import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../data/models/app_settings.dart';
import '../../../../data/models/chat_models.dart';
import '../../../../data/models/release_info.dart';
import '../../../../data/models/skill_item.dart';
import '../../../../data/repositories/skills_repository.dart';
import '../../../../data/services/local_installer_service.dart';
import '../../../../data/services/thai_nlu_service.dart';
import '../../../../data/services/update_service.dart';

enum SortMode {
  installsDesc,
  starsDesc,
  starsAsc,
  scoreDesc,
  newest,
}

class FeedViewModel extends ChangeNotifier {
  final SkillsRepository _repository;
  final ThaiNluService _nluService;
  final LocalInstallerService _installerService;
  final UpdateService _updateService;

  List<SkillItem> _items = [];
  Set<String> _bookmarkedIds = {};
  Set<String> _installedSkills = {};
  Set<String> _notifiedIds = {};
  List<ChatSession> _chatSessions = [];
  String _activeSessionId = '';
  List<ReminderRule> _reminders = [];
  List<WatchRule> _watchRules = [];
  AppSettings _settings = const AppSettings();
  ReleaseInfo? _latestRelease;
  bool _hasShownUpdatePopup = false;

  String _searchQuery = '';
  String _selectedCategory = 'all';
  SortMode _sortMode = SortMode.installsDesc;
  bool _installableOnly = false;
  String _sourceLabel = 'Loading...';
  bool _isSampleData = false;
  bool _isLoading = false;
  bool _isChatReplying = false;
  String? _errorMessage;
  String _bundledKnowledge = '';
  String _liveChangelog = '';
  int _unseenAlerts = 0;
  Timer? _reminderTimer;

  FeedViewModel(
    this._repository, {
    ThaiNluService? nluService,
    LocalInstallerService? installerService,
    UpdateService? updateService,
  })  : _nluService = nluService ?? ThaiNluService(),
        _installerService = installerService ?? LocalInstallerService(),
        _updateService = updateService ?? UpdateService() {
    _init();
  }

  List<SkillItem> get items => _filteredAndSortedItems();
  List<SkillItem> get allItems => _items;
  List<SkillItem> get bookmarkedItems =>
      _items.where((it) => _bookmarkedIds.contains(it.id)).toList();
  Set<String> get bookmarkedIds => _bookmarkedIds;
  Set<String> get installedSkills => _installedSkills;
  List<ChatSession> get chatSessions => _chatSessions;
  String get activeSessionId => _activeSessionId;
  ChatSession get activeSession {
    if (_chatSessions.isEmpty) {
      _chatSessions.add(_newWelcomeSession());
      _activeSessionId = _chatSessions.first.id;
    }
    return _chatSessions.firstWhere(
      (s) => s.id == _activeSessionId,
      orElse: () => _chatSessions.first,
    );
  }

  List<ChatMessage> get chatMessages => activeSession.messages;
  List<ReminderRule> get reminders => _reminders;
  List<WatchRule> get watchRules => _watchRules;
  AppSettings get settings => _settings;
  ReleaseInfo? get latestRelease => _latestRelease;
  bool get hasUpdate => _latestRelease?.hasUpdate == true;
  String get appVersion => kCurrentAppVersion;
  bool get isWindowsPlatform => Platform.isWindows;
  bool get canAutoInstallOnDevice => _installerService.isSupported;
  bool get hasLiveLlm => _nluService.hasLiveLlmConfigured(_settings);
  String get activeAiEngine => _nluService.activeEngineLabel(_settings);

  bool get isLoading => _isLoading;
  bool get isChatReplying => _isChatReplying;
  bool get isSampleData => _isSampleData;
  String get sourceLabel => _sourceLabel;
  String? get errorMessage => _errorMessage;
  String get selectedCategory => _selectedCategory;
  SortMode get sortMode => _sortMode;
  bool get installableOnly => _installableOnly;
  int get unseenAlerts => _unseenAlerts;

  Map<String, int> get categoryCounts {
    final map = <String, int>{'all': _items.length};
    for (final it in _items) {
      map[it.category] = (map[it.category] ?? 0) + 1;
    }
    return map;
  }

  ChatSession _newWelcomeSession() {
    final now = DateTime.now();
    return ChatSession(
      id: now.microsecondsSinceEpoch.toString(),
      title: 'แชทใหม่',
      createdAt: now,
      updatedAt: now,
      messages: [
        ChatMessage(
          id: 'welcome',
          isUser: false,
          timestamp: now,
          text:
              'สวัสดีครับ! ผมคือ AI Scout Club Assistant (v$kCurrentAppVersion)\n'
              '💬 ถามตอบได้ทุกเรื่องเหมือน ChatGPT ทั้งเรื่องทั่วไปและการใช้งานโปรแกรม AI Scout Club (พร้อมจำประวัติแชทต่อเนื่องและอัปเดตความรู้โปรแกรมตามเวอร์ชันล่าสุดเสมอ)\n'
              '⏰ สั่งตั้งเตือนวันเวลา หรือ 🔔 เฝ้าสกิล 24 ชม. ในแชทนี้ได้เลยครับ!',
        ),
      ],
    );
  }

  bool isInstalledLocally(SkillItem item) {
    if (!_installerService.isSupported) return false;
    final titleLower = item.title.toLowerCase();
    final cmdLower = item.installCommand.toLowerCase();
    for (final name in _installedSkills) {
      if (titleLower.contains(name) || cmdLower.contains(name)) return true;
    }
    return false;
  }

  Future<void> _init() async {
    await loadData();
    await checkUpdates();
    await _ensureDesktopShortcutOnce();
    _reminderTimer = Timer.periodic(const Duration(seconds: 30), (_) => _checkDueReminders());
  }

  Future<void> _ensureDesktopShortcutOnce() async {
    if (!Platform.isWindows || Platform.environment.containsKey('FLUTTER_TEST')) return;
    try {
      final currentExe = Platform.resolvedExecutable;
      final savedExe = await _repository.getShortcutExePath();
      if (savedExe != currentExe) {
        final err = await _updateService.ensureDesktopShortcut(targetExePath: currentExe);
        if (err == null) {
          await _repository.setShortcutExePath(currentExe);
        }
      }
    } catch (_) {}
  }

  Future<String?> createDesktopShortcut() async {
    if (!Platform.isWindows) return 'รองรับเฉพาะบน Windows เท่านั้น';
    final currentExe = Platform.resolvedExecutable;
    final err = await _updateService.ensureDesktopShortcut(targetExePath: currentExe);
    if (err == null && !Platform.environment.containsKey('FLUTTER_TEST')) {
      await _repository.setShortcutExePath(currentExe);
    }
    return err;
  }

  @override
  void dispose() {
    _reminderTimer?.cancel();
    super.dispose();
  }

  Future<void> loadData() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _settings = await _repository.getSettings();
      final result = await _repository.getSkillsFeed(_settings);
      _bookmarkedIds = await _repository.getBookmarks();
      _reminders = await _repository.getReminders();
      _watchRules = await _repository.getWatchRules();
      _notifiedIds = await _repository.getNotifiedIds();
      _chatSessions = await _repository.getChatSessions();
      if (_chatSessions.isEmpty) {
        _chatSessions = [_newWelcomeSession()];
      }
      if (_activeSessionId.isEmpty || !_chatSessions.any((s) => s.id == _activeSessionId)) {
        _activeSessionId = _chatSessions.first.id;
      }
      _installedSkills = await _installerService.listInstalledSkills();
      try {
        if (_bundledKnowledge.isEmpty) {
          _bundledKnowledge = await rootBundle.loadString('assets/app_knowledge.md');
        }
      } catch (_) {}
      _items = result.items;
      _sourceLabel = result.sourceLabel;
      _isSampleData = result.isSampleData;
      _errorMessage = result.errorMessage;
      _evaluateWatchRules();
    } catch (e) {
      _errorMessage = 'โหลดข้อมูลไม่สำเร็จ: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> createNewChat() async {
    final session = _newWelcomeSession();
    _chatSessions.insert(0, session);
    _activeSessionId = session.id;
    await _repository.saveChatSessions(_chatSessions);
    notifyListeners();
  }

  void selectChat(String sessionId) {
    _activeSessionId = sessionId;
    notifyListeners();
  }

  Future<void> deleteChat(String sessionId) async {
    _chatSessions.removeWhere((s) => s.id == sessionId);
    if (_chatSessions.isEmpty) {
      _chatSessions.add(_newWelcomeSession());
    }
    if (_activeSessionId == sessionId || !_chatSessions.any((s) => s.id == _activeSessionId)) {
      _activeSessionId = _chatSessions.first.id;
    }
    await _repository.saveChatSessions(_chatSessions);
    notifyListeners();
  }

  Future<void> checkUpdates() async {
    try {
      _latestRelease = await _updateService.checkLatestRelease(_settings);
      final cl = await _updateService.fetchLatestChangelog(_settings);
      if (cl != null && cl.isNotEmpty) {
        _liveChangelog = cl;
      } else if (_latestRelease != null && _latestRelease!.notes.trim().isNotEmpty) {
        _liveChangelog = _latestRelease!.notes.trim();
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<bool> shouldAutoOpenWhatsNew() async {
    if (_hasShownUpdatePopup) return false;
    final lastSeen = await _repository.getLastSeenVersion();
    if (hasUpdate || lastSeen != kCurrentAppVersion) {
      _hasShownUpdatePopup = true;
      await _repository.setLastSeenVersion(kCurrentAppVersion);
      return true;
    }
    return false;
  }

  Future<String?> applyUpdate({UpdateProgressCallback? onProgress}) async {
    if (_latestRelease == null) return 'ยังไม่มีข้อมูลเวอร์ชันล่าสุด';
    return await _updateService.applyUpdate(_latestRelease!, onProgress: onProgress);
  }

  Future<void> saveSettings(AppSettings newSettings) async {
    await _repository.saveSettings(newSettings);
    _settings = newSettings;
    await loadData();
    await checkUpdates();
  }

  Future<void> toggleDarkMode() async {
    final updated = _settings.copyWith(isDarkMode: !_settings.isDarkMode);
    await _repository.saveSettings(updated);
    _settings = updated;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void selectCategory(String category) {
    _selectedCategory = category;
    notifyListeners();
  }

  void setSortMode(SortMode mode) {
    _sortMode = mode;
    notifyListeners();
  }

  void toggleInstallableOnly() {
    _installableOnly = !_installableOnly;
    notifyListeners();
  }

  void markAlertsRead() {
    if (_unseenAlerts != 0) {
      _unseenAlerts = 0;
      notifyListeners();
    }
  }

  Future<void> toggleBookmark(String id) async {
    await _repository.toggleBookmark(id);
    if (_bookmarkedIds.contains(id)) {
      _bookmarkedIds.remove(id);
    } else {
      _bookmarkedIds.add(id);
    }
    notifyListeners();
  }

  Future<InstallResult> installSkillLocally(SkillItem item) async {
    final res = await _installerService.installSkill(
      installCommand: item.installCommand,
      repoUrl: item.repoUrl.isNotEmpty ? item.repoUrl : item.url,
    );
    if (res.ok) {
      _installedSkills = await _installerService.listInstalledSkills();
      _appendBotMessage(
        '✅ ติดตั้งสกิล "${item.title}" ลงโฟลเดอร์ Global (${res.targetPath}) เรียบร้อยแล้ว!',
        isAlert: true,
        attachedSkills: [item],
      );
    }
    notifyListeners();
    return res;
  }

  Future<void> sendChatMessage(String text) async {
    final clean = text.trim();
    if (clean.isEmpty) return;

    final session = activeSession;
    if (session.title == 'แชทใหม่') {
      session.title = clean.length > 28 ? '${clean.substring(0, 28)}...' : clean;
    }
    session.updatedAt = DateTime.now();
    session.messages.add(ChatMessage(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      isUser: true,
      text: clean,
      timestamp: DateTime.now(),
    ));
    _isChatReplying = true;
    notifyListeners();

    try {
      final intent = _nluService.parseIntent(clean);

      if (intent.type == 'reminder' && intent.dueAt != null) {
        final rem = ReminderRule(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          message: intent.message,
          dueAt: intent.dueAt!,
        );
        _reminders.add(rem);
        await _repository.saveReminders(_reminders);

        String pushStatus = 'บันทึกการแจ้งเตือนในโปรแกรมแล้ว';
        if (_settings.ntfyTopic.trim().isNotEmpty) {
          final r = await _nluService.sendNtfyPush(
            topic: _settings.ntfyTopic,
            title: 'AI Scout Reminder',
            message: '⏰ ${rem.message}',
            atDate: rem.dueAt,
          );
          if (r == 'ok') {
            pushStatus = 'ตั้งเวลาส่งเข้ามือถือผ่าน ntfy (${_settings.ntfyTopic}) แล้ว!';
          } else if (r == 'exceeds_3_days') {
            pushStatus = 'บันทึกในโปรแกรมแล้ว (วันนัดเกิน 3 วัน: ntfy โดยตรงตั้งล่วงหน้าได้ 3 วัน หรือเชื่อมต่อ Cloudflare Worker เพิ่มเติม)';
          }
        }

        _appendBotMessage(
          '⏰ ตั้งนัดแจ้งเตือนเรียบร้อย!\n📌 เรื่อง: ${rem.message}\n🗓 เวลา: ${rem.dueAt.day}/${rem.dueAt.month}/${rem.dueAt.year} ${rem.dueAt.hour.toString().padLeft(2, '0')}:${rem.dueAt.minute.toString().padLeft(2, '0')} น.\n📡 สถานะ: $pushStatus',
        );
        return;
      }

      if (intent.type == 'watch_rule') {
        final rule = WatchRule(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          category: intent.category,
          categoryLabel: intent.categoryLabel,
          minScore: intent.minScore,
          minStars: intent.minStars,
        );
        _watchRules.add(rule);
        await _repository.saveWatchRules(_watchRules);

        final matches = _items
            .where((s) => (rule.category == 'all' || s.category == rule.category) && s.score >= rule.minScore)
            .toList()
          ..sort((a, b) => b.score.compareTo(a.score));
        final top = matches.take(2).toList();
        for (final m in top) {
          _notifiedIds.add('${rule.id}:${m.id}');
        }
        await _repository.saveNotifiedIds(_notifiedIds);

        _appendBotMessage(
          '📡 ตั้งกฎเฝ้าสกิลแล้ว! หมวด: ${rule.categoryLabel} | คะแนน ≥ ${rule.minScore}\n${top.isNotEmpty ? "พบสกิลตรงเงื่อนไขในระบบตอนนี้ ${top.length} ตัวเด่นๆ:" : "เมื่อบอท 24 ชม. เจอสกิลใหม่ที่เข้าเกณฑ์จะแจ้งเตือนทันทีครับ"}',
          attachedSkills: top,
        );
        return;
      }

      if (intent.type == 'install') {
        final q = intent.query.toLowerCase();
        final match = _items.where((s) => s.isInstallable && s.title.toLowerCase().contains(q)).toList();
        if (match.isEmpty) {
          _appendBotMessage('ไม่พบสกิลชื่อ "${intent.query}" ที่ติดตั้งได้ ลองดูชื่อจากหน้าคลังสกิลนะครับ');
          return;
        }
        final target = match.first;
        if (_installerService.isSupported) {
          final res = await installSkillLocally(target);
          if (!res.ok) {
            _appendBotMessage('⚠️ ${res.message}', attachedSkills: [target]);
          }
        } else {
          _appendBotMessage('พบสกิล "${target.title}" แล้วครับ กดคัดลอก Prompt ด้านล่างได้เลย:', attachedSkills: [target]);
        }
        return;
      }

      if (intent.type == 'search') {
        final matches = _items
            .where((s) => intent.category == 'all' || s.category == intent.category)
            .toList()
          ..sort((a, b) => b.installs.compareTo(a.installs));
        final top = matches.take(3).toList();
        _appendBotMessage(
          top.isNotEmpty
              ? '🔎 คัดสกิลยอดนิยมหมวด "${intent.categoryLabel}" มาให้ ${top.length} ตัวครับ:'
              : 'ยังไม่พบสกิลในหมวด "${intent.categoryLabel}" ลองดูหมวดอื่นในคลังสกิลนะครับ',
          attachedSkills: top,
        );
        return;
      }

      // Open-ended / ChatGPT-style conversation with full history + always-synced AI Scout Club knowledge
      final llmReply = await _nluService.askRemoteLlm(
        clean,
        session.messages,
        _settings,
        _items,
        appVersion: kCurrentAppVersion,
        bundledKnowledge: _bundledKnowledge,
        liveChangelog: _liveChangelog,
        installedSkills: _installedSkills,
        watchRules: _watchRules,
        reminders: _reminders,
        platformLabel: Platform.isWindows ? 'Windows' : 'Android',
      );
      if (llmReply != null && llmReply.trim().isNotEmpty) {
        _appendBotMessage(llmReply.trim());
        return;
      }

      _appendBotMessage(_nluService.answerBuiltInFallback(clean, _items, appVersion: kCurrentAppVersion));
    } finally {
      _isChatReplying = false;
      notifyListeners();
    }
  }

  Future<void> deleteWatchRule(String id) async {
    _watchRules.removeWhere((r) => r.id == id);
    await _repository.saveWatchRules(_watchRules);
    notifyListeners();
  }

  Future<void> deleteReminder(String id) async {
    _reminders.removeWhere((r) => r.id == id);
    await _repository.saveReminders(_reminders);
    notifyListeners();
  }

  Future<String> testGroqConnection(String rawKey) =>
      _nluService.testGroqKey(rawKey, workerUrl: _settings.workerUrl);

  Future<String> sendTestNtfy() async {
    return await _nluService.sendNtfyPush(
      topic: _settings.ntfyTopic,
      title: 'AI Scout Club Test',
      message: '🔔 ทดสอบการแจ้งเตือนจากโปรแกรม AI Scout Club สำเร็จ!',
    );
  }

  void _appendBotMessage(String text, {bool isAlert = false, List<SkillItem> attachedSkills = const []}) {
    final session = activeSession;
    session.updatedAt = DateTime.now();
    session.messages.add(ChatMessage(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      isUser: false,
      text: text,
      isAlert: isAlert,
      attachedSkills: attachedSkills,
      timestamp: DateTime.now(),
    ));
    if (isAlert) _unseenAlerts += 1;
    _repository.saveChatSessions(_chatSessions);
    notifyListeners();
  }

  void _evaluateWatchRules() {
    if (_watchRules.isEmpty || _items.isEmpty) return;
    bool changed = false;
    for (final rule in _watchRules) {
      final matches = _items.where((s) {
        if (_notifiedIds.contains('${rule.id}:${s.id}')) return false;
        final catOk = rule.category == 'all' || s.category == rule.category;
        final scoreOk = s.score >= rule.minScore;
        final starsOk = s.stars >= rule.minStars;
        return catOk && scoreOk && starsOk;
      }).take(3).toList();

      for (final m in matches) {
        _notifiedIds.add('${rule.id}:${m.id}');
        changed = true;
        _appendBotMessage(
          '🔔 พบ Skill ใหม่ตรงเงื่อนไข [${rule.categoryLabel} | คะแนน ≥ ${rule.minScore}]!\n'
          '• ใช้ทำอะไร: ${m.summary}\n'
          '• ประโยชน์: ${m.benefits}\n'
          '• วิธีใช้: ${m.howToUse}',
          isAlert: true,
          attachedSkills: [m],
        );
      }
    }
    if (changed) _repository.saveNotifiedIds(_notifiedIds);
  }

  void _checkDueReminders() {
    final now = DateTime.now();
    bool changed = false;
    for (final rem in _reminders) {
      if (!rem.fired && !rem.dueAt.isAfter(now)) {
        rem.fired = true;
        changed = true;
        _appendBotMessage('⏰ ถึงเวลานัดแจ้งเตือนแล้ว!\n📌 ${rem.message}', isAlert: true);
      }
    }
    if (changed) {
      _repository.saveReminders(_reminders);
      notifyListeners();
    }
  }

  List<SkillItem> _filteredAndSortedItems() {
    final q = _searchQuery.trim().toLowerCase();
    final list = _items.where((item) {
      if (_selectedCategory != 'all' && item.category != _selectedCategory) return false;
      if (_installableOnly && !item.isInstallable) return false;
      if (q.isNotEmpty) {
        final hay = '${item.title} ${item.summary} ${item.benefits} ${item.author} ${item.categoryLabel} ${item.tags.join(' ')} ${item.installCommand}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();

    list.sort((a, b) {
      switch (_sortMode) {
        case SortMode.installsDesc:
          final c = b.installs.compareTo(a.installs);
          return c != 0 ? c : b.stars.compareTo(a.stars);
        case SortMode.starsDesc:
          final c = b.stars.compareTo(a.stars);
          return c != 0 ? c : b.installs.compareTo(a.installs);
        case SortMode.starsAsc:
          return a.stars.compareTo(b.stars);
        case SortMode.scoreDesc:
          final c = b.score.compareTo(a.score);
          return c != 0 ? c : b.installs.compareTo(a.installs);
        case SortMode.newest:
          return b.createdAt.compareTo(a.createdAt);
      }
    });
    return list;
  }
}
