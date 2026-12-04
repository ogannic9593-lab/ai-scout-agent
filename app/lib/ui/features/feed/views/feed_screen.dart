import 'package:flutter/material.dart';
import '../../../../data/models/skill_item.dart';
import '../../../../data/services/thai_nlu_service.dart';
import '../../../core/app_theme.dart';
import '../view_models/feed_view_model.dart';
import '../widgets/skill_card.dart';
import '../widgets/skill_security_dialog.dart';

class FeedScreen extends StatefulWidget {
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

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  late final TextEditingController _searchCtrl;

  @override
  void initState() {
    super.initState();
    _searchCtrl = TextEditingController(text: widget.viewModel.searchQuery);
    widget.viewModel.addListener(_syncSearchController);
  }

  @override
  void didUpdateWidget(covariant FeedScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewModel != widget.viewModel) {
      oldWidget.viewModel.removeListener(_syncSearchController);
      widget.viewModel.addListener(_syncSearchController);
      _syncSearchController();
    }
  }

  void _syncSearchController() {
    if (!mounted) return;
    final vmQ = widget.viewModel.searchQuery;
    if (_searchCtrl.text != vmQ) {
      _searchCtrl.value = TextEditingValue(
        text: vmQ,
        selection: TextSelection.collapsed(offset: vmQ.length),
      );
    }
  }

  @override
  void dispose() {
    widget.viewModel.removeListener(_syncSearchController);
    _searchCtrl.dispose();
    super.dispose();
  }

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

  Widget _buildSkillTile(BuildContext context, SkillItem item) {
    final vm = widget.viewModel;
    return SkillCard(
      item: item,
      isBookmarked: vm.bookmarkedIds.contains(item.id),
      isInstalled: vm.isInstalledLocally(item),
      canDirectInstall: vm.canAutoInstallOnDevice,
      onBookmarkToggle: () => vm.toggleBookmark(item.id),
      onOpenDetail: widget.onOpenSkillDetail != null ? () => widget.onOpenSkillDetail!(item) : null,
      onDirectInstall: () => installSkillWithSecurityGate(context, vm, item),
      onUninstall: () async {
        final res = await vm.uninstallSkillForItem(item);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(res.message)),
          );
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    return ListenableBuilder(
      listenable: vm,
      builder: (context, _) {
        if (vm.isLoading && vm.allItems.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }

        final items = vm.items;
        final remoteItems = vm.remoteSearchResults;
        final counts = vm.categoryCounts;
        final hasRemoteSection = vm.searchQuery.trim().length >= 2 &&
            (vm.isSearchingRemote || remoteItems.isNotEmpty || vm.remoteSearchError != null);

        return Column(
          children: [
            _buildScoutCountdownStrip(context),
            _buildFilterHeader(context, counts),
            if (vm.showOnboardingBanner && vm.searchQuery.trim().isEmpty)
              _buildOnboardingBanner(context),
            if (vm.isSampleData || vm.errorMessage != null)
              _buildStatusBanner(context),
            Expanded(
              child: RefreshIndicator(
                onRefresh: vm.loadData,
                child: (items.isEmpty && !hasRemoteSection)
                    ? _buildEmptyState(context)
                    : ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                        itemCount: items.length + (hasRemoteSection ? 1 + remoteItems.length : 0),
                        itemBuilder: (context, index) {
                          if (index < items.length) {
                            return _buildSkillTile(context, items[index]);
                          }
                          if (index == items.length) {
                            return _buildRemoteSearchBanner(context);
                          }
                          final rItem = remoteItems[index - items.length - 1];
                          return _buildSkillTile(context, rItem);
                        },
                      ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildOnboardingBanner(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF14213D) : const Color(0xFFEFF6FF),
        border: Border(
          bottom: BorderSide(color: cs.primary.withOpacity(0.18)),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(Icons.rocket_launch_rounded, size: 18, color: cs.primary),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'เริ่มใช้ใน 3 ขั้น: 1) เลือกสกิลหรือพิมพ์ค้นหา  2) กด "ติดตั้งลง Global" (มี Security สแกนให้ก่อนลง • ไม่ต้องมี Node.js ก็ลงได้!)  3) คุยถามวิธีใช้ใน Chat AI ได้ทันที',
              style: TextStyle(fontSize: 12.2, fontWeight: FontWeight.w600, height: 1.35),
            ),
          ),
          IconButton(
            tooltip: 'ซ่อนคำแนะนำนี้',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close_rounded, size: 17),
            onPressed: widget.viewModel.dismissOnboarding,
          ),
        ],
      ),
    );
  }

  Widget _buildRemoteSearchBanner(BuildContext context) {
    final vm = widget.viewModel;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final err = vm.remoteSearchError;
    final isErr = !vm.isSearchingRemote && err != null;
    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isErr
            ? (isDark ? const Color(0xFF3A1D1D) : const Color(0xFFFEF2F2))
            : (isDark ? const Color(0xFF132238) : const Color(0xFFE0F2FE)),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isErr ? Colors.redAccent.withOpacity(0.45) : cs.primary.withOpacity(0.25),
        ),
      ),
      child: Row(
        children: [
          if (vm.isSearchingRemote)
            const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
          else
            Icon(
              isErr ? Icons.cloud_off_rounded : Icons.public_rounded,
              size: 18,
              color: isErr ? Colors.redAccent : cs.primary,
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              vm.isSearchingRemote
                  ? 'กำลังค้นหาเพิ่มเติมจากคลังออนไลน์ skills.sh...'
                  : (isErr
                      ? err
                      : 'พบเพิ่มเติมจากคลังออนไลน์ skills.sh (${vm.remoteSearchResults.length} รายการ) — ติดตั้งฟรีได้ทันที'),
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScoutCountdownStrip(BuildContext context) {
    final vm = widget.viewModel;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final border = isDark ? Colors.white.withOpacity(0.08) : Colors.black.withOpacity(0.07);
    final latestCycle = vm.scoutCycles.isNotEmpty ? vm.scoutCycles.first : null;
    final unseen = vm.unseenScoutCycles;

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
                        'ค้นหารอบถัดไป ${vm.formattedCountdown}',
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
                    color: vm.isSampleData
                        ? const Color(0xFFFEF3C7)
                        : AppTheme.liveGreen.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    vm.isSampleData ? 'Preview' : 'Live ${vm.allItems.length} สกิล',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: vm.isSampleData
                          ? const Color(0xFF92400E)
                          : (isDark ? const Color(0xFF6EE7B7) : const Color(0xFF0A6C38)),
                    ),
                  ),
                ),
                if (widget.onOpenScoutLog != null)
                  Badge(
                    isLabelVisible: unseen > 0,
                    label: Text('$unseen'),
                    child: OutlinedButton.icon(
                      onPressed: widget.onOpenScoutLog,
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
    final vm = widget.viewModel;
    final msg = vm.errorMessage ??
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
            if (widget.onOpenSettings != null)
              TextButton(
                onPressed: widget.onOpenSettings,
                child: const Text('ตั้งค่า', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterHeader(BuildContext context, Map<String, int> counts) {
    final vm = widget.viewModel;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final headerBg = isDark ? const Color(0xFF171E30) : Colors.white;
    final inputBg = isDark ? const Color(0xFF0F1422) : const Color(0xFFF1F5F9);
    final border = isDark ? Colors.white.withOpacity(0.08) : Colors.black.withOpacity(0.08);

    Widget sortPill(SortMode mode, String label, IconData icon) {
      final selected = vm.sortMode == mode;
      return ChoiceChip(
        showCheckmark: true,
        avatar: selected ? null : Icon(icon, size: 16, color: cs.onSurface.withOpacity(0.7)),
        label: Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
        selected: selected,
        onSelected: (_) => vm.setSortMode(mode),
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
                  constraints: const BoxConstraints(minWidth: 240, maxWidth: 360),
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (val) {
                      vm.setSearchQuery(val);
                      setState(() {});
                    },
                    onSubmitted: (_) => vm.searchOnlineSkillsSh(),
                    decoration: InputDecoration(
                      hintText: 'ค้นหาสกิล (เช่น UI/UX Promax), วิธีใช้, คำสั่ง...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      suffixIcon: _searchCtrl.text.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18),
                              tooltip: 'ล้างคำค้นหา',
                              onPressed: () {
                                _searchCtrl.clear();
                                vm.setSearchQuery('');
                                setState(() {});
                              },
                            ),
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
                if (vm.searchQuery.trim().length >= 2)
                  ActionChip(
                    avatar: vm.isSearchingRemote
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                        : Icon(Icons.public_rounded, size: 16, color: cs.primary),
                    label: const Text('ค้นหาใน skills.sh ออนไลน์', style: TextStyle(fontSize: 12)),
                    onPressed: vm.isSearchingRemote ? null : () => vm.searchOnlineSkillsSh(),
                  ),
                FilterChip(
                  showCheckmark: true,
                  avatar: vm.installableOnly
                      ? null
                      : Icon(Icons.bolt_rounded, size: 16, color: cs.primary),
                  label: const Text('เฉพาะที่ติดตั้งได้', style: TextStyle(fontSize: 12.5)),
                  selected: vm.installableOnly,
                  onSelected: (_) => vm.toggleInstallableOnly(),
                ),
                FilterChip(
                  showCheckmark: true,
                  avatar: vm.starterPackOnly
                      ? null
                      : const Icon(Icons.auto_awesome_rounded, size: 16, color: Color(0xFFF59E0B)),
                  label: Text(
                    'Starter Pack ชมรมฯ (${vm.starterPackItems.length})',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                  selected: vm.starterPackOnly,
                  onSelected: (_) => vm.toggleStarterPackOnly(),
                ),
                if (vm.canAutoInstallOnDevice)
                  FilterChip(
                    showCheckmark: true,
                    avatar: vm.installedOnly
                        ? null
                        : const Icon(Icons.folder_special_rounded, size: 16, color: AppTheme.liveGreen),
                    label: Text(
                      'ในเครื่องฉัน (${vm.installedEntries.length})',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                    selected: vm.installedOnly,
                    onSelected: (_) => vm.toggleInstalledOnly(),
                  ),
              ],
            ),
            const SizedBox(height: 10),

            // Tickable Sort Filter Chips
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
                  final selected = vm.selectedCategory == cat.id;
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
                      onSelected: (_) => vm.selectCategory(cat.id),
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

  Widget _buildEmptyState(BuildContext context) {
    final vm = widget.viewModel;
    final hasQuery = vm.searchQuery.trim().length >= 2;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Padding(
          padding: const EdgeInsets.all(48),
          child: Column(
            children: [
              const Icon(Icons.radar_rounded, size: 56, color: Colors.grey),
              const SizedBox(height: 12),
              const Text('ยังไม่พบสกิลในคลังหลักที่ตรงกับเงื่อนไขนี้', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              const Text('ลองเปลี่ยนหมวดหมู่ ยกเลิกติ๊กตัวกรอง หรือกดค้นหาออนไลน์จาก skills.sh ด้านล่าง', textAlign: TextAlign.center),
              if (hasQuery) ...[
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: vm.isSearchingRemote ? null : () => vm.searchOnlineSkillsSh(),
                  icon: const Icon(Icons.public_rounded, size: 18),
                  label: Text('ค้นหา "${vm.searchQuery.trim()}" จากคลัง skills.sh ออนไลน์'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
