import 'package:flutter/material.dart';
import '../../feed/view_models/feed_view_model.dart';
import '../../feed/views/feed_screen.dart';
import '../../bookmarks/views/bookmarks_screen.dart';
import '../../settings/widgets/settings_dialog.dart';
import '../../../core/app_theme.dart';

class HomeShell extends StatefulWidget {
  final FeedViewModel viewModel;

  const HomeShell({super.key, required this.viewModel});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _currentIndex = 0;

  void _openSettings() {
    showDialog(
      context: context,
      builder: (_) => SettingsDialog(
        initialSettings: widget.viewModel.settings,
        onSave: widget.viewModel.saveSettings,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Implement LayoutBuilder based on constraints.maxWidth (flutter-build-responsive-layout)
    return LayoutBuilder(
      builder: (context, constraints) {
        final isLargeScreen = constraints.maxWidth >= 720;

        final screens = [
          FeedScreen(viewModel: widget.viewModel, onOpenSettings: _openSettings),
          BookmarksScreen(viewModel: widget.viewModel),
        ];

        if (isLargeScreen) {
          return Scaffold(
            body: Row(
              children: [
                NavigationRail(
                  selectedIndex: _currentIndex,
                  onDestinationSelected: (idx) => setState(() => _currentIndex = idx),
                  labelType: NavigationRailLabelType.all,
                  leading: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppTheme.primary,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.radar_rounded, color: Colors.white, size: 24),
                    ),
                  ),
                  destinations: const [
                    NavigationRailDestination(
                      icon: Icon(Icons.feed_outlined),
                      selectedIcon: Icon(Icons.feed_rounded),
                      label: Text('ฟีดความรู้'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.bookmark_outline_rounded),
                      selectedIcon: Icon(Icons.bookmark_rounded),
                      label: Text('บันทึกไว้'),
                    ),
                  ],
                  trailing: Expanded(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.tune_rounded),
                              tooltip: 'ตั้งค่าแหล่งข้อมูล',
                              onPressed: _openSettings,
                            ),
                            IconButton(
                              icon: const Icon(Icons.refresh_rounded),
                              tooltip: 'รีเฟรชข้อมูล',
                              onPressed: widget.viewModel.loadData,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const VerticalDivider(width: 1, thickness: 1, color: Color(0xFFE2E8F0)),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 960),
                      child: Column(
                        children: [
                          AppBar(
                            title: Text(_currentIndex == 0 ? 'AI Scout: ฟีดความรู้ 24 ชม.' : 'รายการที่บันทึกไว้'),
                            actions: [
                              IconButton(
                                icon: const Icon(Icons.tune_rounded),
                                tooltip: 'ตั้งค่าแหล่งข้อมูล',
                                onPressed: _openSettings,
                              ),
                              IconButton(
                                icon: const Icon(Icons.refresh_rounded),
                                tooltip: 'รีเฟรชข้อมูล',
                                onPressed: widget.viewModel.loadData,
                              ),
                            ],
                          ),
                          Expanded(child: screens[_currentIndex]),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        // Mobile layout: Standard AppBar + Bottom NavigationBar
        return Scaffold(
          appBar: AppBar(
            title: Text(_currentIndex == 0 ? 'AI Scout: ฟีดความรู้' : 'บันทึกไว้'),
            actions: [
              IconButton(
                icon: const Icon(Icons.tune_rounded),
                onPressed: _openSettings,
                tooltip: 'ตั้งค่าแหล่งข้อมูล',
              ),
              IconButton(
                icon: const Icon(Icons.refresh_rounded),
                onPressed: widget.viewModel.loadData,
                tooltip: 'รีเฟรช',
              ),
            ],
          ),
          body: screens[_currentIndex],
          bottomNavigationBar: NavigationBar(
            selectedIndex: _currentIndex,
            onDestinationSelected: (idx) => setState(() => _currentIndex = idx),
            backgroundColor: Colors.white,
            elevation: 2,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.feed_outlined),
                selectedIcon: Icon(Icons.feed_rounded),
                label: 'ฟีดความรู้',
              ),
              NavigationDestination(
                icon: Icon(Icons.bookmark_outline_rounded),
                selectedIcon: Icon(Icons.bookmark_rounded),
                label: 'บันทึกไว้',
              ),
            ],
          ),
        );
      },
    );
  }
}
