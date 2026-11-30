import 'package:flutter/material.dart';
import '../../../../data/models/skill_item.dart';
import '../../../../data/repositories/skills_repository.dart';

class FeedViewModel extends ChangeNotifier {
  final SkillsRepository _repository;

  List<SkillItem> _items = [];
  Set<String> _bookmarkedIds = {};
  String _searchQuery = '';
  String _selectedPlatform = 'All';
  bool _isLoading = false;
  String? _errorMessage;

  FeedViewModel(this._repository) {
    loadData();
  }

  List<SkillItem> get items => _filterItems();
  List<SkillItem> get bookmarkedItems => _items.where((it) => _bookmarkedIds.contains(it.id)).toList();
  Set<String> get bookmarkedIds => _bookmarkedIds;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String get selectedPlatform => _selectedPlatform;

  List<String> get platforms => ['All', 'GitHub', 'Reddit', 'Facebook', 'Instagram', 'Web'];

  Future<void> loadData() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final results = await _repository.getSkillsFeed();
      final bookmarks = await _repository.getBookmarks();
      _items = results;
      _bookmarkedIds = bookmarks;
    } catch (e) {
      _errorMessage = 'Failed to load skills: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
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
      final matchesSearch = _searchQuery.isEmpty ||
          item.title.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          item.summary.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          item.tags.any((t) => t.toLowerCase().contains(_searchQuery.toLowerCase()));

      final matchesPlatform = _selectedPlatform == 'All' ||
          item.platform.toLowerCase().contains(_selectedPlatform.toLowerCase());

      return matchesSearch && matchesPlatform;
    }).toList();
  }
}
