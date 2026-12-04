import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../data/models/skill_item.dart';
import '../../../core/app_theme.dart';

class SkillDetailDialog extends StatelessWidget {
  final SkillItem item;
  final bool isBookmarked;
  final bool isInstalled;
  final bool canAutoInstall;
  final VoidCallback onToggleBookmark;
  final Future<void> Function()? onInstallLocally;
  final Future<void> Function()? onUninstallLocally;
  final VoidCallback? onAskChatAi;

  const SkillDetailDialog({
    super.key,
    required this.item,
    required this.isBookmarked,
    required this.isInstalled,
    required this.canAutoInstall,
    required this.onToggleBookmark,
    this.onInstallLocally,
    this.onUninstallLocally,
    this.onAskChatAi,
  });

  String _formatCount(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return '$n';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final d = item.details;
    final metricColor = item.score >= 9.0 ? AppTheme.liveGreen : cs.primary;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 740, maxHeight: 780),
        child: Column(
          children: [
            // Header
            Container(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 14),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: isDark ? Colors.white.withOpacity(0.1) : Colors.black.withOpacity(0.08),
                  ),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _badge(
                              label: item.categoryLabel,
                              bg: cs.primary.withOpacity(0.14),
                              fg: isDark ? const Color(0xFFBAC8FF) : cs.primary,
                            ),
                            _badge(
                              label: item.platform,
                              bg: isDark ? Colors.white.withOpacity(0.08) : Colors.black.withOpacity(0.06),
                              fg: cs.onSurface.withOpacity(0.85),
                            ),
                            if (item.isOfficial)
                              _badge(
                                label: 'Official',
                                bg: AppTheme.liveGreen.withOpacity(0.15),
                                fg: isDark ? const Color(0xFF7BE8A6) : const Color(0xFF0A6C38),
                              ),
                            if (item.isStarterPack)
                              _badge(
                                label: 'Starter Pack',
                                bg: const Color(0xFFF59E0B).withOpacity(0.16),
                                fg: isDark ? const Color(0xFFFCD34D) : const Color(0xFF92400E),
                              ),
                            if (isInstalled)
                              _badge(
                                label: 'ติดตั้งในเครื่องแล้ว',
                                bg: AppTheme.liveGreen.withOpacity(0.18),
                                fg: isDark ? const Color(0xFF7BE8A6) : const Color(0xFF0A6C38),
                              ),
                            if (item.securityLevel == 'safe')
                              _badge(
                                label: '🛡️ สแกนปลอดภัย',
                                bg: AppTheme.liveGreen.withOpacity(0.15),
                                fg: isDark ? const Color(0xFF7BE8A6) : const Color(0xFF0A6C38),
                              )
                            else if (item.securityLevel == 'caution')
                              _badge(
                                label: '⚠️ ตรวจพบสคริปต์/ควรระวัง',
                                bg: const Color(0xFFF59E0B).withOpacity(0.16),
                                fg: isDark ? const Color(0xFFFCD34D) : const Color(0xFF92400E),
                              )
                            else if (item.securityLevel == 'blocked')
                              _badge(
                                label: '🚫 บล็อกเพื่อความปลอดภัย',
                                bg: Colors.redAccent.withOpacity(0.18),
                                fg: isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        SelectableText(
                          item.title,
                          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'โดย ${item.author} • อัปเดตเมื่อ ${item.createdAt.day}/${item.createdAt.month}/${item.createdAt.year}',
                          style: TextStyle(fontSize: 12, color: cs.onSurface.withOpacity(0.65)),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      isBookmarked ? Icons.bookmark_rounded : Icons.bookmark_outline_rounded,
                      color: isBookmarked ? AppTheme.accent : null,
                    ),
                    tooltip: 'บันทึกไว้ดูภายหลัง',
                    onPressed: onToggleBookmark,
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    tooltip: 'ปิดหน้าต่าง',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // Body
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Metrics strip
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.03),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isDark ? Colors.white.withOpacity(0.08) : Colors.black.withOpacity(0.06),
                        ),
                      ),
                      child: Wrap(
                        spacing: 18,
                        runSpacing: 8,
                        children: [
                          if (item.installs > 0)
                            _metric(Icons.download_done_rounded, '${_formatCount(item.installs)} ติดตั้ง', cs.primary),
                          _metric(Icons.star_rounded, '${_formatCount(item.stars)} ดาว/ไลก์', const Color(0xFFF59E0B)),
                          _metric(Icons.verified_rounded, 'คะแนนคุณภาพ ${item.score.toStringAsFixed(1)}/10', metricColor),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    _detailSection(
                      context,
                      icon: Icons.lightbulb_outline_rounded,
                      title: 'สกิลนี้ใช้ทำอะไร & ทำงานอย่างไร',
                      body: d.whatItDoes,
                      accent: cs.primary,
                    ),
                    const SizedBox(height: 12),

                    LayoutBuilder(
                      builder: (context, constraints) {
                        if (constraints.maxWidth >= 520) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: _detailSection(
                                  context,
                                  icon: Icons.work_outline_rounded,
                                  title: 'เหมาะกับงานแบบไหน',
                                  body: d.suitableFor,
                                  accent: const Color(0xFF0EA5E9),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _detailSection(
                                  context,
                                  icon: Icons.schedule_rounded,
                                  title: 'ควรใช้ตอนไหน',
                                  body: d.whenToUse,
                                  accent: const Color(0xFF8B5CF6),
                                ),
                              ),
                            ],
                          );
                        }
                        return Column(
                          children: [
                            _detailSection(
                              context,
                              icon: Icons.work_outline_rounded,
                              title: 'เหมาะกับงานแบบไหน',
                              body: d.suitableFor,
                              accent: const Color(0xFF0EA5E9),
                            ),
                            const SizedBox(height: 12),
                            _detailSection(
                              context,
                              icon: Icons.schedule_rounded,
                              title: 'ควรใช้ตอนไหน',
                              body: d.whenToUse,
                              accent: const Color(0xFF8B5CF6),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 12),

                    _detailSection(
                      context,
                      icon: Icons.compare_arrows_rounded,
                      title: 'เปรียบเทียบ: ตอนไม่ได้ใช้ vs ตอนใช้งานจริง',
                      body: d.withoutVsWith,
                      accent: AppTheme.liveGreen,
                    ),
                    const SizedBox(height: 12),

                    _detailSection(
                      context,
                      icon: Icons.emoji_events_outlined,
                      title: 'ผลลัพธ์ที่ได้หลังใช้งาน',
                      body: d.expectedResults,
                      accent: const Color(0xFFF59E0B),
                    ),
                    const SizedBox(height: 12),

                    _detailSection(
                      context,
                      icon: Icons.checklist_rounded,
                      title: 'ขั้นตอนเริ่มต้นใช้งานจริง',
                      body: d.stepByStep,
                      accent: cs.secondary,
                    ),

                    if (item.installCommand.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: isDark ? Colors.black.withOpacity(0.35) : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isDark ? Colors.white.withOpacity(0.1) : Colors.black.withOpacity(0.08),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: SelectableText(
                                item.installCommand,
                                style: const TextStyle(fontFamily: 'Consolas', fontSize: 12.5),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.copy_rounded, size: 18),
                              tooltip: 'คัดลอกคำสั่งติดตั้ง',
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: item.installCommand));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('คัดลอกคำสั่งติดตั้งแล้ว')),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // Footer Actions
            Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: isDark ? Colors.white.withOpacity(0.1) : Colors.black.withOpacity(0.08),
                  ),
                ),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (canAutoInstall && item.isInstallable && item.securityLevel != 'blocked' && onInstallLocally != null)
                        FilledButton.icon(
                          onPressed: () async {
                            Navigator.of(context).pop();
                            await onInstallLocally!();
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: isInstalled ? const Color(0xFF0E7C42) : AppTheme.primary,
                          ),
                          icon: Icon(isInstalled ? Icons.sync_rounded : Icons.bolt_rounded, size: 17),
                          label: Text(isInstalled ? 'อัปเดตสกิลในเครื่อง' : 'ติดตั้งลง Global (Windows)'),
                        ),
                      if (canAutoInstall && isInstalled && onUninstallLocally != null)
                        OutlinedButton.icon(
                          onPressed: () async {
                            Navigator.of(context).pop();
                            await onUninstallLocally!();
                          },
                          style: OutlinedButton.styleFrom(foregroundColor: Colors.redAccent),
                          icon: const Icon(Icons.delete_outline_rounded, size: 17),
                          label: const Text('ถอนการติดตั้ง'),
                        ),
                      OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: item.installPrompt));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('คัดลอก Prompt สำเร็จ นำไปวางใน Chat AI ได้เลย')),
                          );
                        },
                        icon: const Icon(Icons.content_copy_rounded, size: 16),
                        label: const Text('คัดลอก Prompt'),
                      ),
                      if (onAskChatAi != null)
                        FilledButton.tonalIcon(
                          onPressed: () {
                            Navigator.of(context).pop();
                            onAskChatAi!();
                          },
                          icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                          label: const Text('ถาม Chat AI เพิ่ม'),
                        ),
                    ],
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      final uri = Uri.tryParse(item.url);
                      if (uri != null && await canLaunchUrl(uri)) {
                        await launchUrl(uri, mode: LaunchMode.externalApplication);
                      }
                    },
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: const Text('ดูหน้าต้นทาง (GitHub / Web)'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _badge({required String label, required Color bg, required Color fg}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg)),
    );
  }

  Widget _metric(IconData icon, String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
      ],
    );
  }

  Widget _detailSection(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String body,
    required Color accent,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withOpacity(0.04) : Colors.black.withOpacity(0.025),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? Colors.white.withOpacity(0.08) : Colors.black.withOpacity(0.07),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: accent),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SelectableText(
            body,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.5,
              color: Theme.of(context).colorScheme.onSurface.withOpacity(0.9),
            ),
          ),
        ],
      ),
    );
  }
}
