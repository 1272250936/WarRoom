import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart' hide Tab;
import 'package:flutter_test/flutter_test.dart';
import 'package:warroom/data/backend.dart';
import 'package:warroom/data/store.dart';
import 'package:warroom/format.dart' as f;
import 'package:warroom/main.dart';
import 'package:warroom/notify.dart';
import 'package:warroom/screens/home.dart';
import 'package:warroom/screens/notes.dart';
import 'package:warroom/ui/kit.dart';
import 'package:warroom/ui_state.dart';
import 'fake.dart';

late FakeServer srv;
final dialled = <String>[];
Directory? dir;
Future<Store> open(WidgetTester t, String uid, {void Function(FakeServer)? before, bool again = false}) async {
  t.view.physicalSize = const Size(720, 1560);
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  ui.clear();
  if (!again) srv = FakeServer(uid);
  before?.call(srv);
  late Store s;
  await t.runAsync(() async {
    if (!again) dir = Directory.systemTemp.createTempSync('warroom');
    s = Store(srv, cacheDir: dir);
    await s.start();
  });
  await t.pumpWidget(StoreScope(store: s, child: WarRoom(key: UniqueKey(), home: const Start())));
  await t.pump();
  return s;
}

Future<void> wait(WidgetTester t) async {
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 200));
  }
}

Future<void> finish(WidgetTester t) async {
  hideToast();
  await t.pump(const Duration(seconds: 20));
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 20));
}

/// Lets the phone finish writing its saved copy.
Future<void> saved(WidgetTester t, String has) async {
  for (var i = 0; i < 200; i++) {
    final there = await t.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 25));
      try {
        return (await File('${dir!.path}/warroom-records.json').readAsString()).contains(has);
      } catch (_) {
        return false;
      }
    });
    await t.pump();
    if (there!) return;
  }
  fail('the saved copy has no $has');
}

Finder label(String x) => find.byWidgetPredicate((w) => w is Tap && w.label == x);
Future<void> tap(WidgetTester t, Finder x) async {
  await Scrollable.ensureVisible(t.element(x.first), alignment: .5);
  await t.pump(const Duration(milliseconds: 100));
  await t.tap(x.first);
  await wait(t);
}

/// The phone leaves the app for the call and comes back.
Future<void> away(WidgetTester t, {bool really = true}) async {
  for (final x in [AppLifecycleState.inactive, if (really) ...[AppLifecycleState.hidden, AppLifecycleState.paused, AppLifecycleState.hidden, AppLifecycleState.inactive], AppLifecycleState.resumed]) {
    t.binding.handleAppLifecycleStateChanged(x);
  }
  await wait(t);
}

Object? result(int i) => srv.db['marathon_contacts']![i]['result'];

void main() {
  setUpAll(loadFonts);
  setUp(() => f.now = () => DateTime(2026, 12, 24, 8));
  void page(WidgetTester t, Widget p) => unawaited(push(t.element(find.byType(Scaffold).first), p));

  testWidgets('everyone has the way to it on Home', (t) async {
    for (final u in ['u1', 'u2', 'u3', 'u4', 'u6', 'u7', 'u8']) {
      await t.pumpWidget(const SizedBox());
      await open(t, u);
      expect(find.byType(NotesShortcut, skipOffstage: false), findsOneWidget, reason: u);
    }
    await finish(t);
  });

  testWidgets('a to-do: added, ticked, undone, deleted', (t) async {
    final s = await open(t, 'u6');
    page(t, const NotesPage());
    await wait(t);
    expect(find.text('Nothing to do yet'), findsOneWidget);
    await tap(t, label('Add a to-do'));
    await tap(t, find.text('Save'));
    expect(srv.db['todos'], isEmpty);
    await t.enterText(find.byType(TextField).last, 'Print the passes');
    expect(find.text('No date'), findsOneWidget);
    await tap(t, find.text('Save'));
    expect(s.todos.single.title, 'Print the passes');
    expect(s.todos.single.due, null);
    hideToast();
    await wait(t);
    await tap(t, label('Done: Print the passes'));
    expect(s.todos.single.done, isTrue);
    expect(find.text('All done'), findsOneWidget);
    hideToast();
    await wait(t);
    await tap(t, label('Not done: Print the passes'));
    expect(s.todos.single.done, isFalse);
    hideToast();
    await wait(t);
    await tap(t, find.text('Print the passes'));
    await t.ensureVisible(find.text('Delete'));
    await tap(t, find.text('Delete'));
    await wait(t);
    await tap(t, find.text('Delete'));
    await wait(t);
    expect(s.todos, isEmpty);
    await finish(t);
  });

  testWidgets('a meeting: points on their own lines, and a point becomes a to-do', (t) async {
    final s = await open(t, 'u2');
    page(t, const NotesPage(meetings: true));
    await wait(t);
    await tap(t, label('Add a meeting'));
    await t.enterText(find.byType(TextField).at(0), 'Core team');
    await t.enterText(find.byType(TextField).last, '- Book the hall\n\n  Call the sponsors  ');
    await tap(t, find.text('Save'));
    await wait(t);
    final m = s.meetings.single;
    expect([m.title, ...m.points], ['Core team', 'Book the hall', 'Call the sponsors']);
    hideToast();
    await wait(t);
    await tap(t, find.text('Core team'));
    await wait(t);
    expect(find.text('Book the hall'), findsOneWidget);
    await tap(t, label('Make a to-do: Call the sponsors'));
    await tap(t, find.text('Save'));
    await wait(t);
    expect([s.todos.single.title, s.todos.single.meetingId], ['Call the sponsors', m.id]);
    hideToast();
    await wait(t);
    await t.ensureVisible(find.text('Delete this meeting'));
    await tap(t, find.text('Delete this meeting'));
    await tap(t, find.text('Delete'));
    await wait(t);
    expect(s.meetings, isEmpty);
    expect(s.todos.single.meetingId, null);
    await finish(t);
  });

  testWidgets('only one\'s own are there, the nearest date first, with reminders, and nothing is left on the phone after logging out', (t) async {
    final s = await open(t, 'u1', before: (x) {
      x.db['meetings']!.addAll([for (final (i, u) in ['u1', 'u2'].indexed) {'id': 'm$i', 'title': 'Meeting of $u', 'date': '2026-12-23', 'points': 'One', 'created_by': u}]);
      x.db['todos']!.addAll([for (final (i, (n, d, u)) in [('Later', '2026-12-30', 'u1'), ('Sooner', '2026-12-25', 'u1'), ('Not yours', '2026-12-25', 'u2')].indexed) {'id': 't$i', 'title': n, 'due': d, 'done': false, 'created_by': u}]);
    });
    expect([for (final x in s.meetings) x.title], ['Meeting of u1']);
    expect([for (final x in s.todos) x.title], ['Sooner', 'Later']);
    expect({for (final r in remindersFor(s)) if (r.open.startsWith('todo:')) r.title}, {'Sooner', 'Later'});
    page(t, const NotesPage());
    await wait(t);
    expect(find.text('Only you can see this'), findsOneWidget);
    expect(find.text('Not yours'), findsNothing);
    await t.runAsync(s.logout);
    expect([s.meetings.length, s.todos.length], [0, 0]);
    final left = [for (final x in dir!.listSync(recursive: true)) if (x is File) x.readAsStringSync()].join();
    expect(left, isNot(contains('Sooner')));
    await finish(t);
  });

  test('the app works while the server does not have these tables yet', () async {
    final x = FakeServer('u6');
    x.db.remove('meetings');
    x.db.remove('todos');
    final s = Store(_NoTables(x), cacheDir: Directory.systemTemp.createTempSync('warroom'));
    await s.start();
    expect([s.meetings.length, s.todos.length, s.perms.isNotEmpty], [0, 0, true]);
  });
}

/// A server that has not been updated yet.
class _NoTables extends FakeServer {
  _NoTables(FakeServer x) : super(x.uid);
  @override
  Future<List<Map<String, dynamic>>> rows(String t) async => t == 'meetings' || t == 'todos' ? throw Oops('That did not work. Try again') : await super.rows(t);
}
