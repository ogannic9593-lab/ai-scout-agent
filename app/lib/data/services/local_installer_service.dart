import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'skill_security_service.dart';

class InstallResult {
  final bool ok;
  final String message;
  final String targetPath;
  const InstallResult({required this.ok, required this.message, this.targetPath = ''});
}

class InstalledSkillEntry {
  final String folderName;
  final String fullPath;
  final String sourceDirLabel;
  final String description;
  final bool hasSkillMd;

  const InstalledSkillEntry({
    required this.folderName,
    required this.fullPath,
    required this.sourceDirLabel,
    this.description = '',
    this.hasSkillMd = false,
  });
}

class LocalInstallerService {
  final http.Client _httpClient;
  final List<String>? _overrideSkillDirs;

  LocalInstallerService({
    http.Client? httpClient,
    List<String>? overrideSkillDirs,
  })  : _httpClient = httpClient ?? http.Client(),
        _overrideSkillDirs = overrideSkillDirs;

  bool get isSupported =>
      _overrideSkillDirs != null ||
      (!Platform.environment.containsKey('FLUTTER_TEST') && Platform.isWindows);

  List<String> _skillDirs() {
    final overrides = _overrideSkillDirs;
    if (overrides != null) return overrides;
    if (!isSupported) return [];
    final home = Platform.environment['USERPROFILE'] ?? '';
    if (home.isEmpty) return [];
    return [
      '$home\\.gemini\\config\\skills',
      '$home\\.agents\\skills',
    ];
  }

  String get primaryGlobalDir {
    final overrides = _overrideSkillDirs;
    if (overrides != null && overrides.isNotEmpty) {
      return overrides.first;
    }
    final home = Platform.environment['USERPROFILE'] ?? '~';
    return '$home\\.gemini\\config\\skills';
  }

  Future<Set<String>> listInstalledSkills() async {
    final found = <String>{};
    if (!isSupported) return found;
    for (final dirPath in _skillDirs()) {
      try {
        final dir = Directory(dirPath);
        if (await dir.exists()) {
          await for (final entity in dir.list()) {
            if (entity is Directory) {
              final name = entity.path.split(Platform.pathSeparator).last.toLowerCase();
              if (name.isNotEmpty) found.add(name);
            }
          }
        }
      } catch (_) {}
    }
    return found;
  }

  Future<List<InstalledSkillEntry>> listInstalledSkillEntries() async {
    final entries = <InstalledSkillEntry>[];
    final seenFolders = <String>{};
    if (!isSupported) return entries;

    for (final dirPath in _skillDirs()) {
      final dirLabel = dirPath.contains('.gemini') ? '.gemini\\config\\skills' : '.agents\\skills';
      try {
        final dir = Directory(dirPath);
        if (!await dir.exists()) continue;
        await for (final entity in dir.list()) {
          if (entity is! Directory) continue;
          final folderName = entity.path.split(Platform.pathSeparator).last;
          final key = '${dirLabel.toLowerCase()}::$folderName';
          if (folderName.isEmpty || seenFolders.contains(key)) continue;
          seenFolders.add(key);

          String desc = '';
          bool hasMd = false;
          final skillMd = File('${entity.path}${Platform.pathSeparator}SKILL.md');
          if (await skillMd.exists()) {
            hasMd = true;
            try {
              final raw = await skillMd.readAsString();
              final m = RegExp(r'^description:\s*(.+)$', multiLine: true).firstMatch(raw);
              if (m != null) {
                desc = m.group(1)!.replaceAll(RegExp(r'''^["']|["']$'''), '').trim();
              }
            } catch (_) {}
          }
          entries.add(InstalledSkillEntry(
            folderName: folderName,
            fullPath: entity.path,
            sourceDirLabel: dirLabel,
            description: desc,
            hasSkillMd: hasMd,
          ));
        }
      } catch (_) {}
    }
    entries.sort((a, b) => a.folderName.toLowerCase().compareTo(b.folderName.toLowerCase()));
    return entries;
  }

  Future<InstallResult> uninstallSkill(String skillOrFolderName) async {
    if (!isSupported) {
      return const InstallResult(
        ok: false,
        message: 'การถอนการติดตั้งอัตโนมัติรองรับเฉพาะบน Windows ครับ',
      );
    }

    final cleanTarget = skillOrFolderName.trim().toLowerCase();
    if (!_isSafeSegment(cleanTarget)) {
      return const InstallResult(ok: false, message: 'ชื่อโฟลเดอร์สกิลไม่ถูกต้อง');
    }

    int removedCount = 0;
    for (final dirPath in _skillDirs()) {
      try {
        final rootDir = Directory(dirPath);
        if (!await rootDir.exists()) continue;
        await for (final entity in rootDir.list()) {
          if (entity is! Directory) continue;
          final folder = entity.path.split(Platform.pathSeparator).last;
          if (folder.toLowerCase() == cleanTarget) {
            await entity.delete(recursive: true);
            removedCount++;
          }
        }
      } catch (e) {
        return InstallResult(ok: false, message: 'ถอนการติดตั้งไม่สำเร็จ: $e');
      }
    }

    if (removedCount == 0) {
      return InstallResult(ok: false, message: 'ไม่พบโฟลเดอร์สกิล "$skillOrFolderName" ในเครื่อง');
    }
    return InstallResult(
      ok: true,
      message: 'ถอนการติดตั้ง "$skillOrFolderName" ออกเรียบร้อยแล้ว ($removedCount ตำแหน่ง)',
    );
  }

  static bool _isSafeSegment(String seg) {
    final s = seg.trim();
    if (s.isEmpty || s == '.' || s == '..') return false;
    if (s.contains('..') || s.contains(':') || s.contains('/') || s.contains('\\') || s.contains('\u0000')) {
      return false;
    }
    return RegExp(r'^[A-Za-z0-9_.-]+$').hasMatch(s);
  }

  static bool _isSafeRelPath(String rel) {
    final normalized = rel.replaceAll('\\', '/').trim();
    if (normalized.isEmpty || normalized.startsWith('/')) return false;
    final parts = normalized.split('/');
    return parts.every(_isSafeSegment);
  }

  static ({String target, String skillName})? parseInstallTarget({
    required String installCommand,
    required String repoUrl,
  }) {
    final trimmedCmd = installCommand.trim();
    final cmdMatch = RegExp(
      r'^npx\s+skills\s+add\s+([A-Za-z0-9_.-]+(?:/[A-Za-z0-9_.-]+)*)(?:\s+--skill\s+([A-Za-z0-9_.-]+))?(?:\s|$)',
    ).firstMatch(trimmedCmd);
    if (cmdMatch != null) {
      final target = cmdMatch.group(1)!;
      final skillName = cmdMatch.group(2) ?? '';
      if (!target.contains('..') && target != '.' && (target.contains('/') || target.contains('.'))) {
        return (target: target, skillName: skillName);
      }
    }

    final cleanUrl = repoUrl.trim();
    final ghMatch = RegExp(r'^https://github\.com/([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)').firstMatch(cleanUrl);
    if (ghMatch != null) {
      final slug = ghMatch.group(1)!.replaceAll(RegExp(r'\.git$'), '');
      if (!slug.contains('..')) return (target: slug, skillName: '');
    }

    final skillsShMatch = RegExp(r'^https://skills\.sh/([A-Za-z0-9_.-]+(?:/[A-Za-z0-9_.-]+)?)/([A-Za-z0-9_.-]+)').firstMatch(cleanUrl);
    if (skillsShMatch != null) {
      final src = skillsShMatch.group(1)!;
      final sid = skillsShMatch.group(2)!;
      if (!src.contains('..') && !sid.contains('..')) {
        return (target: src, skillName: sid);
      }
    }
    return null;
  }

  Future<bool> hasNpxCommand() async {
    if (!Platform.isWindows || Platform.environment.containsKey('FLUTTER_TEST')) return false;
    try {
      final npxCheck = await Process.run('where', ['npx.cmd']);
      return npxCheck.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  /// Shared GitHub tree fetcher: prefers Cloudflare Worker edge cache when no personal token
  /// is supplied so shared school Wi-Fi clubs do not exhaust GitHub's 60 req/hr IP quota.
  static Future<List<String>> fetchGithubTreePaths({
    required String repoSlug,
    String githubToken = '',
    String workerUrl = '',
    http.Client? client,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final cleanSlug = repoSlug.trim();
    final parts = cleanSlug.split('/');
    if (parts.length != 2 ||
        !_isSafeSegment(parts[0]) ||
        !_isSafeSegment(parts[1]) ||
        parts[0].contains('.')) {
      return [];
    }

    final httpClient = client ?? http.Client();
    final ownsClient = client == null;
    try {
      final cleanToken = githubToken.trim();
      final workerBase = workerUrl.trim().replaceAll(RegExp(r'/$'), '');
      final uris = <({Uri uri, Map<String, String> headers})>[
        if (cleanToken.isEmpty && workerBase.isNotEmpty)
          (
            uri: Uri.parse('$workerBase/github-tree?repo=${Uri.encodeQueryComponent(cleanSlug)}'),
            headers: const {'User-Agent': 'AI-Scout-Installer/2.4', 'Accept': 'application/json'},
          ),
        (
          uri: Uri.parse('https://api.github.com/repos/$cleanSlug/git/trees/HEAD?recursive=1'),
          headers: <String, String>{
            'User-Agent': 'AI-Scout-Installer/2.4',
            'Accept': 'application/vnd.github+json',
            if (cleanToken.isNotEmpty) 'Authorization': 'Bearer $cleanToken',
          },
        ),
      ];

      for (final target in uris) {
        try {
          final treeRes = await httpClient.get(target.uri, headers: target.headers).timeout(timeout);
          if (treeRes.statusCode == 200) {
            final treeJson = json.decode(utf8.decode(treeRes.bodyBytes));
            if (treeJson is Map<String, dynamic>) {
              final paths = <String>[];
              for (final node in (treeJson['tree'] as List<dynamic>? ?? const [])) {
                if (node is Map<String, dynamic> && node['type'] == 'blob') {
                  final p = (node['path'] ?? '').toString();
                  if (p.isNotEmpty) paths.add(p);
                }
              }
              if (paths.isNotEmpty) return paths;
            }
          }
        } catch (_) {}
      }
      return [];
    } finally {
      if (ownsClient) {
        httpClient.close();
      }
    }
  }

  /// Installs a skill directly from GitHub via HTTPS without requiring Node.js / npx.
  /// Validates paths against traversal and scans every downloaded file before writing to disk.
  Future<InstallResult> installFromGithubDirect({
    required String repoSlug,
    String skillName = '',
    String githubToken = '',
    String workerUrl = '',
  }) async {
    final cleanSlug = repoSlug.trim();
    final slugParts = cleanSlug.split('/');
    if (slugParts.length != 2 ||
        !_isSafeSegment(slugParts[0]) ||
        !_isSafeSegment(slugParts[1]) ||
        slugParts[0].contains('.')) {
      return const InstallResult(ok: false, message: 'รูปแบบ GitHub Repository ไม่ถูกต้อง');
    }
    if (skillName.isNotEmpty && !_isSafeSegment(skillName)) {
      return const InstallResult(ok: false, message: 'ชื่อสกิลไม่ถูกต้อง (ป้องกัน path traversal)');
    }

    // Map<folderName, Map<relativeFilePath, fileBytes>>
    final stagedFolders = <String, Map<String, List<int>>>{};

    final repoPaths = await fetchGithubTreePaths(
      repoSlug: cleanSlug,
      githubToken: githubToken,
      workerUrl: workerUrl,
      client: _httpClient,
      timeout: const Duration(seconds: 12),
    );

    final wantedLower = skillName.toLowerCase();
    final repoFolderFallback = slugParts[1];
    final installPlans = <({String folderName, String repoPrefix, List<String> paths})>[];

    if (repoPaths.isNotEmpty) {
      final skillMdPaths = repoPaths.where((p) => p.toLowerCase() == 'skill.md' || p.toLowerCase().endsWith('/skill.md')).toList();
      if (wantedLower.isNotEmpty) {
        String? matchedPrefix;
        for (final md in skillMdPaths) {
          final lower = md.toLowerCase();
          if (lower == '$wantedLower/skill.md' || lower.endsWith('/$wantedLower/skill.md')) {
            matchedPrefix = md.substring(0, md.length - 'skill.md'.length);
            break;
          }
        }
        if (matchedPrefix != null) {
          final files = repoPaths
              .where((p) => p.startsWith(matchedPrefix!) && SkillSecurityService.isScannableTextPath(p))
              .take(30)
              .toList();
          // Reject if any blocked binary exists in this skill folder
          final binaries = repoPaths.where((p) => p.startsWith(matchedPrefix!) && SkillSecurityService.isBlockedBinaryPath(p));
          if (binaries.isNotEmpty) {
            return InstallResult(ok: false, message: '🚫 พบไฟล์ปฏิบัติการอันตราย (${binaries.first}) ในสกิล จึงยกเลิกการติดตั้ง');
          }
          if (files.isNotEmpty) {
            installPlans.add((folderName: skillName, repoPrefix: matchedPrefix, paths: files));
          }
        } else if (skillMdPaths.contains('SKILL.md') || repoPaths.contains('SKILL.md')) {
          final files = repoPaths.where((p) => !p.contains('/') && SkillSecurityService.isScannableTextPath(p)).take(10).toList();
          if (files.isNotEmpty) {
            installPlans.add((folderName: skillName, repoPrefix: '', paths: files));
          }
        }
      } else {
        // Install all SKILL.md packs (or root SKILL.md under repo name)
        for (final md in skillMdPaths.take(12)) {
          final prefix = md.length > 'skill.md'.length ? md.substring(0, md.length - 'skill.md'.length) : '';
          final dirSeg = prefix.isEmpty
              ? repoFolderFallback
              : prefix.split('/').where((s) => s.isNotEmpty).last;
          if (!_isSafeSegment(dirSeg)) continue;
          final binaries = repoPaths.where((p) =>
              (prefix.isEmpty ? !p.contains('/') : p.startsWith(prefix)) && SkillSecurityService.isBlockedBinaryPath(p));
          if (binaries.isNotEmpty) {
            return InstallResult(ok: false, message: '🚫 พบไฟล์ปฏิบัติการอันตราย (${binaries.first}) จึงยกเลิกการติดตั้ง');
          }
          final files = repoPaths
              .where((p) => (prefix.isEmpty ? !p.contains('/') : p.startsWith(prefix)) && SkillSecurityService.isScannableTextPath(p))
              .take(15)
              .toList();
          if (files.isNotEmpty) {
            installPlans.add((folderName: dirSeg, repoPrefix: prefix, paths: files));
          }
        }
      }
    }

    // Download plan files OR fallback raw SKILL.md probes if tree API unavailable/rate-limited
    if (installPlans.isNotEmpty) {
      for (final plan in installPlans) {
        final fileMap = <String, List<int>>{};
        for (final repoPath in plan.paths) {
          final relPath = plan.repoPrefix.isEmpty
              ? repoPath
              : repoPath.substring(plan.repoPrefix.length);
          if (!_isSafeRelPath(relPath)) continue;
          try {
            final res = await _httpClient
                .get(Uri.parse('https://raw.githubusercontent.com/$cleanSlug/HEAD/$repoPath'),
                    headers: {'User-Agent': 'AI-Scout-Installer/2.4'})
                .timeout(const Duration(seconds: 10));
            if (res.statusCode == 200 && res.bodyBytes.length <= 262144) {
              final text = utf8.decode(res.bodyBytes, allowMalformed: true);
              final findings = SkillSecurityService.scanText(text, fileHint: relPath);
              if (findings.any((f) => f.severity == SecurityLevel.blocked)) {
                return InstallResult(
                  ok: false,
                  message: '🚫 บล็อกระหว่างดาวน์โหลด: พบคำสั่งอันตรายใน $relPath',
                );
              }
              fileMap[relPath] = res.bodyBytes;
            }
          } catch (_) {}
        }
        if (fileMap.isNotEmpty) {
          stagedFolders[plan.folderName] = fileMap;
        }
      }
    } else {
      final probePaths = <String>[
        if (skillName.isNotEmpty) ...[
          'skills/$skillName/SKILL.md',
          '.agents/skills/$skillName/SKILL.md',
          '.gemini/config/skills/$skillName/SKILL.md',
          '$skillName/SKILL.md',
        ],
        'SKILL.md',
      ];
      final targetFolder = skillName.isNotEmpty ? skillName : repoFolderFallback;
      if (_isSafeSegment(targetFolder)) {
        outer:
        for (final branch in ['main', 'master']) {
          for (final p in probePaths) {
            try {
              final res = await _httpClient
                  .get(Uri.parse('https://raw.githubusercontent.com/$cleanSlug/$branch/$p'),
                      headers: {'User-Agent': 'AI-Scout-Installer/2.4'})
                  .timeout(const Duration(seconds: 8));
              if (res.statusCode == 200 && res.bodyBytes.length > 20 && res.bodyBytes.length <= 262144) {
                final text = utf8.decode(res.bodyBytes, allowMalformed: true);
                final findings = SkillSecurityService.scanText(text, fileHint: p);
                if (findings.any((f) => f.severity == SecurityLevel.blocked)) {
                  return InstallResult(
                    ok: false,
                    message: '🚫 บล็อกระหว่างดาวน์โหลด: พบคำสั่งอันตรายใน $p',
                  );
                }
                stagedFolders[targetFolder] = {'SKILL.md': res.bodyBytes};
                break outer;
              }
            } catch (_) {}
          }
        }
      }
    }

    if (stagedFolders.isEmpty) {
      return InstallResult(
        ok: false,
        message: 'ไม่พบไฟล์ SKILL.md ที่ปลอดภัยใน $cleanSlug (หากสกิลซับซ้อน ลองติดตั้ง Node.js หรือใช้ปุ่มคัดลอก Prompt แทนครับ)',
      );
    }

    // Write staged verified files atomically to every target skills root
    final createdDirs = <Directory>[];
    try {
      for (final rootPath in _skillDirs()) {
        for (final entry in stagedFolders.entries) {
          if (!_isSafeSegment(entry.key)) continue;
          final skillDir = Directory('$rootPath${Platform.pathSeparator}${entry.key}');
          await skillDir.create(recursive: true);
          createdDirs.add(skillDir);
          for (final fEntry in entry.value.entries) {
            if (!_isSafeRelPath(fEntry.key)) continue;
            final outFile = File(
              '${skillDir.path}${Platform.pathSeparator}${fEntry.key.replaceAll('/', Platform.pathSeparator)}',
            );
            await outFile.parent.create(recursive: true);
            await outFile.writeAsBytes(fEntry.value, flush: true);
          }
        }
      }
    } catch (e) {
      for (final d in createdDirs) {
        try {
          if (await d.exists()) await d.delete(recursive: true);
        } catch (_) {}
      }
      return InstallResult(ok: false, message: 'เขียนไฟล์สกิลลงเครื่องไม่สำเร็จ: $e');
    }

    return InstallResult(
      ok: true,
      message: 'ติดตั้งสกิลจาก $cleanSlug ลงเครื่องสำเร็จแล้ว (${stagedFolders.length} โฟลเดอร์ • โหมดติดตั้งตรง ไม่ต้องใช้ Node.js)!',
      targetPath: primaryGlobalDir,
    );
  }

  Future<InstallResult> installSkill({
    required String installCommand,
    required String repoUrl,
    String githubToken = '',
    String workerUrl = '',
  }) async {
    if (!isSupported) {
      return const InstallResult(
        ok: false,
        message: 'การติดตั้งลงโฟลเดอร์ Global อัตโนมัติรองรับเฉพาะโปรแกรมบน Windows ครับ (บนมือถือให้กดคัดลอก Prompt แทน)',
      );
    }

    final parsed = parseInstallTarget(installCommand: installCommand, repoUrl: repoUrl);
    if (parsed == null) {
      return const InstallResult(ok: false, message: 'ไม่พบ Repository ปลายทางสำหรับติดตั้งสกิลนี้');
    }
    final repoSlug = parsed.target;
    final skillName = parsed.skillName;
    final isGithubSlug = repoSlug.contains('/') && !repoSlug.split('/').first.contains('.');

    if (!await hasNpxCommand()) {
      if (isGithubSlug) {
        return installFromGithubDirect(
          repoSlug: repoSlug,
          skillName: skillName,
          githubToken: githubToken,
          workerUrl: workerUrl,
        );
      }
      return InstallResult(
        ok: false,
        message: 'สกิลจากโดเมน $repoSlug ต้องใช้ Node.js (npx) — ติดตั้ง Node.js ได้ที่ https://nodejs.org/ หรือกด "คัดลอก Prompt" ให้ AI แทนครับ',
      );
    }

    final npxArgs = <String>[
      'skills',
      'add',
      repoSlug,
      if (skillName.isNotEmpty) ...['--skill', skillName] else '--all',
      '-g',
      '-y',
    ];

    try {
      final result = await Process.run(
        'npx.cmd',
        npxArgs,
        runInShell: false,
      ).timeout(const Duration(minutes: 2));

      if (result.exitCode == 0) {
        return InstallResult(
          ok: true,
          message: 'ติดตั้งสกิลจาก $repoSlug ลงโฟลเดอร์ Global สำเร็จแล้ว!',
          targetPath: primaryGlobalDir,
        );
      }
      if (isGithubSlug) {
        // Fallback smoothly to Direct GitHub Installer if npx failed on network/registry quirks
        final directRes = await installFromGithubDirect(
          repoSlug: repoSlug,
          skillName: skillName,
          githubToken: githubToken,
          workerUrl: workerUrl,
        );
        if (directRes.ok) return directRes;
      }
      final errText = (result.stderr.toString().isNotEmpty ? result.stderr : result.stdout).toString().trim();
      return InstallResult(
        ok: false,
        message: 'ติดตั้งไม่สำเร็จ: ${errText.length > 180 ? errText.substring(0, 180) : errText}',
      );
    } catch (e) {
      return InstallResult(ok: false, message: 'เกิดข้อผิดพลาดขณะติดตั้ง: $e');
    }
  }
}
