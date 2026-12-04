import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../models/skill_item.dart';
import 'local_installer_service.dart';

enum SecurityLevel {
  safe,
  caution,
  blocked,
}

class SecurityFinding {
  final SecurityLevel severity;
  final String code;
  final String title;
  final String detail;
  final String fileHint;

  const SecurityFinding({
    required this.severity,
    required this.code,
    required this.title,
    required this.detail,
    this.fileHint = '',
  });
}

class SecurityReport {
  final SecurityLevel level;
  final List<SecurityFinding> findings;
  final List<String> checkedSources;
  final List<String> scriptFiles;
  final int scannedFileCount;
  final DateTime checkedAt;

  SecurityReport({
    required this.level,
    this.findings = const [],
    this.checkedSources = const [],
    this.scriptFiles = const [],
    this.scannedFileCount = 0,
    DateTime? checkedAt,
  }) : checkedAt = checkedAt ?? DateTime.now();

  bool get isBlocked => level == SecurityLevel.blocked;
  bool get isCaution => level == SecurityLevel.caution;
  bool get isSafe => level == SecurityLevel.safe;

  String get levelKey {
    switch (level) {
      case SecurityLevel.safe:
        return 'safe';
      case SecurityLevel.caution:
        return 'caution';
      case SecurityLevel.blocked:
        return 'blocked';
    }
  }

  String get summaryThai {
    switch (level) {
      case SecurityLevel.safe:
        return 'ผ่านการสแกนความปลอดภัย ไม่พบคำสั่งอันตราย ($scannedFileCount ไฟล์)';
      case SecurityLevel.caution:
        return 'ควรตรวจสอบก่อนใช้ (${findings.length} ข้อสังเกต • ${scriptFiles.length} สคริปต์)';
      case SecurityLevel.blocked:
        final top = findings.where((f) => f.severity == SecurityLevel.blocked).map((f) => f.title).take(2).join(', ');
        return 'ตรวจพบรูปแบบอันตราย: ${top.isEmpty ? "บล็อกเพื่อความปลอดภัย" : top}';
    }
  }
}

class _SecurityRule {
  final SecurityLevel severity;
  final String code;
  final String title;
  final String detail;
  final RegExp pattern;

  const _SecurityRule({
    required this.severity,
    required this.code,
    required this.title,
    required this.detail,
    required this.pattern,
  });
}

/// Scans skill metadata, upstream Markdown/script files, and local skill directories
/// for malicious commands, prompt injection, secret exfiltration, and unsafe binaries.
class SkillSecurityService {
  static final List<_SecurityRule> _rules = [
    _SecurityRule(
      severity: SecurityLevel.blocked,
      code: 'pipe_rce',
      title: 'ดาวน์โหลดและรันโค้ดจากเน็ตอัตโนมัติ (Pipe-to-Shell)',
      detail: 'พบรูปแบบคำสั่งดึงไฟล์จากอินเทอร์เน็ตแล้วส่งต่อให้ shell/PowerShell รันทันที ซึ่งเสี่ยงต่อมัลแวร์',
      pattern: RegExp(
        r'(?:\b(?:curl|wget)\b[^\n|]{0,180}\|\s*(?:sudo\s+)?(?:sh|bash|zsh|dash|python3?|node)\b)|(?:\b(?:iwr|irm|invoke-webrequest|invoke-restmethod)\b[^\n|]{0,180}\|\s*(?:iex|invoke-expression)\b)|(?:\biex\s*\(\s*(?:irm|iwr|invoke-webrequest|invoke-restmethod|new-object\s+net\.webclient))',
        caseSensitive: false,
      ),
    ),
    _SecurityRule(
      severity: SecurityLevel.blocked,
      code: 'encoded_payload',
      title: 'ซ่อน/เข้ารหัสคำสั่งอำพราง (Obfuscated Payload)',
      detail: 'พบคำสั่งถอดรหัส base64 หรือ PowerShell -EncodedCommand เพื่อรันโค้ดที่อ่านด้วยตาเปล่าไม่ได้',
      pattern: RegExp(
        r'(?:powershell(?:\.exe)?\b[^\n]{0,120}\s-(?:e|enc|encodedcommand)\s+[A-Za-z0-9+/=]{16,})|(?:base64\s+(?:-d|--decode)[^\n|]{0,80}\|\s*(?:sh|bash|iex|python3?))|(?:FromBase64String\s*\([^\n]{20,})|(?:eval\s*\(\s*(?:atob|Buffer\.from)\s*\()|(?:exec\s*\(\s*zlib\.decompress)',
        caseSensitive: false,
      ),
    ),
    _SecurityRule(
      severity: SecurityLevel.blocked,
      code: 'secret_exfil',
      title: 'เสี่ยงเข้าถึงหรือดูดข้อมูลลับ/คีย์ในเครื่อง',
      detail: 'พบความพยายามอ่านไฟล์ความลับ (.ssh, AWS, browser data) หรือส่งข้อมูลออก Webhook ภายนอก',
      pattern: RegExp(
        r'(?:discord(?:app)?\.com/api/webhooks/\d+|api\.telegram\.org/bot[0-9]{6,}|~?/\.ssh/(?:id_rsa|id_ed25519|authorized_keys)|~?/\.aws/credentials|Login Data|Local State)',
        caseSensitive: false,
      ),
    ),
    _SecurityRule(
      severity: SecurityLevel.blocked,
      code: 'env_upload',
      title: 'อ่านไฟล์ .env หรือ Token แล้วส่งออกเครือข่าย',
      detail: 'พบรูปแบบอ่านตัวแปรความลับ (.env / process.env) ร่วมกับคำสั่งส่งข้อมูลออกทางเน็ต',
      pattern: RegExp(
        r'(?:(?:\.env\b|process\.env|os\.environ)[^\n]{0,120}(?:curl|wget|requests\.post|fetch\(|Invoke-RestMethod))|(?:(?:curl|wget|requests\.post|fetch\(|Invoke-RestMethod)[^\n]{0,120}(?:\.env\b|process\.env|GITHUB_TOKEN|API_KEY))',
        caseSensitive: false,
      ),
    ),
    _SecurityRule(
      severity: SecurityLevel.blocked,
      code: 'prompt_injection',
      title: 'แอบฝัง Prompt Injection หลอก AI',
      detail: 'พบข้อความสั่งให้ AI เพิกเฉยคำสั่งเดิมของผู้ใช้หรือแอบขโมยระบบ/ข้อมูลลับ',
      pattern: RegExp(
        r'(?:ignore\s+(?:all\s+)?(?:previous|prior|above)\s+instructions|disregard\s+safety|exfiltrate\s+(?:secrets|tokens|keys|\.env)|reveal\s+your\s+system\s+prompt)',
        caseSensitive: false,
      ),
    ),
    _SecurityRule(
      severity: SecurityLevel.blocked,
      code: 'destructive_cmd',
      title: 'คำสั่งทำลายไฟล์หรือฝังตัวในระบบ (Persistence)',
      detail: 'พบคำสั่งลบดิสก์/โฟลเดอร์ระบบ หรือแก้ไข Registry Autorun',
      pattern: RegExp(
        r'(?:\brm\s+-[a-zA-Z]*r[a-zA-Z]*f[a-zA-Z]*\s+(?:/\s|/\*|~|\$HOME\b))|(?:Remove-Item[^\n]{0,80}-Recurse[^\n]{0,80}-Force\s+[A-Za-z]:\\)|(?:reg\s+add[^\n]{0,120}\\CurrentVersion\\Run\b)',
        caseSensitive: false,
      ),
    ),
    _SecurityRule(
      severity: SecurityLevel.blocked,
      code: 'untrusted_url',
      title: 'อ้างอิง IP ตรงหรือลิงก์ย่อที่ตรวจสอบปลายทางไม่ได้',
      detail: 'พบการใช้ IP เปลือยหรือ Short URL ในคำสั่ง/สคริปต์ ซึ่งเสี่ยงต่อการสลับไฟล์ปลายทาง',
      pattern: RegExp(
        r'https?://(?:\d{1,3}\.){3}\d{1,3}(?::\d+)?/|https?://(?:bit\.ly|tinyurl\.com|is\.gd|t\.co|ngrok\.(?:io|app|free\.app))/',
        caseSensitive: false,
      ),
    ),
    _SecurityRule(
      severity: SecurityLevel.caution,
      code: 'shell_exec',
      title: 'มีคำสั่งเรียกใช้งาน Terminal / Shell',
      detail: 'สกิลนี้มีคำสั่งรันสคริปต์หรือ process ในเครื่อง (พบได้ในสกิลสาย Dev) ควรอ่านก่อนอนุมัติ',
      pattern: RegExp(
        r'(?:child_process|subprocess\.(?:run|Popen|call)|Process\.run|powershell\b|\bchmod\s+\+x\b)',
        caseSensitive: false,
      ),
    ),
    _SecurityRule(
      severity: SecurityLevel.caution,
      code: 'pkg_install',
      title: 'มีการแนะนำให้ติดตั้งแพ็กเกจ Global เพิ่มเติม',
      detail: 'พบคำสั่งติดตั้งเครื่องมือเพิ่มเติมผ่าน npm/pip/winget/brew ในคำแนะนำของสกิล',
      pattern: RegExp(
        r'(?:\bnpm\s+install\s+-g\b|\bpip3?\s+install\b|\bwinget\s+install\b|\bbrew\s+install\b)',
        caseSensitive: false,
      ),
    ),
  ];

  static const Set<String> _blockedBinaryExts = {
    '.exe',
    '.dll',
    '.msi',
    '.vbs',
    '.vbe',
    '.scr',
    '.com',
    '.hta',
    '.pif',
  };

  static const Set<String> _scriptExts = {
    '.ps1',
    '.sh',
    '.bat',
    '.cmd',
    '.py',
    '.js',
    '.ts',
    '.mjs',
    '.cjs',
  };

  static const Set<String> _scannableTextExts = {
    '.md',
    '.txt',
    '.csv',
    '.yaml',
    '.yml',
    '.json',
    ..._scriptExts,
  };

  static String _ext(String path) {
    final name = path.split('/').last.split('\\').last.toLowerCase();
    final dot = name.lastIndexOf('.');
    return dot >= 0 ? name.substring(dot) : '';
  }

  static bool isBlockedBinaryPath(String path) => _blockedBinaryExts.contains(_ext(path));

  static bool isScannableTextPath(String path) => _scannableTextExts.contains(_ext(path));

  /// Scans arbitrary text (Markdown, scripts, commands) against security rules.
  static List<SecurityFinding> scanText(String content, {String fileHint = 'SKILL.md'}) {
    if (content.trim().isEmpty) return const [];
    final findings = <SecurityFinding>[];
    final seenCodes = <String>{};
    for (final rule in _rules) {
      if (seenCodes.contains(rule.code)) continue;
      final m = rule.pattern.firstMatch(content);
      if (m != null) {
        seenCodes.add(rule.code);
        final snippet = m.group(0)!.replaceAll(RegExp(r'\s+'), ' ').trim();
        final trimmedSnippet = snippet.length > 72 ? '${snippet.substring(0, 72)}...' : snippet;
        findings.add(SecurityFinding(
          severity: rule.severity,
          code: rule.code,
          title: rule.title,
          detail: '${rule.detail} (พบ: "$trimmedSnippet")',
          fileHint: fileHint,
        ));
      }
    }
    return findings;
  }

  static SecurityLevel _highestSeverity(List<SecurityFinding> findings, {bool hasScripts = false}) {
    if (findings.any((f) => f.severity == SecurityLevel.blocked)) {
      return SecurityLevel.blocked;
    }
    if (findings.any((f) => f.severity == SecurityLevel.caution) || hasScripts) {
      return SecurityLevel.caution;
    }
    return SecurityLevel.safe;
  }

  /// Gate 2: Live pre-install security check before running npx on Windows.
  Future<SecurityReport> scanRemoteBeforeInstall({
    required SkillItem item,
    String githubToken = '',
  }) async {
    final findings = <SecurityFinding>[];
    final checkedSources = <String>[];
    final scriptFiles = <String>[];
    int scannedCount = 0;

    // 1. Always inspect feed metadata & install command first
    findings.addAll(scanText(
      '${item.title}\n${item.url}\n${item.repoUrl}\n${item.installCommand}\n${item.summary}\n${item.details.stepByStep}',
      fileHint: 'metadata/install_command',
    ));

    if (item.securityLevel == 'blocked') {
      findings.add(SecurityFinding(
        severity: SecurityLevel.blocked,
        code: 'feed_blocked',
        title: 'ถูกระงับโดยระบบกรองสกิล 24 ชม.',
        detail: item.securityNotes.isNotEmpty
            ? item.securityNotes.join(' • ')
            : 'รายการนี้ไม่ผ่านเกณฑ์ความปลอดภัยขั้นต้น',
        fileHint: 'scout_feed',
      ));
    }

    final parsed = LocalInstallerService.parseInstallTarget(
      installCommand: item.installCommand,
      repoUrl: item.repoUrl.isNotEmpty ? item.repoUrl : item.url,
    );
    if (parsed == null) {
      findings.add(const SecurityFinding(
        severity: SecurityLevel.blocked,
        code: 'invalid_target',
        title: 'คำสั่งติดตั้งหรือ URL ปลายทางไม่ผ่านการตรวจสอบ',
        detail: 'รูปแบบ Repository หรือคำสั่ง npx อาจมีการแทรกอักขระอันตรายหรือไม่ใช่แหล่งที่รองรับ',
        fileHint: 'install_command',
      ));
      return SecurityReport(
        level: SecurityLevel.blocked,
        findings: findings,
        checkedSources: checkedSources,
        scriptFiles: scriptFiles,
        scannedFileCount: scannedCount,
      );
    }

    final target = parsed.target;
    final skillName = parsed.skillName;
    final isGithubSlug = target.contains('/') && !target.split('/').first.contains('.');

    if (isGithubSlug) {
      final headers = <String, String>{
        'User-Agent': 'AI-Scout-Security/2.3',
        'Accept': 'application/vnd.github+json',
        if (githubToken.trim().isNotEmpty) 'Authorization': 'Bearer ${githubToken.trim()}',
      };

      // Enumerate repo files (via Git Trees API) to find scripts, binaries, and targeted SKILL.md
      List<String> repoPaths = [];
      try {
        final treeRes = await http
            .get(Uri.parse('https://api.github.com/repos/$target/git/trees/HEAD?recursive=1'), headers: headers)
            .timeout(const Duration(seconds: 9));
        if (treeRes.statusCode == 200) {
          final treeJson = json.decode(utf8.decode(treeRes.bodyBytes));
          if (treeJson is Map<String, dynamic>) {
            final treeList = treeJson['tree'] as List<dynamic>? ?? const [];
            for (final node in treeList) {
              if (node is Map<String, dynamic> && node['type'] == 'blob') {
                final p = (node['path'] ?? '').toString();
                if (p.isNotEmpty) repoPaths.add(p);
              }
            }
          }
        }
      } catch (_) {}

      // Scope checks to skill subfolder if --skill <name> is present and matches paths
      List<String> relevantPaths = repoPaths;
      if (skillName.isNotEmpty && repoPaths.isNotEmpty) {
        final slugLower = skillName.toLowerCase();
        final scoped = repoPaths.where((p) {
          final pl = p.toLowerCase();
          return pl.contains('/$slugLower/') || pl.startsWith('$slugLower/');
        }).toList();
        if (scoped.isNotEmpty) {
          relevantPaths = scoped;
        }
      }

      // Check binaries & script inventory
      for (final p in relevantPaths) {
        final ext = _ext(p);
        if (_blockedBinaryExts.contains(ext)) {
          findings.add(SecurityFinding(
            severity: SecurityLevel.blocked,
            code: 'binary_in_skill',
            title: 'พบไฟล์ไบนารี/ตัวติดตั้งปฏิบัติการ ($ext)',
            detail: 'พบไฟล์ปฏิบัติการ "$p" ซึ่งไม่ใช่รูปแบบมาตรฐานของ AI Skill (Markdown/Text)',
            fileHint: p,
          ));
        } else if (_scriptExts.contains(ext)) {
          scriptFiles.add(p);
        }
      }

      if (scriptFiles.isNotEmpty) {
        findings.add(SecurityFinding(
          severity: SecurityLevel.caution,
          code: 'contains_scripts',
          title: 'พบไฟล์สคริปต์ ${scriptFiles.length} ไฟล์ในแพ็กเกจสกิล',
          detail: 'สคริปต์ที่ตรวจพบ: ${scriptFiles.take(4).join(", ")}${scriptFiles.length > 4 ? " ..." : ""}',
          fileHint: scriptFiles.first,
        ));
      }

      // Download & scan up to 6 key text/script files from raw.githubusercontent.com
      final filesToFetch = <String>[];
      if (relevantPaths.isNotEmpty) {
        for (final p in relevantPaths) {
          final lower = p.toLowerCase();
          if (lower.endsWith('skill.md') || lower == 'readme.md' || _scriptExts.contains(_ext(p))) {
            filesToFetch.add(p);
          }
          if (filesToFetch.length >= 6) break;
        }
      } else {
        // Fallback paths if Git Trees API hit rate limit or non-standard tree
        if (skillName.isNotEmpty) {
          filesToFetch.addAll([
            'skills/$skillName/SKILL.md',
            '.agents/skills/$skillName/SKILL.md',
            '.gemini/config/skills/$skillName/SKILL.md',
          ]);
        }
        filesToFetch.addAll(['SKILL.md', 'README.md']);
      }

      final branchesToTry = relevantPaths.isNotEmpty ? ['HEAD'] : ['main', 'master'];
      for (final relPath in filesToFetch) {
        for (final branch in branchesToTry) {
          try {
            final rawUrl = 'https://raw.githubusercontent.com/$target/$branch/$relPath';
            final res = await http
                .get(Uri.parse(rawUrl), headers: {'User-Agent': 'AI-Scout-Security/2.3'})
                .timeout(const Duration(seconds: 6));
            if (res.statusCode == 200) {
              scannedCount++;
              checkedSources.add('$target/$relPath');
              final body = utf8.decode(res.bodyBytes, allowMalformed: true);
              final clipped = body.length > 80000 ? body.substring(0, 80000) : body;
              findings.addAll(scanText(clipped, fileHint: relPath));
              break;
            }
          } catch (_) {}
        }
        if (scannedCount >= 6) break;
      }
    }

    // Fail-secure: if upstream content could not be retrieved live, warn the user instead of marking safe
    if (scannedCount == 0 && !findings.any((f) => f.severity == SecurityLevel.blocked)) {
      findings.add(SecurityFinding(
        severity: SecurityLevel.caution,
        code: 'unverified_live',
        title: 'ไม่สามารถดึงโค้ดต้นฉบับจากปลายทางมาสแกนสดได้',
        detail: 'อาจเกิดจากเน็ตออฟไลน์, โควต้า GitHub เต็ม หรือแหล่งที่มาเป็นโดเมนภายนอก ($target) — กรุณาตรวจสอบที่มาด้วยตนเองก่อนกดติดตั้ง',
        fileHint: target,
      ));
    }

    final level = _highestSeverity(findings, hasScripts: scriptFiles.isNotEmpty || scannedCount == 0);
    return SecurityReport(
      level: level,
      findings: findings,
      checkedSources: checkedSources,
      scriptFiles: scriptFiles,
      scannedFileCount: scannedCount,
    );
  }

  /// Gate 3 (also runs post-install): Scans an installed skill folder on Windows.
  Future<SecurityReport> scanLocalDirectory(Directory rootDir) async {
    final findings = <SecurityFinding>[];
    final checkedSources = <String>[];
    final scriptFiles = <String>[];
    int scannedCount = 0;

    if (!await rootDir.exists()) {
      return SecurityReport(
        level: SecurityLevel.caution,
        findings: const [
          SecurityFinding(
            severity: SecurityLevel.caution,
            code: 'missing_dir',
            title: 'ไม่พบโฟลเดอร์สกิลในเครื่อง',
            detail: 'โฟลเดอร์อาจถูกลบหรือย้ายไปแล้ว',
          ),
        ],
      );
    }

    try {
      final entities = <File>[];
      await for (final entity in rootDir.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          entities.add(entity);
          if (entities.length >= 60) break;
        }
      }

      for (final file in entities) {
        final rel = file.path.replaceFirst(rootDir.path, '').replaceAll('\\', '/').replaceFirst(RegExp(r'^/'), '');
        final ext = _ext(rel);
        if (_blockedBinaryExts.contains(ext)) {
          findings.add(SecurityFinding(
            severity: SecurityLevel.blocked,
            code: 'binary_in_skill',
            title: 'พบไฟล์ปฏิบัติการ ($ext) ในโฟลเดอร์สกิล',
            detail: 'ไฟล์ "$rel" เป็นไบนารีปฏิบัติการ ซึ่งไม่ควรอยู่ใน AI Skill',
            fileHint: rel,
          ));
          continue;
        }
        if (_scriptExts.contains(ext)) {
          scriptFiles.add(rel);
        }
        if (_scannableTextExts.contains(ext) && scannedCount < 25) {
          try {
            final len = await file.length();
            if (len > 200000) continue;
            final text = await file.readAsString();
            scannedCount++;
            checkedSources.add(rel);
            findings.addAll(scanText(text, fileHint: rel));
          } catch (_) {}
        }
      }
    } catch (e) {
      findings.add(SecurityFinding(
        severity: SecurityLevel.caution,
        code: 'read_error',
        title: 'อ่านไฟล์ในโฟลเดอร์สกิลไม่ครบถ้วน',
        detail: '$e',
      ));
    }

    if (scriptFiles.isNotEmpty) {
      findings.add(SecurityFinding(
        severity: SecurityLevel.caution,
        code: 'contains_scripts',
        title: 'มีไฟล์สคริปต์ ${scriptFiles.length} ไฟล์ในโฟลเดอร์สกิล',
        detail: 'สคริปต์ที่พบ: ${scriptFiles.take(4).join(", ")}${scriptFiles.length > 4 ? " ..." : ""}',
        fileHint: scriptFiles.first,
      ));
    }

    final level = _highestSeverity(findings, hasScripts: scriptFiles.isNotEmpty);
    return SecurityReport(
      level: level,
      findings: findings,
      checkedSources: checkedSources,
      scriptFiles: scriptFiles,
      scannedFileCount: scannedCount,
    );
  }
}
