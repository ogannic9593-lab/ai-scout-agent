import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../data/models/skill_item.dart';
import '../../../core/app_theme.dart';
import '../../feed/view_models/feed_view_model.dart';

class ChatScreen extends StatefulWidget {
  final FeedViewModel viewModel;
  final VoidCallback? onOpenSettings;

  const ChatScreen({
    super.key,
    required this.viewModel,
    this.onOpenSettings,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  Timer? _scrollSettleTimer;

  bool _showHistoryPanel = true;
  bool _showRulesPanel = true;
  String _lastSessionId = '';
  int _lastMsgCount = 0;
  bool _lastReplying = false;

  @override
  void initState() {
    super.initState();
    _syncSnapshot();
    widget.viewModel.addListener(_onVmChanged);
    _scrollToBottom(jump: true);
  }

  @override
  void didUpdateWidget(covariant ChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewModel != widget.viewModel) {
      oldWidget.viewModel.removeListener(_onVmChanged);
      widget.viewModel.addListener(_onVmChanged);
      _syncSnapshot();
      _scrollToBottom(jump: true);
    }
  }

  @override
  void dispose() {
    _scrollSettleTimer?.cancel();
    widget.viewModel.removeListener(_onVmChanged);
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _syncSnapshot() {
    final vm = widget.viewModel;
    _lastSessionId = vm.activeSession.id;
    _lastMsgCount = vm.chatMessages.length;
    _lastReplying = vm.isChatReplying;
  }

  void _onVmChanged() {
    if (!mounted) return;
    final vm = widget.viewModel;
    final sessionChanged = vm.activeSession.id != _lastSessionId;
    final msgChanged = vm.chatMessages.length != _lastMsgCount;
    final replyingChanged = vm.isChatReplying != _lastReplying;
    if (sessionChanged || msgChanged || replyingChanged) {
      _syncSnapshot();
      _scrollToBottom(jump: sessionChanged);
    }
  }

  void _scrollToBottom({bool jump = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollCtrl.hasClients) return;
      final max = _scrollCtrl.position.maxScrollExtent;
      if (jump) {
        _scrollCtrl.jumpTo(max);
      } else {
        _scrollCtrl.animateTo(
          max,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
      _scrollSettleTimer?.cancel();
      _scrollSettleTimer = Timer(const Duration(milliseconds: 90), () {
        if (!mounted || !_scrollCtrl.hasClients) return;
        final newMax = _scrollCtrl.position.maxScrollExtent;
        if (newMax > _scrollCtrl.offset + 4) {
          _scrollCtrl.jumpTo(newMax);
        }
      });
    });
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _inputCtrl.text).trim();
    if (text.isEmpty || widget.viewModel.isChatReplying) return;
    if (preset == null) _inputCtrl.clear();
    _scrollToBottom();
    await widget.viewModel.sendChatMessage(text);
    _scrollToBottom();
  }

  void _toggleExpandChat(bool isDesktopWide) {
    setState(() {
      final currentlyExpanded = isDesktopWide ? (!_showHistoryPanel && !_showRulesPanel) : !_showHistoryPanel;
      if (currentlyExpanded) {
        _showHistoryPanel = true;
        _showRulesPanel = true;
      } else {
        _showHistoryPanel = false;
        _showRulesPanel = false;
      }
    });
  }

  void _openHistorySheet(FeedViewModel vm) {
    showModalBottomSheet(
      context: context,
      builder: (_) => SizedBox(
        height: 420,
        child: _buildHistoryColumn(vm, onSelected: () => Navigator.pop(context)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final vm = widget.viewModel;
        final width = MediaQuery.sizeOf(context).width;
        final isDesktopWide = width >= 1040;
        final isMediumWide = width >= 760;

        if (isDesktopWide) {
          return Row(
            children: [
              if (_showHistoryPanel) ...[
                SizedBox(width: 200, child: _buildHistoryColumn(vm)),
                const VerticalDivider(width: 1),
              ],
              Expanded(
                child: _buildChatColumn(
                  vm,
                  showHistorySheetBtn: false,
                  isDesktopWide: true,
                  isMediumWide: true,
                ),
              ),
              if (_showRulesPanel) ...[
                const VerticalDivider(width: 1),
                SizedBox(width: 265, child: _buildRulesSidePanel(vm)),
              ],
            ],
          );
        }

        if (isMediumWide) {
          return Row(
            children: [
              if (_showHistoryPanel) ...[
                SizedBox(width: 195, child: _buildHistoryColumn(vm)),
                const VerticalDivider(width: 1),
              ],
              Expanded(
                child: _buildChatColumn(
                  vm,
                  showHistorySheetBtn: false,
                  isDesktopWide: false,
                  isMediumWide: true,
                ),
              ),
            ],
          );
        }

        return Column(
          children: [
            _buildCompactRulesExpander(vm),
            Expanded(
              child: _buildChatColumn(
                vm,
                showHistorySheetBtn: true,
                isDesktopWide: false,
                isMediumWide: false,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildHistoryColumn(FeedViewModel vm, {VoidCallback? onSelected}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      color: isDark ? const Color(0xFF14171C) : const Color(0xFFFAFAF7),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () {
                  vm.createNewChat();
                  if (onSelected != null) onSelected();
                },
                icon: const Icon(Icons.add_comment_rounded, size: 18),
                label: const Text('เริ่มแชทใหม่'),
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(8),
              itemCount: vm.chatSessions.length,
              itemBuilder: (context, idx) {
                final session = vm.chatSessions[idx];
                final isActive = session.id == vm.activeSession.id;
                return Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  color: isActive
                      ? (isDark ? const Color(0xFF1D3557) : const Color(0xFFEBF2FF))
                      : null,
                  child: ListTile(
                    dense: true,
                    selected: isActive,
                    leading: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                    title: Text(
                      session.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${session.messages.length} ข้อความ',
                      style: const TextStyle(fontSize: 11),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, size: 16),
                      tooltip: 'ลบแชทนี้',
                      onPressed: () => vm.deleteChat(session.id),
                    ),
                    onTap: () {
                      vm.selectChat(session.id);
                      if (onSelected != null) onSelected();
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChatColumn(
    FeedViewModel vm, {
    required bool showHistorySheetBtn,
    required bool isDesktopWide,
    required bool isMediumWide,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isExpanded = isDesktopWide ? (!_showHistoryPanel && !_showRulesPanel) : !_showHistoryPanel;
    return Column(
      children: [
        // Active AI Model & History Controls Bar
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          color: isDark ? const Color(0xFF161A22) : const Color(0xFFEBF2FF),
          child: Row(
            children: [
              if (showHistorySheetBtn) ...[
                IconButton(
                  icon: const Icon(Icons.history_rounded, size: 20),
                  tooltip: 'ประวัติแชท & แชทใหม่',
                  onPressed: () => _openHistorySheet(vm),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
                const SizedBox(width: 8),
              ] else ...[
                IconButton(
                  icon: Icon(_showHistoryPanel ? Icons.menu_open_rounded : Icons.view_sidebar_outlined, size: 19),
                  tooltip: _showHistoryPanel ? 'ซ่อนแถบประวัติแชทซ้าย' : 'แสดงแถบประวัติแชทซ้าย',
                  onPressed: () => setState(() => _showHistoryPanel = !_showHistoryPanel),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
                const SizedBox(width: 8),
              ],
              const Icon(Icons.memory_rounded, size: 16, color: AppTheme.accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'โมเดลที่ใช้งาน: ${vm.activeAiEngine}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
              if (!vm.hasLiveLlm && widget.onOpenSettings != null)
                TextButton(
                  onPressed: widget.onOpenSettings,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('ใส่ Groq Key ฟรี', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                ),
              if (isMediumWide || isDesktopWide) ...[
                const SizedBox(width: 6),
                TextButton.icon(
                  onPressed: () => _toggleExpandChat(isDesktopWide),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: Icon(isExpanded ? Icons.close_fullscreen_rounded : Icons.open_in_full_rounded, size: 15),
                  label: Text(isExpanded ? 'แสดงแถบข้าง' : 'ขยายแชท', style: const TextStyle(fontSize: 11.5)),
                ),
              ],
              if (isDesktopWide) ...[
                const SizedBox(width: 4),
                IconButton(
                  icon: Icon(_showRulesPanel ? Icons.notifications_active_rounded : Icons.notifications_none_rounded, size: 18),
                  tooltip: _showRulesPanel ? 'ซ่อนแถบกฎแจ้งเตือนขวา' : 'แสดงแถบกฎแจ้งเตือนขวา',
                  onPressed: () => setState(() => _showRulesPanel = !_showRulesPanel),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
              const SizedBox(width: 6),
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
          child: LayoutBuilder(
            builder: (context, constraints) {
              final bubbleMaxW = math.max(260.0, math.min(880.0, constraints.maxWidth * 0.84));
              return ListView.builder(
                controller: _scrollCtrl,
                padding: const EdgeInsets.all(14),
                itemCount: vm.chatMessages.length + (vm.isChatReplying ? 1 : 0),
                itemBuilder: (context, idx) {
                  if (idx >= vm.chatMessages.length) {
                    return Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isDark ? AppTheme.darkCard : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                            SizedBox(width: 8),
                            Text('กำลังคิดคำตอบ...', style: TextStyle(fontSize: 13)),
                          ],
                        ),
                      ),
                    );
                  }
                  final msg = vm.chatMessages[idx];
                  return Align(
                    alignment: msg.isUser ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      constraints: BoxConstraints(maxWidth: bubbleMaxW),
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
                              height: 1.48,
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
              _quickChip('➕ แชทใหม่', null, onCustomTap: vm.createNewChat),
              const SizedBox(width: 6),
              _quickChip('📅 เตือนวันที่ 2 ธันวา', 'วันที่ 2 ธันวา เตือนส่งงานภาษาไทย'),
              const SizedBox(width: 6),
              _quickChip('🌐 เฝ้าเว็บ 9.0+', 'เมื่อเจอ skill หมวดทำเว็บ ดาว 9.0 ขึ้นไป ให้แจ้งเตือนด้วย'),
              const SizedBox(width: 6),
              _quickChip('❓ ระบบทำงานยังไง', 'อยากรู้ว่าโปรแกรมตอนนี้ยังค้นหา skill ทุก 2 ชม. รึป่าว หรือทำงานยังไง'),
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
                    hintText: 'พิมพ์ถามอะไรก็ได้ หรือสั่งตั้งเตือน / เฝ้าสกิล...',
                    filled: true,
                    fillColor: isDark ? AppTheme.darkCard : Colors.white,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: vm.isChatReplying ? null : () => _send(),
                icon: const Icon(Icons.send_rounded, size: 18),
                label: const Text('ส่ง'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _quickChip(String label, String? prompt, {VoidCallback? onCustomTap}) {
    return ActionChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      onPressed: onCustomTap ?? () => _send(prompt),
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
          const Text('ยังไม่มีกฎ — พิมพ์สั่งในแชทเช่น "เมื่อเจอ skill หมวดทำเว็บ 9.0+ แจ้งเตือน"', style: TextStyle(fontSize: 12, color: Colors.grey))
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
        title: const Text('โมเดล Chat AI & การใช้งานหลายคน'),
        content: const Text(
          '1) โหมดพื้นฐาน (Built-in Assistant): ทำงานในเครื่อง 100% ตอบคำถามเกี่ยวกับโปรแกรม AI Scout Club + ตั้งเตือน + เฝ้าสกิลได้ทันที ไม่เสีย Token\n\n'
          '2) โหมด ChatGPT เต็มรูปแบบ (Llama 3.3 70B Versatile ผ่าน Groq ฟรี): สมัครคีย์ฟรี 0 บาทได้ที่ console.groq.com แล้วนำมาวางในหน้า ⚙️ ตั้งค่า จะคุยถาม-ตอบได้ทุกเรื่องพร้อมจำประวัติแชทต่อเนื่อง!\n\n'
          '• ถ้าใส่คีย์แยกคนละเครื่อง: โควต้าแยกใครแยกมัน\n'
          '• ถ้าแชร์คีย์กลางผ่าน Cloudflare Worker: ประวัติแชทไม่ปนกัน แต่หากกดแชทพร้อมกันหลายคนอาจเจอ Rate Limit ชั่วคราว (HTTP 429)',
          style: TextStyle(fontSize: 13, height: 1.5),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('เข้าใจแล้ว'))],
      ),
    );
  }
}
