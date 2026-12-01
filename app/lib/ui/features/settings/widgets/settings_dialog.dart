import 'package:flutter/material.dart';
import '../../../../data/models/app_settings.dart';
import '../../../core/app_theme.dart';

class SettingsDialog extends StatefulWidget {
  final AppSettings initialSettings;
  final Future<void> Function(AppSettings) onSave;

  const SettingsDialog({
    super.key,
    required this.initialSettings,
    required this.onSave,
  });

  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog> {
  late final TextEditingController _repoCtrl;
  late final TextEditingController _tokenCtrl;
  late final TextEditingController _firebaseCtrl;
  late final TextEditingController _customUrlCtrl;
  bool _obscureToken = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _repoCtrl = TextEditingController(text: widget.initialSettings.githubRepo);
    _tokenCtrl = TextEditingController(text: widget.initialSettings.githubToken);
    _firebaseCtrl = TextEditingController(text: widget.initialSettings.firebaseProjectId);
    _customUrlCtrl = TextEditingController(text: widget.initialSettings.customFeedUrl);
  }

  @override
  void dispose() {
    _repoCtrl.dispose();
    _tokenCtrl.dispose();
    _firebaseCtrl.dispose();
    _customUrlCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    setState(() => _saving = true);
    final updated = AppSettings(
      githubRepo: _repoCtrl.text.trim(),
      githubToken: _tokenCtrl.text.trim(),
      firebaseProjectId: _firebaseCtrl.text.trim(),
      customFeedUrl: _customUrlCtrl.text.trim(),
    );
    await widget.onSave(updated);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.tune_rounded, color: AppTheme.accent),
          SizedBox(width: 8),
          Text('ตั้งค่าแหล่งข้อมูล 24 ชม.', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'เชื่อมต่อแอปกับข้อมูลที่ Scout Bot เก็บมาได้ (เลือกอย่างใดอย่างหนึ่ง)',
                style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _repoCtrl,
                decoration: const InputDecoration(
                  labelText: 'GitHub Repository (owner/repo)',
                  hintText: 'ogannic9593-lab/ai-scout-agent',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _tokenCtrl,
                obscureText: _obscureToken,
                decoration: InputDecoration(
                  labelText: 'GitHub Token (จำเป็นถ้า Repo เป็น Private)',
                  hintText: 'ghp_... หรือ github_pat_...',
                  border: const OutlineInputBorder(),
                  isDense: true,
                  suffixIcon: IconButton(
                    icon: Icon(_obscureToken ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => _obscureToken = !_obscureToken),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 12),
              TextField(
                controller: _firebaseCtrl,
                decoration: const InputDecoration(
                  labelText: 'Firebase Project ID (ทางเลือก)',
                  hintText: 'my-ai-scout-project',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _customUrlCtrl,
                decoration: const InputDecoration(
                  labelText: 'Custom Feed JSON URL (ทางเลือก)',
                  hintText: 'https://.../skills_feed.json',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('ยกเลิก'),
        ),
        FilledButton.icon(
          onPressed: _saving ? null : _handleSave,
          icon: _saving
              ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.save_rounded, size: 18),
          label: const Text('บันทึกและรีเฟรช'),
        ),
      ],
    );
  }
}
