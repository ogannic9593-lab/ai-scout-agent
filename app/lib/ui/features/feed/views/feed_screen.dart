import 'package:flutter/material.dart';
import '../../../../data/services/thai_nlu_service.dart';
import '../view_models/feed_view_model.dart';
import '../widgets/skill_card.dart';
import '../../../core/app_theme.dart';

class FeedScreen extends StatelessWidget {
  final FeedViewModel viewModel;
  final VoidCallback? onOpenSettings;

  const FeedScreen({
    super.key,
    required this.viewModel,
    this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        if (viewModel.isLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        final items = viewModel.items;
        final counts = viewModel.categoryCounts;

        return Column(
          children: [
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
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        itemCount: items.length,
                        itemBuilder: (context, index) {
                          final item = items[index];
                          return SkillCard(
                            item: item,
                            isBookmarked: viewModel.bookmarkedIds.contains(item.id),
                            isInstalled: viewModel.isInstalledLocally(item),
                            canDirectInstall: viewModel.canAutoInstallOnDevice,
                            onBookmarkToggle: () => viewModel.toggleBookmark(item.id),
                            onDirectInstall: () async {
                              final res = await viewModel.installSkillLocally(item);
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

  Widget _buildStatusBanner(BuildContext context) {
    final msg = viewModel.errorMessage ??
        'กำลังแสดงข้อมูลตัวอย่าง — เปิด Repo เป็น Public เพื่อรับฟีดจริง 24 ชม.';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: const Color(0xFFFEF3C7),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded, size: 18, color: Color(0xFF92400E)),
          const SizedBox(width: 8),
          Expanded(child: Text(msg, style: const TextStyle(fontSize: 12, color: Color(0xFF92400E)))),
          if (onOpenSettings != null)
            TextButton(onPressed: onOpenSettings, child: const Text('ตั้งค่า', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
        ],
      ),
    );
  }

  Widget _buildFilterHeader(BuildContext context, Map<String, int> counts) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final headerBg = isDark ? AppTheme.darkCard : Colors.white;
    final inputBg = isDark ? const Color(0xFF111317) : const Color(0xFFF4F4F0);

    return Container(
      color: headerBg,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Search + Sort + Live badge
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 280,
                child: TextField(
                  onChanged: viewModel.setSearchQuery,
                  decoration: InputDecoration(
                    hintText: 'ค้นหาชื่อสกิล, วิธีใช้, คำสั่ง...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    filled: true,
                    fillColor: inputBg,
                    contentPadding: const EdgeInsets.symmetric(vertical: 0),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              DropdownButton<SortMode>(
                value: viewModel.sortMode,
                underline: const SizedBox(),
                borderRadius: BorderRadius.circular(10),
                onChanged: (val) {
                  if (val != null) viewModel.setSortMode(val);
                },
                items: const [
                  DropdownMenuItem(value: SortMode.installsDesc, child: Text('👥 ติดตั้งเยอะสุด → น้อยสุด', style: TextStyle(fontSize: 13))),
                  DropdownMenuItem(value: SortMode.starsDesc, child: Text('⭐ ดาวเยอะสุด → น้อยสุด', style: TextStyle(fontSize: 13))),
                  DropdownMenuItem(value: SortMode.starsAsc, child: Text('⭐ ดาวน้อยสุด → มากสุด', style: TextStyle(fontSize: 13))),
                  DropdownMenuItem(value: SortMode.scoreDesc, child: Text('🎯 คะแนนแนะนำสูงสุด', style: TextStyle(fontSize: 13))),
                  DropdownMenuItem(value: SortMode.newest, child: Text('🕒 มาใหม่ล่าสุด', style: TextStyle(fontSize: 13))),
                ],
              ),
              FilterChip(
                label: const Text('⚡ เฉพาะที่ติดตั้งได้', style: TextStyle(fontSize: 12)),
                selected: viewModel.installableOnly,
                onSelected: (_) => viewModel.toggleInstallableOnly(),
              ),
              Chip(
                label: Text(
                  viewModel.isSampleData ? 'Preview' : 'Live (${viewModel.allItems.length})',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: viewModel.isSampleData ? Colors.orange.shade900 : AppTheme.liveGreen,
                  ),
                ),
                backgroundColor: viewModel.isSampleData ? Colors.orange.shade50 : const Color(0xFFE6F4ED),
                side: BorderSide.none,
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 10),
          // 7 Categories Rail (+ All)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: kAppCategories.map((cat) {
                final selected = viewModel.selectedCategory == cat.id;
                final c = counts[cat.id] ?? 0;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text('${cat.icon} ${cat.label} ($c)', style: const TextStyle(fontSize: 12.5)),
                    selected: selected,
                    onSelected: (_) => viewModel.selectCategory(cat.id),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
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
              Text('ลองเปลี่ยนหมวดหมู่ หรือล้างคำค้นหาดูนะครับ', textAlign: TextAlign.center),
            ],
          ),
        ),
      ],
    );
  }
}
