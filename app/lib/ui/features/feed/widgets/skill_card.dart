import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../data/models/skill_item.dart';
import '../../../core/app_theme.dart';

class SkillCard extends StatelessWidget {
  final SkillItem item;
  final bool isBookmarked;
  final VoidCallback onBookmarkToggle;

  const SkillCard({
    super.key,
    required this.item,
    required this.isBookmarked,
    required this.onBookmarkToggle,
  });

  Future<void> _launchUrl(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Header: Platform Badge + Score + Bookmark Button
            Row(
              children: [
                _buildPlatformBadge(item.platform),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.amber.shade200),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.star_rounded, size: 16, color: Colors.amber),
                      const SizedBox(width: 4),
                      Text(
                        item.score.toStringAsFixed(1),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.amber.shade900,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: Icon(
                    isBookmarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                    color: isBookmarked ? AppTheme.accent : AppTheme.textMuted,
                  ),
                  onPressed: onBookmarkToggle,
                  tooltip: isBookmarked ? 'Remove bookmark' : 'Save bookmark',
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Title
            Text(
              item.title,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppTheme.textMain,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 8),
            // AI Summary
            Text(
              item.summary,
              style: const TextStyle(
                fontSize: 14,
                color: AppTheme.textMuted,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 12),
            // Tags
            if (item.tags.isNotEmpty)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: item.tags.map((tag) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '#$tag',
                    style: const TextStyle(fontSize: 11, color: Color(0xFF475569), fontWeight: FontWeight.w500),
                  ),
                )).toList(),
              ),
            const SizedBox(height: 16),
            // Bottom Action: Author & Open Link Button
            Row(
              children: [
                Icon(Icons.person_outline_rounded, size: 15, color: Colors.grey.shade600),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    item.author,
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _launchUrl(item.url),
                  icon: const Icon(Icons.open_in_new_rounded, size: 16),
                  label: const Text('เปิดดูต้นทาง'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.accent,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlatformBadge(String platform) {
    Color bg = const Color(0xFFEEF2FF);
    Color text = const Color(0xFF4F46E5);
    IconData icon = Icons.public_rounded;

    if (platform.toLowerCase().contains('github')) {
      bg = const Color(0xFFF3F4F6);
      text = const Color(0xFF1F2937);
      icon = Icons.code_rounded;
    } else if (platform.toLowerCase().contains('reddit')) {
      bg = const Color(0xFFFFEDD5);
      text = const Color(0xFFC2410C);
      icon = Icons.forum_rounded;
    } else if (platform.toLowerCase().contains('facebook')) {
      bg = const Color(0xFFDBEAFE);
      text = const Color(0xFF1D4ED8);
      icon = Icons.facebook_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: text),
          const SizedBox(width: 4),
          Text(platform, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: text)),
        ],
      ),
    );
  }
}
