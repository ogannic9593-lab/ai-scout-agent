import 'package:flutter/material.dart';
import '../../../../data/models/release_info.dart';
import '../../../../data/services/update_service.dart';
import '../../../core/app_theme.dart';

class UpdateDialog extends StatefulWidget {
  final ReleaseInfo info;
  final Future<String?> Function() onUpdate;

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
  String? _error;

  Future<void> _startUpdate() async {
    setState(() {
      _updating = true;
      _error = null;
    });
    final err = await widget.onUpdate();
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
    return AlertDialog(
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
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'เวอร์ชันที่ติดตั้งอยู่ตอนนี้: v$kCurrentAppVersion',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppTheme.accent),
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFF111317)
                      : const Color(0xFFF4F4F0),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SelectableText(
                  widget.info.notes,
                  style: const TextStyle(fontSize: 13, height: 1.5),
                ),
              ),
              if (_updating) ...[
                const SizedBox(height: 10),
                const Text(
                  '⏳ กำลังดาวน์โหลดและเตรียมติดตั้งเวอร์ชันใหม่... กรุณารอสักครู่ โปรแกรมจะเปิดใหม่อัตโนมัติเมื่อเสร็จ',
                  style: TextStyle(fontSize: 12.5, color: AppTheme.accent, fontWeight: FontWeight.w500),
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
            label: Text(_updating ? 'กำลังอัปเดต...' : 'อัปเดตเดี๋ยวนี้'),
          ),
      ],
    );
  }
}
