import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../data/models/scout_status.dart';
import '../../../../data/models/skill_item.dart';
import '../../../core/app_theme.dart';

class ScoutLogDialog extends StatelessWidget {
  final List<ScoutCycleLog> cycles;
  final String formattedCountdown;
  final SkillItem? Function(String id) findSkillById;
  final void Function(SkillItem item) onOpenSkillDetail;

  const ScoutLogDialog({
    super.key,
    required this.cycles,
    required this.formattedCountdown,
    required this.findSkillById,
    required this.onOpenSkillDetail,
  });

  String _formatThaiTime(DateTime utcDt) {
    final local = utcDt.toLocal();
    return DateFormat('dd/MM/yyyy HH:mm น.').format(local);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 740),
        child: Column(
          children: [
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
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: AppTheme.liveGreen.withOpacity(0.16),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.radar_rounded, color: AppTheme.liveGreen, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'บันทึกการสอดแนมสกิล 24 ชม. (แจ้งเตือนรวมทุกคน)',
                          style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'รอบค้นหาถัดไปในอีก $formattedCountdown • แสดงเฉพาะในโปรแกรม ไม่รบกวน Chat AI หรือมือถือ',
                          style: TextStyle(fontSize: 12, color: cs.onSurface.withOpacity(0.7)),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Expanded(
              child: cycles.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.history_toggle_off_rounded, size: 48, color: cs.onSurface.withOpacity(0.4)),
                            const SizedBox(height: 12),
                            const Text(
                              'ยังไม่มีประวัติรอบสอดแนมในขณะนี้',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'ระบบจะออกไปตรวจสอบสกิลใหม่ทุก 2 ชั่วโมงแล้วอัปเดตผลที่นี่ให้ทุกคนเห็นตรงกัน',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 12.5, color: cs.onSurface.withOpacity(0.65)),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: cycles.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final cycle = cycles[index];
                        final found = cycle.hasNewSkills;
                        return Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: isDark ? Colors.white.withOpacity(0.04) : Colors.black.withOpacity(0.025),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: found
                                  ? AppTheme.liveGreen.withOpacity(0.35)
                                  : (isDark ? Colors.white.withOpacity(0.08) : Colors.black.withOpacity(0.07)),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    found ? Icons.new_releases_rounded : Icons.check_circle_outline_rounded,
                                    size: 18,
                                    color: found ? AppTheme.liveGreen : cs.onSurface.withOpacity(0.6),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'เวลา ${_formatThaiTime(cycle.runAt)}',
                                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: found
                                          ? AppTheme.liveGreen.withOpacity(0.15)
                                          : cs.onSurface.withOpacity(0.08),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      found ? 'พบใหม่ ${cycle.newCount} รายการ' : 'ไม่พบสกิลใหม่',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: found
                                            ? (isDark ? const Color(0xFF7BE8A6) : const Color(0xFF0A6C38))
                                            : cs.onSurface.withOpacity(0.7),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              if (!found)
                                Text(
                                  'ออกไปค้นหาตามแพลตฟอร์มต่างๆ แล้ว (ตรวจสอบ ${cycle.checkedCount} รายการ) ยังไม่เจอสกิลใหม่เพิ่มเติมในรอบนี้',
                                  style: TextStyle(fontSize: 12.5, color: cs.onSurface.withOpacity(0.75)),
                                )
                              else ...[
                                Text(
                                  'ตรวจพบและเพิ่มสกิลใหม่เข้าคลังเรียบร้อยแล้ว (คลิกเพื่อดูรายละเอียดเชิงลึก):',
                                  style: TextStyle(fontSize: 12.5, color: cs.onSurface.withOpacity(0.8)),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: cycle.newSkills.map((ref) {
                                    final matched = findSkillById(ref.id);
                                    return ActionChip(
                                      avatar: Icon(
                                        Icons.auto_awesome_rounded,
                                        size: 14,
                                        color: cs.primary,
                                      ),
                                      label: Text(
                                        '${ref.title} • ${ref.categoryLabel}',
                                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                                      ),
                                      onPressed: matched == null
                                          ? null
                                          : () {
                                              Navigator.of(context).pop();
                                              onOpenSkillDetail(matched);
                                            },
                                    );
                                  }).toList(),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
