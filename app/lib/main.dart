import 'package:flutter/material.dart';
import 'data/repositories/skills_repository.dart';
import 'data/services/skills_service.dart';
import 'ui/core/app_theme.dart';
import 'ui/features/feed/view_models/feed_view_model.dart';
import 'ui/features/home/views/home_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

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
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        return MaterialApp(
          title: 'AI Scout Club',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: viewModel.settings.isDarkMode ? ThemeMode.dark : ThemeMode.light,
          home: HomeShell(viewModel: viewModel),
        );
      },
    );
  }
}
