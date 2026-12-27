import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart' hide Tab;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:warroom/data/store.dart';
import 'package:warroom/docs/doc.dart';
import 'package:warroom/docs/fixed.dart';
import 'package:warroom/docs/rich.dart';
import 'package:warroom/format.dart' as f;
import 'package:warroom/main.dart';
import 'package:warroom/notify.dart';
import 'package:warroom/data/models.dart' show Json;
import 'package:warroom/screens/account.dart';
import 'package:warroom/screens/editor.dart';
import 'package:warroom/screens/signing.dart';
import 'package:warroom/screens/perms.dart';
import 'package:warroom/screens/pr.dart';
import 'package:warroom/screens/search.dart';
import 'package:warroom/screens/speak.dart';
import 'package:warroom/screens/sponsors.dart';
import 'package:warroom/screens/writer.dart';
import 'package:warroom/ui/kit.dart';
import 'package:warroom/ui_state.dart';
import 'fake.dart';

late FakeServer srv;
Future<Store> open(WidgetTester t, String? uid) async {
  t.view.physicalSize = const Size(720, 1560);
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  ui.clear();
  srv = FakeServer(uid);
  late Store s;
  await t.runAsync(() async {
    s = Store(srv, cacheDir: Directory.systemTemp.createTempSync('warroom'));
    await s.start();
  });
  await t.pumpWidget(
    StoreScope(
      store: s,
      child: const WarRoom(home: Start()),
    ),
  );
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
  await t.pump(const Duration(seconds: 6));
}

Finder label(String x) =>
    find.byWidgetPredicate((w) => w is Tap && w.label == x);
Future<void> tap(WidgetTester t, Finder x) async {
  await Scrollable.ensureVisible(t.element(x.first), alignment: .5);
  await t.pump(const Duration(milliseconds: 100));
  await t.tap(x.first);
  await wait(t);
}

void page(WidgetTester t, Widget p) =>
    push(t.element(find.byType(Scaffold).first), p);

void main() {
  setUpAll(loadFonts);
  setUp(() => f.now = () => DateTime(2026, 12, 24, 8));

  testWidgets('each role sees only its own tabs', (t) async {
    for (final (u, there, not) in [
      (
        'u1',
        [
          'Home',
          'Permissions',
          'Finance',
          'Sponsors and PR',
          'Speak a letter, MOU or proposal',
        ],
        <String>[],
      ),
      (
        'u3',
        ['Home', 'Sponsors', 'PR work', 'Speak an MOU or proposal'],
        ['Permissions', 'Finance', 'Speak a letter, MOU or proposal'],
      ),
      (
        'u4',
        ['Home', 'PR work'],
        ['Permissions', 'Finance', 'Sponsors', 'Speak an MOU or proposal'],
      ),
      (
        'u6',
        ['Home', 'Permissions', 'Finance'],
        ['Sponsors', 'PR work', 'Speak a letter, MOU or proposal'],
      ),
    ]) {
      await t.pumpWidget(const SizedBox());
      await open(t, u);
      for (final x in there) {
        expect(label(x), findsOneWidget, reason: '$u $x');
      }
      for (final x in not) {
        expect(label(x), findsNothing, reason: '$u $x');
      }
    }
  });

  testWidgets('search keeps a full-screen scaffold with the keyboard open', (
    t,
  ) async {
    await open(t, 'u1');
    page(t, const SearchPage());
    await wait(t);
    final focus = t.widget<EditableText>(find.byType(EditableText)).focusNode;
    expect(focus.hasFocus, isTrue);
    final scaffold = t.widget<Scaffold>(
      find
          .descendant(
            of: find.byType(PushedPage),
            matching: find.byType(Scaffold),
          )
          .first,
    );
    expect(scaffold.resizeToAvoidBottomInset, isFalse);
    await tap(t, label('Back'));
    expect(focus.hasFocus, isFalse);
    await finish(t);
  });

  testWidgets('login: wrong password, then right one', (t) async {
    await open(t, null);
    await t.enterText(find.byType(TextField).first, 'UserU4');
    await tap(t, find.text('Forgot password?'));
    expect(find.text('Ask the super admin for a new password'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, 'nope');
    await tap(t, find.text('Log in'));
    expect(find.text('That username or password is not right'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, 'password1');
    await t.tap(find.text('Log in'));
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await wait(t);
    expect(find.text('Hello, Isha'), findsOneWidget);
    await finish(t);
  });

  testWidgets('a new user must choose a password first', (t) async {
    final s = await open(t, 'u6');
    srv.choose = true;
    unawaited(s.refresh());
    await wait(t);
    expect(find.text('Choose your own password'), findsOneWidget);
    expect(find.textContaining('Hello'), findsNothing);
    await t.enterText(find.byType(TextField), 'short');
    await tap(t, find.text('Save'));
    expect(find.text('Use at least 8 characters'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'long enough');
    await tap(t, find.text('Save'));
    expect(find.text('Hello, Meera'), findsOneWidget);
    await finish(t);
  });

  testWidgets('home: permissions only for admins, and a day filters the list', (
    t,
  ) async {
    await open(t, 'u1');
    expect(find.byType(PrTab), findsNothing);
    expect(find.text('Instagram post'), findsNothing);
    expect(find.text('Ambulance and first aid on route'), findsOneWidget);
    await tap(
      t,
      find.byWidgetPredicate(
        (w) => w is Tap && (w.label ?? '').startsWith('Friday 25 Dec, has'),
      ),
    );
    expect(find.text('Friday'), findsOneWidget);
    expect(find.text('Ambulance and first aid on route'), findsNothing);
    expect(find.text('Loudspeaker use after 8 pm'), findsOneWidget);
    await finish(t);
  });

  testWidgets('permissions: search in Working on and in Approved', (t) async {
    final s = await open(t, 'u6');
    await tap(t, label('Permissions'));
    final box = find.descendant(
      of: find.byType(SearchBox),
      matching: find.byType(TextField),
    );
    await t.enterText(box, 'LOUD 8 pm');
    await wait(t);
    expect(find.text('Loudspeaker use after 8 pm'), findsOneWidget);
    expect(find.text('Ambulance and first aid on route'), findsNothing);
    expect(find.text('Working on 1'), findsOneWidget);
    final got = s.approved.first;
    await t.enterText(box, got.title);
    await wait(t);
    expect(find.text('Nothing found'), findsOneWidget);
    await tap(t, find.text('Approved 1'));
    expect(find.text(got.title), findsWidgets);
    await tap(t, label('Clear search'));
    expect(find.text('Approved ${s.approved.length}'), findsOneWidget);
    await t.enterText(box, 'zzz');
    await wait(t);
    expect(find.text('Nothing found'), findsOneWidget);
    await finish(t);
  });

  testWidgets('a permission can be for several events', (t) async {
    final s = await open(t, 'u1');
    permForm(t.element(find.byType(Scaffold).first));
    await wait(t);
    await t.enterText(find.byType(TextField).first, 'Generator');
    await t.enterText(find.byType(TextField).last, 'Fire office');
    await tap(t, find.text('Save'));
    expect(find.text('This is needed'), findsOneWidget);
    await tap(t, find.text('Choose one or more'));
    await tap(t, find.text('Sports week').last);
    await tap(t, find.text('Pune eliminations').last);
    await tap(t, find.text('Aarohan fest').last);
    await tap(t, find.text('Aarohan fest').last);
    await tap(t, find.text('Done'));
    expect(find.text('Pune eliminations, Sports week'), findsOneWidget);
    await tap(t, find.text('Save'));
    final p = s.perms.firstWhere((p) => p.title == 'Generator');
    expect(p.eventIds, ['e0', 'e3']);
    ui.set(
      () => ui
        ..tab = Tab.perms
        ..permSort = PermSort.event,
    );
    await wait(t);
    expect(find.text('Generator'), findsNWidgets(2));
    page(t, PermPage(p.id));
    await wait(t);
    expect(find.text('Pune eliminations, Sports week'), findsOneWidget);
    await finish(t);
  });

  testWidgets('speaking starts even when the phone never lists its languages', (
    t,
  ) async {
    const ch = MethodChannel('plugin.csdcorp.com/speech_to_text');
    final calls = <String>[];
    Future<void> say(String method, Object arg) =>
        t.binding.defaultBinaryMessenger.handlePlatformMessage(
          ch.name,
          const StandardMethodCodec().encodeMethodCall(MethodCall(method, arg)),
          (_) {},
        );
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (c) {
      calls.add(c.method);
      return c.method == 'locales'
          ? Completer<Object?>().future
          : Future.value(true);
    });
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, null),
    );
    await open(t, 'u1');
    openSpeak(t.element(find.byType(Scaffold).first), DocKind.letter);
    await wait(t);
    await t.tap(label('Start speaking'));
    await wait(t);
    expect(find.text('Listening…'), findsOneWidget);
    expect(calls, isNot(contains('locales')));
    await say(
      'textRecognition',
      '{"alternates":[{"recognizedWords":"we need the main ground","confidence":0.9}],"resultType":2}',
    );
    await t.pump();
    await t.tap(label('Stop'));
    await wait(t);
    expect(
      t.widget<TextField>(find.byType(TextField)).controller!.text,
      contains('we need the main ground'),
    );
    await finish(t);
  });

  testWidgets(
    'speaking: pauses to think lose nothing, and listening goes on by itself',
    (t) async {
      const ch = MethodChannel('plugin.csdcorp.com/speech_to_text');
      var rounds = 0;
      Future<void> say(String method, Object arg) =>
          t.binding.defaultBinaryMessenger.handlePlatformMessage(
            ch.name,
            const StandardMethodCodec().encodeMethodCall(
              MethodCall(method, arg),
            ),
            (_) {},
          );
      Future<void> words(String x, {bool last = false}) => say(
        'textRecognition',
        '{"alternates":[{"recognizedWords":"$x","confidence":0.9}],"resultType":${last ? 2 : 0}}',
      );
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (c) async {
        if (c.method == 'listen') rounds++;
        return true;
      });
      addTearDown(
        () =>
            t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, null),
      );
      await open(t, 'u1');
      openSpeak(t.element(find.byType(Scaffold).first), DocKind.letter);
      await wait(t);
      await t.tap(label('Start speaking'));
      await wait(t);
      // The phone starts its text over after a short pause.
      await words('we need the main ground');
      await words('on');
      await words('on 5 february');
      // Then it gives up on its own, with no final result, and the app listens again. Several silent rounds follow.
      for (var i = 0; i < 8; i++) {
        await say('notifyStatus', 'notListening');
        await say('notifyStatus', i == 0 ? 'done' : 'doneNoResult');
        await t.pump(const Duration(seconds: 2));
        await wait(t);
        expect(find.text('Listening…'), findsOneWidget, reason: 'round $i');
      }
      expect(rounds, greaterThan(5));
      await words('from 9 am to 6 pm', last: true);
      await t.tap(label('Stop'));
      await wait(t);
      expect(
        t.widget<TextField>(find.byType(TextField)).controller!.text,
        'we need the main ground on 5 february from 9 am to 6 pm',
      );
      await t.pump(const Duration(seconds: 3)); // The plugin's own timer.
      await finish(t);
    },
  );

  testWidgets('permission: approve, asks for a photo, undo works', (t) async {
    final s = await open(t, 'u1');
    page(t, const PermPage('p0'));
    await wait(t);
    await tap(t, find.text('Mark approved'));
    expect(s.perm('p0')!.status.name, 'approved');
    expect(find.text('Take a photo'), findsOneWidget);
    await t.tap(label('Close'));
    await wait(t);
    await t.tap(find.text('Undo'));
    await wait(t);
    expect(s.perm('p0')!.status.name, 'pending');
    await finish(t);
  });

  testWidgets(
    'permission: a signed copy brings Approved and Rejected; finished ones are deleted with their file',
    (t) async {
      final s = await open(t, 'u1');
      final sure = find.byWidgetPredicate(
        (w) => w is BigButton && w.text == 'Delete',
      );
      srv.db['documents']!.add({
        'id': 'x1',
        'kind': 'letter',
        'title': 'Ground letter',
        'permission_id': 'p2',
      });
      unawaited(s.refresh());
      await wait(t);
      page(t, const PermPage('p3'));
      await wait(t);
      expect(find.text('Letter sent'), findsOneWidget);
      expect(sure, findsNothing);
      expect(find.text('Delete this permission'), findsOneWidget);
      unawaited(s.change('permissions', 'p3', {'signed_path': 'p3/1.jpg'}));
      await wait(t);
      expect(find.text('Letter sent'), findsNothing);
      expect(find.text('Mark approved'), findsOneWidget);
      await t.tap(find.text('Rejected'));
      await wait(t);
      expect(s.perm('p3')!.status.name, 'rejected');
      // The file could not be deleted: the permission stays.
      srv.filesStuck = true;
      await t.tap(sure);
      await wait(t);
      expect(
        find.text(
          'Its signed copy will be deleted too. This cannot be undone.',
        ),
        findsOneWidget,
      );
      await t.tap(sure.last);
      await wait(t);
      expect(s.perm('p3'), isNotNull);
      expect(srv.log, isNot(contains('delete permissions')));
      srv.filesStuck = false;
      Navigator.pop(t.element(find.byType(PermPage)));
      await wait(t);
      page(t, const PermPage('p2'));
      await wait(t);
      await t.tap(sure);
      await wait(t);
      await t.tap(find.text('Keep it'));
      await wait(t);
      expect(s.perm('p2'), isNotNull);
      await t.tap(sure);
      await wait(t);
      await t.tap(sure.last);
      await wait(t);
      expect(s.perm('p2'), isNull);
      expect(
        srv.log,
        containsAllInOrder(['delete signed-copies/p2', 'delete permissions']),
      );
      expect(find.byType(PermPage), findsNothing);
      expect(s.doc('x1')!.permissionId, isNull);
      await tap(t, label('Permissions'));
      await tap(t, find.text('Rejected 2'));
      expect(find.text('Loudspeaker use after 8 pm'), findsOneWidget);
      await finish(t);
    },
  );

  testWidgets(
    'permission: the super admin deletes one still being worked on, other admins delete none',
    (t) async {
      final s = await open(t, 'u1');
      page(t, const PermPage('p0'));
      await wait(t);
      await tap(t, find.text('Delete this permission'));
      await t.tap(
        find.byWidgetPredicate((w) => w is BigButton && w.text == 'Delete'),
      );
      await wait(t);
      expect(s.perm('p0'), isNull);
      expect(
        srv.log,
        containsAllInOrder(['delete signed-copies/p0', 'delete permissions']),
      );
      await finish(t);
      await t.pumpWidget(const SizedBox());
      await open(t, 'u2');
      for (final id in ['p0', 'p2', 'p6']) {
        page(t, PermPage(id));
        await wait(t);
        expect(find.byType(PermPage), findsOneWidget);
        expect(find.textContaining('Delete'), findsNothing, reason: id);
        Navigator.pop(t.element(find.byType(PermPage)));
        await wait(t);
      }
    },
  );

  testWidgets('members can look, not change', (t) async {
    await open(t, 'u6');
    page(t, const PermPage('p0'));
    await wait(t);
    for (final x in [
      'Mark approved',
      'Rejected',
      'Write the letter',
      'Add signed copy',
    ]) {
      expect(find.text(x), findsNothing, reason: x);
    }
    expect(label('Edit permission'), findsNothing);
  });

  testWidgets('sponsor team cannot move PR work', (t) async {
    await open(t, 'u3');
    page(t, const PrPage('r0'));
    await wait(t);
    expect(
      find.text('Only the PR team and admins can update this.'),
      findsOneWidget,
    );
    expect(find.text('Mark posted'), findsNothing);
    expect(find.text('Add the post link'), findsNothing);
    await t.tap(find.text('Posted'));
    await wait(t);
    expect(srv.log.where((x) => x.startsWith('update')), isEmpty);
  });

  testWidgets('PR team marks posted, then gives the link', (t) async {
    final s = await open(t, 'u4');
    page(t, const PrPage('r0'));
    await wait(t);
    expect(label('Edit PR work'), findsNothing);
    await tap(t, find.text('Mark posted'));
    expect(find.text('Paste the link'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'instagram.com/x');
    await tap(t, find.text('Save'));
    expect(find.text('Start the link with https://'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'https://instagram.com/x');
    await tap(t, find.text('Save'));
    expect(
      (s.pr('r0')!.status.name, s.pr('r0')!.link),
      ('done', 'https://instagram.com/x'),
    );
    await finish(t);
  });

  testWidgets(
    'confirming a sponsor opens the deliverables, each item becomes its own row',
    (t) async {
      final s = await open(t, 'u3');
      page(t, const SponsorPage('s2'));
      await wait(t);
      await tap(t, find.text('Mark confirmed'));
      expect(find.text('What does Mapro get?'), findsOneWidget);
      await tap(t, find.text('Instagram reel'));
      await tap(t, find.text('Instagram reel'));
      await tap(t, find.text('Banners'));
      await tap(t, find.text('Add 3 items'));
      await tap(t, find.text('Send to PR team'));
      await wait(t);
      expect(
        s.prs.where((r) => r.sponsorId == 's2').map((r) => r.name).toList()
          ..sort(),
        ['Banners', 'Instagram reel', 'Instagram reel'],
      );
      await finish(t);
    },
  );

  testWidgets(
    'chosen deliverables write an MOU and a proposal, and a new one can be added',
    (t) async {
      final s = await open(t, 'u2');
      openSpeak(
        t.element(find.byType(Scaffold).first),
        DocKind.mou,
        sponsorId: 's0',
      );
      await wait(t);
      // What was promised in the app is there from the start.
      expect(ui.draft!.picks, {'d1': 1, 'd2': 1, 'd5': 1});
      await t.ensureVisible(find.text('Choose deliverables'));
      await tap(t, find.text('Choose deliverables'));
      await wait(t);
      await tap(t, find.text('Instagram reel').last);
      await t.ensureVisible(find.text('Kiosk at the fest').last);
      await tap(t, find.text('Kiosk at the fest').last);
      await t.ensureVisible(find.bySemanticsLabel('Add a deliverable').last);
      await tap(t, find.bySemanticsLabel('Add a deliverable').last);
      await wait(t);
      final name = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      );
      await t.enterText(name, 'instagram REEL');
      await tap(t, find.text('Save'));
      await wait(t);
      expect(find.text('This is already in the list'), findsOneWidget);
      await t.enterText(name, 'Drone show logo');
      await tap(t, find.text('Save'));
      await wait(t);
      expect(s.deliverables.any((d) => d.name == 'Drone show logo'), isTrue);
      await tap(t, find.text('Done, 6 chosen'));
      await wait(t);
      await tap(t, find.text('Write it'));
      await wait(t);
      final x = s.docs.single.blocks.map((b) => b.x).toList();
      expect(
        x,
        containsAll([
          '**Two dedicated Instagram reels** for **Bluepeak Water**.',
          '**One dedicated Instagram story** for **Bluepeak Water**.',
          'A **kiosk** for **Bluepeak Water** to be set up at **Aarohan Fest** for branding and promotion.',
          '**Drone show logo** for **Bluepeak Water**.',
        ]),
      );
      expect(x.where((l) => l.contains('bibs')).length, 1);
      expect(srv.log.where((l) => l.contains('write-document')), isEmpty);
      t
          .state<NavigatorState>(find.byType(Navigator).first)
          .popUntil((r) => r.isFirst);
      await wait(t);
      // A proposal has only what was chosen and said.
      openSpeak(
        t.element(find.byType(Scaffold).first),
        DocKind.proposal,
        sponsorId: 's2',
      );
      ui.draft!.picks['d9'] = 5;
      await wait(t);
      await t.enterText(
        find.byType(TextField),
        'They pay 50000 rupees and we give two reels.',
      );
      await t.pump();
      await tap(t, find.text('Write it'));
      await wait(t);
      final all = s.docs.firstWhere((d) => d.kind == DocKind.proposal).blocks,
          y = all
              .skip(all.lastIndexWhere((b) => b.t == 's') + 1)
              .map((b) => b.x)
              .toList();
      expect(y.where((l) => l.contains('Five special VIP passes')).length, 1);
      expect(y.where((l) => l.toLowerCase().contains('reel')).length, 1);
      expect(y.where((l) => l.toLowerCase().contains('standee')), isEmpty);
      expect(y.first, contains('Rs.50,000'));
      await finish(t);
    },
  );

  testWidgets(
    'back from a document shows the words, and writing again changes the same document',
    (t) async {
      final s = await open(t, 'u1');
      openSpeak(t.element(find.byType(Scaffold).first), DocKind.mou);
      await wait(t);
      await t.ensureVisible(find.text('Choose the brand'));
      await tap(t, find.text('Choose the brand'));
      await wait(t);
      await tap(t, find.text('Mapro'));
      await wait(t);
      await t.enterText(
        find.byType(TextField),
        'They give 200 bottles. We give 2 real and 2 posts.',
      );
      await t.pump();
      await tap(t, find.text('Write it'));
      await wait(t);
      expect(find.byType(EditorPage), findsOneWidget);
      String all() => s.docs.single.blocks.map((b) => b.x).join('\n');
      expect(
        all(),
        allOf(
          contains('2 Instagram reels'),
          contains('2 Instagram posts'),
          contains('Mapro'),
        ),
      );
      expect(s.docs.single.sponsorId, 's2');
      final id = s.docs.single.id;
      await t.binding.handlePopRoute();
      await wait(t);
      expect(find.byType(SpeakPage), findsOneWidget);
      expect(
        find.text('They give 200 bottles. We give 2 reels and 2 posts.'),
        findsOneWidget,
      );
      await t.enterText(
        find.byType(TextField),
        'They give 300 bottles. We give 4 reels.',
      );
      await t.pump();
      await tap(t, find.text('Write it'));
      await wait(t);
      expect(s.docs.single.id, id);
      expect(
        all(),
        allOf(
          contains('300 bottles'),
          contains('4 Instagram reels'),
          isNot(contains('Instagram posts')),
        ),
      );
      // Undo in the document brings the first version back.
      await tap(t, find.bySemanticsLabel('Undo'));
      await t.pump(const Duration(seconds: 3));
      await wait(t);
      expect(all(), contains('200 bottles'));
      // Emptied and said anew: another document.
      await t.binding.handlePopRoute();
      await wait(t);
      await t.enterText(find.byType(TextField), '');
      await t.pump();
      await t.enterText(find.byType(TextField), 'We give 1 post.');
      await t.pump();
      await tap(t, find.text('Write it'));
      await wait(t);
      expect(s.docs.length, 2);
      // Leaving after writing starts fresh the next time.
      await t.binding.handlePopRoute();
      await wait(t);
      await t.binding.handlePopRoute();
      await wait(t);
      expect(find.byType(SpeakPage), findsNothing);
      expect(ui.draft, isNull);
      await finish(t);
    },
  );

  testWidgets('the sponsorship team writes MOUs and proposals only', (t) async {
    final s = await open(t, 'u3');
    await tap(t, label('Speak an MOU or proposal'));
    await wait(t);
    expect(find.text('MOU'), findsOneWidget);
    expect(find.text('Proposal'), findsOneWidget);
    expect(find.text('Permission'), findsNothing);
    expect(find.text('Email'), findsNothing);
    await t.enterText(
      find.byType(TextField),
      'MOU with Mapro, they give 200 bottles. We give 2 reels.',
    );
    await t.pump();
    await tap(t, find.text('Write it'));
    await wait(t);
    expect(find.byType(EditorPage), findsOneWidget);
    expect(s.docs.single.kind, DocKind.mou);
    t
        .state<NavigatorState>(find.byType(Navigator).first)
        .popUntil((r) => r.isFirst);
    await wait(t);
    page(t, const WriterPage());
    await wait(t);
    expect(find.text('MOU with Mapro'), findsOneWidget);
    expect(find.text('Permission letter'), findsNothing);
    expect(find.bySemanticsLabel('Delete MOU with Mapro'), findsNothing);
    expect(
      find.bySemanticsLabel('People who sign and letterhead'),
      findsNothing,
    );
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await wait(t);
    page(t, const SponsorPage('s0'));
    await wait(t);
    expect(find.text('MOU'), findsOneWidget);
    // Only the brand's own address, no button to write one.
    expect(find.text('Email'), findsOneWidget);
    await finish(t);
  });

  testWidgets('only the super admin deletes documents', (t) async {
    for (final u in ['u2', 'u1']) {
      final s = await open(t, u);
      await s.add('documents', {
        'kind': 'mou',
        ...const Doc(
          kind: DocKind.mou,
          title: 'MOU with X',
          blocks: [Block('p', 'Hello')],
          sigs: [],
        ).body(),
      });
      page(t, const WriterPage());
      await wait(t);
      final bin = find.bySemanticsLabel('Delete MOU with X');
      if (u == 'u2') {
        expect(bin, findsNothing);
      } else {
        await t.ensureVisible(bin);
        await tap(t, bin);
        await wait(t);
        expect(find.text('Delete this draft?'), findsOneWidget);
        await tap(t, find.text('Keep it'));
        await wait(t);
        expect(s.docs.length, 1);
        await tap(t, bin);
        await wait(t);
        await tap(t, find.text('Delete'));
        await wait(t);
        expect(s.docs, isEmpty);
        expect(srv.log, contains('delete documents'));
      }
      await finish(t);
    }
  });

  testWidgets(
    'the PR team chooses who does the work, and sponsors add several at once',
    (t) async {
      var s = await open(t, 'u4');
      page(t, const PrPage('r3'));
      await wait(t);
      await tap(t, find.text('Choose who does it'));
      await wait(t);
      await tap(
        t,
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Nobody yet'),
        ),
      );
      await wait(t);
      await tap(t, find.text('Kabir Shah').last);
      await wait(t);
      await tap(t, find.text('Save'));
      await wait(t);
      expect(s.pr('r3')!.ownerId, 'u5');
      expect(srv.log, contains('update pr_items owner_id'));
      await finish(t);

      s = await open(t, 'u3');
      page(t, const PrPage('r3'));
      await wait(t);
      expect(find.text('Choose who does it'), findsNothing);
      final had = s.prs.length;
      prForm(t.element(find.byType(Scaffold).first));
      await wait(t);
      final boxes = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      );
      await t.ensureVisible(boxes.last);
      await t.enterText(boxes.last, '3');
      await t.ensureVisible(find.text('Save'));
      await tap(t, find.text('Save'));
      await wait(t);
      expect(s.prs.length, had + 3);
      await finish(t);
    },
  );

  testWidgets('only the super admin adds people who sign, and deletes users', (
    t,
  ) async {
    var s = await open(t, 'u2');
    page(t, const SetupPage());
    await wait(t);
    expect(find.bySemanticsLabel('Add a person'), findsNothing);
    expect(
      find.text('Only the super admin can change who signs.'),
      findsOneWidget,
    );
    await tap(t, find.text('Pritam Bonde'));
    await wait(t);
    expect(find.text('Edit person'), findsNothing);
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await wait(t);
    changeSig(
      t.element(find.byType(Scaffold).first),
      const [Sig(label: 'Approved by')],
      0,
      headings: true,
    );
    await wait(t);
    expect(find.text('Pritam Bonde'), findsOneWidget);
    expect(find.text('Someone new'), findsNothing);
    await finish(t);

    s = await open(t, 'u1');
    Json? sent;
    srv.functions['manage-users'] = (b) {
      sent = b;
      srv.db['profiles']!.removeWhere((p) => p['id'] == b['id']);
      return {'ok': true};
    };
    page(t, const UsersPage());
    await wait(t);
    Future<void> ask() async {
      await tap(t, find.text('Meera Joshi'));
      await wait(t);
      await t.ensureVisible(find.text('Delete user'));
      await tap(t, find.text('Delete user'));
      await wait(t);
      expect(find.text('Delete Meera Joshi?'), findsOneWidget);
    }

    await ask();
    await tap(t, find.text('Keep'));
    await wait(t);
    expect(sent, isNull);
    await ask();
    await tap(t, find.text('Delete'));
    await wait(t);
    expect(sent, {'action': 'delete', 'id': 'u6'});
    expect(find.text('Meera Joshi'), findsNothing);
    expect(s.perm('p1')!.ownerId, isNull);
    await finish(t);
  });

  testWidgets('Speak: the bot writes the MOU, and its terms are whole', (
    t,
  ) async {
    final s = await open(t, 'u1');
    openSpeak(
      t.element(find.byType(Scaffold).first),
      DocKind.mou,
      sponsorId: 's0',
    );
    await wait(t);
    await t.enterText(find.byType(TextField), 'They give 8,000 bottles.');
    await t.pump();
    await tap(t, find.text('Write it'));
    await wait(t);
    expect(find.byType(EditorPage), findsOneWidget);
    final d = s.docs.single;
    expect(d.title, 'MOU with Bluepeak Water');
    expect(d.sponsorId, 's0');
    expect(d.blocks.where((b) => b.t == 'c').map((b) => b.x), terms);
    expect(
      d.blocks.any(
        (b) => b.x == '**In-kind sponsorship** of **8,000 bottles**.',
      ),
      isTrue,
    );
    expect(d.sigs.first.name, 'Neha Kulkarni');
    await finish(t);
  });

  testWidgets('Speak: Hindi words are kept as they were said', (t) async {
    final s = await open(t, 'u1');
    openSpeak(t.element(find.byType(Scaffold).first), DocKind.letter);
    await wait(t);
    await t.enterText(find.byType(TextField), 'हमें मैदान चाहिए');
    await t.pump();
    await tap(t, find.text('Write it'));
    await wait(t);
    expect(s.docs.single.blocks.any((b) => b.x == 'हमें मैदान चाहिए'), isTrue);
    await finish(t);
  });

  testWidgets(
    'Speak: the online AI writes when it is on, and the bot when it makes a figure up',
    (t) async {
      final s = await open(t, 'u1');
      for (final (amount, online) in [
        ('Rs.50,000', true),
        ('Rs.75,000', false),
      ]) {
        srv.functions['write-document'] = (b) {
          expect(b['said'], contains('Rs.50,000'));
          return {
            'subject': 'About **money**',
            'to': 'Hello Team,',
            'paras': ['Hello **Team**,', 'Kindly pay **$amount** soon.'],
          };
        };
        openSpeak(t.element(find.byType(Scaffold).first), DocKind.email);
        await wait(t);
        await t.enterText(
          find.byType(TextField),
          'ask them to pay 50 thousand rupees soon',
        );
        await t.pump();
        await tap(t, find.text('Write it'));
        await wait(t);
        expect(
          s.docs.any(
            (d) => d.blocks.any(
              (b) => b.x.contains('Kindly pay **$amount** soon.'),
            ),
          ),
          online,
        );
        Navigator.of(t.element(find.byType(EditorPage))).pop();
        await wait(t);
      }
      expect(s.docs.length, 2);
      expect(
        s.docs.expand((d) => d.blocks).where((b) => b.x.startsWith('Hello **')),
        isEmpty,
      );
      expect(s.docs.map((d) => d.title), contains('About money'));
      await finish(t);
    },
  );

  testWidgets(
    'Speak: an online MOU for the marathon only is accepted, with the terms for money',
    (t) async {
      final s = await open(t, 'u1');
      srv.functions['write-document'] = (b) => {
        'brand': 'Mapro',
        'scope': 'marathon',
        'partner': 'Title Sponsor',
        'ours': ['Online kiosk.'],
        'theirs': ['**Monetary Sponsorship** of **Rs.50,000**.'],
        'notes': [],
      };
      openSpeak(t.element(find.byType(Scaffold).first), DocKind.mou);
      await wait(t);
      await t.enterText(
        find.byType(TextField),
        'mou with mapro, title sponsor of the marathon only, fifty thousand rupees, a kiosk',
      );
      await t.pump();
      await tap(t, find.text('Write it'));
      await wait(t);
      final x = s.docs.single.blocks.map((b) => flat(b.x)).join('\n');
      expect(
        x,
        allOf(
          contains('Online kiosk.'),
          contains('Title Sponsor of the Aarohan Run for Peace Marathon 2027'),
          contains('Non-Refundable Fees'),
          contains('Rs.50,000 (excluding 18% GST)'),
        ),
      );
      await finish(t);
    },
  );

  testWidgets(
    'editor: a column is added empty, then tapped to choose a saved or a new person, and removed',
    (t) async {
      final s = await open(t, 'u1');
      const sigs = [
        Sig(label: 'Prepared By', name: 'One'),
        Sig(label: 'Reviewed by', name: 'Two'),
        Sig(label: 'Approved by', name: 'Three'),
      ];
      final id = await s.add('documents', {
        'kind': 'letter',
        ...const Doc(
          kind: DocKind.letter,
          title: 'T',
          blocks: [Block('p', 'Hello'), Block('sig')],
          sigs: sigs,
        ).body(),
      });
      page(t, EditorPage(id));
      await wait(t);
      await t.ensureVisible(find.text('Add a column'));
      await tap(t, find.text('Add a column'));
      expect(find.text('Choose'), findsOneWidget);
      await tap(t, find.text('Choose'));
      await wait(t);
      final person = s.activeSigners.first;
      await tap(t, find.text(person.name).last);
      await wait(t);
      expect(find.text('Choose'), findsNothing);
      // A fifth, for someone new.
      await t.ensureVisible(find.text('Add a column'));
      await tap(t, find.text('Add a column'));
      await tap(t, find.text('Choose'));
      await wait(t);
      await tap(t, find.text('Someone new'));
      await wait(t);
      final f = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      );
      await t.enterText(
        (f.evaluate().isEmpty ? find.byType(TextField) : f).at(
          f.evaluate().isEmpty
              ? find.byType(TextField).evaluate().length - 3
              : 0,
        ),
        'Dr. New Person',
      );
      await t.enterText(
        (f.evaluate().isEmpty ? find.byType(TextField) : f).at(
          f.evaluate().isEmpty
              ? find.byType(TextField).evaluate().length - 2
              : 1,
        ),
        'Dean',
      );
      await tap(t, find.text('Save'));
      await wait(t);
      expect(find.text('Dr. New Person'), findsOneWidget);
      expect(s.activeSigners.any((x) => x.name == 'Dr. New Person'), isTrue);
      await tap(t, find.text('Dr. New Person'));
      await wait(t);
      await tap(t, find.text('Remove this column'));
      await wait(t);
      expect(find.text('Dr. New Person'), findsNothing);
      await t.pump(const Duration(seconds: 3));
      await wait(t);
      expect(s.docs.firstWhere((d) => d.id == id).sigs.map((x) => x.name), [
        'One',
        'Two',
        'Three',
        person.name,
      ]);
      // The heading can be changed, and the person stays.
      await tap(t, find.text(person.name));
      await wait(t);
      expect(find.text('Heading'), findsNothing);
      await tap(t, find.text('Reviewed by').last);
      // The sheet is still open. Closing it keeps the new heading and the person.
      Navigator.of(t.element(find.text('Someone new'))).pop();
      await wait(t);
      expect(find.text('Reviewed by'), findsNWidgets(2));
      expect(find.text(person.name), findsOneWidget);
      // The sixth column starts a new line under the first.
      for (var i = 0; i < 2; i++) {
        await t.ensureVisible(find.text('Add a column'));
        await tap(t, find.text('Add a column'));
      }
      final free = find.text('Choose');
      expect(free, findsNWidgets(2));
      expect(
        t.getTopLeft(free.at(1)).dy,
        greaterThan(t.getBottomLeft(free.at(0)).dy),
      );
      expect(
        t.getTopLeft(free.at(1)).dx,
        closeTo(t.getTopLeft(find.text('One')).dx, 1),
      );
      await t.ensureVisible(free.at(1));
      await tap(t, free.at(1));
      await wait(t);
      await tap(t, find.text(s.activeSigners[1].name).last);
      await wait(t);
      await t.pump(const Duration(seconds: 3));
      await wait(t);
      expect(
        s.docs
            .firstWhere((d) => d.id == id)
            .sigs
            .map((x) => '${x.label}: ${x.name}')
            .skip(3),
        [
          'Reviewed by: ${person.name}',
          'Approved by: ',
          'Approved by: ${s.activeSigners[1].name}',
        ],
      );
      expect(t.takeException(), isNull);
      await finish(t);
    },
  );

  testWidgets('editor: type, new line, erase line, undo, a change in words', (
    t,
  ) async {
    final s = await open(t, 'u1');
    final id = await s.add('documents', {
      'kind': 'letter',
      ...Doc(
        kind: DocKind.letter,
        title: 'Ground',
        blocks: layout(DocKind.letter, {
          'subject': 'Ground',
          'paras': ['We need the **main** ground on [date].'],
        }),
        sigs: defaultSigs(DocKind.letter, s.activeSigners, null),
        isFinal: true,
      ).body(),
    });
    page(t, EditorPage(id));
    await wait(t);
    expect(find.text('Final'), findsOneWidget);
    expect(find.text('1 to fill in'), findsOneWidget);
    final field = find.byWidgetPredicate(
      (w) =>
          w is TextField &&
          w.controller is RichText0 &&
          (w.controller as RichText0).words.startsWith('We need'),
    );
    await t.tap(field);
    await t.pump();
    await t.enterText(
      field,
      '${RichText0.zero}We need the main ground on 5 February.',
    );
    await t.pump();
    expect(find.text('Draft'), findsOneWidget);
    expect(find.textContaining('to fill in'), findsNothing);
    await t.pump(const Duration(seconds: 1));
    await t.pump();
    expect(
      s.doc(id)!.blocks[3].x,
      'We need the **main** ground on 5 February.',
    );
    expect(s.doc(id)!.isFinal, isFalse);
    // Enter in the middle makes two lines.
    await t.enterText(
      field,
      '${RichText0.zero}We need the main ground\n on 5 February.',
    );
    await t.pump(const Duration(seconds: 1));
    await t.pump();
    expect(
      [for (final b in s.doc(id)!.blocks.sublist(3, 5)) b.x],
      ['We need the **main** ground', 'on 5 February.'],
    );
    // Empty the new line, then Backspace removes it.
    final second = find.byWidgetPredicate(
      (w) =>
          w is TextField &&
          w.controller is RichText0 &&
          (w.controller as RichText0).words.startsWith('on 5'),
    );
    final c = (t.widget(second) as TextField).controller! as RichText0;
    c.value = const TextEditingValue(
      text: RichText0.zero,
      selection: TextSelection.collapsed(offset: 1),
    );
    await t.pump();
    c.value = const TextEditingValue(
      text: '',
      selection: TextSelection.collapsed(offset: 0),
    );
    await wait(t);
    await t.pump(const Duration(seconds: 1));
    expect(s.doc(id)!.blocks[4].t, 'sig');
    await tap(t, label('Undo'));
    await t.pump(const Duration(seconds: 1));
    expect(s.doc(id)!.blocks[4].t, 'p');
    // A change in the person's own words.
    await t.enterText(
      find.byWidgetPredicate(
        (w) =>
            w is TextField &&
            w.decoration?.hintText == 'Add or change anything',
      ),
      'change main to east',
    );
    await t.tap(label('Make this change'));
    await wait(t);
    await t.pump(const Duration(seconds: 2));
    expect(s.doc(id)!.blocks[3].x, 'We need the **east** ground');
    await finish(t);
  });

  testWidgets('offline: records stay readable, changes say why they failed', (
    t,
  ) async {
    final s = await open(t, 'u1');
    srv.off = true;
    await s.refresh();
    await t.pump();
    expect(find.text('Offline'), findsOneWidget);
    expect(find.text('Ambulance and first aid on route'), findsOneWidget);
    expect(
      await attempt(
        () => s.change('permissions', 'p0', {'status': 'approved'}),
      ),
      isFalse,
    );
    await wait(t);
    expect(
      find.text('No internet. Try again when you are online'),
      findsOneWidget,
    );
    await finish(t);
  });

  test(
    'saved copy opens with no internet, and logging out erases it',
    () async {
      final dir = Directory.systemTemp.createTempSync('warroom'),
          a = Store(FakeServer('u6'), cacheDir: dir);
      await a.start();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      final off = FakeServer('u6')..off = true, b = Store(off, cacheDir: dir);
      await b.start();
      expect(
        (b.me!.name, b.offline, b.perms.length, b.txs.length),
        ('Meera Joshi', true, 7, 0),
      );
      final other = Store(FakeServer('u4')..off = true, cacheDir: dir);
      await other.start();
      expect(other.perms, isEmpty);
      await b.logout();
      expect(dir.listSync(), isEmpty);
    },
  );

  test('PR team phone never holds contacts', () async {
    final dir = Directory.systemTemp.createTempSync('warroom'),
        a = Store(FakeServer('u4'), cacheDir: dir);
    await a.start();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final saved = File('${dir.path}/warroom-records.json').readAsStringSync();
    expect(saved.contains('Bluepeak'), isTrue);
    expect(RegExp('Neha|555 010|bluepeak.example').hasMatch(saved), isFalse);
  });

  test('reminders: own open work, the day before and on the day', () async {
    final a = Store(
      FakeServer('u1'),
      cacheDir: Directory.systemTemp.createTempSync('warroom'),
    );
    await a.start();
    expect(
      [for (final r in remindersFor(a)) '${r.at.day} ${r.title}: ${r.body}'],
      [
        '24 Loudspeaker use after 8 pm: Due tomorrow',
        '25 Loudspeaker use after 8 pm: Due today',
      ],
    );
    await a.change('permissions', 'p3', {'status': 'approved'});
    expect(remindersFor(a), isEmpty);
  });
}
