import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../data/models/app_settings.dart';
import '../../../../data/repositories/skills_repository.dart';
import '../../../../data/services/thai_nlu_service.dart';
import '../../../core/app_theme.dart';

class SettingsDialog extends StatefulWidget {
  final AppSettings initialSettings;
  final Future<void> Function(AppSettings) onSave;
  final Future<String?> Function()? onCreateShortcut;
  final Future<String> Function(String rawKey, {String? workerUrl})? onTestGroq;
  final Future<AppSettings> Function()? onResetPersonalData;

  const SettingsDialog({
    super.key,
    required this.initialSettings,
    required this.onSave,
    this.onCreateShortcut,
    this.onTestGroq,
    this.onResetPersonalData,
  });

  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog> {
  late final TextEditingController _repoCtrl;
  late final TextEditingController _tokenCtrl;
  late final TextEditingController _ntfyCtrl;
  late final TextEditingController _workerCtrl;
  late final TextEditingController _groqCtrl;
  late final TextEditingController _firebaseCtrl;
  bool _obscureToken = true;
  bool _obscureGroq = true;
  bool _desktopNotify = true;
  bool _saving = false;
  bool _testingGroq = false;
  String? _groqTestStatus;
  bool _groqTestOk = false;
  bool _creatingShortcut = false;
  String? _shortcutStatus;
  bool _shortcutSuccess = false;
  bool _resettingData = false;
  String? _resetStatus;

  @override
  void initState() {
    super.initState();
    _repoCtrl = TextEditingController(text: widget.initialSettings.githubRepo);
    _tokenCtrl = TextEditingController(text: widget.initialSettings.githubToken);
    _ntfyCtrl = TextEditingController(text: widget.initialSettings.ntfyTopic);
    _workerCtrl = TextEditingController(text: widget.initialSettings.workerUrl);
    _groqCtrl = TextEditingController(text: widget.initialSettings.groqApiKey);
    _firebaseCtrl = TextEditingController(text: widget.initialSettings.firebaseProjectId);
    _desktopNotify = widget.initialSettings.desktopNotificationsEnabled;
  }

  @override
  void dispose() {
    _repoCtrl.dispose();
    _tokenCtrl.dispose();
    _ntfyCtrl.dispose();
    _workerCtrl.dispose();
    _groqCtrl.dispose();
    _firebaseCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    setState(() => _saving = true);
    final rawTopic = _ntfyCtrl.text.trim();
    final updated = widget.initialSettings.copyWith(
      githubRepo: _repoCtrl.text.trim(),
      githubToken: _tokenCtrl.text.trim(),
      ntfyTopic: rawTopic.isEmpty ? SkillsRepository.generateRandomNtfyTopic() : rawTopic,
      workerUrl: _workerCtrl.text.trim(),
      groqApiKey: ThaiNluService.cleanApiKey(_groqCtrl.text),
      firebaseProjectId: _firebaseCtrl.text.trim(),
      desktopNotificationsEnabled: _desktopNotify,
    );
    await widget.onSave(updated);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _handleTestGroq() async {
    if (widget.onTestGroq == null) return;
    setState(() {
      _testingGroq = true;
      _groqTestStatus = null;
    });
    final res = await widget.onTestGroq!(_groqCtrl.text, workerUrl: _workerCtrl.text);
    if (!mounted) return;
    setState(() {
      _testingGroq = false;
      _groqTestOk = res == 'ok_free' || res == 'ok_worker' || res.startsWith('ok:');
      if (res == 'ok_worker') {
        _groqTestStatus = 'เชื่อมต่อ Club Worker AI สำเร็จ! พร้อมใช้งานทุกเครื่องโดยไม่ต้องใส่ Key';
      } else if (res == 'ok_free') {
        _groqTestStatus = 'เชื่อมต่อ Club Cloud AI ฟรีสำเร็จ! คุยได้ทันทีโดยไม่ต้องใส่ Key';
      } else if (res.startsWith('ok:')) {
        final model = res.substring(3);
        _groqTestStatus = 'เชื่อมต่อสำเร็จ! (โมเดลที่ใช้งาน: $model) กด "บันทึกและรีเฟรช" ได้เลย';
      } else {
        _groqTestStatus = res;
      }
    });
  }

  Future<void> _handleCreateShortcut() async {
    if (widget.onCreateShortcut == null) return;
    setState(() {
      _creatingShortcut = true;
      _shortcutStatus = null;
    });
    final err = await widget.onCreateShortcut!();
    if (!mounted) return;
    setState(() {
      _creatingShortcut = false;
      _shortcutSuccess = err == null;
      _shortcutStatus = err ?? 'สร้างไอคอน AI Scout Club บนหน้าจอ Desktop เรียบร้อยแล้ว!';
    });
  }

  Future<void> _handleResetPersonalData() async {
    if (widget.onResetPersonalData == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ล้างข้อมูลส่วนตัวในเครื่อง?', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
        content: const Text(
          'จะล้างประวัติแชท AI, บุ๊กมาร์ก, กฎเตือน, API Key และสุ่มช่อง ntfy.sh ใหม่ (เหมาะสำหรับคอมส่วนกลางของชมรม)\n*ไม่ลบสกิลที่ติดตั้งไว้แล้ว',
          style: TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('ยกเลิก')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('ล้างข้อมูลส่วนตัว'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() {
      _resettingData = true;
      _resetStatus = null;
    });
    final fresh = await widget.onResetPersonalData!();
    if (!mounted) return;
    setState(() {
      _resettingData = false;
      _groqCtrl.clear();
      _tokenCtrl.clear();
      _ntfyCtrl.text = fresh.ntfyTopic;
      _resetStatus = 'ล้างข้อมูลส่วนตัวและสร้าง Topic แจ้งเตือนใหม่ (${fresh.ntfyTopic}) แล้ว!';
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      title: const Row(
        children: [
          Icon(Icons.tune_rounded, color: AppTheme.accent),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'ตั้งค่าระบบ AI Scout Club',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _repoCtrl,
                decoration: const InputDecoration(
                  labelText: 'GitHub Repository (owner/repo)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _ntfyCtrl,
                decoration: InputDecoration(
                  labelText: 'ช่องรับแจ้งเตือนมือถือส่วนตัว (ntfy.sh Topic)',
                  hintText: 'เช่น aiscout-ab12cd3',
                  helperText: 'ใช้สำหรับนัดเตือนจาก Chat AI เท่านั้น (ไม่ปนกับรอบค้นหา 2 ชม.)',
                  border: const OutlineInputBorder(),
                  isDense: true,
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'สุ่ม Topic ใหม่เฉพาะเครื่องนี้',
                        icon: const Icon(Icons.casino_rounded, size: 19),
                        onPressed: () {
                          setState(() {
                            _ntfyCtrl.text = SkillsRepository.generateRandomNtfyTopic();
                          });
                        },
                      ),
                      IconButton(
                        tooltip: 'เปิดช่อง ntfy.sh บนเบราว์เซอร์',
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        onPressed: () async {
                          final topic = _ntfyCtrl.text.trim();
                          if (topic.isEmpty) return;
                          final uri = Uri.parse('https://ntfy.sh/$topic');
                          if (await canLaunchUrl(uri)) {
                            await launchUrl(uri, mode: LaunchMode.externalApplication);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () {
                    final topic = _ntfyCtrl.text.trim();
                    if (topic.isEmpty) return;
                    Clipboard.setData(ClipboardData(text: 'https://ntfy.sh/$topic'));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('คัดลอกลิงก์ https://ntfy.sh/$topic แล้ว')),
                    );
                  },
                  child: const Text.rich(
                    TextSpan(
                      children: [
                        WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: Padding(
                            padding: EdgeInsets.only(right: 6),
                            child: Icon(Icons.copy_rounded, size: 15),
                          ),
                        ),
                        TextSpan(
                          text: 'คัดลอกลิงก์รับแจ้งเตือนสำหรับแอป ntfy บนมือถือ',
                          style: TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('เด้งแจ้งเตือนบน Windows (Desktop Toast)', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                subtitle: const Text(
                  'แจ้งเตือนเฉพาะนัดสำคัญและกฎที่คุณสั่งใน Chat AI เท่านั้น',
                  style: TextStyle(fontSize: 11.5),
                ),
                value: _desktopNotify,
                onChanged: (v) => setState(() => _desktopNotify = v),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _tokenCtrl,
                obscureText: _obscureToken,
                decoration: InputDecoration(
                  labelText: 'GitHub Token (ปล่อยว่างได้ถ้าเปิด Repo เป็น Public)',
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
              const Text('ตัวเลือกเสริมสำหรับ Chat AI (ไม่บังคับ)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              TextField(
                controller: _groqCtrl,
                obscureText: _obscureGroq,
                decoration: InputDecoration(
                  labelText: 'AI Key ส่วนตัว (ไม่บังคับ • รองรับ Groq gsk_ / Gemini AIza / OpenRouter)',
                  hintText: 'เว้นว่างได้ หรือวาง gsk_... / AIza... / sk-or-...',
                  border: const OutlineInputBorder(),
                  isDense: true,
                  suffixIcon: IconButton(
                    icon: Icon(_obscureGroq ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => _obscureGroq = !_obscureGroq),
                  ),
                ),
              ),
              if (widget.onTestGroq != null) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton(
                      onPressed: _testingGroq ? null : _handleTestGroq,
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 2,
                        children: [
                          if (_testingGroq)
                            const SizedBox(width: 13, height: 13, child: CircularProgressIndicator(strokeWidth: 2))
                          else
                            const Icon(Icons.bolt_rounded, size: 16),
                          Text(
                            _testingGroq ? 'กำลังทดสอบ...' : 'ทดสอบการเชื่อมต่อ AI',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    const Text('เช็ก Key ส่วนตัว หรือทดสอบ Club Cloud AI ฟรีได้เลย', style: TextStyle(fontSize: 11, color: Colors.grey)),
                  ],
                ),
                if (_groqTestStatus != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    _groqTestStatus!,
                    style: TextStyle(
                      fontSize: 12,
                      color: _groqTestOk ? AppTheme.liveGreen : Colors.red,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _workerCtrl,
                decoration: const InputDecoration(
                  labelText: 'Cloudflare Worker URL (เตือนข้ามเดือน/แชทกลาง)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _firebaseCtrl,
                decoration: const InputDecoration(
                  labelText: 'Firebase Project ID (ไม่บังคับ)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              if (widget.onCreateShortcut != null) ...[
                const SizedBox(height: 16),
                const Divider(),
                const Text('ทางลัดบน Windows Desktop', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _creatingShortcut ? null : _handleCreateShortcut,
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 2,
                    children: [
                      if (_creatingShortcut)
                        const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                      else
                        const Icon(Icons.desktop_windows_rounded, size: 18),
                      Text(_creatingShortcut ? 'กำลังสร้างทางลัด...' : 'สร้างไอคอนบนหน้า Desktop'),
                    ],
                  ),
                ),
                if (_shortcutStatus != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    _shortcutStatus!,
                    style: TextStyle(
                      fontSize: 12,
                      color: _shortcutSuccess ? AppTheme.liveGreen : Colors.red,
                    ),
                  ),
                ],
              ],
              if (widget.onResetPersonalData != null) ...[
                const SizedBox(height: 16),
                const Divider(),
                const Text('ความเป็นส่วนตัว (คอมส่วนกลางชมรม)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _resettingData ? null : _handleResetPersonalData,
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.redAccent),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 2,
                    children: [
                      const Icon(Icons.cleaning_services_rounded, size: 17),
                      Text(_resettingData ? 'กำลังล้างข้อมูล...' : 'ล้างข้อมูลส่วนตัว & สุ่ม Topic ใหม่'),
                    ],
                  ),
                ),
                if (_resetStatus != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    _resetStatus!,
                    style: const TextStyle(fontSize: 12, color: AppTheme.liveGreen, fontWeight: FontWeight.w600),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('ยกเลิก'),
        ),
        FilledButton(
          onPressed: _saving ? null : _handleSave,
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 2,
            children: [
              if (_saving)
                const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              else
                const Icon(Icons.save_rounded, size: 18),
              const Text('บันทึกและรีเฟรช'),
            ],
          ),
        ),
      ],
    );
  }
}
