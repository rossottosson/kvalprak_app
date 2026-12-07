// test/todo_filter_test.dart
// Testar filtreringen bakom flikarna (Mina uppgifter / Alla / Försenade)
// och statusknapparna i en lista.

import 'package:flutter_test/flutter_test.dart';
import 'package:kvalprak_app/models/todo_models.dart';

void main() {
  final now = DateTime(2026, 8, 19);
  const meId = 'user-me';
  const otherId = 'user-annan';

  TodoItem item(
    String name, {
    String? responsible,
    String status = 'not_started',
    String? finishDate,
    bool checked = false,
  }) =>
      TodoItem.fromJson({
        'id': name,
        'name': name,
        'responsible_user_id': responsible,
        'status': status,
        'finish_date': finishDate,
        'is_checked': checked,
      });

  final allItems = [
    item('min-öppna', responsible: meId, status: 'in_progress'),
    item('min-försenade', responsible: meId, finishDate: '2026-08-01'),
    item('annans', responsible: otherId, status: 'waiting'),
    item('utan-ansvarig'),
    item('försenad-annans', responsible: otherId, finishDate: '2026-07-01'),
    item('klar-gammal', finishDate: '2026-01-01', checked: true),
  ];

  List<String> namesOf(List<TodoItem> items) => items.map((i) => i.name).toList();

  group('Fliken "Mina uppgifter"', () {
    test('visar bara uppgifter där jag är ansvarig', () {
      final result = TodoItemFilter.apply(
        allItems,
        tabIndex: TodoItemFilter.tabMine,
        myUserId: meId,
        now: now,
      );
      expect(namesOf(result), ['min-öppna', 'min-försenade']);
    });

    test('visar inget om vi inte vet vem som är inloggad', () {
      final result = TodoItemFilter.apply(
        allItems,
        tabIndex: TodoItemFilter.tabMine,
        myUserId: null,
        now: now,
      );
      expect(result, isEmpty);
    });
  });

  group('Fliken "Alla"', () {
    test('visar alla uppgifter', () {
      final result = TodoItemFilter.apply(
        allItems,
        tabIndex: TodoItemFilter.tabAll,
        myUserId: meId,
        now: now,
      );
      expect(result.length, allItems.length);
    });
  });

  group('Fliken "Försenade"', () {
    test('visar alla försenade oavsett ansvarig', () {
      final result = TodoItemFilter.apply(
        allItems,
        tabIndex: TodoItemFilter.tabOverdue,
        myUserId: meId,
        now: now,
      );
      expect(namesOf(result), ['min-försenade', 'försenad-annans']);
    });

    test('tar inte med avbockade även om datumet passerat', () {
      final result = TodoItemFilter.apply(
        allItems,
        tabIndex: TodoItemFilter.tabOverdue,
        myUserId: meId,
        now: now,
      );
      expect(namesOf(result), isNot(contains('klar-gammal')));
    });
  });

  group('Sortering', () {
    test('avklarade uppgifter hamnar sist, som i webben', () {
      final blandat = [
        item('klar-1', checked: true),
        item('öppen-1'),
        item('klar-2', checked: true),
        item('öppen-2'),
      ];
      final result = TodoItemFilter.apply(
        blandat,
        tabIndex: TodoItemFilter.tabAll,
        myUserId: meId,
        now: now,
      );
      expect(namesOf(result), ['öppen-1', 'öppen-2', 'klar-1', 'klar-2']);
    });

    test('ordningen inom grupperna behålls', () {
      final blandat = [
        item('b'),
        item('a'),
        item('c', checked: true),
      ];
      final result = TodoItemFilter.apply(
        blandat,
        tabIndex: TodoItemFilter.tabAll,
        myUserId: meId,
        now: now,
      );
      expect(namesOf(result), ['b', 'a', 'c']);
    });
  });

  group('Statusfiltret', () {
    test('filtrerar på vald status', () {
      final result = TodoItemFilter.apply(
        allItems,
        tabIndex: TodoItemFilter.tabAll,
        myUserId: meId,
        status: 'waiting',
        now: now,
      );
      expect(namesOf(result), ['annans']);
    });

    test('"all" släpper igenom allt', () {
      final result = TodoItemFilter.apply(
        allItems,
        tabIndex: TodoItemFilter.tabAll,
        myUserId: meId,
        status: 'all',
        now: now,
      );
      expect(result.length, allItems.length);
    });

    test('kombineras med flikvalet', () {
      final result = TodoItemFilter.apply(
        allItems,
        tabIndex: TodoItemFilter.tabMine,
        myUserId: meId,
        status: 'in_progress',
        now: now,
      );
      expect(namesOf(result), ['min-öppna']);
    });

    test('ger tom lista när inget matchar', () {
      final result = TodoItemFilter.apply(
        allItems,
        tabIndex: TodoItemFilter.tabMine,
        myUserId: meId,
        status: 'approved',
        now: now,
      );
      expect(result, isEmpty);
    });
  });
}
