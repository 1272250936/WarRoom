import 'package:warroom/docs/give.dart';
import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:warroom/data/models.dart';
import 'package:warroom/docs/doc.dart';
import 'package:warroom/docs/export_docx.dart';
import 'package:warroom/docs/export_pdf.dart';
import 'package:warroom/docs/fixed.dart';
import 'package:warroom/format.dart' as f;

final people = [for (final (n, t, o) in [('Tejas Kawde', 'Student Coordinator', 'Aarohan'), ('Dr. Sachin Gadekar', 'Faculty Coordinator', 'Aarohan'), ('Dr. Hitesh Joshi', 'Director of Student Affairs', 'MIT-WPU')]) Signer({'id': n, 'name': n, 'title': t, 'org': o})];
Doc make(DocKind k, Json r) => Doc(kind: k, title: titleFor(k, r, ''), blocks: layout(k, r), sigs: defaultSigs(k, people, null));
final mou = {'brand': 'BRAND', 'partner': 'Official Jewellery Partner', 'ours': ['**One Instagram post** featuring **BRAND**.'], 'theirs': ['**In-kind** 15 pieces.'], 'notes': ['*Returned by [date].']};
final letter = {'subject': 'Request for Permission for Main Ground', 'to': 'Respected faculty,', 'paras': [for (var i = 0; i < 5; i++) 'I am writing on behalf of **Team Aarohan** to request the ground. ' * 5], 'annexure': {'title': 'Volunteers', 'cols': ['Sr. No.', 'Name'], 'rows': [for (var i = 1; i < 40; i++) ['$i', 'Person $i']]}};

void main() {
  final shots = Directory('test/shots')..createSync(recursive: true);
  f.now = () => DateTime(2026, 12, 24, 10);
  test('MOU keeps all 13 terms word for word, and the fixed lines', () {
    final d = make(DocKind.mou, mou);
    final got = d.blocks.where((b) => b.t == 'c').map((b) => b.x).toList();
    final spec = File('reference/AAROHAN-APP-BUILD.md').readAsStringSync();
    expect(got, terms);
    expect(got.length, 13);
    for (final t in got) {
      expect(spec.contains(t), isTrue);
    }
    expect(d.blocks[d.blocks.indexWhere((b) => b.x.startsWith('Deliverables from MIT-WPU')) + 1].x, '**BRAND** to be officially recognised as the **Official Jewellery Partner** of MIT-WPU Aarohan The Cultural Fest 2027.');
    expect(d.blocks.any((b) => b.x.startsWith('**BRAND** will provide its logo and creatives, in **high resolution**')), isTrue);
    expect(d.sigs.first.ext, isTrue);
    expect(gapCount(d.blocks), 1);
  });
  test('the bot\'s edits touch only what they may', () {
    final d = make(DocKind.mou, mou), t = d.blocks.indexWhere((b) => b.t == 'c'), s = d.blocks.indexWhere((b) => b.t == 'sig');
    final (out, ch) = applyEdits(d.blocks, [
      {'op': 'replace', 'n': t, 'x': 'hacked'}, {'op': 'delete', 'n': t + 1}, {'op': 'delete', 'n': s}, {'op': 'delete', 'n': 999},
      {'op': 'replace', 'n': 6, 'x': 'Two posts.'}, {'op': 'insert', 'after': 6, 't': 'b', 'x': 'A kiosk.'}, {'op': 'delete', 'n': 8},
    ]);
    expect(out.where((b) => b.t == 'c').map((b) => b.x), terms);
    expect(out.where((b) => b.t == 'sig').length, 1);
    expect([out[6].x, out[7].x], ['Two posts.', 'A kiosk.']);
    expect(ch, {6, 7});
    expect(out.length, d.blocks.length);
  });
  test('money and dates', () {
    expect([f.inr(123000), f.inr(999), f.inr(12345678), f.inr(-500.5), f.inr(100000)], ['₹1,23,000', '₹999', '₹1,23,45,678', '−₹500.50', '₹1,00,000']);
    expect([f.inrShort(17600), f.inrShort(270000), f.inrShort(12000000), f.inrShort(950), f.inrShort(99990)], ['₹17.6K', '₹2.7L', '₹1.2Cr', '₹950', '₹99.9K']);
    expect([f.dueLabel(DateTime(2026, 12, 23)), f.dueLabel(DateTime(2026, 12, 24)), f.dueLabel(DateTime(2026, 12, 25)), f.dueLabel(DateTime(2026, 12, 30)), f.dueLabel(DateTime(2027, 1, 24))], ['1d late', 'Today', 'Tomorrow', '6 days', '24 Jan']);
  });
  test('saved and read back unchanged', () {
    final d = make(DocKind.letter, letter);
    final again = Doc.fromJson({'id': 'x', 'kind': 'letter', ...jsonDecode(jsonEncode(d.body()))});
    expect(jsonEncode(again.body()), jsonEncode(d.body()));
  });
  for (final (k, r) in [(DocKind.letter, letter), (DocKind.mou, mou), (DocKind.proposal, {'brand': 'BRAND', 'packages': [{'name': 'Co-Powered By', 'items': ['**Estimated Investment of Rs.50,000** (Excluding 18% GST).']}]}), (DocKind.email, {'subject': 'Hello & <welcome>', 'to': 'Hello Neha,', 'paras': ['Short note about ₹5,000.']})]) {
    test('${k.name} exports to PDF and Word', () async {
      final d = make(k, r), page = File('assets/letterhead.jpg').readAsBytesSync();
      final pdf = await toPdf(d, letterhead: page, regular: File('assets/fonts/Tinos_400Regular.ttf').readAsBytesSync().buffer.asByteData(), bold: File('assets/fonts/Tinos_700Bold.ttf').readAsBytesSync().buffer.asByteData());
      File('${shots.path}/${k.name}.pdf').writeAsBytesSync(pdf);
      final docx = toDocx(d, letterhead: page);
      File('${shots.path}/${k.name}.docx').writeAsBytesSync(docx);
      final z = ZipDecoder().decodeBytes(docx), xml = utf8.decode(z.findFile('word/document.xml')!.content as List<int>);
      expect(xml.contains('headerReference'), isTrue);
      if (k == DocKind.email) expect(xml.contains('Hello &amp; &lt;welcome&gt;'), isTrue);
      expect(pdf.length, greaterThan(50000));
    });
  }
  test('seven signature columns, one still empty, go on two lines in PDF and Word', () async {
    final d = Doc(kind: DocKind.letter, title: 'Five', blocks: const [Block('p', 'I am writing on behalf of Team Aarohan to request permission.'), Block('sig')], sigs: const [Sig(label: 'Prepared By', name: 'Tejas Kawde', title: 'Marketing Head', org: 'Aarohan'), Sig(label: 'Reviewed by', name: 'Dr. Sachin Gadekar', title: 'Faculty Coordinator', org: 'MIT-WPU'), Sig(label: 'Approved by', name: 'Dr. Hitesh Joshi', title: 'Associate Director', org: 'Student Affairs'), Sig(label: 'Approved by', name: 'Prof. Anuradha Deshpande', title: 'Head of Department', org: 'MIT-WPU'), Sig(label: 'Approved by'), Sig(label: 'Recommended by', name: 'Dr. Meera Kulkarni', title: 'Registrar', org: 'MIT-WPU'), Sig(label: 'Noted by', name: 'Ravi Patil', title: 'Estate Officer', org: 'MIT-WPU')]);
    final pdf = await toPdf(d, letterhead: File('assets/letterhead.jpg').readAsBytesSync(), regular: File('assets/fonts/Tinos_400Regular.ttf').readAsBytesSync().buffer.asByteData(), bold: File('assets/fonts/Tinos_700Bold.ttf').readAsBytesSync().buffer.asByteData());
    File('${shots.path}/five.pdf').writeAsBytesSync(pdf);
    final xml = utf8.decode(ZipDecoder().decodeBytes(toDocx(d, letterhead: File('assets/letterhead.jpg').readAsBytesSync())).findFile('word/document.xml')!.content as List<int>);
    expect('Approved by'.allMatches(xml).length, 3);
    expect(xml.contains('Choose'), isFalse);
    expect('<w:tbl>'.allMatches(xml).length, 2);
  });

  test('chosen deliverables: every one is written once, with its count', () {
    // The whole list of the app, one and three of each.
    final sql = File('supabase/migrations/20261224000001_warroom.sql').readAsStringSync(), names = [for (final m in RegExp(r"\('(?:Social media|Branding|On ground|Extras)','[^']+','([^']+)'\)").allMatches(sql)) m[1]!];
    expect(names.length, 31);
    for (final n in [1, 3]) {
      for (final name in names) {
        final l = withChosen(const [], {name: n}, 'Ben N Co').single;
        expect(l, isNot(matches(RegExp(r'[{}]'))), reason: name);
        if (!l.contains('raw media')) expect(l, contains('**Ben N Co**'), reason: name);
        if (n == 3) expect(l.toLowerCase(), matches(RegExp(r'three|x 3')), reason: name);
        // Its own line counts as written, so nothing comes twice.
        expect(withChosen([l], {name: n}, 'Ben N Co'), [l], reason: name);
      }
      final all = withChosen(const [], {for (final x in names) x: n}, 'X');
      expect(all.length, n == 1 ? 29 : 31);
    }
    expect(withChosen(const [], const {'Banners': 1, 'Posters': 1, 'Drone': 2}, ''), ['**[brand name]** logo on all **banners and posters**.', '**2 x Drone** for **[brand name]**.']);
    // Said with detail: kept. Another count: asked about.
    expect(withChosen(const ['Two reels on the first day.'], const {'Instagram reel': 2}, 'X'), ['Two reels on the first day.']);
    expect(withChosen(const ['Two reels on the first day.'], const {'Instagram reel': 3}, 'X'), ['Two reels on the first day [check: 3 x Instagram reel chosen].']);
    final r = <String, dynamic>{'brand': 'X', 'packages': [{'amount': 'Rs.50,000', 'items': ['A **kiosk** at the fest.']}, {'amount': 'Rs.90,000', 'items': []}]};
    addChosen(DocKind.proposal, r, const {'Kiosk at the fest': 1, 'Standee': 2});
    expect([for (final p in r['packages']) (p['items'] as List).length], [2, 2]);
  });
}
