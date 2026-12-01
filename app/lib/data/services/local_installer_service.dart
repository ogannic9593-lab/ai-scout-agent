import 'dart:io';

class InstallResult {
  final bool ok;
  final String message;
  final String targetPath;
  const InstallResult({required this.ok, required this.message, this.targetPath = ''});
}

class LocalInstallerService {
  bool get isSupported => Platform.isWindows;

  List<String> _skillDirs() {
    if (!Platform.isWindows) return [];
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
    if (!Platform.isWindows) return found;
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

    String repoSlug = '';
    String skillName = '';

    final cmdMatch = RegExp(
      r'^npx skills add ([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)(?:\s+--skill\s+([A-Za-z0-9_.-]+))?',
    ).firstMatch(installCommand.trim());
    if (cmdMatch != null) {
      repoSlug = cmdMatch.group(1)!;
      skillName = cmdMatch.group(2) ?? '';
    } else {
      final urlMatch = RegExp(r'^https://github\.com/([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)').firstMatch(repoUrl.trim());
      if (urlMatch != null) {
        repoSlug = urlMatch.group(1)!.replaceAll(RegExp(r'\.git$'), '');
      }
    }

    if (repoSlug.isEmpty) {
      return const InstallResult(ok: false, message: 'ไม่พบ Repository ปลายทางสำหรับติดตั้งสกิลนี้');
    }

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

    final args = skillName.isNotEmpty
        ? 'npx.cmd skills add $repoSlug --skill $skillName -g -y'
        : 'npx.cmd skills add $repoSlug --all -g -y';

    try {
      final result = await Process.run(
        'powershell.exe',
        ['-NoProfile', '-WindowStyle', 'Hidden', '-Command', args],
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
