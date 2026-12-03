import 'package:flutter/material.dart';
import '../../../../data/models/skill_item.dart';
import '../../../../data/services/thai_nlu_service.dart';
import '../../../core/app_theme.dart';
import '../view_models/feed_view_model.dart';
import '../widgets/skill_card.dart';

class FeedScreen extends StatelessWidget {
  final FeedViewModel viewModel;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onOpenScoutLog;
  final void Function(SkillItem item)? onOpenSkillDetail;

  const FeedScreen({
    super.key,
    required this.viewModel,
    this.onOpenSettings,
    this.onOpenScoutLog,
    this.onOpenSkillDetail,
  });

  static IconData _categoryIcon(String id) {
    switch (id) {
      case 'all':
        return Icons.apps_rounded;
      case 'web':
        return Icons.language_rounded;
      case 'game':
        return Icons.sports_esports_rounded;
      case '3d':
        return Icons.view_in_ar_rounded;
      case 'media':
        return Icons.movie_creation_rounded;
      case 'concept':
        return Icons.psychology_rounded;
      case 'automation':
        return Icons.smart_toy_rounded;
      default:
        return Icons.category_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        if (viewModel.isLoading && viewModel.allItems.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }

        final items = viewModel.items;
        final counts = viewModel.categoryCounts;

        return Column(
          children: [
            _buildScoutCountdownStrip(context),
            _buildFilterHeader(context, counts),
            if (viewModel.isSampleData || viewModel.errorMessage != null)
              _buildStatusBanner(context),
            Expanded(
              child: RefreshIndicator(
                onRefresh: viewModel.loadData,
                child: items.isEmpty
                    ? _buildEmptyState()
                    : ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                        itemCount: items.length,
                        itemBuilder: (context, index) {
                          final item = items[index];
                          return SkillCard(
                            item: item,
                            isBookmarked: viewModel.bookmarkedIds.contains(item.id),
                            isInstalled: viewModel.isInstalledLocally(item),
                            canDirectInstall: viewModel.canAutoInstallOnDevice,
                            onBookmarkToggle: () => viewModel.toggleBookmark(item.id),
                            onOpenDetail: onOpenSkillDetail != null ? () => onOpenSkillDetail!(item) : null,
                            onDirectInstall: () async {
                              final res = await viewModel.installSkillLocally(item);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(res.message)),
                                );
                              }
                            },
                            onUninstall: () async {
                              final res = await viewModel.uninstallLocalSkill(item.skillSlug);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(res.message)),
                                );
                              }
                            },
                          );
                        },
                      ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildScoutCountdownStrip(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final border = isDark ? Colors.white.withOpacity(0.08) : Colors.black.withOpacity(0.07);
    final latestCycle = viewModel.scoutCycles.isNotEmpty ? viewModel.scoutCycles.first : null;
    final unseen = viewModel.unseenScoutCycles;

    String latestLabel = 'ระบบสอดแนมอัตโนมัติทำงานทุก 2 ชั่วโมง';
    if (latestCycle != null) {
      final t = latestCycle.runAt.toLocal();
      final hhmm = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')} น.';
      if (latestCycle.hasNewSkills) {
        latestLabel = 'รอบล่าสุด $hhmm: พบสกิลใหม่ ${latestCycle.newCount} รายการ';
      } else {
        latestLabel = 'รอบล่าสุด $hhmm: ออกค้นหาทุกแพลตฟอร์มแล้ว ยังไม่พบสกิลใหม่';
      }
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isDark
                ? [const Color(0xFF152038), const Color(0xFF121826)]
                : [const Color(0xFFEEF4FF), const Color(0xFFF8FAFC)],
          ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border),
        ),
        child: Wrap(
          spacing: 12,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppTheme.liveGreen.withOpacity(0.16),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: AppTheme.liveGreen.withOpacity(0.35)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.timer_outlined, size: 16, color: AppTheme.liveGreen),
                      const SizedBox(width: 6),
                      Text(
                        'ค้นหารอบถัดไป ${viewModel.formattedCountdown}',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                          color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF0A6C38),
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  latestLabel,
                  style: TextStyle(fontSize: 12.5, color: cs.onSurface.withOpacity(0.8)),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: viewModel.isSampleData
                        ? const Color(0xFFFEF3C7)
                        : AppTheme.liveGreen.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    viewModel.isSampleData ? 'Preview' : 'Live ${viewModel.allItems.length} สกิล',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: viewModel.isSampleData
                          ? const Color(0xFF92400E)
                          : (isDark ? const Color(0xFF6EE7B7) : const Color(0xFF0A6C38)),
                    ),
                  ),
                ),
                if (onOpenScoutLog != null)
                  Badge(
                    isLabelVisible: unseen > 0,
                    label: Text('$unseen'),
                    child: OutlinedButton.icon(
                      onPressed: onOpenScoutLog,
                      icon: const Icon(Icons.notifications_active_outlined, size: 16),
                      label: const Text('ประวัติค้นหา 24 ชม.', style: TextStyle(fontSize: 12)),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusBanner(BuildContext context) {
    final msg = viewModel.errorMessage ??
        'กำลังแสดงข้อมูลตัวอย่าง — เปิด Repo เป็น Public เพื่อรับฟีดจริง 24 ชม.';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF3C7),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            const Icon(Icons.info_outline_rounded, size: 18, color: Color(0xFF92400E)),
            const SizedBox(width: 8),
            Expanded(child: Text(msg, style: const TextStyle(fontSize: 12, color: Color(0xFF92400E)))),
            if (onOpenSettings != null)
              TextButton(
                onPressed: onOpenSettings,
                child: const Text('ตั้งค่า', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterHeader(BuildContext context, Map<String, int> counts) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final headerBg = isDark ? const Color(0xFF171E30) : Colors.white;
    final inputBg = isDark ? const Color(0xFF0F1422) : const Color(0xFFF1F5F9);
    final border = isDark ? Colors.white.withOpacity(0.08) : Colors.black.withOpacity(0.08);

    Widget sortPill(SortMode mode, String label, IconData icon) {
      final selected = viewModel.sortMode == mode;
      return ChoiceChip(
        showCheckmark: true,
        avatar: selected ? null : Icon(icon, size: 16, color: cs.onSurface.withOpacity(0.7)),
        label: Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
        selected: selected,
        onSelected: (_) => viewModel.setSortMode(mode),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: headerBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Search + Quick toggles
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 240, maxWidth: 340),
                  child: TextField(
                    onChanged: viewModel.setSearchQuery,
                    decoration: InputDecoration(
                      hintText: 'ค้นหาชื่อสกิล, วิธีใช้, เหมาะกับงานไหน...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      filled: true,
                      fillColor: inputBg,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                FilterChip(
                  showCheckmark: true,
                  avatar: viewModel.installableOnly
                      ? null
                      : Icon(Icons.bolt_rounded, size: 16, color: cs.primary),
                  label: const Text('เฉพาะที่ติดตั้งได้', style: TextStyle(fontSize: 12.5)),
                  selected: viewModel.installableOnly,
                  onSelected: (_) => viewModel.toggleInstallableOnly(),
                ),
                FilterChip(
                  showCheckmark: true,
                  avatar: viewModel.starterPackOnly
                      ? null
                      : const Icon(Icons.auto_awesome_rounded, size: 16, color: Color(0xFFF59E0B)),
                  label: Text(
                    'Starter Pack ชมรมฯ (${viewModel.starterPackItems.length})',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                  selected: viewModel.starterPackOnly,
                  onSelected: (_) => viewModel.toggleStarterPackOnly(),
                ),
                if (viewModel.canAutoInstallOnDevice)
                  FilterChip(
                    showCheckmark: true,
                    avatar: viewModel.installedOnly
                        ? null
                        : const Icon(Icons.folder_special_rounded, size: 16, color: AppTheme.liveGreen),
                    label: Text(
                      'ในเครื่องฉัน (${viewModel.installedEntries.length})',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                    selected: viewModel.installedOnly,
                    onSelected: (_) => viewModel.toggleInstalledOnly(),
                  ),
              ],
            ),
            const SizedBox(height: 10),

            // Tickable Sort Filter Chips (Replaces DropdownButton)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  Text(
                    'จัดเรียง:',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.onSurface.withOpacity(0.68)),
                  ),
                  const SizedBox(width: 8),
                  sortPill(SortMode.installsDesc, 'ติดตั้งเยอะสุด', Icons.download_done_rounded),
                  const SizedBox(width: 6),
                  sortPill(SortMode.starsDesc, 'ดาวเยอะสุด', Icons.star_rounded),
                  const SizedBox(width: 6),
                  sortPill(SortMode.newest, 'เพิ่งเพิ่มล่าสุด', Icons.schedule_rounded),
                  const SizedBox(width: 6),
                  sortPill(SortMode.scoreDesc, 'คะแนนสูงสุด', Icons.verified_rounded),
                  const SizedBox(width: 6),
                  sortPill(SortMode.starsAsc, 'ดาวน้อยไปมาก', Icons.sort_rounded),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // Categories Rail with crisp Vector Icons
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: kAppCategories.map((cat) {
                  final selected = viewModel.selectedCategory == cat.id;
                  final c = counts[cat.id] ?? 0;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      showCheckmark: true,
                      avatar: selected
                          ? null
                          : Icon(_categoryIcon(cat.id), size: 16, color: cs.onSurface.withOpacity(0.75)),
                      label: Text('${cat.label} ($c)', style: const TextStyle(fontSize: 12.5)),
                      selected: selected,
                      onSelected: (_) => viewModel.selectCategory(cat.id),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: const [
        Padding(
          padding: EdgeInsets.all(48),
          child: Column(
            children: [
              Icon(Icons.radar_rounded, size: 56, color: Colors.grey),
              SizedBox(height: 12),
              Text('ยังไม่พบสกิลที่ตรงกับเงื่อนไขนี้', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              SizedBox(height: 6),
              Text('ลองเปลี่ยนหมวดหมู่ ยกเลิกติ๊กตัวกรอง หรือล้างคำค้นหาดูนะครับ', textAlign: TextAlign.center),
            ],
          ),
        ),
      ],
    );
  }
}
