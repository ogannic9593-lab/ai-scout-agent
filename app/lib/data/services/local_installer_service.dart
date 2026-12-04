import 'dart:io';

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
  bool get isSupported =>
      !Platform.environment.containsKey('FLUTTER_TEST') && Platform.isWindows;

  List<String> _skillDirs() {
    if (!isSupported) return [];
    final home = Platform.environment['USERPROFILE'] ?? '';
    if (home.isEmpty) return [];
    return [
      '$home\\.gemini\\config\\skills',
      '$home\\.agents\\skills',
    ];
  }

  String get primaryGlobalDir {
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
    if (cleanTarget.isEmpty ||
        cleanTarget == '.' ||
        cleanTarget.contains('..') ||
        cleanTarget.contains(':') ||
        cleanTarget.contains('/') ||
        cleanTarget.contains('\\')) {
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

  Future<InstallResult> installSkill({
    required String installCommand,
    required String repoUrl,
  }) async {
    if (!Platform.isWindows) {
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

    // Check if npx exists
    try {
      final npxCheck = await Process.run('where', ['npx.cmd']);
      if (npxCheck.exitCode != 0) {
        return const InstallResult(
          ok: false,
          message: 'เครื่องนี้ยังไม่ได้ติดตั้ง Node.js (ไม่พบ npx) กรุณากด "คัดลอก Prompt" ไปวางให้ AI แทนครับ',
        );
      }
    } catch (_) {}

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
