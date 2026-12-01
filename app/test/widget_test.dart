import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ai_scout_agent/data/models/app_settings.dart';
import 'package:ai_scout_agent/data/models/feed_result.dart';
import 'package:ai_scout_agent/data/models/skill_item.dart';
import 'package:ai_scout_agent/data/repositories/skills_repository.dart';
import 'package:ai_scout_agent/data/services/skills_service.dart';
import 'package:ai_scout_agent/main.dart';
import 'package:ai_scout_agent/ui/features/feed/view_models/feed_view_model.dart';

class _FakeSkillsService extends SkillsService {
  @override
  Future<FeedResult> fetchFeedItems(AppSettings settings) async {
    return FeedResult(
      items: [
        SkillItem(
          id: 'test-1',
          title: 'Sample AI Skill',
          platform: 'GitHub',
          author: 'tester',
          url: 'https://github.com',
          score: 9.0,
          summary: 'Test summary',
          tags: ['AI'],
          createdAt: DateTime(2026, 1, 1),
        ),
      ],
      sourceLabel: 'Test',
      isSampleData: false,
    );
  }
}

void main() {
  testWidgets('AIScoutApp renders feed item', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final repository = SkillsRepository(_FakeSkillsService());
    final viewModel = FeedViewModel(repository);

    await tester.pumpWidget(AIScoutApp(viewModel: viewModel));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.text('Sample AI Skill'), findsOneWidget);
  });
}
