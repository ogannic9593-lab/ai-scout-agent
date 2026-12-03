import 'dart:convert';
import 'dart:io';

/// Sends local desktop toast/balloon notifications on Windows.
///
/// Strictly reserved for user-scheduled personal Chat AI reminders and personal
/// Watch Rules — never used for 2-hour public scout cycle announcements.
class DesktopNotifyService {
  bool get isSupported =>
      !Platform.environment.containsKey('FLUTTER_TEST') && Platform.isWindows;

  Future<bool> showNotification({
    required String title,
    required String body,
  }) async {
    if (!isSupported) return false;
    final cleanTitle = _sanitize(title, 90);
    final cleanBody = _sanitize(body, 220);

    // Try modern Windows ToastNotification first, fall back to WinForms NotifyIcon balloon.
    const psScript = r'''
$t = $env:AISCOUT_TOAST_TITLE
$b = $env:AISCOUT_TOAST_BODY
try {
  [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
  [Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime] | Out-Null
  $escT = [System.Security.SecurityElement]::Escape($t)
  $escB = [System.Security.SecurityElement]::Escape($b)
  $xmlStr = "<toast><visual><binding template='ToastGeneric'><text>$escT</text><text>$escB</text></binding></visual></toast>"
  $xml = New-Object Windows.Data.Xml.Dom.XmlDocument
  $xml.LoadXml($xmlStr)
  $toast = [Windows.UI.Notifications.ToastNotification]::new($xml)
  $appId = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'
  [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($appId).Show($toast)
  exit 0
} catch {
  try {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    $n = New-Object System.Windows.Forms.NotifyIcon
    $n.Icon = [System.Drawing.SystemIcons]::Information
    $n.BalloonTipTitle = $t
    $n.BalloonTipText = $b
    $n.Visible = $true
    $n.ShowBalloonTip(7000)
    Start-Sleep -Milliseconds 1200
    $n.Dispose()
    exit 0
  } catch {
    exit 1
  }
}
''';

    Directory? tempDir;
    try {
      tempDir = await Directory.systemTemp.createTemp('aiscout_toast_');
      final scriptFile = File('${tempDir.path}\\notify.ps1');
      // UTF-8 BOM ensures Thai characters render accurately in PowerShell 5.1
      await scriptFile.writeAsBytes([0xEF, 0xBB, 0xBF, ...utf8.encode(psScript)]);
      final result = await Process.run(
        'powershell',
        ['-NoProfile', '-WindowStyle', 'Hidden', '-ExecutionPolicy', 'Bypass', '-File', scriptFile.path],
        environment: {
          'AISCOUT_TOAST_TITLE': cleanTitle,
          'AISCOUT_TOAST_BODY': cleanBody,
        },
      ).timeout(const Duration(seconds: 12));
      return result.exitCode == 0;
    } catch (_) {
      return false;
    } finally {
      try {
        if (tempDir != null && await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      } catch (_) {}
    }
  }

  String _sanitize(String raw, int maxLen) {
    final single = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (single.length <= maxLen) return single;
    return '${single.substring(0, maxLen - 3)}...';
  }
}
