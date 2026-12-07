// test/todo_models_test.dart
// Testar att svar från todolist-API:et tolkas korrekt.
// Exempeldatan är hämtad från riktiga svar mot playground-servern.

import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:kvalprak_app/models/todo_models.dart';
import 'package:kvalprak_app/models/clinic_user.dart';

void main() {
  group('TodoList.fromJson', () {
    test('tolkar en lista från /todolist/lists', () {
      final json = jsonDecode('''
      {
        "id": "68895f53-5a39-450f-b845-abc9d379bfd3",
        "name": "Certifiering",
        "description": "Alla aktiviteter för ett Certifieringsprojekt",
        "us_id": null,
        "repeat_type": "none",
        "repeat_value": null,
        "finish_date": null,
        "created_date": "2026-07-29 13:17:18",
        "updated_date": "2026-07-29 13:19:11"
      }''');

      final list = TodoList.fromJson(json);

      expect(list.id, '68895f53-5a39-450f-b845-abc9d379bfd3');
      expect(list.name, 'Certifiering');
      expect(list.repeatType, 'none');
      expect(list.finishDate, isNull);
    });

    test('ger rimliga standardvärden när fält saknas', () {
      final list = TodoList.fromJson({});
      expect(list.id, '');
      expect(list.name, 'Namnlös lista');
      expect(list.description, '');
    });
  });

  group('TodoItem.fromJson', () {
    test('tolkar en uppgift från /list/{id}/items', () {
      final json = jsonDecode('''
      {
        "id": "025debe8-a3a0-4fe2-828b-befb60714089",
        "todo_list_id": "68895f53-5a39-450f-b845-abc9d379bfd3",
        "name": "Kemikaliehantering inkl. kemikalielista",
        "description": "Lista och säker hantering av kemikalier",
        "responsible_user_id": null,
        "finish_date": null,
        "priority": "medium",
        "status": "not_started",
        "is_checked": true,
        "checked_date": "2026-07-29 14:28:19",
        "comments": "",
        "connected_page_id": null,
        "connected_type": null
      }''');

      final item = TodoItem.fromJson(json);

      expect(item.id, '025debe8-a3a0-4fe2-828b-befb60714089');
      expect(item.name, 'Kemikaliehantering inkl. kemikalielista');
      expect(item.priority, 'medium');
      expect(item.isChecked, isTrue);
      expect(item.responsibleUserId, isNull);
    });

    // Servern har skickat is_checked både som bool och som sträng.
    test('tolkar is_checked oavsett format', () {
      expect(TodoItem.fromJson({'is_checked': true}).isChecked, isTrue);
      expect(TodoItem.fromJson({'is_checked': false}).isChecked, isFalse);
      expect(TodoItem.fromJson({'is_checked': '1'}).isChecked, isTrue);
      expect(TodoItem.fromJson({'is_checked': '0'}).isChecked, isFalse);
      expect(TodoItem.fromJson({'is_checked': 'true'}).isChecked, isTrue);
      expect(TodoItem.fromJson({'is_checked': 1}).isChecked, isTrue);
      expect(TodoItem.fromJson({}).isChecked, isFalse);
    });
  });

  group('TodoItem.isOverdue', () {
    final now = DateTime(2026, 8, 19);

    TodoItem item({String? finishDate, bool checked = false}) => TodoItem.fromJson({
          'id': 'x',
          'finish_date': finishDate,
          'is_checked': checked,
        });

    test('gårdagens datum är försenat', () {
      expect(item(finishDate: '2026-08-18').isOverdue(now: now), isTrue);
    });

    test('dagens datum är inte försenat', () {
      expect(item(finishDate: '2026-08-19').isOverdue(now: now), isFalse);
    });

    test('framtida datum är inte försenat', () {
      expect(item(finishDate: '2026-09-01').isOverdue(now: now), isFalse);
    });

    test('avbockad uppgift är aldrig försenad', () {
      expect(item(finishDate: '2020-01-01', checked: true).isOverdue(now: now), isFalse);
    });

    test('utan datum är inget försenat', () {
      expect(item(finishDate: null).isOverdue(now: now), isFalse);
      expect(item(finishDate: '').isOverdue(now: now), isFalse);
    });

    test('trasigt datum kraschar inte', () {
      expect(item(finishDate: 'inte-ett-datum').isOverdue(now: now), isFalse);
    });
  });

  group('TodoConnection.fromJson', () {
    test('läser koppling som ligger under "connection"', () {
      final json = jsonDecode('''
      {
        "success": true,
        "connection": {
          "connected_page_id": "3ece2795-2a5c-444d-89c1-bf666ab87a55",
          "connected_type": "checklist"
        }
      }''');

      final conn = TodoConnection.fromJson(json);
      expect(conn.hasConnection, isTrue);
      expect(conn.connectedType, 'checklist');
      expect(conn.connectedPageId, '3ece2795-2a5c-444d-89c1-bf666ab87a55');
    });

    test('tom koppling räknas som ingen koppling', () {
      final json = jsonDecode('''
      {
        "success": true,
        "connection": {"connected_page_id": null, "connected_type": null},
        "message": "No connections found for this item"
      }''');

      expect(TodoConnection.fromJson(json).hasConnection, isFalse);
    });

    // Servern har tidigare lagt fälten direkt i roten.
    test('klarar även platt struktur', () {
      final conn = TodoConnection.fromJson({
        'connected_page_id': 'abc',
        'connected_type': 'document',
      });
      expect(conn.hasConnection, isTrue);
      expect(conn.connectedType, 'document');
    });
  });

  group('ClinicUser.fromJson', () {
    test('tolkar en användare från /users', () {
      final user = ClinicUser.fromJson(jsonDecode('''
      {
        "user_id": "f9945c35-f57c-4bdf-8f65-a686b7c08ae6",
        "name": "Amgad Naiem",
        "email": "amgad@optomatica.com",
        "position": ""
      }'''));

      expect(user.userId, 'f9945c35-f57c-4bdf-8f65-a686b7c08ae6');
      expect(user.name, 'Amgad Naiem');
      expect(user.displayName, 'Amgad Naiem (amgad@optomatica.com)');
    });

    test('visar bara namnet om e-post saknas', () {
      final user = ClinicUser.fromJson({'user_id': '1', 'name': 'Anna'});
      expect(user.displayName, 'Anna');
    });
  });

  group('Etiketter matchar webbapplikationen', () {
    test('statusar heter samma som i webben', () {
      expect(TodoLabels.statusLabel('not_started'), 'Ej startad');
      expect(TodoLabels.statusLabel('in_progress'), 'Pågår');
      expect(TodoLabels.statusLabel('waiting'), 'Väntar');
      expect(TodoLabels.statusLabel('clear'), 'Klar');
      expect(TodoLabels.statusLabel('approved'), 'Godkänd');
    });

    test('prioriteter heter samma som i webben', () {
      expect(TodoLabels.priorityLabel('high'), 'Hög');
      expect(TodoLabels.priorityLabel('medium'), 'Medel');
      expect(TodoLabels.priorityLabel('low'), 'Låg');
    });

    test('okänt värde visas som det är i stället för att krascha', () {
      expect(TodoLabels.statusLabel('nagot_nytt'), 'nagot_nytt');
    });

    // Verifierat mot servern: andra värden faller tillbaka till 'none'.
    test('upprepningsvärdena är de servern accepterar', () {
      expect(TodoLabels.repeatTypes.keys.toSet(),
          {'none', 'daily', 'weekly', 'monthly', 'yearly'});
    });
  });
}
