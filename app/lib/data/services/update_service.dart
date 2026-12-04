import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import '../models/app_settings.dart';
import '../models/release_info.dart';

const String kCurrentAppVersion = '2.4.2';

typedef UpdateProgressCallback = void Function(double? progress, String statusText);

class UpdateService {
  final http.Client _httpClient;

  UpdateService({http.Client? httpClient}) : _httpClient = httpClient ?? http.Client();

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

    final token = settings.githubToken.trim();
    final workerBase = settings.workerUrl.trim().replaceAll(RegExp(r'/$'), '');
    final changelogFuture = fetchLatestChangelog(settings);

    // 1. Prefer zero-API-limit release endpoints when no personal PAT is configured
    //    (prevents 60/hr shared-Wi-Fi exhaustion across club laptops/phones).
    if (token.isEmpty) {
      final nonApiCandidates = <Uri>[
        Uri.parse('https://github.com/$repo/releases/latest'),
        if (workerBase.isNotEmpty)
          Uri.parse('$workerBase/latest-release?repo=${Uri.encodeQueryComponent(repo)}'),
      ];
      for (final uri in nonApiCandidates) {
        try {
          final res = await _httpClient.get(
            uri,
            headers: const {'User-Agent': 'AI-Scout-Club/$kCurrentAppVersion', 'Accept': 'application/json'},
          ).timeout(const Duration(seconds: 9));
          if (res.statusCode == 200) {
            final decoded = json.decode(utf8.decode(res.bodyBytes));
            if (decoded is Map<String, dynamic>) {
              final tag = (decoded['tag_name'] ?? '').toString().trim();
              if (tag.isNotEmpty) {
                final changelog = await changelogFuture;
                final winUrl = (decoded['windows_zip_url'] ?? '').toString().trim();
                final apkUrl = (decoded['android_apk_url'] ?? '').toString().trim();
                return ReleaseInfo(
                  version: tag.replaceFirst(RegExp(r'^v'), ''),
                  tagName: tag,
                  notes: (changelog != null && changelog.trim().isNotEmpty)
                      ? changelog.trim()
                      : 'อัปเดตเวอร์ชัน $tag จาก AI Scout Club',
                  htmlUrl: (decoded['html_url'] ?? 'https://github.com/$repo/releases/tag/$tag').toString(),
                  windowsZipUrl: winUrl.isNotEmpty
                      ? winUrl
                      : 'https://github.com/$repo/releases/download/$tag/ai-scout-agent-windows.zip',
                  androidApkUrl: apkUrl.isNotEmpty
                      ? apkUrl
                      : 'https://github.com/$repo/releases/download/$tag/app-release.apk',
                  hasUpdate: isNewerVersion(tag, kCurrentAppVersion),
                );
              }
            }
          }
        } catch (_) {}
      }
    }

    final headers = <String, String>{
      'User-Agent': 'AI-Scout-Club/$kCurrentAppVersion',
      'Accept': 'application/vnd.github+json',
      if (token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    try {
      final res = await _httpClient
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

    // Fallback: reuse CHANGELOG.md from main branch so What's New always works
    try {
      final text = await changelogFuture;
      if (text != null && text.isNotEmpty) {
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
      notes: 'AI Scout Club v$kCurrentAppVersion\n• Chat AI ตอบได้ทุกเรื่องทันทีแม้ไม่ใส่ Key (Club Cloud AI + Auto Model Discovery)\n• อัปเดตความรู้โปรแกรมจาก README + CHANGELOG อัตโนมัติทุกครั้งที่อัปเดต\n• หลอดโหลดอัปเดต 0%–100% แบบ Game Launcher & ทางลัด Desktop',
      htmlUrl: 'https://github.com/ogannic9593-lab/ai-scout-agent/releases',
      hasUpdate: false,
    );
  }

  Future<String?> fetchLatestChangelog(AppSettings settings) async {
    final repo = settings.githubRepo.trim();
    if (repo.isEmpty) return null;
    final headers = <String, String>{'User-Agent': 'AI-Scout-Club/$kCurrentAppVersion'};
    if (settings.githubToken.trim().isNotEmpty) {
      headers['Authorization'] = 'Bearer ${settings.githubToken.trim()}';
    }
    try {
      final res = await _httpClient
          .get(Uri.parse('https://raw.githubusercontent.com/$repo/main/CHANGELOG.md'), headers: headers)
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final text = utf8.decode(res.bodyBytes).trim();
        return text.length > 3200 ? text.substring(0, 3200) : text;
      }
    } catch (_) {}
    return null;
  }

  Future<void> _writeUtf8BomFile(File file, String content) async {
    final bytes = <int>[0xEF, 0xBB, 0xBF, ...utf8.encode(content)];
    await file.writeAsBytes(bytes, flush: true);
  }

  String _toPowerShellEncodedCommand(String command) {
    final utf16Le = <int>[];
    for (final codeUnit in command.codeUnits) {
      utf16Le.add(codeUnit & 0xFF);
      utf16Le.add((codeUnit >> 8) & 0xFF);
    }
    return base64Encode(utf16Le);
  }

  String? _findExeDirectory(String rootPath, String exeName) {
    final direct = File('$rootPath\\$exeName');
    if (direct.existsSync()) return rootPath;

    final rootDir = Directory(rootPath);
    if (!rootDir.existsSync()) return null;
    for (final entity in rootDir.listSync(recursive: true, followLinks: false)) {
      if (entity is File) {
        final name = entity.uri.pathSegments.isNotEmpty ? entity.uri.pathSegments.last : '';
        if (name.toLowerCase() == exeName.toLowerCase()) {
          return entity.parent.path;
        }
      }
    }
    return null;
  }

  Future<String?> ensureDesktopShortcut({String? targetExePath}) async {
    if (!Platform.isWindows || Platform.environment.containsKey('FLUTTER_TEST')) {
      return null;
    }

    final exePath = targetExePath ?? Platform.resolvedExecutable;
    final exeFile = File(exePath);
    if (!exeFile.existsSync()) {
      return 'ไม่พบไฟล์โปรแกรมสำหรับสร้างทางลัด';
    }

    final tempDir = Directory.systemTemp.path;
    final scriptFile = File('$tempDir\\ai_scout_shortcut.ps1');

    try {
      const script = r'''
$ErrorActionPreference = 'Stop'
$desktop = [Environment]::GetFolderPath('Desktop')
if ([string]::IsNullOrWhiteSpace($desktop)) {
  throw 'Desktop folder not found'
}
$lnkPath = Join-Path $desktop 'AI Scout Club.lnk'
$ws = New-Object -ComObject WScript.Shell
$sc = $ws.CreateShortcut($lnkPath)
$sc.TargetPath = $env:AI_SCOUT_EXE
$sc.WorkingDirectory = $env:AI_SCOUT_DIR
$sc.IconLocation = "$($env:AI_SCOUT_EXE),0"
$sc.Description = 'AI Scout Club - 24/7 Skill Radar'
$sc.Save()
''';
      await _writeUtf8BomFile(scriptFile, script);

      final result = await Process.run(
        'powershell.exe',
        [
          '-NoProfile',
          '-WindowStyle',
          'Hidden',
          '-ExecutionPolicy',
          'Bypass',
          '-File',
          scriptFile.path,
        ],
        environment: {
          'AI_SCOUT_EXE': exePath,
          'AI_SCOUT_DIR': exeFile.parent.path,
        },
      ).timeout(const Duration(seconds: 15));

      if (result.exitCode != 0) {
        final err = result.stderr.toString().trim();
        return err.isEmpty ? 'สร้างทางลัดบน Desktop ไม่สำเร็จ (Exit ${result.exitCode})' : 'สร้างทางลัดไม่สำเร็จ: $err';
      }
      return null;
    } catch (e) {
      return 'สร้างทางลัดบน Desktop ไม่สำเร็จ: $e';
    } finally {
      try {
        if (scriptFile.existsSync()) scriptFile.deleteSync();
      } catch (_) {}
    }
  }

  Future<String?> applyUpdate(
    ReleaseInfo info, {
    UpdateProgressCallback? onProgress,
  }) async {
    if (Platform.isAndroid) {
      onProgress?.call(0.5, 'กำลังเปิดลิงก์ดาวน์โหลด APK...');
      final target = info.androidApkUrl.isNotEmpty ? info.androidApkUrl : info.htmlUrl;
      final uri = Uri.parse(target);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        onProgress?.call(1.0, 'เปิดหน้าดาวน์โหลด APK เรียบร้อยแล้ว');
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

      final exeFile = File(Platform.resolvedExecutable);
      final appDir = exeFile.parent.path;
      final exeName = exeFile.uri.pathSegments.isNotEmpty ? exeFile.uri.pathSegments.last : 'ai_scout_agent.exe';

      onProgress?.call(0.01, 'กำลังตรวจสอบสิทธิ์โฟลเดอร์โปรแกรม...');
      // Verify folder write permission before downloading or closing the app
      try {
        final probe = File('$appDir\\.ai_scout_write_probe');
        await probe.writeAsString('ok', flush: true);
        if (probe.existsSync()) await probe.delete();
      } catch (e) {
        return 'ไม่สามารถเขียนไฟล์ทับในโฟลเดอร์โปรแกรมได้ ($e) แนะนำให้ย้ายโฟลเดอร์โปรแกรมออกจาก Program Files ไปไว้ใน Desktop หรือ Downloads';
      }

      final client = http.Client();
      try {
        onProgress?.call(0.03, 'กำลังเชื่อมต่อเซิร์ฟเวอร์ดาวน์โหลด v${info.version}...');
        final req = http.Request('GET', Uri.parse(info.windowsZipUrl))
          ..headers['User-Agent'] = 'AI-Scout-Club/$kCurrentAppVersion';
        final streamedRes = await client.send(req).timeout(const Duration(minutes: 3));

        if (streamedRes.statusCode != 200) {
          return 'ดาวน์โหลดไฟล์อัปเดตไม่สำเร็จ (HTTP ${streamedRes.statusCode})';
        }

        final total = streamedRes.contentLength ?? 0;
        final List<int> bodyBytes = <int>[];
        int received = 0;
        int lastReportBytes = 0;

        await for (final chunk in streamedRes.stream.timeout(const Duration(minutes: 3))) {
          bodyBytes.addAll(chunk);
          received += chunk.length;
          if (received - lastReportBytes >= 65536 || (total > 0 && received >= total)) {
            lastReportBytes = received;
            final recvMb = (received / (1024 * 1024)).toStringAsFixed(1);
            if (total > 0) {
              final totalMb = (total / (1024 * 1024)).toStringAsFixed(1);
              final frac = (received / total).clamp(0.0, 1.0);
              final overall = 0.03 + frac * 0.77; // 3% -> 80%
              onProgress?.call(overall, 'กำลังดาวน์โหลดไฟล์อัปเดต... $recvMb / $totalMb MB');
            } else {
              onProgress?.call(null, 'กำลังดาวน์โหลดไฟล์อัปเดต... $recvMb MB');
            }
          }
        }

        if (total > 0 && bodyBytes.length < total) {
          return 'ดาวน์โหลดไฟล์อัปเดตไม่ครบถ้วน (${bodyBytes.length} / $total bytes) กรุณาลองใหม่อีกครั้ง';
        }
        if (bodyBytes.length < 500000) {
          return 'ดาวน์โหลดไฟล์อัปเดตไม่สำเร็จ (ขนาด ${bodyBytes.length} bytes เล็กผิดปกติ)';
        }
        if (bodyBytes[0] != 0x50 || bodyBytes[1] != 0x4B) {
          return 'ไฟล์อัปเดตที่โหลดมาไม่ใช่ ZIP ที่ถูกต้อง กรุณาลองใหม่อีกครั้ง';
        }

        onProgress?.call(0.83, 'ดาวน์โหลดเสร็จแล้ว กำลังบันทึกและแตกไฟล์...');

        final tempDir = Directory.systemTemp.path;
        final zipFile = File('$tempDir\\ai_scout_update.zip');
        final extractDir = '$tempDir\\ai_scout_extract';
        final extractScript = File('$tempDir\\ai_scout_extract.ps1');
        final swapScript = File('$tempDir\\ai_scout_swap.ps1');

        await zipFile.writeAsBytes(bodyBytes, flush: true);

        final extractDirObj = Directory(extractDir);
        if (extractDirObj.existsSync()) {
          await extractDirObj.delete(recursive: true);
        }

        const extractPs = r'''
$ErrorActionPreference = 'Stop'
if (Test-Path -LiteralPath $env:AI_SCOUT_EXTRACT) {
  Remove-Item -LiteralPath $env:AI_SCOUT_EXTRACT -Recurse -Force
}
Expand-Archive -LiteralPath $env:AI_SCOUT_ZIP -DestinationPath $env:AI_SCOUT_EXTRACT -Force
''';
        await _writeUtf8BomFile(extractScript, extractPs);

        final extractRes = await Process.run(
          'powershell.exe',
          [
            '-NoProfile',
            '-WindowStyle',
            'Hidden',
            '-ExecutionPolicy',
            'Bypass',
            '-File',
            extractScript.path,
          ],
          environment: {
            'AI_SCOUT_ZIP': zipFile.path,
            'AI_SCOUT_EXTRACT': extractDir,
          },
        ).timeout(const Duration(minutes: 2));

        try {
          if (extractScript.existsSync()) extractScript.deleteSync();
        } catch (_) {}

        if (extractRes.exitCode != 0) {
          return 'แตกไฟล์อัปเดตไม่สำเร็จ: ${extractRes.stderr.toString().trim()}';
        }

        onProgress?.call(0.92, 'กำลังตรวจสอบไฟล์และเตรียมติดตั้งเวอร์ชันใหม่...');
        final sourceDir = _findExeDirectory(extractDir, exeName);
        if (sourceDir == null) {
          return 'ไม่พบไฟล์โปรแกรม ($exeName) หลังแตกไฟล์อัปเดต จึงยังไม่ปิดโปรแกรมครับ';
        }

        const swapPs = r'''
$ErrorActionPreference = 'Continue'
$logPath = Join-Path $env:TEMP 'ai_scout_update.log'
function Write-Log($msg) {
  $ts = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
  Add-Content -LiteralPath $logPath -Value "[$ts] $msg" -Encoding UTF8
}

try {
  $appPid = [int]$env:AI_SCOUT_PID
  $src = $env:AI_SCOUT_SRC
  $dst = $env:AI_SCOUT_DST
  $exeName = $env:AI_SCOUT_EXE_NAME
  $targetExe = Join-Path $dst $exeName

  Write-Log "Updater started (PID=$appPid, src=$src, dst=$dst)"
  Wait-Process -Id $appPid -Timeout 20 -ErrorAction SilentlyContinue

  for ($i = 0; $i -lt 15; $i++) {
    $running = Get-Process -ErrorAction SilentlyContinue | Where-Object {
      try { $_.Path -eq $targetExe } catch { $false }
    }
    if (-not $running) { break }
    Start-Sleep -Milliseconds 500
  }
  Start-Sleep -Milliseconds 500

  & robocopy.exe "$src" "$dst" /E /IS /IT /R:8 /W:1 /NFL /NDL /NJH /NJS | Out-Null
  $rc = $LASTEXITCODE
  Write-Log "Robocopy exit code=$rc"

  if ($rc -ge 8) {
    for ($attempt = 1; $attempt -le 5; $attempt++) {
      try {
        Copy-Item -Path "$src\*" -Destination $dst -Recurse -Force -ErrorAction Stop
        Write-Log "Fallback Copy-Item succeeded on attempt $attempt"
        break
      } catch {
        Write-Log "Copy attempt $attempt failed: $_"
        Start-Sleep -Seconds 1
      }
    }
  }

  try {
    $desktop = [Environment]::GetFolderPath('Desktop')
    if (-not [string]::IsNullOrWhiteSpace($desktop)) {
      $lnkPath = Join-Path $desktop 'AI Scout Club.lnk'
      $ws = New-Object -ComObject WScript.Shell
      $sc = $ws.CreateShortcut($lnkPath)
      $sc.TargetPath = $targetExe
      $sc.WorkingDirectory = $dst
      $sc.IconLocation = "$targetExe,0"
      $sc.Description = 'AI Scout Club - 24/7 Skill Radar'
      $sc.Save()
      Write-Log "Desktop shortcut updated: $lnkPath"
    }
  } catch {
    Write-Log "Desktop shortcut warning: $_"
  }

  Write-Log "Launching updated app: $targetExe"
  Start-Process -FilePath $targetExe -WorkingDirectory $dst
  try {
    $zipCleanup = Join-Path $env:TEMP 'ai_scout_update.zip'
    $extCleanup = Join-Path $env:TEMP 'ai_scout_extract'
    if (Test-Path -LiteralPath $zipCleanup) { Remove-Item -LiteralPath $zipCleanup -Force -ErrorAction SilentlyContinue }
    if (Test-Path -LiteralPath $extCleanup) { Remove-Item -LiteralPath $extCleanup -Recurse -Force -ErrorAction SilentlyContinue }
  } catch {}
} catch {
  Write-Log "Fatal updater error: $_"
}
''';
        final logFile = File('$tempDir\\ai_scout_update.log');
        if (logFile.existsSync()) {
          try {
            await logFile.delete();
          } catch (_) {}
        }

        await _writeUtf8BomFile(swapScript, swapPs);

        final encodedCmd = _toPowerShellEncodedCommand(r'& $env:AI_SCOUT_SWAP_PS');
        await Process.start(
          'cmd.exe',
          [
            '/c',
            'start',
            '/min',
            'powershell.exe',
            '-NoProfile',
            '-WindowStyle',
            'Hidden',
            '-ExecutionPolicy',
            'Bypass',
            '-EncodedCommand',
            encodedCmd,
          ],
          environment: {
            'AI_SCOUT_SWAP_PS': swapScript.path,
            'AI_SCOUT_PID': '$pid',
            'AI_SCOUT_SRC': sourceDir,
            'AI_SCOUT_DST': appDir,
            'AI_SCOUT_EXE_NAME': exeName,
          },
          mode: ProcessStartMode.detached,
        );

        // Wait until the independent PowerShell updater confirms startup by creating its log
        bool started = false;
        for (int i = 0; i < 60; i++) {
          if (logFile.existsSync()) {
            started = true;
            break;
          }
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }

        if (!started) {
          return 'ตัวติดตั้งอัปเดตไม่ตอบสนองภายใน 6 วินาที จึงยังไม่ปิดโปรแกรมครับ';
        }

        onProgress?.call(1.0, 'เตรียมติดตั้งครบ 100%! กำลังรีสตาร์ทเป็นเวอร์ชันใหม่...');
        await Future<void>.delayed(const Duration(milliseconds: 450));
        exit(0);
      } catch (e) {
        return 'อัปเดตอัตโนมัติไม่สำเร็จ: $e (สามารถเปิดหน้าเว็บ GitHub Releases เพื่อโหลดไฟล์ ZIP ใหม่ได้)';
      } finally {
        client.close();
      }
    }

    return 'แพลตฟอร์มนี้ยังไม่รองรับการอัปเดตอัตโนมัติ';
  }
}
