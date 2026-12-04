import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../data/models/skill_item.dart';
import '../../../core/app_theme.dart';
import '../../feed/view_models/feed_view_model.dart';
import '../../feed/widgets/skill_security_dialog.dart';

class ChatScreen extends StatefulWidget {
  final FeedViewModel viewModel;
  final VoidCallback? onOpenSettings;
  final void Function(SkillItem item)? onOpenSkillDetail;

  const ChatScreen({
    super.key,
    required this.viewModel,
    this.onOpenSettings,
    this.onOpenSkillDetail,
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
      builder: (sheetCtx) => ListenableBuilder(
        listenable: vm,
        builder: (_, __) => SizedBox(
          height: 420,
          child: _buildHistoryColumn(vm, onSelected: () => Navigator.pop(sheetCtx)),
        ),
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
                  child: const Text('ตั้งค่า AI Key', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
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
                          _ChatRichMessage(
                            text: msg.text,
                            isUser: msg.isUser,
                            isDark: isDark,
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
        // Input Bar
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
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

  Widget _buildAttachedSkillTile(FeedViewModel vm, SkillItem skill, bool isDark) {
    final isInstalled = vm.isInstalledLocally(skill);
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF111317) : const Color(0xFFF4F4F0),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isInstalled
              ? AppTheme.liveGreen.withOpacity(0.45)
              : cs.primary.withOpacity(0.18),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${skill.title} [${skill.categoryLabel}] • ⭐ ${skill.stars} | 🎯 ${skill.score}',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              if (skill.isRemoteSearch)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: cs.primary.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'skills.sh ออนไลน์',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: cs.primary),
                  ),
                ),
              if (isInstalled)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppTheme.liveGreen.withOpacity(0.16),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    '✅ ติดตั้งแล้ว',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppTheme.liveGreen),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(skill.summary, style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (skill.isInstallable && vm.canAutoInstallOnDevice && !isInstalled)
                FilledButton.icon(
                  onPressed: () => installSkillWithSecurityGate(context, vm, skill),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.liveGreen,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                  icon: const Icon(Icons.bolt_rounded, size: 16),
                  label: const Text('ติดตั้งลง Global', style: TextStyle(fontSize: 12)),
                ),
              if (isInstalled)
                OutlinedButton.icon(
                  onPressed: () async {
                    final res = await vm.uninstallSkillForItem(skill);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res.message)));
                    }
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.redAccent,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 15),
                  label: const Text('ถอนการติดตั้ง', style: TextStyle(fontSize: 12)),
                ),
              if (widget.onOpenSkillDetail != null)
                OutlinedButton.icon(
                  onPressed: () => widget.onOpenSkillDetail!(skill),
                  icon: const Icon(Icons.info_outline_rounded, size: 15),
                  label: const Text('ดูรายละเอียด', style: TextStyle(fontSize: 12)),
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
                  title: Text(
                    r.minStars > 0
                        ? '${r.categoryLabel} • ≥ ${r.minStars} ดาว'
                        : '${r.categoryLabel} • ≥ ${r.minScore} คะแนน',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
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
          '1) โหมดพร้อมใช้ทันที (Club Worker AI): เปิดโปรแกรมก็คุยตอบได้ทุกเรื่องเหมือน ChatGPT พร้อมจำประวัติแชทต่อเนื่อง และรู้ข้อมูลอัปเดตล่าสุดของโปรแกรม AI Scout Club โดยไม่ต้องใส่คีย์ก็ได้\n\n'
          '2) โหมดคีย์ส่วนตัว (ไม่บังคับ): รองรับทั้ง Groq (gsk_... + ค้นหาโมเดลที่บัญชีเปิดใช้อัตโนมัติ), Google Gemini (AQ. / AIza...), OpenRouter (sk-or-...) และ OpenAI — ถ้าคีย์ส่วนตัวติดขัด ระบบจะสลับมา Club Worker AI ให้ไม่สะดุด\n\n'
          '• ความรู้โปรแกรมอัปเดตตามเวอร์ชันใหม่ตลอดเวลา: แนบคู่มือ & CHANGELOG ล่าสุดเข้ากับตัวช่วยทุกครั้งที่อัปเดตโปรแกรมครับ',
          style: TextStyle(fontSize: 13.5, height: 1.55),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('เข้าใจแล้ว'))],
      ),
    );
  }
}

class _ChatRichMessage extends StatelessWidget {
  final String text;
  final bool isUser;
  final bool isDark;

  const _ChatRichMessage({
    required this.text,
    required this.isUser,
    required this.isDark,
  });

  static String _normalizeDisplay(String raw) {
    var out = raw
        .replaceAll('\r\n', '\n')
        .replaceAll('\u202F', ' ')
        .replaceAll('\u00A0', ' ')
        .replaceAll('\u200B', '')
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAllMapped(RegExp(r'<(https?://[^>]+)>'), (m) => m.group(1)!);

    // Convert raw Markdown table rows into clean bullet lines so pipes never clutter the chat
    final lines = out.split('\n');
    final cleaned = <String>[];
    for (final line in lines) {
      final trimmed = line.trim();
      if (RegExp(r'^\|[\s:-]+\|$').hasMatch(trimmed) || RegExp(r'^\|(?:\s*:?-{2,}:?\s*\|)+$').hasMatch(trimmed)) {
        continue;
      }
      if (trimmed.startsWith('|') && trimmed.endsWith('|') && trimmed.length > 2) {
        final cells = trimmed
            .substring(1, trimmed.length - 1)
            .split('|')
            .map((c) => c.trim())
            .where((c) => c.isNotEmpty)
            .toList();
        if (cells.isNotEmpty) {
          cleaned.add(cells.length >= 2 ? '• ${cells.first}: ${cells.sublist(1).join(" — ")}' : '• ${cells.first}');
          continue;
        }
      }
      cleaned.add(line);
    }
    return cleaned.join('\n');
  }

  TextStyle _baseStyle() => TextStyle(
        fontSize: 15.0,
        height: 1.65,
        letterSpacing: 0,
        fontFamilyFallback: AppTheme.thaiFontFallback,
        color: isUser ? Colors.white : (isDark ? const Color(0xFFEDF2F7) : const Color(0xFF14171A)),
      );

  List<InlineSpan> _parseInline(String line, TextStyle base) {
    final spans = <InlineSpan>[];
    final tokenRe = RegExp(r'\*\*(.+?)\*\*|`([^`]+)`');
    int pos = 0;
    for (final m in tokenRe.allMatches(line)) {
      if (m.start > pos) {
        spans.add(TextSpan(text: line.substring(pos, m.start), style: base));
      }
      if (m.group(1) != null) {
        spans.add(TextSpan(
          text: m.group(1),
          style: base.copyWith(fontWeight: FontWeight.w700),
        ));
      } else if (m.group(2) != null) {
        spans.add(TextSpan(
          text: ' ${m.group(2)} ',
          style: base.copyWith(
            fontFamily: 'Consolas',
            fontFamilyFallback: const ['Courier New', 'monospace', ...AppTheme.thaiFontFallback],
            fontSize: (base.fontSize ?? 15.0) - 1.0,
            fontWeight: FontWeight.w600,
            backgroundColor: isUser
                ? Colors.white.withOpacity(0.18)
                : (isDark ? const Color(0xFF262D38) : const Color(0xFFEAECE6)),
          ),
        ));
      }
      pos = m.end;
    }
    if (pos < line.length) {
      spans.add(TextSpan(text: line.substring(pos), style: base));
    }
    if (spans.isEmpty) {
      spans.add(TextSpan(text: line, style: base));
    }
    return spans;
  }

  Widget _buildProseBlock(String block) {
    final base = _baseStyle();
    final widgets = <Widget>[];
    final lines = block.split('\n');
    final buf = <String>[];

    void flushBuf() {
      if (buf.isEmpty) return;
      final paragraph = buf.join('\n').trimRight();
      buf.clear();
      if (paragraph.isEmpty) return;
      final pLines = paragraph.split('\n');
      final spans = <InlineSpan>[];
      for (int i = 0; i < pLines.length; i++) {
        var ln = pLines[i];
        final bullet = RegExp(r'^(\s*)[*-]\s+(.*)$').firstMatch(ln);
        if (bullet != null) {
          ln = '${bullet.group(1)}• ${bullet.group(2)}';
        }
        spans.addAll(_parseInline(ln, base));
        if (i < pLines.length - 1) spans.add(const TextSpan(text: '\n'));
      }
      widgets.add(SelectableText.rich(TextSpan(children: spans)));
    }

    for (final rawLine in lines) {
      final t = rawLine.trim();
      if (RegExp(r'^[-*_]{3,}$').hasMatch(t)) {
        flushBuf();
        widgets.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Divider(height: 1, color: isDark ? Colors.white12 : Colors.black12),
        ));
        continue;
      }
      final heading = RegExp(r'^(#{1,4})\s+(.+)$').firstMatch(t);
      if (heading != null) {
        flushBuf();
        final level = heading.group(1)!.length;
        final headingStyle = base.copyWith(
          fontSize: level <= 2 ? 16.5 : 15.5,
          fontWeight: FontWeight.w700,
          height: 1.5,
        );
        widgets.add(Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 2),
          child: SelectableText.rich(TextSpan(children: _parseInline(heading.group(2)!, headingStyle))),
        ));
        continue;
      }
      buf.add(rawLine);
    }
    flushBuf();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }

  @override
  Widget build(BuildContext context) {
    final normalized = _normalizeDisplay(text);
    final codeBlockRe = RegExp(r'```([a-zA-Z0-9_-]*)\n?([\s\S]*?)```');
    final matches = codeBlockRe.allMatches(normalized).toList();
    if (matches.isEmpty) {
      return _buildProseBlock(normalized);
    }

    final children = <Widget>[];
    int pos = 0;
    for (final m in matches) {
      if (m.start > pos) {
        final before = normalized.substring(pos, m.start).trim();
        if (before.isNotEmpty) {
          children.add(_buildProseBlock(before));
          children.add(const SizedBox(height: 8));
        }
      }
      final lang = (m.group(1) ?? '').trim();
      final code = (m.group(2) ?? '').trimRight();
      children.add(Container(
        width: double.infinity,
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0E1116) : const Color(0xFF1F242D),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  lang.isEmpty ? 'code' : lang,
                  style: const TextStyle(fontSize: 11, color: Colors.white60, fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: code));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('คัดลอกโค้ดแล้ว'), duration: Duration(seconds: 1)),
                    );
                  },
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.copy_rounded, size: 13, color: Colors.white70),
                      SizedBox(width: 4),
                      Text('คัดลอก', style: TextStyle(fontSize: 11, color: Colors.white70)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            SelectableText(
              code,
              style: const TextStyle(
                fontFamily: 'Consolas',
                fontFamilyFallback: ['Courier New', 'monospace'],
                fontSize: 13,
                height: 1.45,
                color: Color(0xFFE6EDF3),
              ),
            ),
          ],
        ),
      ));
      pos = m.end;
    }
    if (pos < normalized.length) {
      final tail = normalized.substring(pos).trim();
      if (tail.isNotEmpty) {
        children.add(const SizedBox(height: 6));
        children.add(_buildProseBlock(tail));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }
}
