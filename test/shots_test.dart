@Tags(['shots'])
library;

import 'dart:io';
import 'dart:ui' as ui_;
import 'package:flutter/material.dart' hide Tab;
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:warroom/data/models.dart' show CallResult;
import 'package:warroom/data/store.dart';
import 'package:warroom/docs/doc.dart';
import 'package:warroom/format.dart' as f;
import 'package:warroom/main.dart';
import 'package:warroom/ui/kit.dart';
import 'package:warroom/ui/theme.dart';
import 'package:warroom/ui_state.dart';
import 'package:warroom/screens/account.dart';
import 'package:warroom/screens/editor.dart';
import 'package:warroom/screens/finance.dart';
import 'package:warroom/contacts/sheet.dart';
import 'package:warroom/screens/marathon.dart';
import 'package:warroom/screens/notes.dart';
import 'package:warroom/screens/perms.dart';
import 'package:warroom/screens/pr.dart';
import 'package:warroom/screens/search.dart';
import 'package:warroom/screens/speak.dart';
import 'package:warroom/screens/sponsors.dart';
import 'package:warroom/screens/writer.dart';
import 'fake.dart';

/// Pictures of every screen at 360 px wide, in test/shots. They are for looking at, not for comparing.
void main() {
  setUpAll(() async {
    await loadFonts();
    Directory('test/shots').createSync(recursive: true);
  });
  setUp(() => f.now = () => DateTime(2026, 12, 24, 10));

  Future<Store> open(WidgetTester t, String? uid, {ThemeMode mode = ThemeMode.light, double text = 1, void Function(FakeServer)? before}) async {
    t.view.physicalSize = const Size(720, 1560);
    t.view.devicePixelRatio = 2;
    t.view.padding = const FakeViewPadding(top: 60, bottom: 40);
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    look.value = mode;
    ui.clear();
    late Store s;
    // Made in real time, or its saved copy would wait for a clock that stands still.
    await t.runAsync(() async {
      final srv = FakeServer(uid);
      before?.call(srv);
      s = Store(srv, cacheDir: Directory.systemTemp.createTempSync('warroom'));
      await s.start();
    });
    await t.pumpWidget(RepaintBoundary(child: StoreScope(store: s, child: const WarRoom(home: Start()))));
    return s;
  }
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 4; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await t.pump(const Duration(milliseconds: 250));
    }
  }
  Future<void> shot(WidgetTester t, String name) async {
    await settle(t);
    for (final e in find.byType(Image).evaluate()) {
      final p = (e.widget as Image).image;
      if (p is! NetworkImage && !(p is ResizeImage && p.imageProvider is NetworkImage)) await t.runAsync(() => precacheImage(p, e).timeout(const Duration(seconds: 2), onTimeout: () => debugPrint('waits for $p')));
    }
    await settle(t);
    final b = t.renderObject<RenderRepaintBoundary>(find.byType(RepaintBoundary).first);
    await t.runAsync(() async {
      final img = await b.toImage(pixelRatio: 1.5).timeout(const Duration(seconds: 5)), d = await img.toByteData(format: ui_.ImageByteFormat.png);
      File('test/shots/$name.png').writeAsBytesSync(d!.buffer.asUint8List());
    });
    hideToast();
    await t.pump(const Duration(milliseconds: 400));
  }
  void go(WidgetTester t, Widget page) => push(t.element(find.byType(Scaffold).first), page);

  for (final (name, mode, text) in [('light', ThemeMode.light, 1.0), ('dark', ThemeMode.dark, 1.0), ('big', ThemeMode.light, 1.5)]) {
    testWidgets('admin tabs $name', (t) async {
      await open(t, 'u1', mode: mode, text: text);
      for (final x in Tab.values) {
        ui.go(x);
        await shot(t, '$name-tab-${x.name}');
      }
      ui.set(() {
        ui.tab = Tab.perms;
        ui.permView = PermView.approved;
      });
      await shot(t, '$name-tab-approved');
      ui.set(() => ui.permView = PermView.rejected);
      await shot(t, '$name-tab-rejected');
    });
    testWidgets('marathon $name', (t) async {
      void before(FakeServer s) {
        s..contacts(12, to: 'u8')..contacts(6, to: 'u7')..contacts(240);
        final l = s.db['marathon_contacts']!;
        for (final (i, n) in ['Asha Kale', 'Ravi More', 'Meera Joshi', 'Dev Kulkarni', 'Isha Nair', 'Om Shinde', 'Kabir Shah', 'Sana Khan', 'Neha Deshmukh', 'Vikram Desai'].indexed) {
          l[i]['name'] = n;
        }
        for (final (i, r) in ['registered', 'probable', 'rejected', 'registered', 'probable'].indexed) {
          l[i]['result'] = r;
        }
      }
      await open(t, 'u7', mode: mode, text: text, before: before);
      for (final x in [Tab.home, Tab.marathon, Tab.calls]) {
        ui.go(x);
        await shot(t, '$name-lead-${x.name}');
      }
      final back = t.state<NavigatorState>(find.byType(Navigator).first);
      for (final (n, p) in <(String, Widget)>[('sheet', SheetPage(analyse(File('test/files/runners.xlsx').readAsBytesSync()).take(1).toList())), ('caller', const CallerPage('u8')), ('registered', const ResultPage(CallResult.registered))]) {
        go(t, p);
        await shot(t, '$name-lead-$n');
        back.pop();
        await settle(t);
      }
      giveForm(t.element(find.byType(Scaffold).first), 240);
      await shot(t, '$name-lead-give');
      final s = await open(t, 'u8', mode: mode, text: text, before: before);
      await settle(t);
      if (find.text('Give contacts').evaluate().isNotEmpty) back.pop();
      ui.go(Tab.calls);
      await shot(t, '$name-caller-calls');
      answerSheet(t.element(find.byType(Scaffold).first), s.runners.last, after: true);
      await shot(t, '$name-caller-ask');
    });
    testWidgets('pages $name', (t) async {
      final s = await open(t, 'u1', mode: mode, text: text);
      await settle(t);
      final d = Doc(kind: DocKind.mou, title: 'MOU with Bluepeak Water', blocks: layout(DocKind.mou, {'brand': 'Bluepeak Water', 'partner': 'Official Water Partner', 'ours': ['**One Instagram post** featuring **Bluepeak Water**.'], 'theirs': ['**8,000 bottles** by [date].']}), sigs: defaultSigs(DocKind.mou, s.activeSigners, s.sponsor('s0')));
      final id = await s.add('documents', {'kind': 'mou', ...d.body()});
      ui.picks['s0'] = {'d1': 2, 'd7': 1};
      for (final (n, p) in <(String, Widget)>[
        ('perm', const PermPage('p0')), ('perm-approved', const PermPage('p2')), ('perm-rejected', const PermPage('p6')), ('event', const EventPage('e1')), ('entry', const TxPage('t0')), ('sponsor', const SponsorPage('s0')),
        ('deliver', const DeliverPage('s0')), ('pr', const PrPage('r0')), ('account', const AccountPage()), ('users', const UsersPage()), ('setup', const SetupPage()), ('list', const DeliverablesPage()), ('search', const SearchPage()), ('writer', const WriterPage()), ('doc', EditorPage(id)),
      ]) {
        go(t, p);
        await shot(t, '$name-$n');
        t.state<NavigatorState>(find.byType(Navigator).first).pop();
        await settle(t);
      }
      openSpeak(t.element(find.byType(Scaffold).first), DocKind.letter, permissionId: 'p0');
      await shot(t, '$name-speak');
      t.state<NavigatorState>(find.byType(Navigator).first).pop();
      await settle(t);
      openSpeak(t.element(find.byType(Scaffold).first), DocKind.mou, sponsorId: 's0');
      await shot(t, '$name-speak-mou');
      await t.ensureVisible(find.text('Choose deliverables'));
      await settle(t);
      await t.tap(find.text('Choose deliverables'));
      await shot(t, '$name-choose');
    });
    testWidgets('sheets $name', (t) async {
      await open(t, 'u1', mode: mode, text: text);
      await settle(t);
      permForm(t.element(find.byType(Scaffold).first));
      await shot(t, '$name-form');
      await t.tap(find.text('Save'));
      await shot(t, '$name-form-errors');
      toast('Marked approved', undo: () async {});
      await shot(t, '$name-toast');
    });
  }
  for (final u in ['u3', 'u4', 'u6']) {
    testWidgets('role $u', (t) async {
      final s = await open(t, u);
      await shot(t, 'role-${s.role.name}-home');
      if (u == 'u3') {
        go(t, const SponsorPage('s0'));
        await shot(t, 'role-sponsor-brand');
        t.state<NavigatorState>(find.byType(Navigator).first).pop();
        await settle(t);
        go(t, const PrPage('r0'));
        await shot(t, 'role-sponsor-pr');
      }
      if (u == 'u6') {
        ui.go(Tab.finance);
        await shot(t, 'role-member-finance');
        go(t, const EventPage('e1'));
        await shot(t, 'role-member-event');
      }
    });
  }
  for (final (n, mode, text) in [('', ThemeMode.light, 1.0), ('-dark', ThemeMode.dark, 1.0), ('-large', ThemeMode.light, 1.6)]) {
    testWidgets('meetings and to-dos$n', (t) async {
      final s = await open(t, 'u1', mode: mode, text: text, before: (x) {
        x.db['meetings']!.addAll([{'id': 'm1', 'title': 'Core team meeting', 'date': '2026-12-23', 'points': 'Book the main ground for the second week of February\nCall Bluepeak about the bottles\nFix the budget', 'created_by': 'u1'}, {'id': 'm2', 'title': 'Sponsor call', 'date': '2026-12-20', 'points': 'Rates', 'created_by': 'u1'}]);
        x.db['todos']!.addAll([{'id': 't1', 'title': 'Call Bluepeak about the bottles', 'due': '2026-12-25', 'done': false, 'created_by': 'u1', 'meeting_id': 'm1'}, {'id': 't2', 'title': 'Print the volunteer passes', 'due': null, 'done': false, 'created_by': 'u1'}, {'id': 't3', 'title': 'Order the medals', 'due': null, 'done': true, 'created_by': 'u1'}]);
      });
      expect(s.meetings, hasLength(2));
      go(t, const NotesPage());
      await shot(t, 'notes-todo$n');
      go(t, const MeetingPage('m1'));
      await shot(t, 'notes-meeting$n');
      if (n.isEmpty) {
        go(t, const NotesPage(meetings: true));
        await shot(t, 'notes-meetings');
        await t.tap(find.byWidgetPredicate((w) => w is Tap && w.label == 'Add a meeting').last);
        await shot(t, 'notes-form');
        go(t, const NotesPage());
        await settle(t);
        await t.tap(find.byWidgetPredicate((w) => w is Tap && w.label == 'Add a to-do').last);
        await shot(t, 'notes-todo-form');
      }
    });
  }
  testWidgets('login', (t) async {
    await open(t, null);
    await shot(t, 'login');
  });
  testWidgets('five signature columns', (t) async {
    final s = await open(t, 'u1');
    await settle(t);
    final id = await s.add('documents', {'kind': 'letter', ...const Doc(kind: DocKind.letter, title: 'Main ground', blocks: [Block('p', 'I am writing on behalf of Team Aarohan to request permission.'), Block('sig')], sigs: [Sig(label: 'Prepared By', name: 'Tejas Kawde', title: 'Marketing Head', org: 'Aarohan'), Sig(label: 'Reviewed by', name: 'Dr. Sachin Gadekar', title: 'Faculty Coordinator', org: 'MIT-WPU'), Sig(label: 'Approved by', name: 'Dr. Hitesh Joshi', title: 'Associate Director', org: 'Student Affairs'), Sig(label: 'Approved by', name: 'Prof. Anuradha Deshpande', title: 'Head of Department', org: 'MIT-WPU'), Sig(label: 'Approved by'), Sig(label: 'Recommended by', name: 'Dr. Meera Kulkarni', title: 'Registrar', org: 'MIT-WPU'), Sig(label: 'Noted by', name: 'Ravi Patil', title: 'Estate Officer', org: 'MIT-WPU')]).body()});
    go(t, EditorPage(id));
    await shot(t, 'sig-five');
    await t.tap(find.text('Choose').last);
    await shot(t, 'sig-pick');
    Navigator.of(t.element(find.text('Someone new'))).pop();
    await settle(t);
    s.docs;
    ui.draft = null;
    final id4 = await s.add('documents', {'kind': 'letter', ...Doc(kind: DocKind.letter, title: 'Main ground', blocks: const [Block('p', 'I am writing on behalf of Team Aarohan to request permission.'), Block('sig')], sigs: const [Sig(label: 'Prepared By', name: 'Tejas Kawde', title: 'Marketing Head', org: 'Aarohan'), Sig(label: 'Reviewed by', name: 'Dr. Sachin Gadekar', title: 'Faculty Coordinator', org: 'MIT-WPU'), Sig(label: 'Approved by', name: 'Dr. Hitesh Joshi', title: 'Associate Director', org: 'Student Affairs'), Sig(label: 'Approved by', name: 'Prof. Anuradha Deshpande', title: 'Head of Department', org: 'MIT-WPU'), Sig(label: 'Approved by')].sublist(1)).body()});
    go(t, EditorPage(id4));
    await shot(t, 'sig-four');
  });
}
