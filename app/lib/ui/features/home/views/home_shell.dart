import 'package:flutter/material.dart';
import '../../../../data/models/skill_item.dart';
import '../../../core/app_theme.dart';
import '../../bookmarks/views/bookmarks_screen.dart';
import '../../chat/views/chat_screen.dart';
import '../../feed/view_models/feed_view_model.dart';
import '../../feed/views/feed_screen.dart';
import '../../feed/widgets/skill_detail_dialog.dart';
import '../../feed/widgets/skill_security_dialog.dart';
import '../../installed/views/installed_skills_screen.dart';
import '../../settings/widgets/settings_dialog.dart';
import '../../updates/widgets/scout_log_dialog.dart';
import '../../updates/widgets/update_dialog.dart';

class HomeShell extends StatefulWidget {
  final FeedViewModel viewModel;

  const HomeShell({super.key, required this.viewModel});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _currentIndex = 0;
  bool _openingUpdateDialog = false;

  @override
  void initState() {
    super.initState();
    widget.viewModel.addListener(_onVmUpdate);
  }

  @override
  void dispose() {
    widget.viewModel.removeListener(_onVmUpdate);
    super.dispose();
  }

  Future<void> _onVmUpdate() async {
    if (!mounted) return;
    if (widget.viewModel.latestRelease != null) {
      final show = await widget.viewModel.shouldAutoOpenWhatsNew();
      if (show && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _openUpdateDialog();
        });
      }
    }
  }

  void _openSettings() {
    showDialog(
      context: context,
      builder: (_) => SettingsDialog(
        initialSettings: widget.viewModel.settings,
        onSave: widget.viewModel.saveSettings,
        onCreateShortcut: widget.viewModel.isWindowsPlatform ? widget.viewModel.createDesktopShortcut : null,
        onTestGroq: widget.viewModel.testGroqConnection,
        onResetPersonalData: widget.viewModel.resetPersonalData,
      ),
    );
  }

  Future<void> _openUpdateDialog() async {
    if (_openingUpdateDialog) return;
    _openingUpdateDialog = true;
    try {
      if (widget.viewModel.latestRelease == null) {
        await widget.viewModel.checkUpdates();
      }
      if (!mounted || widget.viewModel.latestRelease == null) return;
      await showDialog(
        context: context,
        builder: (_) => UpdateDialog(
          info: widget.viewModel.latestRelease!,
          onUpdate: widget.viewModel.applyUpdate,
        ),
      );
    } finally {
      _openingUpdateDialog = false;
    }
  }

  void _openScoutLog() {
    widget.viewModel.markScoutLogSeen();
    showDialog(
      context: context,
      builder: (_) => ScoutLogDialog(
        cycles: widget.viewModel.scoutCycles,
        formattedCountdown: widget.viewModel.formattedCountdown,
        findSkillById: widget.viewModel.findSkillById,
        onOpenSkillDetail: _openSkillDetail,
      ),
    );
  }

  void _openSkillDetail(SkillItem item) {
    final vm = widget.viewModel;
    showDialog(
      context: context,
      builder: (_) => ListenableBuilder(
        listenable: vm,
        builder: (dialogCtx, __) => SkillDetailDialog(
          item: item,
          isBookmarked: vm.bookmarkedIds.contains(item.id),
          isInstalled: vm.isInstalledLocally(item),
          canAutoInstall: vm.canAutoInstallOnDevice,
          onToggleBookmark: () => vm.toggleBookmark(item.id),
          onInstallLocally: () => installSkillWithSecurityGate(context, vm, item),
          onUninstallLocally: () async {
            final res = await vm.uninstallSkillForItem(item);
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res.message)));
            }
          },
          onAskChatAi: () {
            _selectTab(2);
            vm.askAboutSkillInChat(item);
          },
        ),
      ),
    );
  }

  void _selectTab(int idx) {
    setState(() => _currentIndex = idx);
    if (idx == 2) widget.viewModel.markAlertsRead();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final vm = widget.viewModel;
        final isDark = vm.settings.isDarkMode;
        final cs = Theme.of(context).colorScheme;

        return LayoutBuilder(
          builder: (context, constraints) {
            final isLargeScreen = constraints.maxWidth >= 720;

            final screens = [
              FeedScreen(
                viewModel: vm,
                onOpenSettings: _openSettings,
                onOpenScoutLog: _openScoutLog,
                onOpenSkillDetail: _openSkillDetail,
              ),
              InstalledSkillsScreen(
                viewModel: vm,
                onOpenSkillDetail: _openSkillDetail,
              ),
              ChatScreen(
                viewModel: vm,
                onOpenSettings: _openSettings,
                onOpenSkillDetail: _openSkillDetail,
              ),
              BookmarksScreen(
                viewModel: vm,
                onOpenSkillDetail: _openSkillDetail,
              ),
            ];

            final titles = [
              'AI Scout Club: คลังสกิล 24 ชม.',
              'สกิลในเครื่องฉัน',
              'Chat AI & แจ้งเตือนส่วนตัว',
              'รายการที่บันทึกไว้',
            ];

            final actionButtons = <Widget>[
              Badge(
                isLabelVisible: vm.unseenScoutCycles > 0,
                label: Text('${vm.unseenScoutCycles}'),
                child: IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.notifications_none_rounded),
                  tooltip: 'บันทึกสอดแนมสกิล 24 ชม. (แจ้งเตือนรวมในโปรแกรม)',
                  onPressed: _openScoutLog,
                ),
              ),
              Stack(
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.campaign_rounded),
                    tooltip: 'ประกาศอัปเดต / ตรวจเวอร์ชันใหม่',
                    onPressed: _openUpdateDialog,
                  ),
                  if (vm.hasUpdate)
                    const Positioned(
                      right: 6,
                      top: 6,
                      child: CircleAvatar(radius: 4.5, backgroundColor: AppTheme.liveGreen),
                    ),
                ],
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: Icon(isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded),
                tooltip: isDark ? 'สลับเป็นโหมดสว่าง' : 'สลับเป็นโหมดมืด',
                onPressed: vm.toggleDarkMode,
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.tune_rounded),
                tooltip: 'ตั้งค่าระบบ',
                onPressed: _openSettings,
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.refresh_rounded),
                tooltip: 'รีเฟรชข้อมูล',
                onPressed: vm.loadData,
              ),
            ];

            if (isLargeScreen) {
              final content = Column(
                children: [
                  // Aligned Desktop Header Row matching body horizontal padding (20px)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(20, 12, 12, 10),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: isDark ? Colors.white.withOpacity(0.08) : Colors.black.withOpacity(0.06),
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  titles[_currentIndex],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: cs.primary.withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'v${vm.appVersion}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: cs.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        ...actionButtons,
                      ],
                    ),
                  ),
                  Expanded(child: screens[_currentIndex]),
                ],
              );

              return Scaffold(
                body: Row(
                  children: [
                    NavigationRail(
                      selectedIndex: _currentIndex,
                      onDestinationSelected: _selectTab,
                      labelType: NavigationRailLabelType.all,
                      leading: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: AppTheme.primary,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.radar_rounded, color: Colors.white, size: 24),
                        ),
                      ),
                      destinations: [
                        const NavigationRailDestination(
                          icon: Icon(Icons.explore_outlined),
                          selectedIcon: Icon(Icons.explore_rounded),
                          label: Text('คลังสกิล'),
                        ),
                        NavigationRailDestination(
                          icon: Badge(
                            isLabelVisible: vm.installedEntries.isNotEmpty,
                            label: Text('${vm.installedEntries.length}'),
                            child: const Icon(Icons.folder_special_outlined),
                          ),
                          selectedIcon: const Icon(Icons.folder_special_rounded),
                          label: const Text('ในเครื่องฉัน'),
                        ),
                        NavigationRailDestination(
                          icon: Badge(
                            isLabelVisible: vm.unseenAlerts > 0,
                            label: Text('${vm.unseenAlerts}'),
                            child: const Icon(Icons.chat_bubble_outline_rounded),
                          ),
                          selectedIcon: const Icon(Icons.chat_bubble_rounded),
                          label: const Text('Chat AI'),
                        ),
                        NavigationRailDestination(
                          icon: Badge(
                            isLabelVisible: vm.bookmarkedIds.isNotEmpty,
                            label: Text('${vm.bookmarkedIds.length}'),
                            child: const Icon(Icons.bookmark_outline_rounded),
                          ),
                          selectedIcon: const Icon(Icons.bookmark_rounded),
                          label: const Text('บันทึกไว้'),
                        ),
                      ],
                      trailing: Expanded(
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: Tooltip(
                              message: vm.hasUpdate
                                  ? 'มีอัปเดตใหม่ คลิกเพื่อดูรายละเอียด'
                                  : 'เวอร์ชันปัจจุบัน (คลิกเพื่อตรวจอัปเดต)',
                              child: InkWell(
                                onTap: _openUpdateDialog,
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: isDark ? Colors.white.withOpacity(0.08) : Colors.black.withOpacity(0.06),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (vm.hasUpdate) ...[
                                        const CircleAvatar(radius: 3.5, backgroundColor: AppTheme.liveGreen),
                                        const SizedBox(width: 4),
                                      ],
                                      Text(
                                        'v${vm.appVersion}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: isDark ? Colors.white70 : Colors.black54,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(
                      child: _currentIndex == 2
                          ? content
                          : Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 1180),
                                child: content,
                              ),
                            ),
                    ),
                  ],
                ),
              );
            }

            return Scaffold(
              appBar: AppBar(
                title: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      titles[_currentIndex],
                      style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      'v${vm.appVersion}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                  ],
                ),
                actions: actionButtons,
              ),
              body: screens[_currentIndex],
              bottomNavigationBar: NavigationBar(
                selectedIndex: _currentIndex,
                onDestinationSelected: _selectTab,
                destinations: [
                  const NavigationDestination(
                    icon: Icon(Icons.explore_outlined),
                    selectedIcon: Icon(Icons.explore_rounded),
                    label: 'คลังสกิล',
                  ),
                  NavigationDestination(
                    icon: Badge(
                      isLabelVisible: vm.installedEntries.isNotEmpty,
                      label: Text('${vm.installedEntries.length}'),
                      child: const Icon(Icons.folder_special_outlined),
                    ),
                    selectedIcon: const Icon(Icons.folder_special_rounded),
                    label: 'ในเครื่องฉัน',
                  ),
                  NavigationDestination(
                    icon: Badge(
                      isLabelVisible: vm.unseenAlerts > 0,
                      label: Text('${vm.unseenAlerts}'),
                      child: const Icon(Icons.chat_bubble_outline_rounded),
                    ),
                    selectedIcon: const Icon(Icons.chat_bubble_rounded),
                    label: 'Chat AI',
                  ),
                  NavigationDestination(
                    icon: Badge(
                      isLabelVisible: vm.bookmarkedIds.isNotEmpty,
                      label: Text('${vm.bookmarkedIds.length}'),
                      child: const Icon(Icons.bookmark_outline_rounded),
                    ),
                    selectedIcon: const Icon(Icons.bookmark_rounded),
                    label: 'บันทึกไว้',
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
