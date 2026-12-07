// lib/providers/todo_provider.dart

import 'package:flutter/foundation.dart';
import 'package:kvalprak_app/models/todo_models.dart';
import 'package:kvalprak_app/services/todolist_service.dart';
import 'package:kvalprak_app/services/exceptions.dart';

class TodoProvider with ChangeNotifier {
  final TodolistService _service = TodolistService();

  // ---------- Listor ----------
  List<TodoList> _lists = [];
  List<TodoList> get lists => List.unmodifiable(_lists);

  bool _isLoadingLists = false;
  bool get isLoadingLists => _isLoadingLists;

  String? _listsError;
  String? get listsError => _listsError;

  // ---------- Items för den lista som visas just nu ----------
  List<TodoItem> _items = [];
  List<TodoItem> get items => List.unmodifiable(_items);

  bool _isLoadingItems = false;
  bool get isLoadingItems => _isLoadingItems;

  String? _itemsError;
  String? get itemsError => _itemsError;

  String? _currentListId;

  // ---------- Arkiverade uppgifter i den lista som visas ----------
  List<TodoItem> _archivedItems = [];
  List<TodoItem> get archivedItems => List.unmodifiable(_archivedItems);

  bool _isLoadingArchived = false;
  bool get isLoadingArchived => _isLoadingArchived;

  String? _archivedError;
  String? get archivedError => _archivedError;

  // ---------- Uppgiftsöversikt (öppna / försenade / avklarade, tvärs alla listor) ----------
  final Map<TodoOverviewType, List<TodoItem>> _overviews = {
    TodoOverviewType.pending: [],
    TodoOverviewType.overdue: [],
    TodoOverviewType.completed: [],
  };
  final Map<TodoOverviewType, bool> _overviewLoading = {};
  final Map<TodoOverviewType, String?> _overviewError = {};

  List<TodoItem> overviewItems(TodoOverviewType t) => List.unmodifiable(_overviews[t] ?? const []);
  bool overviewLoading(TodoOverviewType t) => _overviewLoading[t] ?? false;
  String? overviewError(TodoOverviewType t) => _overviewError[t];

  // ---------- Sök ----------
  List<TodoItem> _searchResults = [];
  List<TodoItem> get searchResults => List.unmodifiable(_searchResults);

  bool _isSearching = false;
  bool get isSearching => _isSearching;

  String? _searchError;
  String? get searchError => _searchError;

  // Ändringar (skapa, spara, radera ...) ska aldrig krascha tyst. Går anropet
  // inte fram returneras false så att skärmen visar ett felmeddelande.
  // Utgången session skickas vidare så att användaren hamnar på inloggningen.
  Future<bool> _guard(Future<bool> Function() action) async {
    try {
      return await action();
    } on SessionExpiredException {
      rethrow;
    } catch (e) {
      debugPrint('Ändringen kunde inte genomföras: $e');
      return false;
    }
  }

  // Tömmer allt som hämtats, så att inget ligger kvar till nästa användare.
  void reset() {
    _lists = [];
    _listsError = null;
    _items = [];
    _itemsError = null;
    _currentListId = null;
    _archivedItems = [];
    _archivedError = null;
    for (final t in TodoOverviewType.values) {
      _overviews[t] = [];
    }
    _overviewLoading.clear();
    _overviewError.clear();
    _searchResults = [];
    _searchError = null;
    _isSearching = false;
    _openCount.clear();
    _doneCount.clear();
    notifyListeners();
  }

  // ================= LISTOR =================

  Future<void> fetchLists() async {
    _isLoadingLists = true;
    _listsError = null;
    notifyListeners();

    try {
      _lists = await _service.getLists();
    } catch (e) {
      _listsError = e.toString();
      if (e is SessionExpiredException) rethrow;
    } finally {
      _isLoadingLists = false;
      notifyListeners();
    }
  }

  Future<bool> createList({
    required String name,
    String description = '',
    String? finishDate,
    String repeatType = 'none',
    String? repeatValue,
  }) async {
    final success = await _guard(() => _service.createList(
      name: name,
      description: description,
      finishDate: finishDate,
      repeatType: repeatType,
      repeatValue: repeatValue,
    ));
    if (success) await fetchLists();
    return success;
  }

  Future<bool> updateList({
    required String id,
    required String name,
    String description = '',
    String? finishDate,
    String repeatType = 'none',
    String? repeatValue,
  }) async {
    final success = await _guard(() => _service.updateList(
      id: id,
      name: name,
      description: description,
      finishDate: finishDate,
      repeatType: repeatType,
      repeatValue: repeatValue,
    ));
    if (success) await fetchLists();
    return success;
  }

  Future<bool> deleteList(String id) async {
    final success = await _guard(() => _service.deleteList(id));
    if (success) {
      _lists.removeWhere((l) => l.id == id);
      notifyListeners();
    }
    return success;
  }

  // ================= ITEMS =================

  Future<void> fetchItems(String listId) async {
    _isLoadingItems = true;
    _itemsError = null;
    _currentListId = listId;
    _items = [];
    notifyListeners();

    try {
      _items = await _service.getItems(listId);
    } catch (e) {
      _itemsError = e.toString();
      if (e is SessionExpiredException) rethrow;
    } finally {
      _isLoadingItems = false;
      notifyListeners();
    }
  }

  Future<bool> createItem({
    required String name,
    String description = '',
    String? finishDate,
    String priority = 'medium',
    String status = 'not_started',
    String comments = '',
    String? responsibleUserId,
  }) async {
    if (_currentListId == null) return false;
    final success = await _guard(() => _service.createItem(
      listId: _currentListId!,
      name: name,
      description: description,
      finishDate: finishDate,
      priority: priority,
      status: status,
      comments: comments,
      responsibleUserId: responsibleUserId,
    ));
    if (success) await fetchItems(_currentListId!);
    return success;
  }

  Future<bool> updateItem({
    required String id,
    required String name,
    String description = '',
    String priority = 'medium',
    String status = 'not_started',
    String comments = '',
    String? finishDate,
    String? responsibleUserId,
  }) async {
    final success = await _guard(() => _service.updateItem(
      id: id,
      name: name,
      description: description,
      priority: priority,
      status: status,
      comments: comments,
      finishDate: finishDate,
      responsibleUserId: responsibleUserId,
    ));
    if (success && _currentListId != null) await fetchItems(_currentListId!);
    return success;
  }

  Future<bool> deleteItem(String id) async {
    final success = await _guard(() => _service.deleteItem(id));
    if (success) {
      _items.removeWhere((i) => i.id == id);
      notifyListeners();
    }
    return success;
  }

  Future<bool> archiveItem(String id) async {
    final success = await _guard(() => _service.archiveItem(id));
    if (success) {
      // Arkiverade items ska inte visas bland de aktiva.
      _items.removeWhere((i) => i.id == id);
      notifyListeners();
      if (_currentListId != null) await fetchArchivedItems(_currentListId!);
    }
    return success;
  }

  Future<void> fetchArchivedItems(String listId) async {
    _isLoadingArchived = true;
    _archivedError = null;
    notifyListeners();

    try {
      _archivedItems = await _service.getArchivedItems(listId);
    } catch (e) {
      _archivedError = e.toString();
      if (e is SessionExpiredException) rethrow;
    } finally {
      _isLoadingArchived = false;
      notifyListeners();
    }
  }

  // Återställer en arkiverad uppgift så den dyker upp bland de aktiva igen.
  Future<bool> unarchiveItem(String id) async {
    final success = await _guard(() => _service.unarchiveItem(id));
    if (success) {
      _archivedItems.removeWhere((i) => i.id == id);
      notifyListeners();
      if (_currentListId != null) await fetchItems(_currentListId!);
    }
    return success;
  }

  // Bockar i/ur en uppgift. Uppdaterar lokalt direkt för snabb respons och
  // återställer om anropet misslyckas.
  Future<bool> toggleChecked(String id, bool isChecked) async {
    final index = _items.indexWhere((i) => i.id == id);
    if (index == -1) return false;

    final previous = _items[index];
    _items[index] = previous.copyWith(isChecked: isChecked);
    notifyListeners();

    try {
      final success = await _service.setItemChecked(id, isChecked);
      if (!success) {
        _items[index] = previous; // Återställ vid fel
        notifyListeners();
      }
      return success;
    } catch (e) {
      _items[index] = previous; // Återställ vid fel/exception
      notifyListeners();
      if (e is SessionExpiredException) rethrow;
      return false;
    }
  }

  void clearItems() {
    _items = [];
    _currentListId = null;
    _itemsError = null;
    notifyListeners();
  }

  // ---------- Statistik per lista (för progressbaren) ----------
  final Map<String, int> _openCount = {};
  final Map<String, int> _doneCount = {};

  int openCountFor(String listId) => _openCount[listId] ?? 0;
  int doneCountFor(String listId) => _doneCount[listId] ?? 0;
  int totalCountFor(String listId) => openCountFor(listId) + doneCountFor(listId);

  // Andel klara uppgifter i listan, 0.0-1.0. Null om listan saknar uppgifter.
  double? progressFor(String listId) {
    final total = totalCountFor(listId);
    if (total == 0) return null;
    return doneCountFor(listId) / total;
  }

  // Hämtar öppna och avklarade uppgifter över alla listor och räknar per lista.
  Future<void> fetchListStats() async {
    try {
      final pending = await _service.getPendingItems();
      final completed = await _service.getCompletedItems();

      _openCount.clear();
      _doneCount.clear();
      for (final i in pending) {
        _openCount[i.todoListId] = (_openCount[i.todoListId] ?? 0) + 1;
      }
      for (final i in completed) {
        _doneCount[i.todoListId] = (_doneCount[i.todoListId] ?? 0) + 1;
      }
      notifyListeners();
    } catch (e) {
      // Statistiken är extra information - misslyckas den ska listorna ändå visas.
      debugPrint('Kunde inte hämta statistik per lista: $e');
    }
  }

  // ================= UPPGIFTSÖVERSIKT =================

  Future<void> fetchOverview(TodoOverviewType t) async {
    _overviewLoading[t] = true;
    _overviewError[t] = null;
    notifyListeners();

    try {
      switch (t) {
        case TodoOverviewType.pending:
          _overviews[t] = await _service.getPendingItems();
          break;
        case TodoOverviewType.overdue:
          _overviews[t] = await _service.getOverdueItems();
          break;
        case TodoOverviewType.completed:
          _overviews[t] = await _service.getCompletedItems();
          break;
      }
    } catch (e) {
      _overviewError[t] = e.toString();
      if (e is SessionExpiredException) rethrow;
    } finally {
      _overviewLoading[t] = false;
      notifyListeners();
    }
  }

  // Bockar av en uppgift från översikten. Tar bort den ur öppna- och försenade-
  // listorna när servern bekräftat (skärmen sköter utfasnings-animationen innan).
  Future<bool> completeOverviewItem(String id) async {
    try {
      final success = await _service.setItemChecked(id, true);
      if (success) {
        _overviews[TodoOverviewType.pending]?.removeWhere((i) => i.id == id);
        _overviews[TodoOverviewType.overdue]?.removeWhere((i) => i.id == id);
        notifyListeners();
      }
      return success;
    } catch (e) {
      if (e is SessionExpiredException) rethrow;
      return false;
    }
  }

  // ================= SÖK =================

  Future<void> searchItems(String query, {String? status, String? priority}) async {
    if (query.trim().isEmpty) {
      _searchResults = [];
      _isSearching = false;
      _searchError = null;
      notifyListeners();
      return;
    }

    _isSearching = true;
    _searchError = null;
    notifyListeners();

    try {
      _searchResults = await _service.searchItems(
        query.trim(),
        status: status,
        priority: priority,
      );
    } catch (e) {
      _searchError = e.toString();
      if (e is SessionExpiredException) rethrow;
    } finally {
      _isSearching = false;
      notifyListeners();
    }
  }

  void clearSearch() {
    _searchResults = [];
    _searchError = null;
    _isSearching = false;
    notifyListeners();
  }

  // Hjälpare: hittar en listas namn utifrån dess id (om listorna är laddade).
  String? listNameFor(String listId) {
    for (final list in _lists) {
      if (list.id == listId) return list.name;
    }
    return null;
  }
}
