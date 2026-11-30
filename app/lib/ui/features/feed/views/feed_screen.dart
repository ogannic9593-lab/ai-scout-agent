import 'package:flutter/material.dart';
import '../view_models/feed_view_model.dart';
import '../widgets/skill_card.dart';
import '../../../core/app_theme.dart';

class FeedScreen extends StatelessWidget {
  final FeedViewModel viewModel;

  const FeedScreen({super.key, required this.viewModel});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        if (viewModel.isLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        final items = viewModel.items;

        return RefreshIndicator(
          onRefresh: viewModel.loadData,
          child: Column(
            children: [
              // Search & Filter Header
              _buildFilterHeader(context),
              // Feed Content
              Expanded(
                child: items.isEmpty
                    ? _buildEmptyState()
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        itemCount: items.length,
                        itemBuilder: (context, index) {
                          final item = items[index];
                          final isBookmarked = viewModel.bookmarkedIds.contains(item.id);
                          return SkillCard(
                            item: item,
                            isBookmarked: isBookmarked,
                            onBookmarkToggle: () => viewModel.toggleBookmark(item.id),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFilterHeader(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        children: [
          // Search Input
          TextField(
            onChanged: viewModel.setSearchQuery,
            decoration: InputDecoration(
              hintText: 'ค้นหาเทคนิค, สกิล AI, Prompt...',
              hintStyle: const TextStyle(fontSize: 14, color: AppTheme.textMuted),
              prefixIcon: const Icon(Icons.search_rounded, size: 20, color: AppTheme.textMuted),
              filled: true,
              fillColor: const Color(0xFFF1F5F9),
              contentPadding: const EdgeInsets.symmetric(vertical: 0),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 10),
          // Platform Filter Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: viewModel.platforms.map((plat) {
                final isSelected = viewModel.selectedPlatform == plat;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(plat),
                    selected: isSelected,
                    onSelected: (_) => viewModel.selectPlatform(plat),
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                      color: isSelected ? Colors.white : AppTheme.textMain,
                    ),
                    backgroundColor: const Color(0xFFF8FAFC),
                    selectedColor: AppTheme.primary,
                    checkmarkColor: Colors.white,
                    side: BorderSide(
                      color: isSelected ? AppTheme.primary : const Color(0xFFE2E8F0),
                    ),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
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
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.radar_rounded, size: 56, color: Colors.grey.shade400),
            const SizedBox(height: 16),
            const Text(
              'ยังไม่พบรายการที่ตรงกับเงื่อนไข',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.textMain),
            ),
            const SizedBox(height: 6),
            const Text(
              'ระบบกำลังสอดแนมข้อมูลอัตโนมัติทุก 2 ชม. ลองรีเฟรชหรือเปลี่ยนตัวกรองดูครับ',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
