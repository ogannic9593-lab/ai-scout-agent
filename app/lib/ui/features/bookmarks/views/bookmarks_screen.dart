import 'package:flutter/material.dart';
import '../../feed/view_models/feed_view_model.dart';
import '../../feed/widgets/skill_card.dart';
import '../../../core/app_theme.dart';

class BookmarksScreen extends StatelessWidget {
  final FeedViewModel viewModel;

  const BookmarksScreen({super.key, required this.viewModel});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final bookmarked = viewModel.bookmarkedItems;

        if (bookmarked.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.bookmark_outline_rounded, size: 56, color: Colors.grey.shade400),
                  const SizedBox(height: 16),
                  const Text(
                    'ยังไม่มีรายการที่บันทึกไว้',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.textMain),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'กดที่ไอคอน Bookmark บนการ์ดใดๆ เพื่อเก็บไว้อ่านหรือทดลองใช้งานภายหลังได้เลย',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
                  ),
                ],
              ),
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: bookmarked.length,
          itemBuilder: (context, index) {
            final item = bookmarked[index];
            return SkillCard(
              item: item,
              isBookmarked: true,
              onBookmarkToggle: () => viewModel.toggleBookmark(item.id),
            );
          },
        );
      },
    );
  }
}
