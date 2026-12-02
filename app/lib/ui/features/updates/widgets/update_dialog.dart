import 'package:flutter/material.dart';
import '../../../../data/models/release_info.dart';
import '../../../../data/services/update_service.dart';
import '../../../core/app_theme.dart';

class UpdateDialog extends StatefulWidget {
  final ReleaseInfo info;
  final Future<String?> Function({UpdateProgressCallback? onProgress}) onUpdate;

  const UpdateDialog({
    super.key,
    required this.info,
    required this.onUpdate,
  });

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  bool _updating = false;
  double? _progress = 0.0;
  String _statusText = 'กำลังเตรียมการอัปเดต...';
  String? _error;

  Future<void> _startUpdate() async {
    setState(() {
      _updating = true;
      _progress = 0.0;
      _statusText = 'กำลังเริ่มต้นดาวน์โหลด...';
      _error = null;
    });
    final err = await widget.onUpdate(
      onProgress: (progress, statusText) {
        if (!mounted) return;
        setState(() {
          _progress = progress;
          _statusText = statusText;
        });
      },
    );
    if (mounted && err != null) {
      setState(() {
        _updating = false;
        _error = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasUpdate = widget.info.hasUpdate;
    final pct = _progress != null ? (_progress!.clamp(0.0, 1.0) * 100).round() : null;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return PopScope(
      canPop: !_updating,
      child: AlertDialog(
        title: Row(
          children: [
            Icon(
              hasUpdate ? Icons.system_update_rounded : Icons.campaign_rounded,
              color: hasUpdate ? AppTheme.liveGreen : AppTheme.accent,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                hasUpdate
                    ? '🎉 มีอัปเดตใหม่ v${widget.info.version}!'
                    : '📢 ประกาศอัปเดต (v$kCurrentAppVersion)',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 470,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'เวอร์ชันที่ติดตั้งอยู่ตอนนี้: v$kCurrentAppVersion',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppTheme.accent),
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF111317) : const Color(0xFFF4F4F0),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: SelectableText(
                    widget.info.notes,
                    style: const TextStyle(fontSize: 13, height: 1.5),
                  ),
                ),
                if (_updating) ...[
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF161C24) : const Color(0xFFEAF3FF),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.liveGreen.withOpacity(0.5)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _statusText,
                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                              ),
                            ),
                            if (pct != null)
                              Text(
                                '$pct%',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.liveGreen,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: _progress,
                            minHeight: 10,
                            color: AppTheme.liveGreen,
                            backgroundColor: isDark ? Colors.white12 : Colors.black12,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'เมื่อโหลดครบ 100% โปรแกรมจะรีสตาร์ทเปิดเวอร์ชันใหม่ให้อัตโนมัติภายใน 1-2 วินาที',
                          style: TextStyle(fontSize: 11.5, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 12.5)),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _updating ? null : () => Navigator.of(context).pop(),
            child: const Text('ปิด'),
          ),
          if (hasUpdate)
            FilledButton.icon(
              onPressed: _updating ? null : _startUpdate,
              style: FilledButton.styleFrom(backgroundColor: AppTheme.liveGreen),
              icon: _updating
                  ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.download_rounded, size: 18),
              label: Text(_updating ? (pct != null ? 'กำลังอัปเดต $pct%...' : 'กำลังอัปเดต...') : 'อัปเดตเดี๋ยวนี้'),
            ),
        ],
      ),
    );
  }
}
