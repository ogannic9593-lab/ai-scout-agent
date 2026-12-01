import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../data/models/skill_item.dart';
import '../../../core/app_theme.dart';
import '../../feed/view_models/feed_view_model.dart';

class ChatScreen extends StatefulWidget {
  final FeedViewModel viewModel;

  const ChatScreen({super.key, required this.viewModel});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _inputCtrl.text).trim();
    if (text.isEmpty) return;
    if (preset == null) _inputCtrl.clear();
    await widget.viewModel.sendChatMessage(text);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final vm = widget.viewModel;
        final isWide = MediaQuery.sizeOf(context).width >= 900;

        if (isWide) {
          return Row(
            children: [
              Expanded(flex: 3, child: _buildChatColumn(vm)),
              const VerticalDivider(width: 1),
              SizedBox(width: 340, child: _buildRulesSidePanel(vm)),
            ],
          );
        }

        return Column(
          children: [
            _buildCompactRulesExpander(vm),
            Expanded(child: _buildChatColumn(vm)),
          ],
        );
      },
    );
  }

  Widget _buildChatColumn(FeedViewModel vm) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      children: [
        // Active AI Model & Multi-User Token Info Bar
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          color: isDark ? const Color(0xFF161A22) : const Color(0xFFEBF2FF),
          child: Row(
            children: [
              const Icon(Icons.memory_rounded, size: 16, color: AppTheme.accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'โมเดลที่ใช้งาน: ${vm.activeAiEngine}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.help_outline_rounded, size: 18),
                tooltip: 'ข้อมูลการใช้งานหลายคน & Token',
                onPressed: () => _showMultiUserInfo(context),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
        ),
        // Chat Messages
        Expanded(
          child: ListView.builder(
            controller: _scrollCtrl,
            padding: const EdgeInsets.all(14),
            itemCount: vm.chatMessages.length,
            itemBuilder: (context, idx) {
              final msg = vm.chatMessages[idx];
              return Align(
                alignment: msg.isUser ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 560),
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: msg.isUser
                        ? AppTheme.accent
                        : (isDark ? AppTheme.darkCard : Colors.white),
                    borderRadius: BorderRadius.circular(14),
                    border: msg.isUser
                        ? null
                        : Border.all(
                            color: msg.isAlert
                                ? AppTheme.liveGreen
                                : (isDark ? AppTheme.darkBorder : const Color(0xFFDCDCD4)),
                            width: msg.isAlert ? 1.8 : 1,
                          ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SelectableText(
                        msg.text,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.45,
                          color: msg.isUser ? Colors.white : null,
                        ),
                      ),
                      for (final skill in msg.attachedSkills)
                        _buildAttachedSkillTile(vm, skill, isDark),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        // Quick Prompt Pills
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            children: [
              _quickChip('📅 เตือนวันที่ 2 ธันวา', 'วันที่ 2 ธันวา เตือนส่งงานภาษาไทย'),
              const SizedBox(width: 6),
              _quickChip('🌐 เฝ้าเว็บ 9.0+', 'เมื่อเจอ skill หมวดทำเว็บ ดาว 9.0 ขึ้นไป ให้แจ้งเตือนด้วย'),
              const SizedBox(width: 6),
              _quickChip('🎬 สกิลตัดต่อ/สื่อ', 'แนะนำสกิลตัดต่อ/สื่อ หน่อย'),
              const SizedBox(width: 6),
              _quickChip('🧊 สกิล 3D', 'แนะนำสกิล 3D & Blender หน่อย'),
            ],
          ),
        ),
        // Input Bar
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _inputCtrl,
                  onSubmitted: (_) => _send(),
                  decoration: InputDecoration(
                    hintText: 'พิมพ์คำสั่ง เช่น "วันที่ 2 ธันวา เตือนส่งงานภาษาไทย"...',
                    filled: true,
                    fillColor: isDark ? AppTheme.darkCard : Colors.white,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () => _send(),
                icon: const Icon(Icons.send_rounded, size: 18),
                label: const Text('ส่ง'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _quickChip(String label, String prompt) {
    return ActionChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      onPressed: () => _send(prompt),
    );
  }

  Widget _buildAttachedSkillTile(FeedViewModel vm, SkillItem skill, bool isDark) {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF111317) : const Color(0xFFF4F4F0),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${skill.title} [${skill.categoryLabel}] • ⭐ ${skill.stars} | 🎯 ${skill.score}',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          const SizedBox(height: 4),
          Text(skill.summary, style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (skill.isInstallable && vm.canAutoInstallOnDevice)
                FilledButton.icon(
                  onPressed: () async {
                    final res = await vm.installSkillLocally(skill);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res.message)));
                    }
                  },
                  style: FilledButton.styleFrom(backgroundColor: AppTheme.liveGreen, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6)),
                  icon: const Icon(Icons.bolt_rounded, size: 16),
                  label: const Text('ติดตั้งลง Global', style: TextStyle(fontSize: 12)),
                ),
              OutlinedButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: skill.installPrompt));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('คัดลอก Prompt ติดตั้งแล้ว')),
                  );
                },
                icon: const Icon(Icons.content_copy_rounded, size: 15),
                label: const Text('คัดลอก Prompt', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRulesSidePanel(FeedViewModel vm) {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        const Text('📡 กฎเฝ้าแจ้งเตือน Skill', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
        const SizedBox(height: 8),
        if (vm.watchRules.isEmpty)
          const Text('ยังไม่มีกฎ — พิมพ์สั่งในแชทเช่น "เจอสกิลหมวดทำเว็บ 9.0+ แจ้งเตือน"', style: TextStyle(fontSize: 12, color: Colors.grey))
        else
          ...vm.watchRules.map((r) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  dense: true,
                  title: Text('${r.categoryLabel} • ≥ ${r.minScore}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  trailing: IconButton(
                    icon: const Icon(Icons.close_rounded, size: 16),
                    onPressed: () => vm.deleteWatchRule(r.id),
                  ),
                ),
              )),
        const Divider(height: 24),
        const Text('⏰ นัดแจ้งเตือนส่วนตัว', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
        const SizedBox(height: 8),
        if (vm.reminders.isEmpty)
          const Text('ยังไม่มีนัดเตือน — พิมพ์สั่งเช่น "วันที่ 2 ธันวา เตือนส่งงานภาษาไทย"', style: TextStyle(fontSize: 12, color: Colors.grey))
        else
          ...vm.reminders.map((rem) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  dense: true,
                  title: Text(rem.message, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  subtitle: Text('${rem.dueAt.day}/${rem.dueAt.month}/${rem.dueAt.year} ${rem.dueAt.hour.toString().padLeft(2, '0')}:${rem.dueAt.minute.toString().padLeft(2, '0')} น. ${rem.fired ? "✓" : ""}', style: const TextStyle(fontSize: 11.5)),
                  trailing: IconButton(
                    icon: const Icon(Icons.close_rounded, size: 16),
                    onPressed: () => vm.deleteReminder(rem.id),
                  ),
                ),
              )),
        const Divider(height: 24),
        const Text('📲 แจ้งเตือนเข้ามือถือ (ntfy.sh)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
        const SizedBox(height: 6),
        Text('ช่องปัจจุบัน: ${vm.settings.ntfyTopic}', style: const TextStyle(fontSize: 12)),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () async {
            final res = await vm.sendTestNtfy();
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(res == 'ok' ? 'ส่งเข้าช่อง ntfy (${vm.settings.ntfyTopic}) แล้ว!' : 'ส่งไม่สำเร็จ ($res)')),
              );
            }
          },
          icon: const Icon(Icons.notifications_active_rounded, size: 16),
          label: const Text('ทดสอบส่งเข้ามือถือ'),
        ),
      ],
    );
  }

  Widget _buildCompactRulesExpander(FeedViewModel vm) {
    return ExpansionTile(
      title: Text('📡 กฎเฝ้า (${vm.watchRules.length}) • ⏰ นัดเตือน (${vm.reminders.length})', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      children: [
        SizedBox(height: 200, child: _buildRulesSidePanel(vm)),
      ],
    );
  }

  void _showMultiUserInfo(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('ระบบแชทเมื่อมีน้องๆ ใช้หลายคน'),
        content: const Text(
          '1) โหมดพื้นฐาน (Thai Smart NLU): ทำงานในเครื่องแต่ละคน 100% — ไม่ใช้ Token เลย ต่อให้ใช้พร้อมกันหลายคนก็ไม่หมด ไม่เพี้ยน และความจำไม่ปนกันครับ\n\n'
          '2) โหมดเสริม (Groq Llama 3.3 70B): ถ้าใส่ Groq Key แยกคนละเครื่อง โควต้าจะแยกของใครของมัน แต่ถ้าแชร์คีย์กลาง 1 ตัวผ่าน Cloudflare Worker หากคุยพร้อมกันรัวๆ อาจติด Rate Limit ชั่วคราว (HTTP 429) ซึ่งระบบจะสลับกลับมาใช้ผู้ช่วยในเครื่องอัตโนมัติไม่ให้แอปพังครับ',
          style: TextStyle(fontSize: 13, height: 1.5),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('เข้าใจแล้ว'))],
      ),
    );
  }
}
