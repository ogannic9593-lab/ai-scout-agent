import 'package:shared_preferences/shared_preferences.dart';
import '../models/skill_item.dart';
import '../services/skills_service.dart';

class SkillsRepository {
  final SkillsService _service;
  static const String _bookmarksKey = 'saved_bookmarks_ids';

  SkillsRepository(this._service);

  Future<List<SkillItem>> getSkillsFeed() async {
    return await _service.fetchFeedItems();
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
