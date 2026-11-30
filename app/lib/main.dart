import 'package:flutter/material.dart';
import 'data/services/skills_service.dart';
import 'data/repositories/skills_repository.dart';
import 'ui/core/app_theme.dart';
import 'ui/features/feed/view_models/feed_view_model.dart';
import 'ui/features/home/views/home_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize service & repository
  // You can set firestoreProjectId when connected, or rawFallbackUrl to read from GitHub repo directly
  final service = SkillsService();
  final repository = SkillsRepository(service);
  final viewModel = FeedViewModel(repository);

  runApp(AIScoutApp(viewModel: viewModel));
}

class AIScoutApp extends StatelessWidget {
  final FeedViewModel viewModel;

  const AIScoutApp({super.key, required this.viewModel});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AI Scout Agent',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: HomeShell(viewModel: viewModel),
    );
  }
}
