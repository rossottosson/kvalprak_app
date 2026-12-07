// test/error_paths_test.dart
// Provkör felvägarna: inget nät, server som inte svarar, utgången session,
// misslyckade ändringar i Att göra samt att data töms vid utloggning.
// Servern ersätts av en låtsasserver, så inget riktigt anrop görs.

import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kvalprak_app/action_select_screen.dart';
import 'package:kvalprak_app/login_screen.dart';
import 'package:kvalprak_app/models/todo_models.dart';
import 'package:kvalprak_app/providers/checklist_provider.dart';
import 'package:kvalprak_app/providers/document_provider.dart';
import 'package:kvalprak_app/providers/todo_provider.dart';
import 'package:kvalprak_app/screens/clinic_selection_screen.dart';
import 'package:kvalprak_app/screens/todo_lists_screen.dart';
import 'package:kvalprak_app/services/api_service.dart';
import 'package:kvalprak_app/services/exceptions.dart';

final _url = Uri.parse('https://test.orna.vardna.se/api/todolist/lists');
const _listsBody = '{"lists":[{"id":"l1","name":"Lista A"},{"id":"l2","name":"Lista B"}]}';

http.Response _json(String body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(body), status, headers: {'content-type': 'application/json'});

// Låtsasserver. `refreshOk` styr om sessionen går att förnya, `validToken`
// vilken nyckel servern godtar, och `onRequest` kan ta över enskilda anrop.
class _Server {
  bool refreshOk = true;
  String validToken = 'ny';
  int refreshCalls = 0;
  final List<String> log = [];
  FutureOr<http.Response?> Function(http.Request r)? onRequest;

  MockClient get client => MockClient((r) async {
        log.add('${r.method} ${r.url.path}');
        if (r.url.path == '/api/auth/refresh') {
          refreshCalls++;
          await Future<void>.delayed(const Duration(milliseconds: 10));
          return refreshOk ? _json('{"token":"ny","refresh_token":"r2"}') : _json('{}', 401);
        }
        if (r.headers['Authorization'] != 'Bearer $validToken') return _json('{}', 401);
        final custom = await onRequest?.call(r);
        if (custom != null) return custom;
        if (r.url.path == '/api/todolist/lists') return _json(_listsBody);
        if (r.url.path.startsWith('/api/todolist/items/')) return _json('{"items":[]}');
        return _json('{"success":true}');
      });
}

Future<T> _with<T>(_Server s, Future<T> Function() body) => http.runWithClient(body, () => s.client);

Widget _app(Widget home, {TodoProvider? todo, ChecklistProvider? checklist, DocumentProvider? document}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: checklist ?? ChecklistProvider()),
      ChangeNotifierProvider.value(value: document ?? DocumentProvider()),
      ChangeNotifierProvider.value(value: todo ?? TodoProvider()),
    ],
    child: MaterialApp(home: home),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // En inloggad användare vars nyckel ("gammal") har hunnit löpa ut.
    FlutterSecureStorage.setMockInitialValues({
      'jwt_token': 'gammal',
      'refresh_token': 'r1',
      'user_email': 'test@example.com',
      'remember_me': 'true',
    });
    SharedPreferences.setMockInitialValues({'clinicSubdomain': 'test', 'clinicName': 'Testklinik'});
  });

  group('Nätverksfel i ApiService', () {
    test('inget nät ger ett tydligt felmeddelande', () async {
      final s = _Server()
        ..validToken = 'gammal'
        ..onRequest = (_) => throw http.ClientException('Failed host lookup');
      await _with(s, () async {
        await expectLater(ApiService().get(_url), throwsA(isA<NetworkException>()));
        await expectLater(ApiService().post(_url, body: {'a': 1}), throwsA(isA<NetworkException>()));
        await expectLater(ApiService().put(_url, body: {'a': 1}), throwsA(isA<NetworkException>()));
        await expectLater(ApiService().delete(_url), throwsA(isA<NetworkException>()));
        await expectLater(ApiService().getFile(_url), throwsA(isA<NetworkException>()));
      });
      expect(NetworkException().toString(), startsWith('Kunde inte nå servern'));
    });

    testWidgets('server som aldrig svarar avbryts efter 30 sekunder', (tester) async {
      final s = _Server()
        ..validToken = 'gammal'
        ..onRequest = (_) => Completer<http.Response>().future;
      Object? error;
      var done = false;
      await _with(s, () async {
        unawaited(ApiService().get(_url).then<void>((_) {
          done = true;
        }, onError: (Object e) {
          error = e;
          done = true;
        }));
        await tester.pump(const Duration(seconds: 29));
        expect(done, isFalse, reason: 'ska fortfarande vänta efter 29 s');
        await tester.pump(const Duration(seconds: 2));
      });
      expect(error, isA<NetworkException>());
    });

    testWidgets('bilaga som aldrig kommer avbryts efter 60 sekunder', (tester) async {
      final s = _Server()
        ..validToken = 'gammal'
        ..onRequest = (_) => Completer<http.Response>().future;
      Object? error;
      await _with(s, () async {
        unawaited(ApiService().getFile(_url).then<void>((_) {}, onError: (Object e) {
          error = e;
        }));
        await tester.pump(const Duration(seconds: 59));
        expect(error, isNull);
        await tester.pump(const Duration(seconds: 2));
      });
      expect(error, isA<NetworkException>());
    });
  });

  group('Utgången session i ApiService', () {
    test('förnyas osynligt och anropet görs om', () async {
      final s = _Server();
      final response = await _with(s, () => ApiService().get(_url));
      expect(response.statusCode, 200);
      expect(s.refreshCalls, 1);
      expect(s.log, ['GET /api/todolist/lists', 'POST /api/auth/refresh', 'GET /api/todolist/lists']);
    });

    test('går den inte att förnya kastas SessionExpiredException', () async {
      final s = _Server()..refreshOk = false;
      await _with(s, () async {
        await expectLater(ApiService().get(_url), throwsA(isA<SessionExpiredException>()));
        await expectLater(ApiService().delete(_url), throwsA(isA<SessionExpiredException>()));
      });
    });

    test('nekas även den nya nyckeln kastas SessionExpiredException', () async {
      final s = _Server()..validToken = 'ingen';
      await _with(s, () => expectLater(ApiService().get(_url), throwsA(isA<SessionExpiredException>())));
      expect(s.refreshCalls, 1);
    });

    test('flera samtidiga anrop delar på en förnyelse', () async {
      final s = _Server();
      final responses = await _with(
        s,
        () => Future.wait([ApiService().get(_url), ApiService().get(_url), ApiService().get(_url)]),
      );
      expect(responses.map((r) => r.statusCode), everyElement(200));
      expect(s.refreshCalls, 1);
    });
  });

  group('Bilagor', () {
    final fileUrl = Uri.parse('https://test.orna.vardna.se/files/abc.docx');

    test('hämtas efter att sessionen förnyats, trots att svaret inte är JSON', () async {
      final s = _Server()..onRequest = (_) => http.Response.bytes([80, 75, 3, 4], 200);
      final response = await _with(s, () => ApiService().getFile(fileUrl));
      expect(response.bodyBytes, [80, 75, 3, 4]);
      expect(s.refreshCalls, 1);
    });

    test('utgången session som inte går att förnya leder till inloggningen', () async {
      final s = _Server()..refreshOk = false;
      await _with(s, () => expectLater(ApiService().getFile(fileUrl), throwsA(isA<SessionExpiredException>())));
    });
  });

  group('Ändringar i Att göra (TodoProvider)', () {
    test('nätverksfel ger false i stället för krasch, för alla ändringar', () async {
      final s = _Server()..validToken = 'gammal';
      await _with(s, () async {
        final p = TodoProvider();
        await p.fetchLists();
        await p.fetchItems('l1');
        expect(p.lists, hasLength(2));

        s.onRequest = (_) => throw http.ClientException('Connection closed');
        expect(await p.createList(name: 'X'), isFalse);
        expect(await p.updateList(id: 'l1', name: 'X'), isFalse);
        expect(await p.deleteList('l1'), isFalse);
        expect(await p.createItem(name: 'X'), isFalse);
        expect(await p.updateItem(id: 'i1', name: 'X'), isFalse);
        expect(await p.deleteItem('i1'), isFalse);
        expect(await p.archiveItem('i1'), isFalse);
        expect(await p.unarchiveItem('i1'), isFalse);
        expect(p.lists, hasLength(2), reason: 'inget ska ha tagits bort lokalt');
      });
    });

    test('utgången session skickas vidare till skärmen', () async {
      final s = _Server()..refreshOk = false;
      await _with(s, () async {
        final p = TodoProvider();
        await expectLater(p.deleteList('l1'), throwsA(isA<SessionExpiredException>()));
        await expectLater(p.createList(name: 'X'), throwsA(isA<SessionExpiredException>()));
        await expectLater(p.archiveItem('i1'), throwsA(isA<SessionExpiredException>()));
      });
    });

    test('hämtning utan nät sparar det tydliga felmeddelandet', () async {
      final s = _Server()
        ..validToken = 'gammal'
        ..onRequest = (_) => throw http.ClientException('offline');
      await _with(s, () async {
        final p = TodoProvider();
        await p.fetchLists();
        expect(p.listsError, startsWith('Kunde inte nå servern'));
        expect(p.isLoadingLists, isFalse);
      });
    });
  });

  group('Skärmen Att göra', () {
    testWidgets('visar felmeddelande när servern inte går att nå', (tester) async {
      final s = _Server()
        ..validToken = 'gammal'
        ..onRequest = (_) => throw http.ClientException('offline');
      await _with(s, () async {
        await tester.pumpWidget(_app(const TodoListsScreen()));
        await tester.pumpAndSettle();
      });
      expect(find.textContaining('Kunde inte nå servern'), findsOneWidget);
    });

    testWidgets('visar röd ruta när en lista inte går att radera', (tester) async {
      final s = _Server()..validToken = 'gammal';
      await _with(s, () async {
        await tester.pumpWidget(_app(const TodoListsScreen()));
        await tester.pumpAndSettle();
        expect(find.text('Lista A'), findsOneWidget);

        s.onRequest = (r) => r.method == 'DELETE' ? throw http.ClientException('offline') : null;
        await tester.tap(find.byType(PopupMenuButton<String>).first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Radera'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(TextButton, 'Radera'));
        await tester.pumpAndSettle();
      });
      expect(find.text('Kunde inte radera listan.'), findsOneWidget);
      expect(find.text('Lista A'), findsOneWidget, reason: 'listan ska stå kvar');
    });

    testWidgets('visar röd ruta när en ny lista inte går att skapa', (tester) async {
      final s = _Server()..validToken = 'gammal';
      await _with(s, () async {
        await tester.pumpWidget(_app(const TodoListsScreen()));
        await tester.pumpAndSettle();

        s.onRequest = (r) => r.method == 'POST' ? throw http.ClientException('offline') : null;
        await tester.tap(find.text('Ny lista'));
        await tester.pumpAndSettle();
        await tester.enterText(find.widgetWithText(TextFormField, 'Namn *'), 'Min lista');
        await tester.tap(find.text('Skapa'));
        await tester.pumpAndSettle();
      });
      expect(find.text('Kunde inte skapa listan.'), findsOneWidget);
    });

    testWidgets('utgången session leder till inloggningsskärmen', (tester) async {
      final s = _Server()..refreshOk = false;
      await _with(s, () async {
        await tester.pumpWidget(_app(const TodoListsScreen()));
        await tester.pumpAndSettle();
      });
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(TodoListsScreen), findsNothing);
    });
  });

  group('Utloggning', () {
    testWidgets('tömmer hämtad data och går till klinikvalet', (tester) async {
      final s = _Server()..validToken = 'gammal';
      final todo = TodoProvider();
      // Samma skärmstorlek som en iPhone, så att hemskärmen får plats.
      tester.view.physicalSize = const Size(1206, 2622);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      await _with(s, () async {
        await tester.pumpWidget(_app(const ActionSelectScreen(), todo: todo));
        await todo.fetchLists();
        await tester.pumpAndSettle();
        expect(todo.lists, hasLength(2));

        await tester.tap(find.byIcon(Icons.logout_rounded));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(TextButton, 'Byt klinik'));
        await tester.pumpAndSettle();
      });
      expect(todo.lists, isEmpty);
      expect(find.byType(ClinicSelectionScreen), findsOneWidget);
      expect(await const FlutterSecureStorage().read(key: 'refresh_token'), isNull);
    });

    test('reset tömmer alla tre providers', () async {
      final s = _Server()..validToken = 'gammal';
      await _with(s, () async {
        final todo = TodoProvider();
        await todo.fetchLists();
        await todo.fetchOverview(TodoOverviewType.pending);
        todo.reset();
        expect(todo.lists, isEmpty);
        expect(todo.items, isEmpty);
        expect(todo.searchResults, isEmpty);
        expect(todo.listsError, isNull);

        final checklist = ChecklistProvider()..reset();
        expect(checklist.checklists, isEmpty);
        expect(checklist.currentPageData, isNull);
        expect(checklist.error, isNull);

        final document = DocumentProvider()..reset();
        expect(document.mainMenus, isEmpty);
        expect(document.documentDetail, isNull);
        expect(document.error, isNull);
      });
    });
  });
}
