import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../data/models/app_settings.dart';
import '../../../../data/models/chat_models.dart';
import '../../../../data/models/release_info.dart';
import '../../../../data/models/scout_status.dart';
import '../../../../data/models/skill_item.dart';
import '../../../../data/repositories/skills_repository.dart';
import '../../../../data/services/desktop_notify_service.dart';
import '../../../../data/services/local_installer_service.dart';
import '../../../../data/services/skill_security_service.dart';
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
  final SkillSecurityService _securityService;
  final UpdateService _updateService;
  final DesktopNotifyService _desktopNotifyService;

  List<SkillItem> _items = [];
  Set<String> _bookmarkedIds = {};
  Map<String, SkillItem> _bookmarkedRemoteItems = {};
  Set<String> _installedSkills = {};
  List<InstalledSkillEntry> _installedEntries = [];
  Map<String, SecurityReport> _installedSecurityReports = {};
  bool _isScanningInstalledSecurity = false;
  Set<String> _notifiedIds = {};
  List<ChatSession> _chatSessions = [];
  String _activeSessionId = '';
  List<ReminderRule> _reminders = [];
  List<WatchRule> _watchRules = [];
  AppSettings _settings = const AppSettings();
  ReleaseInfo? _latestRelease;
  ScoutStatus _scoutStatus = ScoutStatus.fallback();
  String? _lastSeenScoutRun;
  Duration _timeUntilNextScout = Duration.zero;
  bool _isRefreshingFromCountdown = false;
  bool _hasShownUpdatePopup = false;
  bool _isCheckingWhatsNew = false;
  bool _disposed = false;
  int _sessionSeq = 0;

  String _searchQuery = '';
  List<SkillItem> _remoteSearchResults = [];
  bool _isSearchingRemote = false;
  String? _remoteSearchError;
  Timer? _remoteSearchDebounce;
  int _remoteSearchSeq = 0;
  String _selectedCategory = 'all';
  SortMode _sortMode = SortMode.installsDesc;
  bool _installableOnly = false;
  bool _installedOnly = false;
  bool _starterPackOnly = false;
  bool _isInstallingStarterPack = false;
  String _sourceLabel = 'Loading...';
  bool _isSampleData = false;
  bool _isLoading = false;
  bool _isChatReplying = false;
  bool _showOnboardingBanner = false;
  String? _errorMessage;
  String _bundledKnowledge = '';
  String _liveChangelog = '';
  int _unseenAlerts = 0;
  Timer? _reminderTimer;
  Timer? _countdownTimer;

  FeedViewModel(
    this._repository, {
    ThaiNluService? nluService,
    LocalInstallerService? installerService,
    SkillSecurityService? securityService,
    UpdateService? updateService,
    DesktopNotifyService? desktopNotifyService,
  })  : _nluService = nluService ?? ThaiNluService(),
        _installerService = installerService ?? LocalInstallerService(),
        _securityService = securityService ?? SkillSecurityService(),
        _updateService = updateService ?? UpdateService(),
        _desktopNotifyService = desktopNotifyService ?? DesktopNotifyService() {
    _init();
  }

  List<SkillItem> get items => _filteredAndSortedItems();
  List<SkillItem> get allItems => _items;
  List<SkillItem> get bookmarkedItems {
    final result = <SkillItem>[];
    final seenIds = <String>{};
    for (final it in _items) {
      if (_bookmarkedIds.contains(it.id) && seenIds.add(it.id)) result.add(it);
    }
    for (final it in _remoteSearchResults) {
      if (_bookmarkedIds.contains(it.id) && seenIds.add(it.id)) result.add(it);
    }
    for (final entry in _bookmarkedRemoteItems.entries) {
      if (_bookmarkedIds.contains(entry.key) && seenIds.add(entry.key)) {
        result.add(entry.value);
      }
    }
    return result;
  }
  Set<String> get bookmarkedIds => _bookmarkedIds;
  Set<String> get installedSkills => _installedSkills;
  List<InstalledSkillEntry> get installedEntries => _installedEntries;
  Map<String, SecurityReport> get installedSecurityReports => _installedSecurityReports;
  bool get isScanningInstalledSecurity => _isScanningInstalledSecurity;
  List<SkillItem> get starterPackItems =>
      _items.where((s) => s.isStarterPack && s.isInstallable).toList();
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
  bool get desktopNotifySupported => _desktopNotifyService.isSupported;
  bool get hasLiveLlm => _nluService.hasLiveLlmConfigured(_settings);
  String get activeAiEngine => _nluService.activeEngineLabel(_settings);

  ScoutStatus get scoutStatus => _scoutStatus;
  List<ScoutCycleLog> get scoutCycles => _scoutStatus.cycles;
  Duration get timeUntilNextScout => _timeUntilNextScout;
  String get formattedCountdown {
    final totalSecs = _timeUntilNextScout.inSeconds.clamp(0, 7200);
    final h = (totalSecs ~/ 3600).toString().padLeft(2, '0');
    final m = ((totalSecs % 3600) ~/ 60).toString().padLeft(2, '0');
    final s = (totalSecs % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  int get unseenScoutCycles {
    if (_scoutStatus.cycles.isEmpty) return 0;
    if (_lastSeenScoutRun == null) return 1;
    final lastSeenDt = DateTime.tryParse(_lastSeenScoutRun!);
    if (lastSeenDt == null) return 1;
    return _scoutStatus.cycles.where((c) => c.runAt.isAfter(lastSeenDt)).length;
  }

  bool get isLoading => _isLoading;
  bool get isChatReplying => _isChatReplying;
  bool get showOnboardingBanner => _showOnboardingBanner;
  bool get isSearchingRemote => _isSearchingRemote;
  String? get remoteSearchError => _remoteSearchError;
  List<SkillItem> get remoteSearchResults => _remoteSearchResults;
  String get searchQuery => _searchQuery;
  bool get isSampleData => _isSampleData;
  String get sourceLabel => _sourceLabel;
  String? get errorMessage => _errorMessage;
  String get selectedCategory => _selectedCategory;
  SortMode get sortMode => _sortMode;
  bool get installableOnly => _installableOnly;
  bool get installedOnly => _installedOnly;
  bool get starterPackOnly => _starterPackOnly;
  bool get isInstallingStarterPack => _isInstallingStarterPack;
  int get unseenAlerts => _unseenAlerts;

  static String normalizeForSearch(String raw) =>
      raw.toLowerCase().replaceAll(RegExp(r'[\s/\-_.&+]+'), '');

  Map<String, int> get categoryCounts {
    final map = <String, int>{'all': _items.length};
    for (final it in _items) {
      map[it.category] = (map[it.category] ?? 0) + 1;
    }
    return map;
  }

  ChatSession _newWelcomeSession() {
    final now = DateTime.now();
    _sessionSeq++;
    return ChatSession(
      id: '${now.microsecondsSinceEpoch}-$_sessionSeq',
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
              'ถามตอบได้ทุกเรื่องเหมือน ChatGPT ทั้งเรื่องทั่วไปและการใช้งานโปรแกรม AI Scout Club (จำประวัติแชทต่อเนื่องและอัปเดตความรู้ตามเวอร์ชันล่าสุด)\n'
              'สั่งตั้งเตือนวันเวลา หรือ เฝ้าสกิลส่วนตัวได้ที่นี่ (แยกจากการแจ้งเตือนระบบสอดแนม 24 ชม. บนแถบด้านบน)',
        ),
      ],
    );
  }

  String? resolveInstalledFolderName(SkillItem item) {
    if (!_installerService.isSupported) return null;
    final slugLower = item.skillSlug.toLowerCase();
    final titleLower = item.title.toLowerCase();
    final cmdLower = item.installCommand.toLowerCase();
    final slugNorm = normalizeForSearch(item.skillSlug);
    final titleNorm = normalizeForSearch(item.title);
    for (final name in _installedSkills) {
      if (name == slugLower || name == titleLower || cmdLower.contains('--skill $name')) {
        return name;
      }
      final nameNorm = normalizeForSearch(name);
      if (nameNorm.length >= 6 &&
          (nameNorm == slugNorm ||
              nameNorm == titleNorm ||
              (cmdLower.contains('--all') && titleNorm.contains(nameNorm)))) {
        return name;
      }
    }
    return null;
  }

  bool isInstalledLocally(SkillItem item) => resolveInstalledFolderName(item) != null;

  SkillItem? findSkillById(String id) {
    for (final item in _items) {
      if (item.id == id) return item;
    }
    for (final item in _remoteSearchResults) {
      if (item.id == id) return item;
    }
    return _bookmarkedRemoteItems[id];
  }

  Future<void> _init() async {
    _updateCountdown(triggerCycleRefresh: false);
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) => _onCountdownTick());
    await loadData();
    if (_disposed) return;
    await checkUpdates();
    if (_disposed) return;
    await _ensureDesktopShortcutOnce();
    if (_disposed) return;
    _reminderTimer = Timer.periodic(const Duration(seconds: 30), (_) => _checkDueReminders());
  }

  void _onCountdownTick() {
    _updateCountdown(triggerCycleRefresh: true);
  }

  void _updateCountdown({required bool triggerCycleRefresh}) {
    final nowUtc = DateTime.now().toUtc();
    var diff = _scoutStatus.nextRunAt.difference(nowUtc);
    if (diff <= Duration.zero) {
      if (triggerCycleRefresh &&
          !_isRefreshingFromCountdown &&
          !_isLoading &&
          !Platform.environment.containsKey('FLUTTER_TEST')) {
        _triggerCountdownRefresh(nowUtc);
        return;
      }
      final nextTarget = ScoutStatus.computeNextCronRunUtc(nowUtc);
      _scoutStatus = ScoutStatus(
        lastRunAt: _scoutStatus.lastRunAt,
        nextRunAt: nextTarget,
        cycleSeconds: _scoutStatus.cycleSeconds,
        cycles: _scoutStatus.cycles,
      );
      diff = nextTarget.difference(nowUtc);
    }
    final clamped = diff.isNegative
        ? Duration.zero
        : (diff > const Duration(hours: 2) ? const Duration(hours: 2) : diff);
    if (clamped.inSeconds != _timeUntilNextScout.inSeconds) {
      _timeUntilNextScout = clamped;
      notifyListeners();
    }
  }

  Future<void> _triggerCountdownRefresh(DateTime nowUtc) async {
    _isRefreshingFromCountdown = true;
    _timeUntilNextScout = Duration.zero;
    notifyListeners();
    try {
      await loadData();
      // Advance countdown cleanly to next 2h UTC window even if remote cron takes ~1-2 min to commit
      if (! _scoutStatus.nextRunAt.isAfter(DateTime.now().toUtc())) {
        final nextTarget = ScoutStatus.computeNextCronRunUtc(DateTime.now().toUtc());
        _scoutStatus = ScoutStatus(
          lastRunAt: _scoutStatus.lastRunAt,
          nextRunAt: nextTarget,
          cycleSeconds: _scoutStatus.cycleSeconds,
          cycles: _scoutStatus.cycles,
        );
      }
    } finally {
      _isRefreshingFromCountdown = false;
      _updateCountdown(triggerCycleRefresh: false);
      notifyListeners();
    }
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
  void notifyListeners() {
    if (!_disposed) {
      super.notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _reminderTimer?.cancel();
    _countdownTimer?.cancel();
    _remoteSearchDebounce?.cancel();
    super.dispose();
  }

  Future<void> loadData() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _settings = await _repository.getSettings();
      final result = await _repository.getSkillsFeed(_settings);
      try {
        _scoutStatus = await _repository.getScoutStatus(_settings);
      } catch (_) {
        _scoutStatus = ScoutStatus.fallback();
      }
      _lastSeenScoutRun = await _repository.getLastSeenScoutRun();
      _bookmarkedIds = await _repository.getBookmarks();
      _bookmarkedRemoteItems = await _repository.getBookmarkedRemoteItems();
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
      _installedEntries = await _installerService.listInstalledSkillEntries();
      _items = result.items;
      _sourceLabel = result.sourceLabel;
      _isSampleData = result.isSampleData;
      _errorMessage = result.errorMessage;
      try {
        if (_bundledKnowledge.isEmpty && !Platform.environment.containsKey('FLUTTER_TEST')) {
          _bundledKnowledge = await rootBundle.loadString('assets/app_knowledge.md');
        }
      } catch (_) {}
      _updateCountdown(triggerCycleRefresh: false);
      _evaluateWatchRules();
      _showOnboardingBanner = !(await _repository.getOnboardingSeen());
    } catch (e) {
      _errorMessage = 'โหลดข้อมูลไม่สำเร็จ: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
    if (!_disposed &&
        _installerService.isSupported &&
        _installedEntries.isNotEmpty &&
        !Platform.environment.containsKey('FLUTTER_TEST')) {
      unawaited(scanAllInstalledSkills());
    }
    if (!_disposed && !Platform.environment.containsKey('FLUTTER_TEST')) {
      unawaited(syncUpcomingRemindersToNtfy());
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
    if (_hasShownUpdatePopup || _isCheckingWhatsNew) return false;
    _isCheckingWhatsNew = true;
    try {
      final lastSeen = await _repository.getLastSeenVersion();
      if (hasUpdate || lastSeen != kCurrentAppVersion) {
        _hasShownUpdatePopup = true;
        await _repository.setLastSeenVersion(kCurrentAppVersion);
        return true;
      }
      return false;
    } finally {
      _isCheckingWhatsNew = false;
    }
  }

  Future<String?> applyUpdate({UpdateProgressCallback? onProgress}) async {
    if (_latestRelease == null) return 'ยังไม่มีข้อมูลเวอร์ชันล่าสุด';
    return await _updateService.applyUpdate(_latestRelease!, onProgress: onProgress);
  }

  Future<void> dismissOnboarding() async {
    if (!_showOnboardingBanner) return;
    _showOnboardingBanner = false;
    notifyListeners();
    await _repository.setOnboardingSeen(true);
  }

  Future<AppSettings> resetPersonalData() async {
    final fresh = await _repository.resetPersonalData();
    _settings = fresh;
    _bookmarkedIds = {};
    _bookmarkedRemoteItems = {};
    _reminders = [];
    _watchRules = [];
    _notifiedIds = {};
    _unseenAlerts = 0;
    _chatSessions = [_newWelcomeSession()];
    _activeSessionId = _chatSessions.first.id;
    notifyListeners();
    return fresh;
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
    _remoteSearchSeq++;
    _remoteSearchDebounce?.cancel();
    final clean = query.trim();
    if (clean.length < 2) {
      _remoteSearchResults = [];
      _isSearchingRemote = false;
      _remoteSearchError = null;
      notifyListeners();
      return;
    }
    _remoteSearchError = null;
    notifyListeners();
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      _remoteSearchDebounce = Timer(const Duration(milliseconds: 500), () {
        if (_searchQuery.trim() == clean) {
          searchOnlineSkillsSh(clean);
        }
      });
    }
  }

  Future<void> searchOnlineSkillsSh([String? overrideQuery]) async {
    final clean = (overrideQuery ?? _searchQuery).trim();
    if (clean.length < 2) return;
    final reqSeq = ++_remoteSearchSeq;
    _isSearchingRemote = true;
    _remoteSearchError = null;
    notifyListeners();
    try {
      final fetched = await _repository.searchRemoteSkillsSh(clean);
      if (reqSeq != _remoteSearchSeq) return;
      final localUrls = _items.map((e) => e.url.toLowerCase()).toSet();
      final localCmds = _items
          .where((e) => e.installCommand.isNotEmpty)
          .map((e) => e.installCommand.toLowerCase().trim())
          .toSet();
      _remoteSearchResults = fetched.where((r) {
        if (localUrls.contains(r.url.toLowerCase())) return false;
        if (r.installCommand.isNotEmpty && localCmds.contains(r.installCommand.toLowerCase().trim())) {
          return false;
        }
        return true;
      }).toList();
    } catch (e) {
      if (reqSeq == _remoteSearchSeq) {
        _remoteSearchResults = [];
        _remoteSearchError = e is StateError ? e.message : 'ค้นหาออนไลน์จาก skills.sh ไม่สำเร็จชั่วคราว ($e)';
      }
    } finally {
      if (reqSeq == _remoteSearchSeq) {
        _isSearchingRemote = false;
        notifyListeners();
      }
    }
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

  void toggleInstalledOnly() {
    _installedOnly = !_installedOnly;
    notifyListeners();
  }

  void toggleStarterPackOnly() {
    _starterPackOnly = !_starterPackOnly;
    notifyListeners();
  }

  Future<void> markScoutLogSeen() async {
    if (_scoutStatus.cycles.isEmpty) return;
    final latestIso = _scoutStatus.cycles.first.runAt.toIso8601String();
    _lastSeenScoutRun = latestIso;
    await _repository.setLastSeenScoutRun(latestIso);
    notifyListeners();
  }

  void markAlertsRead() {
    if (_unseenAlerts != 0) {
      _unseenAlerts = 0;
      notifyListeners();
    }
  }

  Future<void> toggleBookmark(String id) async {
    final wasBookmarked = _bookmarkedIds.contains(id);
    if (wasBookmarked) {
      _bookmarkedIds.remove(id);
      _bookmarkedRemoteItems.remove(id);
    } else {
      _bookmarkedIds.add(id);
      for (final r in _remoteSearchResults) {
        if (r.id == id) {
          _bookmarkedRemoteItems[id] = r;
          break;
        }
      }
    }
    notifyListeners();
    await _repository.toggleBookmark(id);
    await _repository.saveBookmarkedRemoteItems(_bookmarkedRemoteItems);
  }

  Future<SecurityReport> scanSkillBeforeInstall(SkillItem item) async {
    return await _securityService.scanRemoteBeforeInstall(
      item: item,
      githubToken: _settings.githubToken,
      workerUrl: _settings.workerUrl,
    );
  }

  Future<Map<String, SecurityReport>> scanAllInstalledSkills() async {
    if (_isScanningInstalledSecurity) return _installedSecurityReports;
    _isScanningInstalledSecurity = true;
    notifyListeners();
    try {
      final results = <String, SecurityReport>{};
      for (final entry in _installedEntries) {
        final report = await _securityService.scanLocalDirectory(Directory(entry.fullPath));
        results[entry.folderName.toLowerCase()] = report;
      }
      _installedSecurityReports = results;
      return results;
    } finally {
      _isScanningInstalledSecurity = false;
      notifyListeners();
    }
  }

  Future<InstallResult> installSkillLocally(
    SkillItem item, {
    SecurityReport? preScanReport,
  }) async {
    final gateReport = preScanReport ??
        (_installerService.isSupported ? await scanSkillBeforeInstall(item) : null);
    if (gateReport != null && gateReport.isBlocked) {
      return InstallResult(
        ok: false,
        message: '🚫 บล็อกการติดตั้งเพื่อความปลอดภัย: ${gateReport.summaryThai}',
      );
    }

    final res = await _installerService.installSkill(
      installCommand: item.installCommand,
      repoUrl: item.repoUrl.isNotEmpty ? item.repoUrl : item.url,
      githubToken: _settings.githubToken,
      workerUrl: _settings.workerUrl,
    );
    if (res.ok) {
      _installedSkills = await _installerService.listInstalledSkills();
      _installedEntries = await _installerService.listInstalledSkillEntries();

      final folderName = resolveInstalledFolderName(item);
      if (folderName != null) {
        final matchedEntries =
            _installedEntries.where((e) => e.folderName.toLowerCase() == folderName).toList();
        if (matchedEntries.isNotEmpty) {
          final entry = matchedEntries.first;
          final postReport = await _securityService.scanLocalDirectory(Directory(entry.fullPath));
          if (postReport.isBlocked) {
            await _installerService.uninstallSkill(entry.folderName);
            _installedSkills = await _installerService.listInstalledSkills();
            _installedEntries = await _installerService.listInstalledSkillEntries();
            notifyListeners();
            return InstallResult(
              ok: false,
              message: '🚫 ตรวจพบไฟล์อันตรายหลังดาวน์โหลด (${postReport.summaryThai}) — ระบบถอนการติดตั้งออกอัตโนมัติแล้ว!',
            );
          }
          _installedSecurityReports = {
            ..._installedSecurityReports,
            entry.folderName.toLowerCase(): postReport,
          };
        }
      }

      _appendBotMessage(
        '✅ ติดตั้งสกิล "${item.title}" ลงโฟลเดอร์ Global (${res.targetPath}) เรียบร้อยแล้ว!',
        isAlert: true,
        attachedSkills: [item],
      );
    }
    notifyListeners();
    return res;
  }

  Future<InstallResult> uninstallSkillForItem(SkillItem item) async {
    final target = resolveInstalledFolderName(item) ?? item.skillSlug;
    return uninstallLocalSkill(target);
  }

  Future<InstallResult> uninstallLocalSkill(String skillOrFolderName) async {
    var res = await _installerService.uninstallSkill(skillOrFolderName);
    if (!res.ok) {
      final normTarget = normalizeForSearch(skillOrFolderName);
      if (normTarget.length >= 6) {
        final normMatches = _installedEntries
            .where((e) => normalizeForSearch(e.folderName) == normTarget)
            .toList();
        if (normMatches.length == 1) {
          res = await _installerService.uninstallSkill(normMatches.first.folderName);
        }
      }
    }
    if (res.ok) {
      _installedSkills = await _installerService.listInstalledSkills();
      _installedEntries = await _installerService.listInstalledSkillEntries();
      final activeKeys = _installedEntries.map((e) => e.folderName.toLowerCase()).toSet();
      _installedSecurityReports = Map.fromEntries(
        _installedSecurityReports.entries.where((e) => activeKeys.contains(e.key)),
      );
    }
    notifyListeners();
    return res;
  }

  Future<String> installStarterPack() async {
    if (!canAutoInstallOnDevice) {
      return 'การติดตั้งอัตโนมัติรองรับเฉพาะบน Windows ครับ';
    }
    final targets = starterPackItems.where((s) => !isInstalledLocally(s)).toList();
    if (targets.isEmpty) {
      return 'Starter Pack ชมรมโสตฯ ติดตั้งครบทุกตัวในเครื่องแล้ว!';
    }
    _isInstallingStarterPack = true;
    notifyListeners();
    int okCount = 0;
    int failCount = 0;
    try {
      for (final item in targets) {
        final report = await scanSkillBeforeInstall(item);
        if (report.isBlocked) {
          failCount++;
          continue;
        }
        final res = await installSkillLocally(item, preScanReport: report);
        if (res.ok) {
          okCount++;
        } else {
          failCount++;
        }
      }
      _installedSkills = await _installerService.listInstalledSkills();
      _installedEntries = await _installerService.listInstalledSkillEntries();
      return 'ติดตั้ง Starter Pack เสร็จสิ้น: สำเร็จ $okCount รายการ${failCount > 0 ? ', ข้าม/ไม่สำเร็จ $failCount รายการ' : ''}';
    } finally {
      _isInstallingStarterPack = false;
      notifyListeners();
    }
  }

  Future<void> askAboutSkillInChat(SkillItem item) async {
    await sendChatMessage(
      'ช่วยอธิบายเชิงลึกและแนะนำขั้นตอนนำสกิล "${item.title}" (หมวด${item.categoryLabel}) ไปใช้กับงานจริงหน่อย พร้อมตัวอย่างคำสั่งที่ใช้ได้ทันที',
    );
  }

  Future<void> sendChatMessage(String text) async {
    final clean = text.trim();
    if (clean.isEmpty) return;

    final targetSession = activeSession;
    if (targetSession.title == 'แชทใหม่') {
      targetSession.title = clean.length > 28 ? '${clean.substring(0, 28)}...' : clean;
    }
    targetSession.updatedAt = DateTime.now();
    targetSession.messages.add(ChatMessage(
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
        if (_settings.ntfyTopic.trim().isNotEmpty && !Platform.environment.containsKey('FLUTTER_TEST')) {
          final r = await _nluService.sendNtfyPush(
            topic: _settings.ntfyTopic,
            title: 'AI Scout Reminder',
            message: '⏰ ${rem.message}',
            atDate: rem.dueAt,
          );
          if (r == 'ok') {
            rem.ntfyScheduled = true;
            await _repository.saveReminders(_reminders);
            pushStatus = 'ตั้งเวลาส่งเข้ามือถือผ่าน ntfy (${_settings.ntfyTopic}) แล้ว!';
          } else if (r == 'exceeds_3_days') {
            final workerOk = await _nluService.postWorkerReminder(
              workerUrl: _settings.workerUrl,
              id: rem.id,
              message: '⏰ ${rem.message}',
              dueAt: rem.dueAt,
              ntfyTopic: _settings.ntfyTopic,
            );
            if (workerOk) {
              rem.ntfyScheduled = true;
              await _repository.saveReminders(_reminders);
              pushStatus = 'บันทึกในโปรแกรม + ฝากคิวแจ้งเตือนข้ามเดือนบน Club Worker แล้ว!';
            } else {
              pushStatus =
                  'บันทึกในโปรแกรมแล้ว (วันนัดเกิน 3 วัน: ระบบจะส่งคิวเข้ามือถือ ntfy ให้อัตโนมัติเมื่อเปิดแอปภายใน 3 วันก่อนถึงกำหนด)';
            }
          } else {
            pushStatus = 'บันทึกในโปรแกรมแล้ว (ส่งเข้ามือถือไม่สำเร็จ: $r)';
          }
        }

        _appendBotMessage(
          '⏰ ตั้งนัดแจ้งเตือนเรียบร้อย!\n📌 เรื่อง: ${rem.message}\n🗓 เวลา: ${rem.dueAt.day}/${rem.dueAt.month}/${rem.dueAt.year} ${rem.dueAt.hour.toString().padLeft(2, '0')}:${rem.dueAt.minute.toString().padLeft(2, '0')} น.\n📡 สถานะ: $pushStatus',
          targetSession: targetSession,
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
            .where((s) =>
                (rule.category == 'all' || s.category == rule.category) &&
                s.score >= rule.minScore &&
                s.stars >= rule.minStars)
            .toList()
          ..sort((a, b) => b.score.compareTo(a.score));
        final top = matches.take(2).toList();
        for (final m in top) {
          _notifiedIds.add('${rule.id}:${m.id}');
        }
        await _repository.saveNotifiedIds(_notifiedIds);

        final thresholdText = rule.minStars > 0
            ? 'ดาว ≥ ${rule.minStars}'
            : 'คะแนน ≥ ${rule.minScore}';
        _appendBotMessage(
          '📡 ตั้งกฎเฝ้าสกิลแล้ว! หมวด: ${rule.categoryLabel} | $thresholdText\n${top.isNotEmpty ? "พบสกิลตรงเงื่อนไขในระบบตอนนี้ ${top.length} ตัวเด่นๆ:" : "เมื่อบอท 24 ชม. เจอสกิลใหม่ที่เข้าเกณฑ์จะแจ้งเตือนทันทีครับ"}',
          attachedSkills: top,
          targetSession: targetSession,
        );
        return;
      }

      if (intent.type == 'install') {
        final q = intent.query.toLowerCase();
        final match = _items.where((s) => s.isInstallable && s.title.toLowerCase().contains(q)).toList();
        if (match.isEmpty) {
          _appendBotMessage(
            'ไม่พบสกิลชื่อ "${intent.query}" ที่ติดตั้งได้ ลองดูชื่อจากหน้าคลังสกิลนะครับ',
            targetSession: targetSession,
          );
          return;
        }
        final target = match.first;
        if (_installerService.isSupported) {
          final res = await installSkillLocally(target);
          if (!res.ok) {
            _appendBotMessage('⚠️ ${res.message}', attachedSkills: [target], targetSession: targetSession);
          }
        } else {
          _appendBotMessage(
            'พบสกิล "${target.title}" แล้วครับ กดคัดลอก Prompt ด้านล่างได้เลย:',
            attachedSkills: [target],
            targetSession: targetSession,
          );
        }
        return;
      }

      final isSkillRequest =
          intent.type == 'search' || ThaiNluService.isSkillRecommendationRequest(clean);
      final List<SkillItem> candidates =
          isSkillRequest ? await _collectRecommendedSkills(clean) : const [];

      // Open-ended / ChatGPT-style conversation with full history + always-synced AI Scout Club knowledge
      final llmReply = await _nluService.askRemoteLlm(
        clean,
        targetSession.messages,
        _settings,
        _items,
        appVersion: kCurrentAppVersion,
        bundledKnowledge: _bundledKnowledge,
        liveChangelog: _liveChangelog,
        installedSkills: _installedSkills,
        watchRules: _watchRules,
        reminders: _reminders,
        matchedSkills: candidates,
        platformLabel: Platform.isWindows ? 'Windows' : 'Android',
      );
      if (llmReply != null && llmReply.trim().isNotEmpty) {
        final attached = _selectAttachedSkillsForReply(llmReply, candidates);
        _appendBotMessage(
          llmReply.trim(),
          attachedSkills: attached,
          targetSession: targetSession,
        );
        return;
      }

      if (isSkillRequest) {
        _appendBotMessage(
          _nluService.formatOfflineSkillRecommendations(clean, candidates),
          attachedSkills: candidates.take(6).toList(),
          targetSession: targetSession,
        );
        return;
      }

      _appendBotMessage(
        _nluService.answerBuiltInFallback(clean, _items, appVersion: kCurrentAppVersion),
        targetSession: targetSession,
      );
    } finally {
      _isChatReplying = false;
      notifyListeners();
    }
  }

  Future<List<SkillItem>> _collectRecommendedSkills(String query) async {
    final localMatches = _nluService.findMatchingSkillsForQuery(query, _items, limit: 8);
    if (Platform.environment.containsKey('FLUTTER_TEST') || localMatches.length >= 6) {
      return localMatches;
    }

    final merged = <SkillItem>[...localMatches];
    final seenKeys = <String>{
      for (final s in merged) ...[
        s.id.toLowerCase(),
        if (s.skillSlug.isNotEmpty) s.skillSlug.toLowerCase(),
        s.title.toLowerCase(),
      ],
    };

    for (final rq in ThaiNluService.buildRemoteSearchQueries(query)) {
      try {
        final remote = await _repository
            .searchRemoteSkillsSh(rq)
            .timeout(const Duration(seconds: 5));
        for (final r in remote) {
          if (r.securityLevel == 'blocked') continue;
          final slugKey = r.skillSlug.toLowerCase();
          final titleKey = r.title.toLowerCase();
          if (seenKeys.contains(r.id.toLowerCase()) ||
              (slugKey.isNotEmpty && seenKeys.contains(slugKey)) ||
              seenKeys.contains(titleKey)) {
            continue;
          }
          seenKeys.add(r.id.toLowerCase());
          if (slugKey.isNotEmpty) seenKeys.add(slugKey);
          seenKeys.add(titleKey);
          merged.add(r);
        }
      } catch (_) {}
    }

    return _nluService.findMatchingSkillsForQuery(query, merged, limit: 8);
  }

  List<SkillItem> _selectAttachedSkillsForReply(String reply, List<SkillItem> candidates) {
    if (candidates.isEmpty) return const [];
    final lower = reply.toLowerCase();
    final mentioned = <SkillItem>[];
    for (final s in candidates) {
      final t = s.title.toLowerCase();
      final slug = s.skillSlug.toLowerCase();
      if ((t.length >= 3 && lower.contains(t)) || (slug.length >= 3 && lower.contains(slug))) {
        mentioned.add(s);
      }
      if (mentioned.length >= 6) break;
    }
    if (mentioned.length >= 2) return mentioned;
    return candidates.take(6).toList();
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

  Future<String> testGroqConnection(String rawKey, {String? workerUrl}) =>
      _nluService.testGroqKey(rawKey, workerUrl: workerUrl ?? _settings.workerUrl);

  Future<String> sendTestNtfy() async {
    return await _nluService.sendNtfyPush(
      topic: _settings.ntfyTopic,
      title: 'AI Scout Club Test',
      message: '🔔 ทดสอบการแจ้งเตือนจากโปรแกรม AI Scout Club สำเร็จ!',
    );
  }

  void _appendBotMessage(
    String text, {
    bool isAlert = false,
    List<SkillItem> attachedSkills = const [],
    ChatSession? targetSession,
  }) {
    final session = targetSession ?? activeSession;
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
    final matchedSummary = <String>[];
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
        matchedSummary.add('${m.title} (${m.categoryLabel})');
        _appendBotMessage(
          '🔔 พบสกิลตรงเงื่อนไขที่คุณตั้งเฝ้าไว้ [${rule.categoryLabel} | คะแนน ≥ ${rule.minScore}]!\n'
          '• ใช้ทำอะไร: ${m.summary}\n'
          '• ประโยชน์: ${m.benefits}\n'
          '• วิธีใช้: ${m.howToUse}',
          isAlert: true,
          attachedSkills: [m],
        );
      }
    }
    if (changed) {
      _repository.saveNotifiedIds(_notifiedIds);
      final summaryText = matchedSummary.take(3).join(', ');
      if (_settings.desktopNotificationsEnabled) {
        _desktopNotifyService.showNotification(
          title: 'AI Scout Watch Rule ตรงเงื่อนไข!',
          body: 'พบสกิลที่คุณตั้งเฝ้าไว้ใน Chat AI: $summaryText',
        );
      }
      if (_settings.ntfyTopic.trim().isNotEmpty && !Platform.environment.containsKey('FLUTTER_TEST')) {
        _nluService.sendNtfyPush(
          topic: _settings.ntfyTopic,
          title: 'AI Scout Watch Alert',
          message: '🔔 พบสกิลตามกฎที่คุณตั้งไว้: $summaryText',
        );
      }
    }
  }

  void _checkDueReminders() {
    final now = DateTime.now();
    bool changed = false;
    for (final rem in _reminders) {
      if (!rem.fired && !rem.dueAt.isAfter(now)) {
        rem.fired = true;
        changed = true;
        _appendBotMessage('⏰ ถึงเวลานัดแจ้งเตือนแล้ว!\n📌 ${rem.message}', isAlert: true);
        if (_settings.desktopNotificationsEnabled) {
          _desktopNotifyService.showNotification(
            title: 'AI Scout Club — เตือนความจำส่วนตัว',
            body: rem.message,
          );
        }
      }
    }
    if (changed) {
      _repository.saveReminders(_reminders);
      notifyListeners();
    }
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      unawaited(syncUpcomingRemindersToNtfy());
    }
  }

  /// Auto-schedules >3-day local reminders to ntfy once they enter ntfy's 72-hour window,
  /// ensuring mobile push works seamlessly even without Cloudflare KV bound.
  Future<int> syncUpcomingRemindersToNtfy({DateTime? nowOverride}) async {
    final topic = _settings.ntfyTopic.trim();
    if (topic.isEmpty || _reminders.isEmpty) return 0;
    final now = nowOverride ?? DateTime.now();
    int syncedCount = 0;
    for (final rem in _reminders) {
      if (rem.fired || rem.ntfyScheduled) continue;
      final diff = rem.dueAt.difference(now);
      if (diff.inSeconds >= 30 && diff <= const Duration(hours: 71)) {
        final res = await _nluService.sendNtfyPush(
          topic: topic,
          title: 'AI Scout Reminder',
          message: '⏰ ${rem.message}',
          atDate: rem.dueAt,
        );
        if (res == 'ok') {
          rem.ntfyScheduled = true;
          syncedCount++;
        }
      }
    }
    if (syncedCount > 0) {
      await _repository.saveReminders(_reminders);
    }
    return syncedCount;
  }

  bool _matchesQuery(SkillItem item, String rawQ, String compactQ, List<String> tokens) {
    final rawHay =
        '${item.title} ${item.summary} ${item.benefits} ${item.details.whatItDoes} ${item.details.suitableFor} ${item.author} ${item.categoryLabel} ${item.tags.join(' ')} ${item.installCommand} ${item.repoUrl}'
            .toLowerCase();
    if (rawHay.contains(rawQ)) return true;
    final compactHay = normalizeForSearch(rawHay);
    if (compactQ.isNotEmpty && compactHay.contains(compactQ)) return true;
    if (tokens.length > 1) {
      return tokens.every((t) {
        final normT = normalizeForSearch(t);
        return rawHay.contains(t) || (normT.isNotEmpty && compactHay.contains(normT));
      });
    }
    return false;
  }

  bool _isTitleMatch(SkillItem item, String rawQ, String compactQ) {
    final tLower = item.title.toLowerCase();
    if (tLower.contains(rawQ)) return true;
    final tNorm = normalizeForSearch(item.title);
    return compactQ.isNotEmpty && tNorm.contains(compactQ);
  }

  List<SkillItem> _filteredAndSortedItems() {
    final q = _searchQuery.trim().toLowerCase();
    final compactQ = normalizeForSearch(q);
    final tokens = q.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();

    final list = _items.where((item) {
      if (_selectedCategory != 'all' && item.category != _selectedCategory) return false;
      if (_installableOnly && !item.isInstallable) return false;
      if (_installedOnly && !isInstalledLocally(item)) return false;
      if (_starterPackOnly && !item.isStarterPack) return false;
      if (q.isNotEmpty && !_matchesQuery(item, q, compactQ, tokens)) return false;
      return true;
    }).toList();

    list.sort((a, b) {
      if (q.isNotEmpty) {
        final am = _isTitleMatch(a, q, compactQ) ? 0 : 1;
        final bm = _isTitleMatch(b, q, compactQ) ? 0 : 1;
        if (am != bm) return am.compareTo(bm);
      }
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
