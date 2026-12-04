import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../data/models/skill_item.dart';
import '../../../core/app_theme.dart';

class SkillCard extends StatefulWidget {
  final SkillItem item;
  final bool isBookmarked;
  final bool isInstalled;
  final bool canDirectInstall;
  final VoidCallback onBookmarkToggle;
  final VoidCallback? onOpenDetail;
  final Future<void> Function()? onDirectInstall;
  final Future<void> Function()? onUninstall;

  const SkillCard({
    super.key,
    required this.item,
    required this.isBookmarked,
    required this.isInstalled,
    required this.canDirectInstall,
    required this.onBookmarkToggle,
    this.onOpenDetail,
    this.onDirectInstall,
    this.onUninstall,
  });

  @override
  State<SkillCard> createState() => _SkillCardState();
}

class _SkillCardState extends State<SkillCard> {
  bool _installing = false;
  bool _uninstalling = false;

  String _formatCount(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(2)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return '$n';
  }

  Future<void> _copy(String text, String label) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('คัดลอก $label เรียบร้อยแล้ว'), duration: const Duration(seconds: 2)),
      );
    }
  }

  Future<void> _handleInstall() async {
    if (widget.onDirectInstall == null) return;
    setState(() => _installing = true);
    try {
      await widget.onDirectInstall!();
    } finally {
      if (mounted) setState(() => _installing = false);
    }
  }

  Future<void> _handleUninstall() async {
    if (widget.onUninstall == null) return;
    setState(() => _uninstalling = true);
    try {
      await widget.onUninstall!();
    } finally {
      if (mounted) setState(() => _uninstalling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final item = widget.item;
    final mutedColor = cs.onSurface.withOpacity(0.65);
    final boxBg = isDark ? const Color(0xFF121826) : const Color(0xFFF6F7FA);
    final borderColor = isDark ? Colors.white.withOpacity(0.08) : Colors.black.withOpacity(0.07);

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: borderColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top badges + bookmark
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _chip(
                        label: item.categoryLabel,
                        bg: isDark ? const Color(0xFF1D3557) : const Color(0xFFE8F0FE),
                        fg: isDark ? const Color(0xFF9EC5FF) : const Color(0xFF1D4ED8),
                      ),
                      _chip(
                        label: item.platform,
                        bg: isDark ? const Color(0xFF23293A) : const Color(0xFFECEFF4),
                        fg: cs.onSurface.withOpacity(0.88),
                      ),
                      if (item.isOfficial)
                        _chip(
                          label: 'Official',
                          icon: Icons.verified_outlined,
                          bg: isDark ? const Color(0xFF123B26) : const Color(0xFFE6F4ED),
                          fg: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF0A6C38),
                        ),
                      if (item.isStarterPack)
                        _chip(
                          label: 'Starter Pack',
                          icon: Icons.auto_awesome_rounded,
                          bg: isDark ? const Color(0xFF3A290D) : const Color(0xFFFEF3C7),
                          fg: isDark ? const Color(0xFFFCD34D) : const Color(0xFF92400E),
                        ),
                      if (widget.isInstalled)
                        _chip(
                          label: 'ติดตั้งแล้ว',
                          icon: Icons.check_circle_rounded,
                          bg: isDark ? const Color(0xFF123B26) : const Color(0xFFE6F4ED),
                          fg: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF0A6C38),
                        ),
                      if (item.isRemoteSearch)
                        _chip(
                          label: 'skills.sh ออนไลน์',
                          icon: Icons.cloud_done_outlined,
                          bg: isDark ? const Color(0xFF16324A) : const Color(0xFFE0F2FE),
                          fg: isDark ? const Color(0xFF7DD3FC) : const Color(0xFF0369A1),
                        ),
                      if (item.securityLevel == 'safe')
                        _chip(
                          label: 'สแกนปลอดภัย',
                          icon: Icons.verified_user_outlined,
                          bg: isDark ? const Color(0xFF123B26) : const Color(0xFFE6F4ED),
                          fg: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF0A6C38),
                        )
                      else if (item.securityLevel == 'caution')
                        _chip(
                          label: 'ควรตรวจก่อนติดตั้ง',
                          icon: Icons.gpp_maybe_rounded,
                          bg: isDark ? const Color(0xFF3A290D) : const Color(0xFFFEF3C7),
                          fg: isDark ? const Color(0xFFFCD34D) : const Color(0xFF92400E),
                        )
                      else if (item.securityLevel == 'blocked')
                        _chip(
                          label: 'บล็อก: อันตราย',
                          icon: Icons.gpp_bad_rounded,
                          bg: isDark ? const Color(0xFF3B1519) : const Color(0xFFFEE2E2),
                          fg: isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(
                    widget.isBookmarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                    color: widget.isBookmarked ? AppTheme.accent : mutedColor,
                  ),
                  onPressed: widget.onBookmarkToggle,
                  tooltip: widget.isBookmarked ? 'นำออกจากรายการบันทึก' : 'บันทึกไว้ดูภายหลัง',
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Title & Author
            Text(
              item.title,
              style: const TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800, height: 1.3),
            ),
            const SizedBox(height: 3),
            Text('โดย ${item.author}', style: TextStyle(fontSize: 12, color: mutedColor)),
            const SizedBox(height: 12),

            // Metrics Strip
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: boxBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: borderColor),
              ),
              child: Wrap(
                spacing: 16,
                runSpacing: 6,
                children: [
                  if (item.installs > 0)
                    _stat(Icons.download_done_rounded, '${_formatCount(item.installs)} ติดตั้ง', iconColor: cs.primary),
                  _stat(
                    Icons.star_rounded,
                    '${_formatCount(item.stars > 0 ? item.stars : item.likes)} ดาว/ไลก์',
                    iconColor: const Color(0xFFF59E0B),
                  ),
                  _stat(
                    Icons.verified_rounded,
                    'คะแนน ${item.score.toStringAsFixed(1)}/10',
                    iconColor: AppTheme.liveGreen,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Concise Thai Summary (What it does + Fits + When to use)
            _infoSection(
              context,
              icon: Icons.lightbulb_outline_rounded,
              label: 'ใช้ทำอะไร • เหมาะกับงานและเวลาใช้',
              content: item.summary,
              bg: boxBg,
              accent: cs.primary,
            ),
            if (item.benefits.isNotEmpty) ...[
              const SizedBox(height: 8),
              _infoSection(
                context,
                icon: Icons.compare_arrows_rounded,
                label: 'ประโยชน์ & ผลลัพธ์ (เทียบตอนไม่ได้ใช้)',
                content: item.benefits,
                bg: boxBg,
                accent: AppTheme.liveGreen,
              ),
            ],
            if (item.howToUse.isNotEmpty) ...[
              const SizedBox(height: 8),
              _infoSection(
                context,
                icon: Icons.play_circle_outline_rounded,
                label: 'วิธีใช้เริ่มต้น',
                content: item.howToUse,
                bg: boxBg,
                accent: const Color(0xFF8B5CF6),
              ),
            ],

            if (item.installCommand.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: const Color(0xFF141821),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: Colors.white.withOpacity(0.08)),
                ),
                child: SelectableText(
                  item.installCommand,
                  style: const TextStyle(
                    fontFamily: 'Consolas',
                    fontSize: 12,
                    color: Color(0xFFE5E7EB),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),

            // Action Buttons (In-App Deep Detail Modal replaces direct URL shortcut)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (item.securityLevel == 'blocked' && widget.canDirectInstall)
                  OutlinedButton.icon(
                    onPressed: null,
                    icon: const Icon(Icons.gpp_bad_rounded, size: 17, color: Colors.redAccent),
                    label: const Text('บล็อกเพื่อความปลอดภัย', style: TextStyle(color: Colors.redAccent)),
                  )
                else if (item.isInstallable && widget.canDirectInstall)
                  FilledButton.icon(
                    onPressed: _installing ? null : _handleInstall,
                    style: FilledButton.styleFrom(
                      backgroundColor: widget.isInstalled ? const Color(0xFF0E7C42) : AppTheme.liveGreen,
                      foregroundColor: Colors.white,
                    ),
                    icon: _installing
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : Icon(widget.isInstalled ? Icons.sync_rounded : Icons.bolt_rounded, size: 18),
                    label: Text(widget.isInstalled ? 'ติดตั้งซ้ำ / อัปเดต Global' : 'ติดตั้งลง Global (Windows)'),
                  ),
                if (widget.onOpenDetail != null)
                  FilledButton.tonalIcon(
                    onPressed: widget.onOpenDetail,
                    icon: const Icon(Icons.menu_book_rounded, size: 17),
                    label: const Text('ดูรายละเอียดเชิงลึก'),
                  ),
                if (item.installPrompt.isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: () => _copy(item.installPrompt, 'Prompt สำหรับ AI'),
                    icon: const Icon(Icons.content_copy_rounded, size: 16),
                    label: const Text('คัดลอก Prompt'),
                  ),
                if (item.installCommand.isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: () => _copy(item.installCommand, 'คำสั่ง npx'),
                    icon: const Icon(Icons.terminal_rounded, size: 16),
                    label: const Text('คัดลอกคำสั่ง'),
                  ),
                if (widget.isInstalled && widget.canDirectInstall && widget.onUninstall != null)
                  OutlinedButton.icon(
                    onPressed: _uninstalling ? null : _handleUninstall,
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.redAccent),
                    icon: const Icon(Icons.delete_outline_rounded, size: 16),
                    label: Text(_uninstalling ? 'กำลังถอน...' : 'ถอนการติดตั้ง'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip({required String label, required Color bg, required Color fg, IconData? icon}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(7)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
          ],
          Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: fg)),
        ],
      ),
    );
  }

  Widget _stat(IconData icon, String text, {Color? iconColor}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: iconColor ?? AppTheme.accent),
        const SizedBox(width: 5),
        Text(text, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
      ],
    );
  }

  Widget _infoSection(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String content,
    required Color bg,
    required Color accent,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: bg,
          border: Border(left: BorderSide(color: accent, width: 3.5)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 14, color: accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: isDark ? accent.withOpacity(0.95) : accent,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(content, style: const TextStyle(fontSize: 13.5, height: 1.48)),
          ],
        ),
      ),
    );
  }
}
