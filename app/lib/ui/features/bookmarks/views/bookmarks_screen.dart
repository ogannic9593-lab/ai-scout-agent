import 'package:flutter/material.dart';
import '../../../../data/models/skill_item.dart';
import '../../feed/view_models/feed_view_model.dart';
import '../../feed/widgets/skill_card.dart';

class BookmarksScreen extends StatelessWidget {
  final FeedViewModel viewModel;
  final void Function(SkillItem item)? onOpenSkillDetail;

  const BookmarksScreen({
    super.key,
    required this.viewModel,
    this.onOpenSkillDetail,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final bookmarked = viewModel.bookmarkedItems;

        if (bookmarked.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.bookmark_outline_rounded, size: 56, color: Colors.grey),
                  SizedBox(height: 16),
                  Text('ยังไม่มีรายการที่บันทึกไว้', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  SizedBox(height: 6),
                  Text(
                    'กดที่ไอคอน Bookmark บนการ์ดใดๆ เพื่อเก็บไว้อ่านหรือติดตั้งภายหลังได้เลย',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: Colors.grey),
                  ),
                ],
              ),
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          itemCount: bookmarked.length,
          itemBuilder: (context, index) {
            final item = bookmarked[index];
            return SkillCard(
              item: item,
              isBookmarked: true,
              isInstalled: viewModel.isInstalledLocally(item),
              canDirectInstall: viewModel.canAutoInstallOnDevice,
              onBookmarkToggle: () => viewModel.toggleBookmark(item.id),
              onOpenDetail: onOpenSkillDetail != null ? () => onOpenSkillDetail!(item) : null,
              onDirectInstall: () async {
                final res = await viewModel.installSkillLocally(item);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res.message)));
                }
              },
              onUninstall: () async {
                final res = await viewModel.uninstallLocalSkill(item.skillSlug);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res.message)));
                }
              },
            );
          },
        );
      },
    );
  }
}
