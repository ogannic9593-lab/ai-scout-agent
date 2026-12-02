import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import '../models/app_settings.dart';
import '../models/release_info.dart';

const String kCurrentAppVersion = '2.1.0';

class UpdateService {
  bool isNewerVersion(String latestTag, String currentVersion) {
    final cleanLatest = latestTag.replaceFirst(RegExp(r'^v'), '').split('+').first.split('-').first;
    final cleanCurr = currentVersion.replaceFirst(RegExp(r'^v'), '').split('+').first.split('-').first;
    final a = cleanLatest.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final b = cleanCurr.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    for (int i = 0; i < 3; i++) {
      final av = i < a.length ? a[i] : 0;
      final bv = i < b.length ? b[i] : 0;
      if (av > bv) return true;
      if (av < bv) return false;
    }
    return false;
  }

  Future<ReleaseInfo?> checkLatestRelease(AppSettings settings) async {
    final repo = settings.githubRepo.trim();
    if (repo.isEmpty) return null;

    final headers = <String, String>{
      'User-Agent': 'AI-Scout-Club/2.0',
      'Accept': 'application/vnd.github+json',
    };
    if (settings.githubToken.trim().isNotEmpty) {
      headers['Authorization'] = 'Bearer ${settings.githubToken.trim()}';
    }

    try {
      final res = await http
          .get(Uri.parse('https://api.github.com/repos/$repo/releases/latest'), headers: headers)
          .timeout(const Duration(seconds: 10));

      if (res.statusCode == 200) {
        final data = json.decode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final tag = data['tag_name']?.toString() ?? 'v$kCurrentAppVersion';
        final notes = data['body']?.toString() ?? 'อัปเดตประสิทธิภาพและความสามารถใหม่';
        final htmlUrl = data['html_url']?.toString() ?? 'https://github.com/$repo/releases';
        String winUrl = '';
        String apkUrl = '';

        for (final asset in (data['assets'] as List<dynamic>? ?? [])) {
          final a = asset as Map<String, dynamic>;
          final name = a['name']?.toString().toLowerCase() ?? '';
          final dl = a['browser_download_url']?.toString() ?? '';
          if (name.endsWith('.zip') && name.contains('windows')) winUrl = dl;
          if (name.endsWith('.apk')) apkUrl = dl;
        }

        return ReleaseInfo(
          version: tag.replaceFirst(RegExp(r'^v'), ''),
          tagName: tag,
          notes: notes,
          htmlUrl: htmlUrl,
          windowsZipUrl: winUrl,
          androidApkUrl: apkUrl,
          hasUpdate: isNewerVersion(tag, kCurrentAppVersion),
        );
      }
    } catch (_) {}

    // Fallback: Read CHANGELOG.md directly from main branch so What's New always works
    try {
      final clUrl = Uri.parse('https://raw.githubusercontent.com/$repo/main/CHANGELOG.md');
      final res = await http.get(clUrl, headers: headers).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final text = utf8.decode(res.bodyBytes);
        return ReleaseInfo(
          version: kCurrentAppVersion,
          tagName: 'v$kCurrentAppVersion',
          notes: text,
          htmlUrl: 'https://github.com/$repo/releases',
          hasUpdate: false,
        );
      }
    } catch (_) {}

    return const ReleaseInfo(
      version: kCurrentAppVersion,
      tagName: 'v$kCurrentAppVersion',
      notes: 'AI Scout Club v$kCurrentAppVersion\n• ฟิลเตอร์แบบ YouTube/TikTok (เรียงดาว/ยอดติดตั้ง/คะแนน)\n• คัดแยก 7 หมวดหมู่ชมรมโสตฯ\n• อธิบายประโยชน์/ความแตกต่าง/วิธีใช้จากการวิเคราะห์ต้นทาง\n• ติดตั้ง Skill ลง Global ในตัวโปรแกรม Windows\n• ห้อง Chat AI สั่งตั้งเตือน & เฝ้าสกิล 24 ชม.',
      htmlUrl: 'https://github.com/ogannic9593-lab/ai-scout-agent/releases',
      hasUpdate: false,
    );
  }

  Future<String?> applyUpdate(ReleaseInfo info) async {
    if (Platform.isAndroid) {
      final target = info.androidApkUrl.isNotEmpty ? info.androidApkUrl : info.htmlUrl;
      final uri = Uri.parse(target);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return null;
      }
      return 'ไม่สามารถเปิดลิงก์ดาวน์โหลด APK ได้';
    }

    if (Platform.isWindows) {
      if (info.windowsZipUrl.isEmpty) {
        final uri = Uri.parse(info.htmlUrl);
        if (await canLaunchUrl(uri)) await launchUrl(uri, mode: LaunchMode.externalApplication);
        return null;
      }

      try {
        final res = await http.get(Uri.parse(info.windowsZipUrl)).timeout(const Duration(minutes: 2));
        if (res.statusCode != 200) {
          return 'ดาวน์โหลดไฟล์อัปเดตไม่สำเร็จ (HTTP ${res.statusCode})';
        }

        final tempDir = Directory.systemTemp.path;
        final zipFile = File('$tempDir\\ai_scout_update.zip');
        final extractDir = '$tempDir\\ai_scout_extract';
        final swapScript = File('$tempDir\\ai_scout_swap.ps1');
        final appDir = File(Platform.resolvedExecutable).parent.path;
        final exeName = File(Platform.resolvedExecutable).uri.pathSegments.last;

        await zipFile.writeAsBytes(res.bodyBytes);

        final scriptContent = '''
Start-Sleep -Seconds 2
if (Test-Path "$extractDir") { Remove-Item "$extractDir" -Recurse -Force }
Expand-Archive -Path "${zipFile.path}" -DestinationPath "$extractDir" -Force
Copy-Item -Path "$extractDir\\*" -Destination "$appDir" -Recurse -Force
Start-Process -FilePath "$appDir\\$exeName"
''';
        await swapScript.writeAsString(scriptContent);

        await Process.start(
          'powershell.exe',
          ['-NoProfile', '-WindowStyle', 'Hidden', '-ExecutionPolicy', 'Bypass', '-File', swapScript.path],
          mode: ProcessStartMode.detached,
        );
        exit(0);
      } catch (e) {
        return 'อัปเดตอัตโนมัติไม่สำเร็จ: $e (แนะนำให้ตรวจสอบว่าโฟลเดอร์โปรแกรมไม่ได้อยู่ใน Program Files)';
      }
    }

    return 'แพลตฟอร์มนี้ยังไม่รองรับการอัปเดตอัตโนมัติ';
  }
}
