import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_settings.dart';
import '../models/feed_result.dart';
import '../services/skills_service.dart';

class SkillsRepository {
  final SkillsService _service;
  static const String _bookmarksKey = 'saved_bookmarks_ids';
  static const String _githubRepoKey = 'cfg_github_repo';
  static const String _githubTokenKey = 'cfg_github_token';
  static const String _firebaseProjectKey = 'cfg_firebase_project_id';
  static const String _customUrlKey = 'cfg_custom_feed_url';

  SkillsRepository(this._service);

  Future<AppSettings> getSettings() async {
    final prefs = await SharedPreferences.getInstance();
    return AppSettings(
      githubRepo: prefs.getString(_githubRepoKey) ?? 'ogannic9593-lab/ai-scout-agent',
      githubToken: prefs.getString(_githubTokenKey) ?? '',
      firebaseProjectId: prefs.getString(_firebaseProjectKey) ?? '',
      customFeedUrl: prefs.getString(_customUrlKey) ?? '',
    );
  }

  Future<void> saveSettings(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_githubRepoKey, settings.githubRepo.trim());
    await prefs.setString(_githubTokenKey, settings.githubToken.trim());
    await prefs.setString(_firebaseProjectKey, settings.firebaseProjectId.trim());
    await prefs.setString(_customUrlKey, settings.customFeedUrl.trim());
  }

  Future<FeedResult> getSkillsFeed(AppSettings settings) async {
    return await _service.fetchFeedItems(settings);
  }

  Future<Set<String>> getBookmarks() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_bookmarksKey) ?? [];
    return list.toSet();
  }

  Future<void> toggleBookmark(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_bookmarksKey) ?? [];
    if (list.contains(id)) {
      list.remove(id);
    } else {
      list.add(id);
    }
    await prefs.setStringList(_bookmarksKey, list);
  }
}
