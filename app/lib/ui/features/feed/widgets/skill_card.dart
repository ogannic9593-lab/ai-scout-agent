import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../data/models/skill_item.dart';
import '../../../core/app_theme.dart';

class SkillCard extends StatefulWidget {
  final SkillItem item;
  final bool isBookmarked;
  final bool isInstalled;
  final bool canDirectInstall;
  final VoidCallback onBookmarkToggle;
  final Future<void> Function()? onDirectInstall;

  const SkillCard({
    super.key,
    required this.item,
    required this.isBookmarked,
    required this.isInstalled,
    required this.canDirectInstall,
    required this.onBookmarkToggle,
    this.onDirectInstall,
  });

  @override
  State<SkillCard> createState() => _SkillCardState();
}

class _SkillCardState extends State<SkillCard> {
  bool _installing = false;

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

  Future<void> _launchUrl(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final item = widget.item;
    final mutedColor = isDark ? AppTheme.darkMuted : AppTheme.textMuted;
    final boxBg = isDark ? const Color(0xFF13161B) : const Color(0xFFF4F4F0);

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top badges + bookmark
            Row(
              children: [
                _chip(
                  item.categoryLabel,
                  isDark ? const Color(0xFF1D3557) : const Color(0xFFEBF2FF),
                  isDark ? const Color(0xFF8AB4FF) : AppTheme.accent,
                ),
                const SizedBox(width: 6),
                _chip(
                  item.platform,
                  isDark ? const Color(0xFF252932) : const Color(0xFFEAEAE4),
                  isDark ? AppTheme.darkText : AppTheme.textMain,
                ),
                if (item.isOfficial) ...[
                  const SizedBox(width: 6),
                  _chip(
                    'Official',
                    isDark ? const Color(0xFF123B26) : const Color(0xFFE6F4ED),
                    isDark ? const Color(0xFF4ADE80) : AppTheme.liveGreen,
                  ),
                ],
                if (widget.isInstalled) ...[
                  const SizedBox(width: 6),
                  _chip(
                    '✓ ติดตั้งแล้ว',
                    isDark ? const Color(0xFF123B26) : const Color(0xFFE6F4ED),
                    isDark ? const Color(0xFF4ADE80) : AppTheme.liveGreen,
                  ),
                ],
                const Spacer(),
                IconButton(
                  icon: Icon(
                    widget.isBookmarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                    color: widget.isBookmarked ? AppTheme.accent : mutedColor,
                  ),
                  onPressed: widget.onBookmarkToggle,
                  tooltip: 'บันทึกไว้',
                ),
              ],
            ),
            const SizedBox(height: 8),
            // Title & Author
            Text(
              item.title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, height: 1.3),
            ),
            const SizedBox(height: 2),
            Text('by ${item.author}', style: TextStyle(fontSize: 12, color: mutedColor)),
            const SizedBox(height: 10),
            // Real Stats Strip
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: boxBg, borderRadius: BorderRadius.circular(10)),
              child: Wrap(
                spacing: 16,
                runSpacing: 6,
                children: [
                  _stat(Icons.download_done_rounded, '${_formatCount(item.installs)} ติดตั้ง'),
                  _stat(Icons.star_rounded, '${_formatCount(item.stars > 0 ? item.stars : item.likes)} ดาว/ไลค์', iconColor: Colors.amber),
                  _stat(Icons.verified_rounded, 'คะแนน ${item.score.toStringAsFixed(1)}/10', iconColor: AppTheme.liveGreen),
                ],
              ),
            ),
            const SizedBox(height: 12),
            // Structured Upstream Explanation (ใช้ทำอะไร + ประโยชน์/ความแตกต่าง + วิธีใช้)
            _infoSection('ใช้ทำอะไรได้บ้าง', item.summary, boxBg),
            if (item.benefits.isNotEmpty) ...[
              const SizedBox(height: 8),
              _infoSection('ประโยชน์ & ความแตกต่าง', item.benefits, boxBg),
            ],
            if (item.howToUse.isNotEmpty) ...[
              const SizedBox(height: 8),
              _infoSection('สอนวิธีใช้สั้นๆ', item.howToUse, boxBg),
            ],
            const SizedBox(height: 12),
            // Command Strip
            if (item.installCommand.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: const Color(0xFF181A1F),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SelectableText(
                  item.installCommand,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    color: Color(0xFFE5E7EB),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            // Action Buttons
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (item.isInstallable && widget.canDirectInstall)
                  FilledButton.icon(
                    onPressed: _installing ? null : _handleInstall,
                    style: FilledButton.styleFrom(backgroundColor: AppTheme.liveGreen),
                    icon: _installing
                        ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.bolt_rounded, size: 18),
                    label: Text(widget.isInstalled ? 'ติดตั้งซ้ำ / อัปเดต Global' : 'ติดตั้งลง Global (Windows)'),
                  ),
                if (item.installPrompt.isNotEmpty)
                  FilledButton.icon(
                    onPressed: () => _copy(item.installPrompt, 'Prompt สำหรับ AI'),
                    icon: const Icon(Icons.content_copy_rounded, size: 16),
                    label: const Text('คัดลอก Prompt ติดตั้ง'),
                  ),
                if (item.installCommand.isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: () => _copy(item.installCommand, 'คำสั่ง npx'),
                    icon: const Icon(Icons.terminal_rounded, size: 16),
                    label: const Text('คัดลอกคำสั่ง'),
                  ),
                OutlinedButton.icon(
                  onPressed: () => _launchUrl(item.url),
                  icon: const Icon(Icons.open_in_new_rounded, size: 16),
                  label: const Text('เปิดดูต้นทาง'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String label, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: fg)),
    );
  }

  Widget _stat(IconData icon, String text, {Color? iconColor}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: iconColor ?? AppTheme.accent),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
      ],
    );
  }

  Widget _infoSection(String label, String content, Color bg) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: bg,
          border: const Border(left: BorderSide(color: AppTheme.accent, width: 3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppTheme.accent)),
            const SizedBox(height: 2),
            Text(content, style: const TextStyle(fontSize: 13, height: 1.45)),
          ],
        ),
      ),
    );
  }
}
