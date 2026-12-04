import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ai_scout_agent/data/models/app_settings.dart';
import 'package:ai_scout_agent/data/models/chat_models.dart';
import 'package:ai_scout_agent/data/models/feed_result.dart';
import 'package:ai_scout_agent/data/models/release_info.dart';
import 'package:ai_scout_agent/data/models/scout_status.dart';
import 'package:ai_scout_agent/data/models/skill_item.dart';
import 'package:ai_scout_agent/data/repositories/skills_repository.dart';
import 'package:ai_scout_agent/data/services/local_installer_service.dart';
import 'package:ai_scout_agent/data/services/skills_service.dart';
import 'package:ai_scout_agent/data/services/thai_nlu_service.dart';
import 'package:ai_scout_agent/data/services/update_service.dart';
import 'package:ai_scout_agent/main.dart';
import 'package:ai_scout_agent/ui/features/feed/view_models/feed_view_model.dart';
import 'package:ai_scout_agent/ui/features/settings/widgets/settings_dialog.dart';
import 'package:ai_scout_agent/ui/features/updates/widgets/update_dialog.dart';

class _FakeSkillsService extends SkillsService {
  @override
  Future<ScoutStatus> fetchScoutStatus(AppSettings settings) async {
    final nowUtc = DateTime.now().toUtc();
    return ScoutStatus(
      lastRunAt: nowUtc.subtract(const Duration(minutes: 15)),
      nextRunAt: ScoutStatus.computeNextCronRunUtc(nowUtc),
      cycleSeconds: 7200,
      cycles: [
        ScoutCycleLog(
          runAt: nowUtc.subtract(const Duration(minutes: 15)),
          status: 'no_new',
          newCount: 0,
          checkedCount: 45,
          newSkills: const [],
        ),
      ],
    );
  }

  @override
  Future<List<SkillItem>> searchRemoteSkillsSh(String query) async {
    return [
      SkillItem(
        id: 'remote:test/banner-design',
        title: 'banner-design',
        platform: 'skills.sh',
        author: 'nextlevelbuilder',
        url: 'https://skills.sh/nextlevelbuilder/ui-ux-pro-max-skill/banner-design',
        repoUrl: 'https://github.com/nextlevelbuilder/ui-ux-pro-max-skill',
        category: 'other',
        categoryLabel: 'ค้นหาออนไลน์',
        score: 8.6,
        installs: 12000,
        isInstallable: true,
        isRemoteSearch: true,
        installCommand: 'npx skills add nextlevelbuilder/ui-ux-pro-max-skill --skill banner-design -g -y',
        summary: 'ออนไลน์สกิลออกแบบแบนเนอร์',
        tags: const ['skills.sh'],
        createdAt: DateTime(2026, 12, 3),
      ),
    ];
  }

  @override
  Future<FeedResult> fetchFeedItems(AppSettings settings) async {
    return FeedResult(
      items: [
        SkillItem(
          id: 'test-1',
          title: 'Sample AI Skill',
          platform: 'skills.sh',
          author: 'tester',
          url: 'https://skills.sh',
          category: 'web',
          categoryLabel: 'ทำเว็บ',
          score: 9.2,
          stars: 1500,
          installs: 25000,
          isInstallable: true,
          installCommand: 'npx skills add vercel-labs/skills --skill find-skills -g -y',
          summary: 'สกิลทดสอบสำหรับหมวดทำเว็บ ใช้เมื่อเริ่มออกแบบเว็บไซต์',
          howToUse: 'กดติดตั้งแล้วใช้งาน',
          benefits: 'ลดข้อผิดพลาดในการเขียนโค้ดเมื่อเทียบกับไม่ใช้สกิล',
          tags: ['ทำเว็บ'],
          createdAt: DateTime(2026, 12, 1),
        ),
        SkillItem.fromJson({
          'id': 'test-2',
          'title': 'nextlevelbuilder/ui-ux-pro-max-skill',
          'platform': 'GitHub',
          'author': 'nextlevelbuilder',
          'url': 'https://github.com/nextlevelbuilder/ui-ux-pro-max-skill',
          'repo_url': 'https://github.com/nextlevelbuilder/ui-ux-pro-max-skill',
          'category': 'web',
          'category_label': 'ทำเว็บ',
          'score': 8.3,
          'stars': 157801,
          'installs': 0,
          'is_installable': true,
          'install_command': 'npx skills add nextlevelbuilder/ui-ux-pro-max-skill --all -g -y',
          'summary': 'สกิลฐานความรู้ด้าน UI/UX',
          'tags': ['ทำเว็บ'],
        }),
      ],
      sourceLabel: 'Test',
      isSampleData: false,
    );
  }
}

class _FakeLocalInstallerService extends LocalInstallerService {
  @override
  bool get isSupported => false;

  @override
  Future<Set<String>> listInstalledSkills() async => <String>{};

  @override
  Future<List<InstalledSkillEntry>> listInstalledSkillEntries() async => const [];
}

class _FakeUpdateService extends UpdateService {
  @override
  Future<String?> ensureDesktopShortcut({String? targetExePath}) async => null;

  @override
  Future<String?> fetchLatestChangelog(AppSettings settings) async => null;

  @override
  Future<ReleaseInfo?> checkLatestRelease(AppSettings settings) async {
    return const ReleaseInfo(
      version: kCurrentAppVersion,
      tagName: 'v$kCurrentAppVersion',
      notes: 'Test release notes',
      htmlUrl: 'https://github.com/ogannic9593-lab/ai-scout-agent/releases',
      hasUpdate: false,
    );
  }
}

void main() {
  testWidgets('AIScoutApp V2.2 renders feed item, sort chips, detail modal, and countdown', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    SharedPreferences.setMockInitialValues({'v2_last_seen_version': kCurrentAppVersion});
    final repository = SkillsRepository(_FakeSkillsService());
    final viewModel = FeedViewModel(
      repository,
      installerService: _FakeLocalInstallerService(),
      updateService: _FakeUpdateService(),
    );

    await tester.pumpWidget(AIScoutApp(viewModel: viewModel));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.text('Sample AI Skill'), findsOneWidget);
    expect(viewModel.allItems[1].title, 'ui-ux-pro-max-skill');
    expect(find.text('ติดตั้งเยอะสุด'), findsOneWidget);
    expect(find.text('ดาวเยอะสุด'), findsOneWidget);
    expect(find.text('เพิ่งเพิ่มล่าสุด'), findsOneWidget);
    expect(find.text('v$kCurrentAppVersion'), findsWidgets);
    expect(viewModel.settings.ntfyTopic.startsWith('aiscout-'), true);
    expect(viewModel.settings.ntfyTopic != 'aiscout-club-general', true);

    // Normalized search handles UI/UX Promax -> ui-ux-pro-max-skill
    viewModel.setSearchQuery('UI/UX Promax');
    await tester.pump();
    expect(viewModel.items.length, 1);
    expect(viewModel.items.first.title, 'ui-ux-pro-max-skill');
    await viewModel.searchOnlineSkillsSh('banner-design');
    await tester.pump();
    expect(viewModel.remoteSearchResults.isNotEmpty, true);
    viewModel.setSearchQuery('');
    await tester.pump();

    // Scroll slightly to bring card bottom actions into view and open in-app detail dialog
    final detailBtn = find.text('ดูรายละเอียดเชิงลึก').first;
    await tester.ensureVisible(detailBtn);
    await tester.pump();
    expect(detailBtn, findsOneWidget);
    await tester.tap(detailBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('สกิลนี้ใช้ทำอะไร & ทำงานอย่างไร'), findsOneWidget);

    // Live bookmark toggle updates icon inside open SkillDetailDialog
    final dialogBookmarkBtn = find.descendant(
      of: find.byType(Dialog),
      matching: find.byIcon(Icons.bookmark_border_rounded),
    );
    expect(dialogBookmarkBtn, findsOneWidget);
    await tester.tap(dialogBookmarkBtn);
    await tester.pump(const Duration(milliseconds: 50));
    expect(
      find.descendant(of: find.byType(Dialog), matching: find.byIcon(Icons.bookmark_rounded)),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.byIcon(Icons.bookmark_rounded)),
    );
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.byIcon(Icons.close_rounded)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // Open public 24/7 scout log dialog
    await tester.tap(find.text('ประวัติค้นหา 24 ชม.'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('บันทึกการสอดแนมสกิล 24 ชม. (แจ้งเตือนรวมทุกคน)'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.byIcon(Icons.close_rounded)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // Navigate to Chat AI tab and verify Quick Prompt Pills are removed
    await tester.tap(find.text('Chat AI').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('📅 เตือนวันที่ 2 ธันวา'), findsNothing);

    await viewModel.createNewChat();
    await tester.pump(const Duration(milliseconds: 200));
    expect(viewModel.chatSessions.length, 2);
    final createdId = viewModel.activeSessionId;
    await viewModel.deleteChat(createdId);
    await tester.pump(const Duration(milliseconds: 200));
    expect(viewModel.chatSessions.length, 1);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 100));
    viewModel.dispose();
  });

  test('ThaiNluService routes commands vs system questions accurately', () {
    final nlu = ThaiNluService();
    final ref = DateTime(2026, 12, 1, 14, 0);

    final rem = nlu.parseIntent('วันที่ 2 ธันวา เตือนส่งงานภาษาไทย', now: ref);
    expect(rem.type, 'reminder');
    expect(rem.dueAt?.day, 2);
    expect(rem.dueAt?.month, 12);
    expect(rem.message.contains('ส่งงานภาษาไทย'), true);

    final watch = nlu.parseIntent('เมื่อเจอ skill หมวดทำเว็บ ดาว 9.0 ขึ้นไป ให้แจ้งเตือนด้วย', now: ref);
    expect(watch.type, 'watch_rule');
    expect(watch.category, 'web');
    expect(watch.minScore, 9.0);

    // Must NOT hijack questions about the 2-hour scout into skill search
    final sysQ = nlu.parseIntent(
      'อยากรู้ว่า โปรแกรมตอนนี้ยังค้นหา skill จากทุกแพลตฟอร์มทุกๆ 2 ชม. รึป่าว หรือมีระบบการทำงานยังไง',
      now: ref,
    );
    expect(sysQ.type, 'chat');
    final fallback = nlu.answerBuiltInFallback(sysQ.query, []);
    expect(fallback.contains('2 ชั่วโมง'), true);

    expect(ThaiNluService.cleanApiKey('  "gsk_abc 123\n"  '), 'gsk_abc123');
    expect(ThaiNluService.sanitizeAiReply('สวัสดี\u202Fครับ/ค่ะ<br>ทดสอบ'), 'สวัสดี ครับ\nทดสอบ');
    expect(ThaiNluService.detectProvider(''), 'club_cloud');
    expect(ThaiNluService.detectProvider('AIzaSyTestKey123'), 'gemini');
    expect(ThaiNluService.detectProvider('AQ.Ab8TestKey123'), 'gemini');
    expect(ThaiNluService.detectProvider('sk-or-v1-test'), 'openrouter');
    expect(ThaiNluService.detectProvider('gsk_test123'), 'groq');
    expect(const AppSettings().workerUrl, kDefaultWorkerUrl);
    expect(nlu.activeEngineLabel(const AppSettings()).contains('Club Worker AI'), true);

    final sysPrompt = nlu.buildSystemPrompt(
      feedContext: const [],
      settings: const AppSettings(),
      appVersion: '2.1.6',
      liveChangelog: '## v2.1.6\n- Club Cloud AI + Auto Knowledge Sync',
    );
    expect(sysPrompt.contains('v2.1.6'), true);
    expect(sysPrompt.contains('Club Cloud AI + Auto Knowledge Sync'), true);

    final greetingReply = nlu.answerBuiltInFallback('สวัสดี', []);
    expect(greetingReply.contains('สวัสดีครับ'), true);
  });

  testWidgets('UpdateDialog shows 0%-100% progress bar during update', (WidgetTester tester) async {
    final completer = Completer<String?>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UpdateDialog(
            info: const ReleaseInfo(
              version: '9.9.9',
              tagName: 'v9.9.9',
              notes: 'New update notes',
              htmlUrl: 'https://example.com',
              hasUpdate: true,
            ),
            onUpdate: ({onProgress}) {
              onProgress?.call(0.45, 'กำลังดาวน์โหลด... 5.2 / 11.5 MB');
              return completer.future;
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('อัปเดตเดี๋ยวนี้'));
    await tester.pump();

    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.text('45%'), findsOneWidget);
    expect(find.text('กำลังดาวน์โหลด... 5.2 / 11.5 MB'), findsOneWidget);

    completer.complete(null);
    await tester.pump();
  });

  test('LocalInstallerService.parseInstallTarget accepts domains and rejects unsafe input', () {
    final gh = LocalInstallerService.parseInstallTarget(
      installCommand: 'npx skills add nextlevelbuilder/ui-ux-pro-max-skill --skill ui-ux-pro-max -g -y',
      repoUrl: '',
    );
    expect(gh?.target, 'nextlevelbuilder/ui-ux-pro-max-skill');
    expect(gh?.skillName, 'ui-ux-pro-max');

    final domain = LocalInstallerService.parseInstallTarget(
      installCommand: 'npx skills add open.feishu.cn --skill lark-shared -g -y',
      repoUrl: 'https://open.feishu.cn',
    );
    expect(domain?.target, 'open.feishu.cn');
    expect(domain?.skillName, 'lark-shared');

    final unsafe = LocalInstallerService.parseInstallTarget(
      installCommand: 'npx skills add ../etc/passwd',
      repoUrl: '',
    );
    expect(unsafe, isNull);
  });

  test('ThaiNluService.parseThaiDateTime rejects invalid dates, ignores versions, and parses Thai hours', () {
    final nlu = ThaiNluService();
    final ref = DateTime(2026, 12, 1, 10, 0);

    expect(nlu.parseThaiDateTime('วันที่ 30 กุมภาพันธ์ เตือนประชุม', now: ref), isNull);

    final verMsg = nlu.parseThaiDateTime('พรุ่งนี้ เตือนอัปเดตเวอร์ชั่น 2.20', now: ref);
    expect(verMsg?.day, 2);
    expect(verMsg?.hour, 9);
    expect(verMsg?.minute, 0);

    final evening = nlu.parseThaiDateTime('พรุ่งนี้ 2 ทุ่ม เตือนประชุม', now: ref);
    expect(evening?.hour, 20);
    expect(evening?.minute, 0);

    final earlyMorning = nlu.parseThaiDateTime('พรุ่งนี้ ตี 4 เตือนตื่น', now: ref);
    expect(earlyMorning?.hour, 4);
  });

  test('SkillsRepository recovers safely from corrupted SharedPreferences JSON', () async {
    SharedPreferences.setMockInitialValues({
      'v2_reminders': '{corrupt json',
      'v2_watch_rules': '[broken',
      'v2_chat_sessions': 'null',
      'saved_bookmarked_remote_items': 'oops',
    });
    final repo = SkillsRepository(_FakeSkillsService());
    expect(await repo.getReminders(), isEmpty);
    expect(await repo.getWatchRules(), isEmpty);
    expect(await repo.getChatSessions(), isEmpty);
    expect(await repo.getBookmarkedRemoteItems(), isEmpty);
  });

  testWidgets('FeedViewModel uninstallSkillForItem resolves normalized pack folder and keeps remote bookmarks', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'v2_last_seen_version': kCurrentAppVersion});
    final fakeInstaller = _MutableFakeInstaller({'ui-ux-pro-max'});
    final repo = SkillsRepository(_FakeSkillsService());
    final vm = FeedViewModel(
      repo,
      installerService: fakeInstaller,
      updateService: _FakeUpdateService(),
    );
    await tester.runAsync(() async {
      while (vm.isLoading) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });

    final uiUxCard = vm.allItems[1]; // ui-ux-pro-max-skill (--all)
    expect(vm.isInstalledLocally(uiUxCard), true);
    final res = await tester.runAsync(() => vm.uninstallSkillForItem(uiUxCard));
    expect(res?.ok, true);
    expect(fakeInstaller.folders, isEmpty);

    await tester.runAsync(() => vm.searchOnlineSkillsSh('banner-design'));
    expect(vm.remoteSearchResults.length, 1);
    final remoteId = vm.remoteSearchResults.first.id;
    await tester.runAsync(() => vm.toggleBookmark(remoteId));
    vm.setSearchQuery('');
    expect(vm.bookmarkedItems.any((e) => e.id == remoteId), true);
    vm.dispose();
  });

  testWidgets('SettingsDialog renders without overflow on 360px phone width and passes unsaved workerUrl to test', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    String? testedWorker;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsDialog(
            initialSettings: const AppSettings(),
            onSave: (_) async {},
            onTestGroq: (key, {workerUrl}) async {
              testedWorker = workerUrl;
              return 'ok_worker';
            },
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    final workerField = find.byWidgetPredicate(
      (w) => w is TextField && (w.decoration?.labelText?.contains('Cloudflare Worker') ?? false),
    );
    await tester.ensureVisible(workerField);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.enterText(workerField, 'https://custom-worker.example.dev');
    await tester.pump(const Duration(milliseconds: 200));
    final testBtn = find.ancestor(
      of: find.text('ทดสอบการเชื่อมต่อ AI'),
      matching: find.byType(OutlinedButton),
    );
    await tester.ensureVisible(testBtn);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(testBtn);
    await tester.pump(const Duration(milliseconds: 50));
    expect(testedWorker, 'https://custom-worker.example.dev');
  });

  testWidgets('FeedViewModel.sendChatMessage writes async reply to originating session even after switching chats', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'v2_last_seen_version': kCurrentAppVersion});
    final completer = Completer<String?>();
    final vm = FeedViewModel(
      SkillsRepository(_FakeSkillsService()),
      nluService: _SlowFakeNluService(completer.future),
      installerService: _FakeLocalInstallerService(),
      updateService: _FakeUpdateService(),
    );
    await tester.runAsync(() async {
      while (vm.isLoading) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });

    final firstSession = vm.activeSession;
    await tester.runAsync(() async {
      final sendFuture = vm.sendChatMessage('สวัสดีช่วยอธิบายหน่อย');
      await vm.createNewChat();
      final secondSession = vm.activeSession;
      expect(secondSession.id != firstSession.id, true);

      completer.complete('คำตอบของห้องแรกครับ');
      await sendFuture;

      expect(firstSession.messages.last.text, 'คำตอบของห้องแรกครับ');
      expect(secondSession.messages.length, 1); // Only welcome message in room 2
    });
    vm.dispose();
  });

  test('Negative: SkillItem and ScoutStatus survive malformed types, NaN, and bad JSON shapes', () {
    final item = SkillItem.fromJson({
      'id': 'dirty-1',
      'title': 'dirty-skill',
      'score': '8.7',
      'stars': 'NaN',
      'installs': 'not-a-number',
      'tags': 'web-only',
      'created_at': 'invalid-date',
    });
    expect(item.score, 8.7);
    expect(item.stars, 0);
    expect(item.installs, 0);
    expect(item.tags, isEmpty);

    final status = ScoutStatus.fromJson({
      'cycle_seconds': 'bad',
      'cycles': ['not-a-map', {'run_at': 'invalid', 'new_count': 'abc'}],
    });
    expect(status.cycleSeconds, 7200);
    expect(status.cycles.length, 1);
    expect(status.cycles.first.newCount, 0);
  });

  test('Negative: ThaiNluService.parseThaiDateTime & UpdateService.isNewerVersion reject malformed inputs', () {
    final nlu = ThaiNluService();
    final ref = DateTime(2026, 12, 1, 10, 0);

    expect(nlu.parseThaiDateTime('', now: ref), isNull);
    expect(nlu.parseThaiDateTime('อีก 99999999999999999999 วัน', now: ref), isNull);
    expect(nlu.parseThaiDateTime('99/99/9999 เตือน', now: ref), isNull);
    expect(nlu.parseThaiDateTime('วันที่ 31 เมษายน เตือน', now: ref), isNull);
    expect(nlu.parseThaiDateTime('29 กุมภาพันธ์ 2026 เตือน', now: ref), isNull);

    final badClock = nlu.parseThaiDateTime('พรุ่งนี้ เตือน 25:99', now: ref);
    expect(badClock?.hour, 9);
    expect(badClock?.minute, 0);

    expect(LocalInstallerService.parseInstallTarget(installCommand: 'npx skills add foo;calc.exe', repoUrl: ''), isNull);
    expect(LocalInstallerService.parseInstallTarget(installCommand: '', repoUrl: 'https://github.com/../secret'), isNull);

    final updater = UpdateService();
    expect(updater.isNewerVersion('', '2.2.2'), false);
    expect(updater.isNewerVersion('invalid-tag', '2.2.2'), false);
    expect(updater.isNewerVersion('v2.2.2-beta', '2.2.2'), false);
    expect(updater.isNewerVersion('v2.3.0', '2.2.2'), true);
  });

  testWidgets('Negative: Remote search HTTP error surfaces cloud_off error banner without hiding local items', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    SharedPreferences.setMockInitialValues({'v2_last_seen_version': kCurrentAppVersion});
    final vm = FeedViewModel(
      SkillsRepository(_FailingRemoteSearchSkillsService()),
      installerService: _FakeLocalInstallerService(),
      updateService: _FakeUpdateService(),
    );
    await tester.pumpWidget(AIScoutApp(viewModel: vm));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    vm.setSearchQuery('unknown-skill-xyz');
    await tester.runAsync(() => vm.searchOnlineSkillsSh('unknown-skill-xyz'));
    await tester.pump();

    expect(vm.remoteSearchResults, isEmpty);
    expect(vm.remoteSearchError?.contains('HTTP 503'), true);
    expect(find.byIcon(Icons.cloud_off_rounded), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 100));
    vm.dispose();
  });

  testWidgets('Negative: Chat offline/LLM failure resets isChatReplying and appends built-in fallback', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'v2_last_seen_version': kCurrentAppVersion});
    final vm = FeedViewModel(
      SkillsRepository(_FakeSkillsService()),
      nluService: _NullLlmNluService(),
      installerService: _MutableFakeInstaller({'existing-skill'}),
      updateService: _FakeUpdateService(),
    );
    await tester.runAsync(() async {
      while (vm.isLoading) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });

    await tester.runAsync(() async {
      await vm.sendChatMessage('สวัสดี');
      expect(vm.isChatReplying, false);
      expect(vm.chatMessages.last.text.contains('โหมดสำรองในเครื่อง'), true);

      // Missing uninstall folder returns ok=false cleanly without deleting existing skills
      final missingRes = await vm.uninstallLocalSkill('non-existent-skill-folder');
      expect(missingRes.ok, false);
      expect(vm.installedSkills.contains('existing-skill'), true);
    });
    vm.dispose();
  });
}

class _FailingRemoteSearchSkillsService extends _FakeSkillsService {
  @override
  Future<List<SkillItem>> searchRemoteSkillsSh(String query) async {
    throw StateError('skills.sh ตอบกลับ HTTP 503');
  }
}

class _NullLlmNluService extends ThaiNluService {
  @override
  Future<String?> askRemoteLlm(
    String userText,
    List<ChatMessage> history,
    AppSettings settings,
    List<SkillItem> feedContext, {
    String appVersion = '',
    String bundledKnowledge = '',
    String liveChangelog = '',
    Set<String> installedSkills = const {},
    List<WatchRule> watchRules = const [],
    List<ReminderRule> reminders = const [],
    String platformLabel = 'Desktop/Mobile',
  }) async =>
      null;
}

class _SlowFakeNluService extends ThaiNluService {
  final Future<String?> replyFuture;
  _SlowFakeNluService(this.replyFuture);

  @override
  Future<String?> askRemoteLlm(
    String userText,
    List<ChatMessage> history,
    AppSettings settings,
    List<SkillItem> feedContext, {
    String appVersion = '',
    String bundledKnowledge = '',
    String liveChangelog = '',
    Set<String> installedSkills = const {},
    List<WatchRule> watchRules = const [],
    List<ReminderRule> reminders = const [],
    String platformLabel = 'Desktop/Mobile',
  }) =>
      replyFuture;
}

class _MutableFakeInstaller extends LocalInstallerService {
  final Set<String> folders;
  _MutableFakeInstaller(this.folders);

  @override
  bool get isSupported => true;

  @override
  Future<Set<String>> listInstalledSkills() async => folders.map((e) => e.toLowerCase()).toSet();

  @override
  Future<List<InstalledSkillEntry>> listInstalledSkillEntries() async => folders
      .map((f) => InstalledSkillEntry(folderName: f, fullPath: 'C:\\fake\\$f', sourceDirLabel: '.agents\\skills'))
      .toList();

  @override
  Future<InstallResult> uninstallSkill(String skillOrFolderName) async {
    final target = skillOrFolderName.trim().toLowerCase();
    final match = folders.where((f) => f.toLowerCase() == target).toList();
    if (match.isEmpty) {
      return InstallResult(ok: false, message: 'ไม่พบ $skillOrFolderName');
    }
    folders.removeAll(match);
    return InstallResult(ok: true, message: 'ถอน $skillOrFolderName แล้ว');
  }
}
