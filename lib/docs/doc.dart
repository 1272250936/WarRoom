import '../data/models.dart';
import '../format.dart';
import 'fixed.dart';
import 'house.dart';

enum DocKind {
  letter('Permission letter', 'Permission', 'To the university'), mou('MOU', 'MOU', 'With a sponsor'), proposal('Proposal', 'Proposal', 'To win a sponsor'), email('Email', 'Email', 'To a brand or person');
  const DocKind(this.label, this.tab, this.hint);
  final String label, tab, hint;
  static List<DocKind> of(Role r) => r.isAdmin ? values : r.writes ? const [mou, proposal] : const [];
}

/// One line or part of a document. Bold is written as **text**.
/// ttl title, date/dr date left/right, sub subject, p paragraph, h heading, s sub-heading,
/// b bullet, c small bullet, n small note, tbl table, sig signatures, page new page.
class Block {
  const Block(this.t, [this.x = '', this.lock = false]) : cols = const [], rows = const [];
  const Block.table(this.cols, this.rows) : t = 'tbl', x = '', lock = false;
  Block.fromJson(Json j) : t = j['t'], x = j['x'] ?? '', lock = j['lock'] == true, cols = List<String>.from(j['cols'] ?? const []), rows = [for (final r in j['rows'] ?? const []) List<String>.from(r)];
  final String t, x;
  /// Terms and conditions. The bot may never change these.
  final bool lock;
  final List<String> cols;
  final List<List<String>> rows;
  bool get isText => !const ['tbl', 'sig', 'page'].contains(t);
  Json toJson() => {'t': t, if (isText) 'x': x, if (lock) 'lock': true, if (t == 'tbl') ...{'cols': cols, 'rows': rows}};
  Block copy({String? t, String? x}) => Block(t ?? this.t, x ?? this.x, lock);
}

/// A box in the signature table. [ext] is the sponsor's own person.
class Sig {
  const Sig({this.label = '', this.name = '', this.title = '', this.org = '', this.signer, this.ext = false});
  Sig.fromJson(Json j) : label = j['l'] ?? '', name = j['n'] ?? '', title = j['t'] ?? '', org = j['o'] ?? '', signer = j['id'], ext = j['ext'] == true;
  Sig.of(Signer? s, [this.label = '']) : name = s?.name ?? '', title = s?.title ?? '', org = s?.org ?? '', signer = s?.id, ext = false;
  final String label, name, title, org;
  final String? signer;
  final bool ext;
  Sig withLabel(String l) => Sig(label: l, name: name, title: title, org: org, signer: signer, ext: ext);
  Json toJson() => {'l': label, 'n': name, 't': title, 'o': org, if (signer != null) 'id': signer, if (ext) 'ext': true};
}

class Doc {
  const Doc({this.id = '', required this.kind, required this.title, required this.blocks, required this.sigs, this.isFinal = false, this.permissionId, this.sponsorId, this.updated = ''});
  Doc.fromJson(Json j)
    : id = j['id'], kind = DocKind.values.byName(j['kind']), title = j['title'], isFinal = j['final'] ?? false, permissionId = j['permission_id'], sponsorId = j['sponsor_id'], updated = '${j['updated_at'] ?? ''}',
      blocks = [for (final b in j['blocks'] ?? const []) Block.fromJson(Json.from(b))], sigs = [for (final s in j['signatures'] ?? const []) Sig.fromJson(Json.from(s))];
  final String id, title, updated;
  final DocKind kind;
  final List<Block> blocks;
  final List<Sig> sigs;
  final bool isFinal;
  final String? permissionId, sponsorId;
  Json body() => {'title': title, 'blocks': [for (final b in blocks) b.toJson()], 'signatures': [for (final s in sigs) s.toJson()], 'final': isFinal};
}

// ---------- text helpers ----------
final _gap = RegExp(r'\[[A-Za-z][^\]\n]*\]');
final gapPattern = _gap;
/// Splits "a **b** c" into runs of (text, bold).
List<(String, bool)> runs(String x) {
  final out = <(String, bool)>[];
  var at = 0;
  for (final m in RegExp(r'\*\*(.+?)\*\*').allMatches(x)) {
    if (m.start > at) out.add((x.substring(at, m.start), false));
    out.add((m[1]!, true));
    at = m.end;
  }
  if (at < x.length) out.add((x.substring(at), false));
  return out;
}

String flat(String x) => runs(x).map((r) => r.$1).join();
int gapCount(List<Block> blocks) => blocks.fold(0, (a, b) => a + [b.x, ...b.cols, ...b.rows.expand((r) => r)].fold(0, (n, x) => n + _gap.allMatches(x).length));

String plainText(Doc d) => d.blocks.map((b) => switch (b.t) {
  'sig' => d.kind == DocKind.email
      ? ['Warm regards,', for (final s in d.sigs.take(1)) ...[s.name, s.title, s.org]].where((x) => x.isNotEmpty).join('\n')
      : d.sigs.map((s) => [s.label, s.name, s.title, s.org].where((x) => x.isNotEmpty).join('\n')).join('\n\n'),
  'page' => '',
  'tbl' => [b.cols, ...b.rows].map((r) => r.map(flat).join('\t')).join('\n'),
  'b' || 'c' => '• ${flat(b.x)}',
  _ => flat(b.x),
}).where((x) => x.isNotEmpty).join('\n\n');

// ---------- signatures ----------
/// As many as fit side by side on the page. The rest go on the next line.
const sigsAcross = 5;
List<List<Sig>> sigLines(List<Sig> all) => [for (var i = 0; i < all.length; i += sigsAcross) all.sublist(i, i + sigsAcross > all.length ? all.length : i + sigsAcross)];
const letterLabels = ['Prepared By', 'Reviewed by', 'Approved by', 'Approved by'];
List<Sig> defaultSigs(DocKind k, List<Signer> people, Sponsor? s) {
  Signer? p(String n) => people.where((x) => x.name.contains(n)).firstOrNull;
  final tejas = p('Tejas Kawde'), gadekar = p('Gadekar'), joshi = p('Hitesh Joshi');
  return switch (k) {
    DocKind.letter => [Sig.of(tejas, letterLabels[0]), Sig.of(gadekar, letterLabels[1]), Sig.of(joshi, letterLabels[2])],
    DocKind.mou => [Sig(ext: true, name: s?.contact ?? '', title: s?.name ?? ''), Sig.of(tejas), Sig.of(gadekar)],
    DocKind.email => [Sig.of(tejas)],
    DocKind.proposal => [],
  };
}

// ---------- the standard layouts ----------
String _s(Object? v) => v is String || v is num ? '$v'.trim() : '';
List<String> _l(Object? v) => v is List ? v.map(_s).where((x) => x.isNotEmpty).toList() : [];
String _subject(Object? v) => 'Subject: ${(_s(v).isEmpty ? '[subject]' : _s(v)).replaceFirst(RegExp(r'^subject:\s*', caseSensitive: false), '')}';

/// Builds the blocks from what the bot (or the person's own words) gave.
List<Block> layout(DocKind k, Json r) {
  final brand = _s(r['brand']).isEmpty ? '[brand name]' : _s(r['brand']), b = '**$brand**';
  List<Block> mk(String t, List<String> l) => [for (final x in l) Block(t, x)];
  switch (k) {
    case DocKind.letter:
      final a = r['annexure'], rows = a is Map && a['rows'] is List ? (a['rows'] as List).map((x) => x is List ? x.map(_s).toList() : <String>[]).where((x) => x.any((c) => c.isNotEmpty)).toList() : <List<String>>[];
      return [
        Block('date', '**Date:** ${dmy(today, '/')}'),
        Block('sub', _subject(r['subject'])),
        Block('p', _s(r['to']).isEmpty ? 'Respected faculty,' : _s(r['to'])),
        ...mk('p', _l(r['paras'])),
        const Block('sig'),
        if (rows.isNotEmpty) ...[
          const Block('page'),
          Block('sub', 'Annexure: ${_s((a as Map)['title']).replaceFirst(RegExp(r'^annexure:\s*', caseSensitive: false), '')}'),
          Block.table(a['cols'] is List ? (a['cols'] as List).map(_s).toList() : const [], rows),
        ],
      ];
    case DocKind.email:
      return [Block('sub', _subject(r['subject'])), Block('p', _s(r['to']).isEmpty ? 'Hello,' : _s(r['to'])), ...mk('p', _l(r['paras'])), const Block('sig')];
    case DocKind.mou:
      final run = r['scope'] == 'marathon', p = _s(r['partner']).isEmpty ? '[partner title]' : _s(r['partner']).replaceFirst(RegExp(r'^Official (?=.*Sponsor$)'), '').replaceFirst(RegExp(r'^(?!Official|\[)(?=.*Partner$)'), 'Official '), ours = _l(r['ours']), theirs = _l(r['theirs']).where((x) => !RegExp(r'^\*{0,2}coordination with', caseSensitive: false).hasMatch(x)).map(withGst).toList(), notes = _l(r['notes']);
      final money = theirs.any(isMoney), goods = theirs.any((x) => RegExp(r'in-kind|^\*{0,2}\d', caseSensitive: false).hasMatch(x) && !isMoney(x));
      bool noted(String x) => notes.any((n) => RegExp(x, caseSensitive: false).hasMatch(n));
      final fest = run ? 'the Aarohan Run for Peace Marathon 2027' : 'MIT-WPU Aarohan The Cultural Fest 2027';
      return [
        const Block('ttl', 'Memorandum of Understanding'),
        Block('dr', 'Date: ${dmy(today, '-')}'),
        Block('p', 'This Memorandum of Understanding (“MOU”) is made between **MIT-WPU Aarohan The Cultural Fest 2027** and **$brand, with respect to ${run ? '$fest scheduled on 24 January 2027' : 'their association as the $p of Aarohan 2027'}.**'),
        const Block('p', 'As per the agreement, we would like to confirm the association. The deliverables from both ends are as follows:'),
        // What is paid or given comes first, then what Aarohan gives for it.
        Block('h', 'Deliverables from $brand:'),
        ...mk('b', theirs.isEmpty ? ['[what the sponsor gives]'] : inOrder(theirs, placeOfTheirs)),
        Block('b', '$b will provide its logo and creatives, in **high resolution**, within the timelines specified by the Aarohan team.'),
        const Block('b', 'Coordination with the Aarohan team for the smooth execution of the agreed activations.'),
        Block('h', 'Deliverables from MIT-WPU Aarohan the Cultural Fest 2027${run ? ' – Run for Peace Marathon' : ''}:'),
        Block('b', '$b to be officially recognised as the **$p** of $fest.'),
        ...mk('b', ours.isEmpty ? ['[what Aarohan gives]'] : r['own'] == true ? ours : inOrder(ours)),
        Block('n', '*The size and placement of the $b logo on the **brand wall** and other printables will be decided by the MIT-WPU Marketing Department.'),
        // Both are in every such MOU of the team, so a missing one is asked for.
        if (money && !noted(r'\bpa(?:y|id)|instal|transfer')) const Block('n', '*The payment must be made by [payment date].'),
        if (goods && !noted(r'hand(?:ed|ing)?[ -]?over|deliver')) const Block('n', '*The specifications of the **in-kind items** and their **handover date** will be mutually **confirmed in writing** before handover.'),
        for (final n in notes) Block('n', '*${n.replaceFirst(RegExp(r'^\*(?!\*)'), '')}'),
        Block('n', run ? '*This MOU covers the **Aarohan Run for Peace Marathon**, scheduled for 24 January 2027, **only**.' : '*This MOU covers the association for **Aarohan The Cultural Fest 2027 only**.'),
        const Block('h', 'Terms & Conditions', true),
        for (final t in termsFor(theirs)) Block('c', t, true),
        const Block('sig'),
      ];
    case DocKind.proposal:
      final pk = r['packages'] is List ? (r['packages'] as List).whereType<Map>().toList() : <Map>[];
      final list = pk.isEmpty ? [{'name': '[package name]', 'items': ['[what is included]']}] : pk;
      return [
        for (final (t, x) in proposalPages) Block(t, x),
        const Block('page'),
        Block('h', list.length > 1 ? 'Sponsorship Options for $brand:' : 'Customized Sponsorship Package for $brand:'),
        for (final (i, (name, lines)) in [for (final p in list) packageLines(p, brand, many: list.length > 1)].indexed) ...[
          Block('s', list.length > 1 ? 'Package ${i + 1}: $name' : name),
          ...mk('b', lines),
        ],
      ];
  }
}

/// Words the bot cannot read, such as Hindi, go into the standard layout as they are.
Json ownWords(DocKind k, String text, {String brand = '', List<String> promised = const [], String need = ''}) {
  final s = text.split(RegExp(r'(?<=[.!?।])\s+|\n+')).map((x) => x.trim()).where((x) => x.isNotEmpty).toList();
  return switch (k) {
    DocKind.letter => {
      'subject': need.isEmpty ? '[subject]' : 'Request for Permission for $need',
      'paras': ['I am writing on behalf of Team Aarohan.', ...s, 'We kindly request you to grant us the necessary permission.'],
    },
    DocKind.email => {'subject': '[subject]', 'paras': s},
    // What was said is kept under Aarohan's points. People move lines in the editor.
    DocKind.mou => {'brand': brand, 'own': true, 'ours': [...promised, ...s]},
    DocKind.proposal => {'brand': brand, 'packages': [{'name': '[package name]', 'items': s}]},
  };
}

String titleFor(DocKind k, Json r, String brand) {
  if (k == DocKind.mou || k == DocKind.proposal) {
    final b = _s(r['brand']).isEmpty ? (brand.isEmpty ? 'sponsor' : brand) : _s(r['brand']);
    return k == DocKind.mou ? 'MOU with $b' : 'Proposal for $b';
  }
  final t = _s(r['subject']).replaceFirst(RegExp(r'^(subject:\s*)?(request for permission (for |to )?)?', caseSensitive: false), '');
  return t.isEmpty || t.startsWith('[') ? k.label : t[0].toUpperCase() + t.substring(1);
}

/// "2 x Instagram reel", for everything already promised to a sponsor.
List<String> promisedList(Iterable<PrItem> items) {
  final m = <String, int>{};
  for (final i in items) {
    m[i.name] = (m[i.name] ?? 0) + 1;
  }
  return [for (final e in m.entries) e.value > 1 ? '${e.value} x ${e.key}' : e.key];
}

/// The headings of an MOU's two lists: what Aarohan gives and what the sponsor gives. Older MOUs have them the other way round.
(int, int)? sides(List<Block> blocks) {
  final h = [for (final (i, b) in blocks.indexed) if (b.t == 'h' && !b.lock) i];
  if (h.length < 2) return null;
  return RegExp('aarohan|mit-wpu', caseSensitive: false).hasMatch(blocks[h[0]].x) ? (h[0], h[1]) : (h[1], h[0]);
}

/// New deliverables go to their place by importance, not to the end of the list. Says where each one goes.
List inPlace(DocKind k, List<Block> blocks, List edits) {
  if (k != DocKind.mou && k != DocKind.proposal) return edits;
  final both = k == DocKind.mou ? sides(blocks) : null, page = blocks.lastIndexWhere((b) => b.t == 'page');
  return [for (final e in edits) () {
    if (e is! Map || e['op'] != 'insert' || e['t'] != 'b' || e['after'] is! int) return e;
    final after = (e['after'] as int).clamp(-1, blocks.length - 1), head = blocks.sublist(0, after + 1).lastIndexWhere((b) => b.t == 'h' || b.t == 's');
    // In a proposal only the package has an order. The pages before it are the same in every proposal.
    if (head < 0 || (k == DocKind.mou ? both == null || head != both.$1 && head != both.$2 : head <= page)) return e;
    final place = both != null && head == both.$2 ? placeOfTheirs : placeOf, at = place('${e['x']}');
    var to = head;
    for (var i = head + 1; i < blocks.length && blocks[i].t == 'b'; i++) {
      if (place(blocks[i].x) <= at) to = i;
    }
    return {...e, 'after': to};
  }()];
}

/// Money and products have different terms. When the sponsor's points change, the right ones are put back.
/// Terms that a person has changed by hand are left alone. Gives the same list when nothing changes.
List<Block> rightTerms(List<Block> blocks) {
  final at = [for (final (i, b) in blocks.indexed) if (b.t == 'c' && b.lock) i], now = [for (final i in at) blocks[i].x];
  bool same(List<String> l) => l.length == now.length && l.indexed.every((x) => x.$2 == now[x.$1]);
  final heads = [for (final (i, b) in blocks.indexed) if (b.t == 'h') i];
  if (heads.length < 3 || !same(terms) && !same(moneyTerms)) return blocks;
  final (_, theirs) = sides(blocks)!;
  final want = termsFor([for (final b in blocks.skip(theirs + 1).takeWhile((b) => b.t != 'h')) if (b.t == 'b') b.x]);
  if (same(want)) return blocks;
  final out = [...blocks];
  for (final (n, i) in at.indexed) {
    out[i] = Block('c', want[n], true);
  }
  return out;
}

/// Applies the bot's edits. Line numbers are those before the change. Fixed and locked lines never change.
(List<Block>, Set<int>) applyEdits(List<Block> blocks, List edits) {
  final rep = <int, String>{}, del = <int>{}, ins = <int, List<Block>>{};
  bool ok(Object? n) => n is int && n >= 0 && n < blocks.length && blocks[n].isText && !blocks[n].lock;
  for (final e in edits.whereType<Map>()) {
    final x = _s(e['x']);
    if (e['op'] == 'replace' && ok(e['n']) && x.isNotEmpty) rep[e['n']] = x;
    if (e['op'] == 'delete' && ok(e['n'])) del.add(e['n']);
    if (e['op'] == 'insert' && e['after'] is int && x.isNotEmpty) {
      (ins[(e['after'] as int).clamp(-1, blocks.length - 1)] ??= []).add(Block(const ['p', 'b', 'h', 's', 'n', 'c'].contains(e['t']) ? e['t'] : 'p', x));
    }
  }
  final out = <Block>[], changed = <int>{};
  void add(int n) {
    for (final b in ins[n] ?? const <Block>[]) {
      changed.add(out.length);
      out.add(b);
    }
  }
  add(-1);
  for (final (n, b) in blocks.indexed) {
    if (!del.contains(n) || rep.containsKey(n)) {
      if (rep.containsKey(n)) changed.add(out.length);
      out.add(rep.containsKey(n) ? b.copy(x: rep[n]) : b);
    }
    add(n);
  }
  return (rightTerms(out), changed);
}
