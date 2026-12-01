import 'package:flutter/material.dart';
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

        return Column(
          children: [
            _buildFilterHeader(context),
            if (viewModel.isSampleData || viewModel.errorMessage != null)
              _buildStatusBanner(context),
            Expanded(
              child: RefreshIndicator(
                onRefresh: viewModel.loadData,
                child: items.isEmpty
                    ? _buildEmptyState()
                    : ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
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
            ),
          ],
        );
      },
    );
  }

  Widget _buildStatusBanner(BuildContext context) {
    final msg = viewModel.errorMessage ??
        'กำลังแสดงข้อมูลตัวอย่าง — ตั้งค่าเชื่อมต่อ GitHub/Firebase เพื่อดูข้อมูลจริง';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: const Color(0xFFFEF3C7),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded, size: 18, color: Color(0xFF92400E)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              msg,
              style: const TextStyle(fontSize: 12, color: Color(0xFF92400E)),
            ),
          ),
          if (onOpenSettings != null)
            TextButton(
              onPressed: onOpenSettings,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('ตั้งค่า', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            ),
        ],
      ),
    );
  }

  Widget _buildFilterHeader(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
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
              ),
              const SizedBox(width: 8),
              Chip(
                label: Text(
                  viewModel.isSampleData ? 'Preview' : 'Live',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: viewModel.isSampleData ? Colors.orange.shade900 : Colors.green.shade900,
                  ),
                ),
                backgroundColor: viewModel.isSampleData ? Colors.orange.shade50 : Colors.green.shade50,
                side: BorderSide.none,
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 10),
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
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Padding(
          padding: const EdgeInsets.all(48),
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
      ],
    );
  }
}
