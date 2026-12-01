import 'package:flutter/material.dart';
import '../../../../data/models/app_settings.dart';
import '../../../../data/models/skill_item.dart';
import '../../../../data/repositories/skills_repository.dart';

class FeedViewModel extends ChangeNotifier {
  final SkillsRepository _repository;

  List<SkillItem> _items = [];
  Set<String> _bookmarkedIds = {};
  AppSettings _settings = const AppSettings();
  String _searchQuery = '';
  String _selectedPlatform = 'All';
  String _sourceLabel = 'Loading...';
  bool _isSampleData = false;
  bool _isLoading = false;
  String? _errorMessage;

  FeedViewModel(this._repository) {
    loadData();
  }

  List<SkillItem> get items => _filterItems();
  List<SkillItem> get bookmarkedItems =>
      _items.where((it) => _bookmarkedIds.contains(it.id)).toList();
  Set<String> get bookmarkedIds => _bookmarkedIds;
  AppSettings get settings => _settings;
  bool get isLoading => _isLoading;
  bool get isSampleData => _isSampleData;
  String get sourceLabel => _sourceLabel;
  String? get errorMessage => _errorMessage;
  String get selectedPlatform => _selectedPlatform;

  List<String> get platforms => ['All', 'GitHub', 'Reddit', 'Facebook', 'Instagram', 'Web'];

  Future<void> loadData() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _settings = await _repository.getSettings();
      final result = await _repository.getSkillsFeed(_settings);
      final bookmarks = await _repository.getBookmarks();
      _items = result.items;
      _sourceLabel = result.sourceLabel;
      _isSampleData = result.isSampleData;
      _errorMessage = result.errorMessage;
      _bookmarkedIds = bookmarks;
    } catch (e) {
      _errorMessage = 'Failed to load skills: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> saveSettings(AppSettings newSettings) async {
    await _repository.saveSettings(newSettings);
    _settings = newSettings;
    await loadData();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void selectPlatform(String platform) {
    _selectedPlatform = platform;
    notifyListeners();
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

  List<SkillItem> _filterItems() {
    return _items.where((item) {
      final q = _searchQuery.toLowerCase();
      final matchesSearch = q.isEmpty ||
          item.title.toLowerCase().contains(q) ||
          item.summary.toLowerCase().contains(q) ||
          item.tags.any((t) => t.toLowerCase().contains(q));

      final matchesPlatform = _selectedPlatform == 'All' ||
          item.platform.toLowerCase().contains(_selectedPlatform.toLowerCase());

      return matchesSearch && matchesPlatform;
    }).toList();
  }
}
