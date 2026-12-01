import 'skill_item.dart';

class FeedResult {
  final List<SkillItem> items;
  final String sourceLabel;
  final bool isSampleData;
  final String? errorMessage;

  const FeedResult({
    required this.items,
    required this.sourceLabel,
    required this.isSampleData,
    this.errorMessage,
  });
}
