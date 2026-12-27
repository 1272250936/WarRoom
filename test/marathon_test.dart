import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Tab;
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart' show PdfPageFormat;
import 'package:pdf/widgets.dart' as pw;
import 'package:warroom/contacts/dial.dart';
import 'package:warroom/contacts/sheet.dart';
import 'package:warroom/data/backend.dart';
import 'package:warroom/data/store.dart';
import 'package:warroom/format.dart' as f;
import 'package:warroom/main.dart';
import 'package:warroom/screens/marathon.dart';
import 'package:warroom/ui/kit.dart';
import 'package:warroom/ui_state.dart';
import 'fake.dart';

Uint8List text(String x) => Uint8List.fromList(utf8.encode(x));
Uint8List zip(Map<String, String> files) {
  final a = Archive();
  files.forEach((n, x) => a.addFile(ArchiveFile.bytes(n, utf8.encode(x))));
  return Uint8List.fromList(ZipEncoder().encode(a));
}

/// The smallest Excel file, with [rows] as the inside of sheetData.
Uint8List xlsx(
  String rows, {
  String shared = '',
  String target = 'worksheets/sheet1.xml',
  String at = 'xl/worksheets/sheet1.xml',
}) => zip({
  'xl/workbook.xml':
      '<workbook xmlns:r="r"><sheets><sheet name="One" sheetId="1" r:id="rId1"/></sheets></workbook>',
  'xl/_rels/workbook.xml.rels':
      '<Relationships><Relationship Id="rId1" Target="$target"/></Relationships>',
  'xl/sharedStrings.xml': '<sst>$shared</sst>',
  at: '<worksheet><sheetData>$rows</sheetData></worksheet>',
});
List<String> said(Uint8List b) => [
  for (final c in contactsIn(analyse(b)).contacts)
    '${c.name} ${c.phone.substring(3)}',
];

late FakeServer srv;
final dialled = <String>[];
Directory? dir;
Future<Store> open(
  WidgetTester t,
  String uid, {
  void Function(FakeServer)? before,
  bool again = false,
}) async {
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
  await t.pumpWidget(
    StoreScope(
      store: s,
      child: WarRoom(key: UniqueKey(), home: const Start()),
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
        return (await File(
          '${dir!.path}/warroom-records.json',
        ).readAsString()).contains(has);
      } catch (_) {
        return false;
      }
    });
    await t.pump();
    if (there!) return;
  }
  fail('the saved copy has no $has');
}

Finder label(String x) =>
    find.byWidgetPredicate((w) => w is Tap && w.label == x);
Future<void> tap(WidgetTester t, Finder x) async {
  await Scrollable.ensureVisible(t.element(x.first), alignment: .5);
  await t.pump(const Duration(milliseconds: 100));
  await t.tap(x.first);
  await wait(t);
}

/// The phone leaves the app for the call and comes back.
Future<void> away(WidgetTester t, {bool really = true}) async {
  for (final x in [
    AppLifecycleState.inactive,
    if (really) ...[
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
    ],
    AppLifecycleState.resumed,
  ]) {
    t.binding.handleAppLifecycleStateChanged(x);
  }
  await wait(t);
}

Object? result(int i) => srv.db['marathon_contacts']![i]['result'];

void main() {
  setUpAll(loadFonts);
  setUp(() {
    f.now = () => DateTime(2026, 12, 24, 8);
    dialled.clear();
    dial = (n) async {
      dialled.add(n);
      return true;
    };
    readSheetFile = (b) async => analyse(b);
  });

  group('phone numbers', () {
    test('every way of writing one', () {
      for (final x in [
        '9876543210',
        '98765 43210',
        '98765-43210',
        '09876543210',
        '919876543210',
        '+91 98765 43210',
        '+91-9876543210',
        '0091 9876543210',
        '(+91) 98765 43210',
        '+91 0 9876543210',
        ' 9876543210 ',
        '9876543210 / 9123456789',
        '12345, 9876543210',
        'Mob: 9876543210',
        '९८७६५४३२१०',
        '9876543210 (WhatsApp)',
        '9876543210 (2nd: 9123456789)',
        "'9876543210",
      ]) {
        expect(phoneOf(x), '+919876543210', reason: x);
      }
      expect(phoneOf('020 2546 1234'), '+912025461234');
      expect(phoneOf('+91 20 2546 1234'), '+912025461234');
      expect(phoneOf('+44 7911 123456'), '+447911123456');
      expect(phoneOf('+1 (415) 555-2671'), '+14155552671');
    });
    test('what is not one', () {
      for (final x in [
        '',
        '-',
        'NA',
        '98765',
        '1234567890',
        '98765432101',
        '12/05/2004',
        '2027-01-24',
        'Pune 411038',
        '123456789012',
        '0',
        'asha@mail.example',
        '+91',
      ]) {
        expect(phoneOf(x), null, reason: x);
      }
    });
  });

  group('sheets', () {
    test('read beside the app, as on the phone', () async {
      final b = File('test/files/runners.xlsx').readAsBytesSync();
      expect(contactsIn(await compute(analyse, b)).contacts.length, 62);
      await expectLater(
        compute(analyse, text('hello')),
        throwsA(isA<SheetOops>()),
      );
    });
    test(
      'a real Excel file: title rows, three sheets, an emergency column, a repeat and a gap',
      () {
        final l = analyse(File('test/files/runners.xlsx').readAsBytesSync()),
            x = contactsIn(l);
        expect([for (final s in l) s.$1.name], ['Pune', 'Mumbai']);
        expect([x.contacts.length, x.twice, x.bad], [62, 1, 1]);
        expect(x.contacts.first, (
          name: 'Runner Aa Patil',
          phone: '+919811100000',
        ));
        expect(x.contacts[60], (name: 'Asha Kale', phone: '+919833300001'));
        expect(x.contacts[61], (name: 'Ravi More', phone: '+919833300002'));
      },
    );
    test('the ways Excel stores a box', () {
      const row =
          '<row r="1"><c r="A1" t="s"><v>0</v></c><c r="C1" t="inlineStr"><is><t>Mobile</t></is></c></row>';
      const shared =
          '<si><t>Name</t></si><si><r><t>Asha </t></r><r><t>Kale</t></r><rPh><t>no</t></rPh></si>';
      for (final (to, at) in [
        ('worksheets/sheet1.xml', 'xl/worksheets/sheet1.xml'),
        ('/xl/worksheets/sheet1.xml', 'xl/worksheets/sheet1.xml'),
        ('worksheets/Sheet1.xml', 'xl/worksheets/sheet1.xml'),
      ]) {
        expect(
          said(
            xlsx(
              '$row<row r="2"><c r="A2" t="s"><v>1</v></c><c r="C2"><v>9.87654321E9</v></c></row><row r="3"><c r="A3" t="str"><f>A2</f><v>Ravi</v></c><c r="C3"><v>9123456789.0</v></c></row><row r="4"/><row r="5"><c r="C5" t="e"><v>#N/A</v></c></row>',
              shared: shared,
              target: to,
              at: at,
            ),
          ),
          ['Asha Kale 9876543210', 'Ravi 9123456789'],
        );
      }
      // No positions, and names with a prefix, as some other programs write them.
      final b = zip({
        'xl/workbook.xml':
            '<x:workbook xmlns:x="x" xmlns:r="r"><x:sheets><x:sheet name="One" r:id="a"/></x:sheets></x:workbook>',
        'xl/_rels/workbook.xml.rels':
            '<Relationships><Relationship Id="a" Target="s.xml"/></Relationships>',
        'xl/s.xml':
            '<x:worksheet xmlns:x="x"><x:sheetData><x:row><x:c t="inlineStr"><x:is><x:t>Asha</x:t></x:is></x:c><x:c><x:v>9876543210</x:v></x:c></x:row></x:sheetData></x:worksheet>',
      });
      expect(said(b), ['Asha 9876543210']);
    });
    test('CSV: commas, semicolons, tabs, quotes and marks at the start', () {
      const want = ['Asha Kale 9876543210', 'Ravi 9123456789'];
      expect(
        said(text('Name,Phone\nAsha Kale,9876543210\nRavi,9123456789\n')),
        want,
      );
      expect(
        said(
          text(
            '\uFEFFName;Phone\r\n"Asha Kale";"98765 43210"\r\nRavi;9123456789',
          ),
        ),
        want,
      );
      expect(
        said(text('Phone\tName\n9876543210\tAsha Kale\n\n9123456789\tRavi')),
        want,
      );
      expect(said(text('9876543210,Asha Kale\n9123456789,Ravi')), want);
      expect(said(text('Name,Phone\n"Kale, ""Asha""",9876543210')), [
        'Kale, "Asha" 9876543210',
      ]);
      expect(
        said(
          Uint8List.fromList([
            0xFF,
            0xFE,
            for (final c in 'Name\tPhone\nआशा\t9876543210'.codeUnits) ...[
              c & 255,
              c >> 8,
            ],
          ]),
        ),
        ['आशा 9876543210'],
      );
    });
    test('the right columns are found', () {
      expect(
        said(
          text(
            'Timestamp,Parent Name,Parent Mobile,Student Name,WhatsApp No\n1/2/2026,Father One,9111111111,Asha,9876543210\n1/2/2026,Father Two,9222222222,Ravi,9123456789',
          ),
        ),
        ['Asha 9876543210', 'Ravi 9123456789'],
      );
      expect(
        said(
          text(
            'Gender,City,Runner,Contact\nMale,Pune,Asha,9876543210\nMale,Pune,Ravi,9123456789',
          ),
        ),
        ['Asha 9876543210', 'Ravi 9123456789'],
      );
      expect(
        said(
          text(
            'Event Name,College Name,Name,Emergency contact number,Contact number\nRun,MIT,Asha,9111111111,9876543210',
          ),
        ),
        ['Asha 9876543210'],
      );
      expect(said(text('नाव,मोबाईल\nआशा काळे,9876543210')), [
        'आशा काळे 9876543210',
      ]);
      expect(
        said(
          text(
            'Male,Asha,9876543210\nMale,Ravi,9123456789\nMale,Meera,9123456780',
          ),
        ),
        ['Asha 9876543210', 'Ravi 9123456789', 'Meera 9123456780'],
      );
      expect(said(text('9876543210\n9123456789')), [
        'No name 9876543210',
        'No name 9123456789',
      ]);
      expect(said(text('Name,Phone\n,9876543210')), ['No name 9876543210']);
    });
    test('another column can be chosen by hand', () {
      final (s, c) = analyse(
        text(
          'Name,Phone,Other,Nick\nAsha,9876543210,9111111111,Ash\nRavi,9123456789,,Rav',
        ),
      ).single;
      List<String> l(Columns c) => [
        for (final x in contactsIn([(s, c)]).contacts)
          '${x.name} ${x.phone.substring(3)}',
      ];
      expect(l(c.change(s, phone: 2)), ['Asha 9111111111']);
      expect(l(c.change(s, name: 3)), ['Ash 9876543210', 'Rav 9123456789']);
      expect(l(c.change(s, name: -1)).first, 'No name 9876543210');
      expect(l(c.change(s, phone: 0)), isEmpty);
    });
    test('files that cannot be used say why', () {
      void no(Uint8List b, String why) => expect(
        () => analyse(b),
        throwsA(
          isA<SheetOops>().having((e) => e.message, 'words', contains(why)),
        ),
      );
      no(Uint8List(0), 'empty');
      no(
        Uint8List.fromList([0xD0, 0xCF, 0x11, 0xE0, 0, 0]),
        'Save it as .xlsx',
      );
      no(Uint8List.fromList([0x50, 0x4B, 3, 4, 9, 9, 9]), 'Excel');
      no(zip({'word/document.xml': '<a/>'}), 'not an Excel');
      no(xlsx('<row><c><v>'), 'could not be read');
      no(xlsx(''), 'No phone numbers');
      no(text('Name,Phone\nAsha,12'), 'No phone numbers');
      no(text('%PDF-1.4 9876543210'), 'scan or a picture');
      no(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0, 0, 1]), 'Choose an Excel');
    });
    test('ten thousand people take a moment, not a minute', () {
      final b = StringBuffer('Name,Phone\n');
      for (var i = 0; i < 10000; i++) {
        b.writeln('Runner $i,${9800000000 + i}');
      }
      final w = Stopwatch()..start();
      expect(contactsIn(analyse(text('$b'))).contacts.length, 10000);
      expect(w.elapsedMilliseconds, lessThan(8000));
    });
  });

  group('PDF', () {
    List<String> all(Uint8List b) => [
      for (final c in contactsIn(analyse(b)).contacts) '${c.name} ${c.phone}',
    ];
    Uint8List file(String n) => File('test/files/$n').readAsBytesSync();
    // The same list, saved by different programs. One name is so long that it runs over several lines.
    final want = all(file('list.xlsx'));
    for (final n in [
      'word',
      'edge-b',
      'edge-c',
      'python-3',
      'python-42',
      'excel',
    ]) {
      test('made by $n: every person, in order, with their own number', () {
        final got = all(file('$n.pdf')),
            l = n.startsWith('python') ? want.take(37).toList() : want;
        expect(got.length, l.length);
        for (final (i, x) in l.indexed) {
          // Excel gives no sign that the long name belongs together, so there only its end is read.
          n == 'excel' && i == 7
              ? expect(x, endsWith(got[i]))
              : expect(got[i], x);
        }
      });
    }

    Future<Uint8List> made(
      List<pw.Widget> x, {
      PdfPageFormat page = PdfPageFormat.a4,
      bool small = true,
    }) {
      final d = pw.Document(compress: small)
        ..addPage(pw.MultiPage(pageFormat: page, build: (_) => x));
      return d.save();
    }

    List<List<String>> people(int n) => [
      ['Name', 'Mobile'],
      for (var i = 0; i < n; i++)
        [
          'Runner ${String.fromCharCode(65 + i % 26)} Kale',
          '${9811100000 + i}',
        ],
    ];
    test('packed or not, upright or wide, one page or many', () async {
      for (final small in [true, false]) {
        for (final page in [PdfPageFormat.a4, PdfPageFormat.a4.landscape]) {
          final b = await made(
                [pw.TableHelper.fromTextArray(data: people(90))],
                page: page,
                small: small,
              ),
              l = all(b);
          expect(
            [l.length, l.first, l.last],
            [90, 'Runner A Kale +919811100000', 'Runner L Kale +919811100089'],
          );
        }
      }
    });
    test('a list without a table, and numbers only', () async {
      expect(
        all(
          await made([
            for (final r in people(30).skip(1)) pw.Text('${r[0]}      ${r[1]}'),
          ]),
        ).last,
        'Runner D Kale +919811100029',
      );
      expect(
        all(await made([for (final r in people(5).skip(1)) pw.Text(r[1])])),
        [for (var i = 0; i < 5; i++) 'No name +91${9811100000 + i}'],
      );
    });
    test('a page lying on its side', () async {
      final l = all(
        await made([
          pw.Transform.rotateBox(
            angle: 1.5707963,
            child: pw.SizedBox(
              width: 600,
              child: pw.TableHelper.fromTextArray(data: people(12)),
            ),
          ),
        ]),
      );
      expect([l.length, l.first], [12, 'Runner A Kale +919811100000']);
    });
    test('what cannot be read safely says so', () async {
      Matcher why(String x) => throwsA(
        isA<SheetOops>().having((e) => e.message, 'words', contains(x)),
      );
      final scan = await made([pw.Container(width: 100, height: 100)]);
      expect(() => analyse(scan), why('scan or a picture'));
      final plain = latin1.decode(
        await made([
          pw.TableHelper.fromTextArray(data: people(12)),
        ], small: false),
      );
      expect(
        () => analyse(
          latin1.encode(plain.replaceFirst('/Root', '/Encrypt 9 0 R /Root')),
        ),
        why('locked'),
      );
      // Letters laid invisibly over a scan are a guess.
      expect(
        () => analyse(latin1.encode(plain.replaceAll('BT ', 'BT 3 Tr '))),
        why('scan or a picture'),
      );
      final none = await made([pw.Text('A letter with no list in it')]);
      expect(() => analyse(none), why('No phone numbers'));
    });
    test(
      'a letter that cannot be read is never left out of a number',
      () => expect(phoneOf('98765\uFFFD43210'), null),
    );
    test('a damaged file never freezes or breaks the app', () {
      final b = file('python-3.pdf');
      for (var i = 0; i < 60; i++) {
        final x = i.isEven
            ? Uint8List.sublistView(b, 0, b.length * i ~/ 60)
            : (Uint8List.fromList(b)..fillRange(
                b.length * i ~/ 61,
                b.length * i ~/ 61 + 40,
                65 + i % 20,
              ));
        try {
          analyse(x);
        } on SheetOops catch (_) {}
      }
    });
  });

  testWidgets('a PDF is uploaded like an Excel sheet', (t) async {
    pickSheetFile = () async => File('test/files/word.pdf').readAsBytesSync();
    await open(t, 'u7');
    ui.go(Tab.marathon);
    await wait(t);
    await tap(t, label('Upload Excel or PDF'));
    expect(find.text('Contact Number'), findsWidgets);
    await tap(t, find.text('Add 127 contacts'));
    expect(srv.db['marathon_contacts']!.length, 127);
    expect(srv.db['marathon_contacts']!.first['phone'], '+919811100000');
    await finish(t);
  });

  testWidgets('each marathon role sees only its own tabs', (t) async {
    for (final (u, there, not) in [
      (
        'u7',
        ['Home', 'Marathon', 'My calls'],
        ['Finance', 'Permissions', 'Search'],
      ),
      (
        'u8',
        ['Home', 'My calls'],
        ['Marathon', 'Finance', 'Search', 'PR work'],
      ),
    ]) {
      await open(t, u);
      for (final x in there) {
        expect(label(x), findsOneWidget, reason: '$u $x');
      }
      for (final x in not) {
        expect(label(x), findsNothing, reason: '$u $x');
      }
    }
    await open(t, 'u1');
    expect(find.text('Marathon calls'), findsOneWidget);
    await open(t, 'u2');
    expect(find.text('Marathon calls'), findsNothing);
    await finish(t);
  });

  testWidgets(
    'upload, check, add, and give the next ones in order to two people and to yourself',
    (t) async {
      pickSheetFile = () async =>
          File('test/files/runners.xlsx').readAsBytesSync();
      final s = await open(t, 'u7');
      await tap(t, label('Marathon'));
      await tap(t, find.text('Upload Excel or PDF'));
      expect(find.text('All 2 sheets'), findsOneWidget);
      expect(find.text('Runner Aa Patil'), findsOneWidget);
      await tap(t, find.text('Add 62 contacts'));
      expect(srv.db['marathon_contacts']!.length, 62);
      expect(find.text('of 62 contacts not given yet'), findsOneWidget);
      Future<void> give(String n, String who) async {
        await tap(t, find.text('Give contacts'));
        await t.enterText(find.byType(TextField).last, n);
        if (who != 'Dev Kale') {
          await tap(t, find.text('Dev Kale').last);
          await tap(t, find.text(who).last);
        }
        await tap(t, find.text('Give').last);
      }

      await give('70', 'Dev Kale');
      expect(find.text('Only 62 left'), findsOneWidget);
      await t.enterText(find.byType(TextField).last, '30');
      await tap(t, find.text('Give').last);
      await give('20', 'Sana Sheikh');
      await give('5', 'Me');
      List<int> of(String id) => [
        for (final r in s.runners)
          if (r.assignedTo == id) r.seq,
      ];
      expect(of('u9'), [for (var i = 1; i <= 30; i++) i]);
      expect(of('u8'), [for (var i = 31; i <= 50; i++) i]);
      expect(of('u7'), [51, 52, 53, 54, 55]);
      expect(find.text('0 of 30 answered'), findsOneWidget);
      await tap(t, label('My calls'));
      expect(find.byType(RunnerRow), findsNWidgets(5));
      // The same file again adds nothing.
      await tap(t, label('Marathon'));
      await tap(t, label('Upload Excel or PDF'));
      expect(find.text('Nothing new to add'), findsOneWidget);
      expect(find.text('Already in the app'), findsOneWidget);
      await finish(t);
    },
  );

  testWidgets('one sheet and another column can be chosen before adding', (
    t,
  ) async {
    pickSheetFile = () async =>
        File('test/files/runners.xlsx').readAsBytesSync();
    await open(t, 'u7');
    ui.go(Tab.marathon);
    await wait(t);
    await tap(t, label('Upload Excel or PDF'));
    await tap(t, find.text('All 2 sheets'));
    await tap(t, find.text('Pune'));
    expect(find.text('Full Name'), findsOneWidget);
    await tap(t, find.text('Mobile Number'));
    await tap(t, find.text('Emergency Contact').last);
    expect(find.text('+91 98222 00000'), findsOneWidget);
    expect(find.text('Add 61 contacts'), findsOneWidget);
    await finish(t);
  });

  testWidgets('a broken upload says so, and trying again adds only the rest', (
    t,
  ) async {
    await open(t, 'u7');
    ui.go(Tab.marathon);
    await wait(t);
    pickSheetFile = () async => text('hello');
    await tap(t, label('Upload Excel or PDF'));
    expect(
      find.text('No phone numbers were found in that file'),
      findsOneWidget,
    );
    hideToast();
    await wait(t);
    pickSheetFile = () async => null;
    await tap(t, label('Upload Excel or PDF'));
    expect(find.byType(SheetPage), findsNothing);
    pickSheetFile = () async => text(
      'Name,Phone\n${[for (var i = 0; i < 1200; i++) 'R$i,${9800000000 + i}'].join('\n')}',
    );
    await tap(t, label('Upload Excel or PDF'));
    srv.off = true;
    await tap(t, find.text('Add 1200 contacts'));
    expect(
      find.text('No internet. Try again when you are online'),
      findsOneWidget,
    );
    srv.off = false;
    await tap(t, find.text('Add 1200 contacts'));
    expect(srv.log.where((x) => x == 'run add_marathon_contacts').length, 3);
    expect(srv.db['marathon_contacts']!.length, 1200);
    expect(find.byType(SheetPage), findsNothing);
    await finish(t);
  });

  testWidgets('a team member calls, comes back and answers', (t) async {
    await open(
      t,
      'u8',
      before: (s) => s
        ..contacts(3, to: 'u8')
        ..contacts(2, to: 'u9'),
    );
    await tap(t, find.text('To call'));
    expect(find.byType(RunnerRow), findsNWidgets(3));
    expect(find.text('+91 98000 00000'), findsOneWidget);
    await tap(t, label('Call Runner 1'));
    expect(dialled, ['+919800000000']);
    // A question on top of the app is not the end of the call.
    await away(t, really: false);
    expect(find.text('How did the call go?'), findsNothing);
    await away(t);
    expect(find.text('How did the call go?'), findsOneWidget);
    await tap(t, find.text('Registered').last);
    expect(result(0), 'registered');
    expect(find.byType(RunnerRow), findsNWidgets(2));
    // No answer: goes to the end.
    await tap(t, label('Call Runner 2'));
    await away(t);
    await tap(t, find.text('No answer, call later'));
    expect(result(1), null);
    expect(
      [
        for (final r in t.widgetList<RunnerRow>(find.byType(RunnerRow)))
          r.r.name,
      ],
      ['Runner 3', 'Runner 2'],
    );
    // Coming back without a call asks nothing.
    await away(t);
    expect(find.text('How did the call go?'), findsNothing);
    // Closing the question notes nothing.
    await tap(t, label('Call Runner 3'));
    await away(t);
    await tap(t, label('Close'));
    expect(result(2), null);
    // An answer can be changed.
    await tap(t, find.text('Registered'));
    await tap(t, find.text('Runner 1'));
    await tap(t, find.text('Rejected').last);
    expect(result(0), 'rejected');
    expect(find.text('Nobody here yet'), findsOneWidget);
    await finish(t);
  });

  testWidgets(
    'the question still comes if the phone closed the app during the call',
    (t) async {
      await open(t, 'u8', before: (s) => s.contacts(3, to: 'u8'));
      ui.go(Tab.calls);
      await wait(t);
      await tap(t, label('Call Runner 2'));
      await saved(t, '"calling":"c1"');
      await t.pumpWidget(const SizedBox());
      final s = await open(t, 'u8', again: true);
      await wait(t);
      expect(find.text('How did the call go?'), findsOneWidget);
      expect(find.text('Runner 2'), findsWidgets);
      await tap(t, find.text('Probable').last);
      expect(result(1), 'probable');
      expect(s.calling, null);
      await finish(t);
    },
  );

  testWidgets('a phone that cannot call says so and asks nothing', (t) async {
    dial = (_) async => false;
    await open(t, 'u8', before: (s) => s.contacts(1, to: 'u8'));
    ui.go(Tab.calls);
    await wait(t);
    await tap(t, label('Call Runner 1'));
    expect(find.text('This phone could not place the call'), findsOneWidget);
    await away(t);
    expect(find.text('How did the call go?'), findsNothing);
    await finish(t);
  });

  testWidgets(
    'answers given with no internet are kept, survive a restart, and are sent later',
    (t) async {
      var s = await open(t, 'u8', before: (s) => s.contacts(4, to: 'u8'));
      ui.go(Tab.calls);
      await wait(t);
      srv.off = true;
      await tap(t, find.text('Runner 1'));
      await tap(t, find.text('Registered').last);
      expect(find.byType(RunnerRow), findsNWidgets(3));
      expect(
        find.textContaining('1 answer is kept on this phone'),
        findsOneWidget,
      );
      expect(result(0), null);
      // Logging out now would lose it.
      await tap(t, label('Home'));
      await tap(t, label('Your account'));
      await tap(t, find.text('Log out'));
      expect(find.textContaining('Go online first'), findsOneWidget);
      expect(srv.uid, 'u8');
      await saved(t, '"c0":"registered"');
      hideToast();
      await t.pumpWidget(const SizedBox());
      s = await open(t, 'u8', again: true);
      expect(s.unsent, 1);
      expect(s.runners.first.result?.name, 'registered');
      srv.off = false;
      // Coming back to the app sends it, with nothing tapped.
      await away(t);
      expect(result(0), 'registered');
      expect([s.unsent, s.offline], [0, false]);
      await finish(t);
    },
  );

  testWidgets(
    'a trouble on the server keeps the answer, a contact taken back gives it up',
    (t) async {
      final s = await open(t, 'u8', before: (s) => s.contacts(2, to: 'u8'));
      ui.go(Tab.calls);
      await wait(t);
      srv.refuse = Oops('That did not work. Try again');
      await tap(t, find.text('Runner 1'));
      await tap(t, find.text('Probable').last);
      expect([s.unsent, s.runners.first.result?.name], [1, 'probable']);
      srv.refuse = null;
      await t.pump(const Duration(seconds: 16));
      expect([s.unsent, result(0)], [0, 'probable']);
      srv.db['marathon_contacts']![1]['assigned_to'] = 'u9';
      await tap(t, find.text('Runner 2'));
      await tap(t, find.text('Registered').last);
      expect(
        find.text('This contact is not with you any more'),
        findsOneWidget,
      );
      expect([s.unsent, result(1)], [0, null]);
      unawaited(s.refresh());
      await wait(t);
      expect(s.runners.length, 1);
      await finish(t);
    },
  );

  testWidgets(
    'the admin sees the three sections, searches, takes back and deletes',
    (t) async {
      await open(
        t,
        'u7',
        before: (s) {
          s
            ..contacts(60, to: 'u8')
            ..contacts(10);
          for (final (i, r) in [
            'probable',
            'registered',
            'rejected',
            'registered',
          ].indexed) {
            s.db['marathon_contacts']![i]['result'] = r;
          }
        },
      );
      ui.go(Tab.marathon);
      await wait(t);
      await tap(t, find.text('Registered'));
      expect(find.byType(RunnerRow), findsNWidgets(2));
      expect(find.text('+91 98000 00001 · Sana Sheikh'), findsOneWidget);
      await tap(t, label('Back'));
      await tap(t, find.text('Sana Sheikh'));
      expect(find.byType(RunnerRow, skipOffstage: false), findsNWidgets(50));
      await tap(t, find.text('Show more'));
      expect(find.byType(RunnerRow, skipOffstage: false), findsNWidgets(56));
      await t.enterText(find.byType(TextField), '98000 00042');
      await wait(t);
      expect(find.byType(RunnerRow), findsOneWidget);
      final scaffold = t.widget<Scaffold>(
        find
            .descendant(
              of: find.byType(CallerPage),
              matching: find.byType(Scaffold),
            )
            .first,
      );
      expect(scaffold.resizeToAvoidBottomInset, isFalse);
      await t.enterText(find.byType(TextField), 'runner 42');
      await wait(t);
      expect(find.byType(RunnerRow), findsOneWidget);
      await tap(t, find.text('Take back these 56'));
      await tap(t, find.text('Take back'));
      expect(
        srv.db['marathon_contacts']!
            .where((c) => c['assigned_to'] == 'u8')
            .length,
        4,
      );
      final searchFocus = FocusManager.instance.primaryFocus;
      await tap(t, label('Back'));
      expect(searchFocus?.hasFocus, isFalse);
      expect(find.text('66'), findsOneWidget);
      await tap(t, find.text('Delete the contacts not given yet'));
      await tap(t, find.text('Cancel'));
      expect(srv.db['marathon_contacts']!.length, 70);
      await tap(t, find.text('Delete the contacts not given yet'));
      await tap(t, find.text('Delete'));
      expect(srv.db['marathon_contacts']!.length, 4);
      await finish(t);
    },
  );

  for (final u in ['u1', 'u7']) {
    testWidgets(
      '$u deletes the whole list: gone from the server and from the phone',
      (t) async {
        final s = await open(
          t,
          u,
          before: (s) {
            s
              ..contacts(5, to: 'u8')
              ..contacts(3);
            s.db['marathon_contacts']![0]['result'] = 'registered';
          },
        );
        u == 'u1'
            ? unawaited(
                push(
                  t.element(find.byType(Scaffold).first),
                  const MarathonPage(),
                ),
              )
            : ui.go(Tab.marathon);
        await wait(t);
        await t.ensureVisible(find.text('Delete the whole list'));
        await tap(t, find.text('Delete the whole list'));
        expect(find.text('Delete all 8 contacts?'), findsOneWidget);
        expect(find.textContaining('1 answer is lost too'), findsOneWidget);
        await tap(t, find.text('Cancel'));
        expect(srv.db['marathon_contacts'], hasLength(8));
        await tap(t, find.text('Delete the whole list'));
        await tap(t, find.text('Delete'));
        await wait(t);
        expect(srv.db['marathon_contacts'], isEmpty);
        expect(s.runners, isEmpty);
        expect(find.text('Delete the whole list'), findsNothing);
        await saved(t, '"marathon_contacts":[]');
        expect(
          [
            for (final x in dir!.listSync(recursive: true))
              if (x is File) x.readAsStringSync(),
          ].join(),
          isNot(contains('Runner 1')),
        );
        await finish(t);
      },
    );
  }

  testWidgets('two answers in a row with a slow net: the last one counts', (
    t,
  ) async {
    final s = await open(t, 'u8', before: (s) => s.contacts(1, to: 'u8'));
    unawaited(s.mark('c0', 'probable'));
    unawaited(s.mark('c0', 'registered'));
    unawaited(s.refresh());
    await wait(t);
    expect(
      [result(0), s.runners.first.result?.name, s.unsent],
      ['registered', 'registered', 0],
    );
    await finish(t);
  });

  testWidgets('the super admin does all of it from Home', (t) async {
    await open(
      t,
      'u1',
      before: (s) => s
        ..contacts(3, to: 'u1')
        ..contacts(2),
    );
    await tap(t, find.text('Marathon calls'));
    expect(find.text('Give contacts'), findsOneWidget);
    await tap(t, find.text('My calls'));
    await tap(t, label('Call Runner 1'));
    await away(t);
    await tap(t, find.text('Rejected').last);
    expect(result(0), 'rejected');
    await finish(t);
  });
}
