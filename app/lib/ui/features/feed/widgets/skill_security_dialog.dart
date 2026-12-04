import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../data/models/skill_item.dart';
import '../../../../data/services/skill_security_service.dart';
import '../../../core/app_theme.dart';
import '../view_models/feed_view_model.dart';

/// Runs live pre-install security scan, presents the security gate dialog,
/// and installs only if verified safe or explicitly confirmed by the user.
Future<void> installSkillWithSecurityGate(
  BuildContext context,
  FeedViewModel vm,
  SkillItem item,
) async {
  SecurityReport? report;
  bool cancelledScan = false;

  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (scanCtx) => _ScanningProgressDialog(
      skillTitle: item.title,
      scanFuture: vm.scanSkillBeforeInstall(item),
      onDone: (r) {
        report = r;
        if (scanCtx.mounted) Navigator.of(scanCtx).pop();
      },
      onCancel: () {
        cancelledScan = true;
        if (scanCtx.mounted) Navigator.of(scanCtx).pop();
      },
    ),
  );

  if (cancelledScan || report == null || !context.mounted) return;

  final proceed = await showDialog<bool>(
    context: context,
    builder: (gateCtx) => SkillSecurityDialog(
      title: item.title,
      sourceUrl: item.repoUrl.isNotEmpty ? item.repoUrl : item.url,
      report: report!,
      isPreInstallGate: true,
    ),
  );

  if (proceed != true || report!.isBlocked || !context.mounted) return;

  final res = await vm.installSkillLocally(item, preScanReport: report);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(res.message),
      backgroundColor: res.ok ? AppTheme.liveGreen : Colors.redAccent,
      duration: const Duration(seconds: 4),
    ),
  );
}

class _ScanningProgressDialog extends StatefulWidget {
  final String skillTitle;
  final Future<SecurityReport> scanFuture;
  final void Function(SecurityReport report) onDone;
  final VoidCallback onCancel;

  const _ScanningProgressDialog({
    required this.skillTitle,
    required this.scanFuture,
    required this.onDone,
    required this.onCancel,
  });

  @override
  State<_ScanningProgressDialog> createState() => _ScanningProgressDialogState();
}

class _ScanningProgressDialogState extends State<_ScanningProgressDialog> {
  @override
  void initState() {
    super.initState();
    widget.scanFuture.then((r) {
      if (mounted) widget.onDone(r);
    }).catchError((_) {
      if (mounted) {
        widget.onDone(
          SecurityReport(
            level: SecurityLevel.caution,
            findings: const [
              SecurityFinding(
                severity: SecurityLevel.caution,
                code: 'scan_error',
                title: 'สแกนต้นฉบับไม่สำเร็จ',
                detail: 'เกิดข้อผิดพลาดระหว่างตรวจไฟล์ต้นทาง กรุณาตรวจสอบก่อนติดตั้ง',
              ),
            ],
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      title: const Row(
        children: [
          Icon(Icons.shield_outlined, color: AppTheme.accent),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'กำลังตรวจความปลอดภัย...',
              style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const LinearProgressIndicator(),
          const SizedBox(height: 12),
          Text(
            'กำลังสแกนไฟล์ SKILL.md และสคริปต์ของ "${widget.skillTitle}" จากต้นทางก่อนอนุญาตให้ติดตั้งลงเครื่อง...',
            style: const TextStyle(fontSize: 13),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: widget.onCancel, child: const Text('ยกเลิก')),
      ],
    );
  }
}

class SkillSecurityDialog extends StatelessWidget {
  final String title;
  final String sourceUrl;
  final SecurityReport report;
  final bool isPreInstallGate;
  final Future<void> Function()? onUninstall;

  const SkillSecurityDialog({
    super.key,
    required this.title,
    required this.report,
    this.sourceUrl = '',
    this.isPreInstallGate = false,
    this.onUninstall,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;

    final Color accent;
    final IconData icon;
    final String heading;
    if (report.isBlocked) {
      accent = Colors.redAccent;
      icon = Icons.gpp_bad_rounded;
      heading = isPreInstallGate ? 'บล็อกการติดตั้งเพื่อความปลอดภัย' : 'ตรวจพบความเสี่ยงระดับอันตราย';
    } else if (report.isCaution) {
      accent = const Color(0xFFD97706);
      icon = Icons.gpp_maybe_rounded;
      heading = isPreInstallGate ? 'พบจุดที่ควรตรวจสอบก่อนติดตั้ง' : 'ผลการตรวจสอบ: ควรระวัง / มีสคริปต์';
    } else {
      accent = AppTheme.liveGreen;
      icon = Icons.verified_user_rounded;
      heading = 'ผ่านการตรวจสอบความปลอดภัย';
    }

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      title: Row(
        children: [
          Icon(icon, color: accent, size: 24),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              heading,
              style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: accent),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                'สแกนไฟล์แล้ว ${report.scannedFileCount} ไฟล์'
                '${report.scriptFiles.isNotEmpty ? " • พบสคริปต์ ${report.scriptFiles.length} ไฟล์" : ""}',
                style: TextStyle(fontSize: 12, color: cs.onSurface.withOpacity(0.7)),
              ),
              const SizedBox(height: 12),
              if (report.findings.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.liveGreen.withOpacity(isDark ? 0.14 : 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'ไม่พบคำสั่งดูดข้อมูลลับ, Prompt Injection, ไบนารีอันตราย หรือสคริปต์เสี่ยงในไฟล์ที่ตรวจสอบครับ',
                    style: TextStyle(fontSize: 13),
                  ),
                )
              else
                ...report.findings.map((f) {
                  final fColor = f.severity == SecurityLevel.blocked ? Colors.redAccent : const Color(0xFFD97706);
                  return Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: fColor.withOpacity(isDark ? 0.14 : 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: fColor.withOpacity(0.35)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          f.title,
                          style: TextStyle(fontSize: 12.8, fontWeight: FontWeight.w700, color: fColor),
                        ),
                        const SizedBox(height: 3),
                        Text(f.detail, style: const TextStyle(fontSize: 12.2, height: 1.4)),
                        if (f.fileHint.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            'ตำแหน่ง: ${f.fileHint}',
                            style: TextStyle(fontSize: 11, color: cs.onSurface.withOpacity(0.65)),
                          ),
                        ],
                      ],
                    ),
                  );
                }),
              if (sourceUrl.isNotEmpty)
                TextButton.icon(
                  onPressed: () async {
                    final uri = Uri.tryParse(sourceUrl);
                    if (uri != null && await canLaunchUrl(uri)) {
                      await launchUrl(uri, mode: LaunchMode.externalApplication);
                    }
                  },
                  icon: const Icon(Icons.open_in_new_rounded, size: 15),
                  label: const Text('เปิดดูโค้ดต้นฉบับเอง', style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
        ),
      ),
      actions: [
        if (!isPreInstallGate && onUninstall != null && !report.isSafe)
          OutlinedButton.icon(
            onPressed: () async {
              Navigator.of(context).pop(false);
              await onUninstall!();
            },
            style: OutlinedButton.styleFrom(foregroundColor: Colors.redAccent),
            icon: const Icon(Icons.delete_outline_rounded, size: 16),
            label: const Text('ถอนออกทันที'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(report.isBlocked && isPreInstallGate ? 'ปิดหน้าต่าง (ไม่อนุญาตให้ติดตั้ง)' : 'ปิด / ยกเลิก'),
        ),
        if (isPreInstallGate && !report.isBlocked)
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: report.isCaution ? const Color(0xFFD97706) : AppTheme.liveGreen,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            icon: const Icon(Icons.bolt_rounded, size: 17),
            label: Text(report.isCaution ? 'เข้าใจความเสี่ยงและติดตั้งต่อ' : 'ยืนยันติดตั้งสกิล'),
          ),
      ],
    );
  }
}
