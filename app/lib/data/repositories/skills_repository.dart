import 'dart:convert';
import 'dart:math';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_settings.dart';
import '../models/chat_models.dart';
import '../models/feed_result.dart';
import '../models/scout_status.dart';
import '../models/skill_item.dart';
import '../services/skills_service.dart';

class SkillsRepository {
  final SkillsService _service;
  static const String _bookmarksKey = 'saved_bookmarks_ids';
  static const String _bookmarkedRemoteKey = 'saved_bookmarked_remote_items';
  static const String _githubRepoKey = 'cfg_github_repo';
  static const String _githubTokenKey = 'cfg_github_token';
  static const String _firebaseProjectKey = 'cfg_firebase_project_id';
  static const String _customUrlKey = 'cfg_custom_feed_url';
  static const String _ntfyKey = 'cfg_ntfy_topic';
  static const String _workerKey = 'cfg_worker_url';
  static const String _groqKey = 'cfg_groq_key';
  static const String _darkModeKey = 'cfg_dark_mode';
  static const String _desktopNotifyKey = 'cfg_desktop_notify';

  static const String _remindersKey = 'v2_reminders';
  static const String _watchRulesKey = 'v2_watch_rules';
  static const String _chatKey = 'v2_chat_history';
  static const String _chatSessionsKey = 'v2_chat_sessions';
  static const String _notifiedKey = 'v2_notified_ids';
  static const String _lastSeenVerKey = 'v2_last_seen_version';
  static const String _lastSeenScoutRunKey = 'v2_last_seen_scout_run';
  static const String _shortcutExeKey = 'v2_shortcut_exe_path';
  static const String _onboardingSeenKey = 'v2_seen_onboarding';

  SkillsRepository(this._service);

  Future<AppSettings> getSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final savedWorker = prefs.getString(_workerKey);
    var ntfyTopic = prefs.getString(_ntfyKey)?.trim() ?? '';
    if (ntfyTopic.isEmpty || ntfyTopic == 'aiscout-club-general') {
      ntfyTopic = generateRandomNtfyTopic();
      await prefs.setString(_ntfyKey, ntfyTopic);
    }
    return AppSettings(
      githubRepo: prefs.getString(_githubRepoKey) ?? 'ogannic9593-lab/ai-scout-agent',
      githubToken: prefs.getString(_githubTokenKey) ?? '',
      firebaseProjectId: prefs.getString(_firebaseProjectKey) ?? '',
      customFeedUrl: prefs.getString(_customUrlKey) ?? '',
      ntfyTopic: ntfyTopic,
      workerUrl: (savedWorker == null || savedWorker.trim().isEmpty) ? kDefaultWorkerUrl : savedWorker.trim(),
      groqApiKey: prefs.getString(_groqKey) ?? '',
      isDarkMode: prefs.getBool(_darkModeKey) ?? false,
      desktopNotificationsEnabled: prefs.getBool(_desktopNotifyKey) ?? true,
    );
  }

  static String generateRandomNtfyTopic() {
    const chars = 'abcdefghjkmnpqrstuvwxyz23456789';
    final rand = Random();
    final code = List.generate(7, (_) => chars[rand.nextInt(chars.length)]).join();
    return 'aiscout-$code';
  }

  Future<void> saveSettings(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    final worker = settings.workerUrl.trim();
    final ntfy = settings.ntfyTopic.trim();
    await prefs.setString(_githubRepoKey, settings.githubRepo.trim());
    await prefs.setString(_githubTokenKey, settings.githubToken.trim());
    await prefs.setString(_firebaseProjectKey, settings.firebaseProjectId.trim());
    await prefs.setString(_customUrlKey, settings.customFeedUrl.trim());
    await prefs.setString(_ntfyKey, ntfy.isEmpty ? generateRandomNtfyTopic() : ntfy);
    await prefs.setString(_workerKey, worker.isEmpty ? kDefaultWorkerUrl : worker);
    await prefs.setString(_groqKey, settings.groqApiKey.trim());
    await prefs.setBool(_darkModeKey, settings.isDarkMode);
    await prefs.setBool(_desktopNotifyKey, settings.desktopNotificationsEnabled);
  }

  Future<FeedResult> getSkillsFeed(AppSettings settings) => _service.fetchFeedItems(settings);

  Future<ScoutStatus> getScoutStatus(AppSettings settings) => _service.fetchScoutStatus(settings);

  Future<List<SkillItem>> searchRemoteSkillsSh(String query) =>
      _service.searchRemoteSkillsSh(query);

  Future<Set<String>> getBookmarks() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_bookmarksKey) ?? []).toSet();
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

  Future<Map<String, SkillItem>> getBookmarkedRemoteItems() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_bookmarkedRemoteKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final list = json.decode(raw) as List<dynamic>;
      final map = <String, SkillItem>{};
      for (final e in list) {
        if (e is Map<String, dynamic>) {
          final item = SkillItem.fromJson(e);
          if (item.id.isNotEmpty) map[item.id] = item;
        }
      }
      return map;
    } catch (_) {
      return {};
    }
  }

  Future<void> saveBookmarkedRemoteItems(Map<String, SkillItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    final list = items.values.map((e) => e.toJson()).toList();
    await prefs.setString(_bookmarkedRemoteKey, json.encode(list));
  }

  Future<List<ReminderRule>> getReminders() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_remindersKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = json.decode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(ReminderRule.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveReminders(List<ReminderRule> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_remindersKey, json.encode(items.map((e) => e.toJson()).toList()));
  }

  Future<List<WatchRule>> getWatchRules() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_watchRulesKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = json.decode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(WatchRule.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveWatchRules(List<WatchRule> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_watchRulesKey, json.encode(items.map((e) => e.toJson()).toList()));
  }

  Future<List<ChatSession>> getChatSessions() async {
    final prefs = await SharedPreferences.getInstance();
    final rawSessions = prefs.getString(_chatSessionsKey);
    if (rawSessions != null && rawSessions.isNotEmpty) {
      try {
        final list = json.decode(rawSessions) as List<dynamic>;
        return list
            .whereType<Map<String, dynamic>>()
            .map(ChatSession.fromJson)
            .toList();
      } catch (_) {}
    }

    // Migrate legacy v2_chat_history if present
    final rawLegacy = prefs.getString(_chatKey);
    if (rawLegacy != null && rawLegacy.isNotEmpty) {
      try {
        final list = json.decode(rawLegacy) as List<dynamic>;
        final msgs = list
            .whereType<Map<String, dynamic>>()
            .map(ChatMessage.fromJson)
            .toList();
        if (msgs.isNotEmpty) {
          final now = DateTime.now();
          return [
            ChatSession(
              id: 'legacy-1',
              title: 'แชทก่อนหน้า',
              createdAt: msgs.first.timestamp,
              updatedAt: now,
              messages: msgs,
            ),
          ];
        }
      } catch (_) {}
    }
    return [];
  }

  Future<void> saveChatSessions(List<ChatSession> sessions) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = sessions.take(30).map((s) {
      final msgs = s.messages.length > 60 ? s.messages.sublist(s.messages.length - 60) : s.messages;
      return ChatSession(
        id: s.id,
        title: s.title,
        createdAt: s.createdAt,
        updatedAt: s.updatedAt,
        messages: msgs,
      );
    }).toList();
    await prefs.setString(_chatSessionsKey, json.encode(trimmed.map((e) => e.toJson()).toList()));
  }

  Future<Set<String>> getNotifiedIds() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_notifiedKey) ?? []).toSet();
  }

  Future<void> saveNotifiedIds(Set<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_notifiedKey, ids.toList());
  }

  Future<String?> getLastSeenVersion() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_lastSeenVerKey);
  }

  Future<void> setLastSeenVersion(String version) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastSeenVerKey, version);
  }

  Future<String?> getShortcutExePath() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_shortcutExeKey);
  }

  Future<void> setShortcutExePath(String path) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_shortcutExeKey, path);
  }

  Future<String?> getLastSeenScoutRun() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_lastSeenScoutRunKey);
  }

  Future<void> setLastSeenScoutRun(String runAtIso) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastSeenScoutRunKey, runAtIso);
  }

  Future<bool> getOnboardingSeen() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_onboardingSeenKey) ?? false;
  }

  Future<void> setOnboardingSeen(bool seen) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_onboardingSeenKey, seen);
  }

  /// Clears personal user state on shared club machines and rotates private ntfy topic.
  Future<AppSettings> resetPersonalData() async {
    final prefs = await SharedPreferences.getInstance();
    for (final k in [
      _bookmarksKey,
      _bookmarkedRemoteKey,
      _remindersKey,
      _watchRulesKey,
      _chatKey,
      _chatSessionsKey,
      _notifiedKey,
      _groqKey,
      _ntfyKey,
      _githubTokenKey,
    ]) {
      await prefs.remove(k);
    }
    return await getSettings();
  }
}
