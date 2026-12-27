import 'dart:convert';
import '../data/store.dart';
import '../data/models.dart';
import '../docs/doc.dart';
import '../docs/give.dart';
import '../docs/house.dart' show packageLines;
import '../format.dart' show inr;
import 'bot.dart';
import 'learner.dart' show stems;
import 'words.dart';

/// Writing with the free online AI. Each function gives null when it cannot be used (no internet,
/// no key, the day's free limit used up, or a figure nobody said), and the bot on the phone writes instead.
Future<Json?> draftOnline(Store s, DocKind k, String said, Known known, {String? permissionId, String? sponsorId}) async {
  final text = Bot.canRead(said) ? tidyFacts(said) : said;
  try {
    final r = await s.api.call('write-document', {'kind': k.name, 'said': text, 'permission_id': permissionId, 'sponsor_id': sponsorId, if (k == DocKind.mou || k == DocKind.proposal) 'chosen': [for (final e in known.chosen.entries) '${e.value} x ${e.key}']});
    for (final f in ['subject', 'to', 'brand', 'partner']) {
      if (r[f] is String) r[f] = flat(r[f]);
    }
    if (k == DocKind.email && r['paras'] is List) r['paras'] = [for (final (i, p) in (r['paras'] as List).indexed) if (i > 0 || !rx(r'^(hello|hi|dear)\b[^.\n]{0,60},?\s*$').hasMatch(flat('$p').trim())) p];
    // The contact's name never goes online, so the greeting is written here.
    if (k == DocKind.email && known.contact.isNotEmpty) r['to'] = 'Hello ${known.contact},';
    final source = [said, text, known.need, known.events, ...known.names, ...known.brands, ...known.promised, for (final e in known.chosen.entries) '${e.value} x ${e.key}', ...layout(k, const {}).map((b) => b.x), if (k == DocKind.mou) ...layout(k, const {'scope': 'marathon'}).map((b) => b.x)].join('\n');
    if (k == DocKind.mou || k == DocKind.proposal) tidyDeal(k, r, text, known);
    if (!Bot.canRead(said)) return Json.from(_marked(r, source) as Map);
    final blocks = layout(k, r);
    if (invented(blocks.map((b) => [b.x, ...b.cols, ...b.rows.expand((x) => x)].join(' ')).join('\n'), source)) return null;
    return r;
  } catch (_) {
    return null;
  }
}

/// Nothing that was said or chosen may be missing. Reels, posts, stories and standees that were counted are written,
/// then what was chosen from the list. Both the online AI and the bot on the phone go through this.
void complete(DocKind k, Json r, String said, Known known) {
  final brand = '${r['brand'] ?? ''}'.trim();
  List<String> l(Object? x) => [for (final y in x is List ? x : const []) '$y'];
  if (Bot.canRead(said)) {
    if (k == DocKind.mou) r['ours'] = withSpoken(l(r['ours']), said, brand, elsewhere: [...l(r['theirs']), ...l(r['notes'])]);
    final packs = r['packages'];
    if (k == DocKind.proposal && packs is List && packs.length == 1 && packs.single is Map) {
      final p = Json.from(packs.single as Map);
      r['packages'] = [{...p, 'items': withSpoken(l(p['items']), said, brand, elsewhere: [...l(p['gives']), ...l(p['without'])])}];
    }
  }
  addChosen(k, r, known.chosen);
}

/// The bot's draft, checked the same way. Anything else that was said but not written becomes a yellow part.
Json draftHere(DocKind k, String said, Known known) {
  final r = Json.from(Bot.it.draft(k, said, known));
  if (k != DocKind.mou && k != DocKind.proposal) return r;
  complete(k, r, said, known);
  final packs = [for (final p in r['packages'] is List ? r['packages'] as List : const []) if (p is Map) p];
  final left = missed(said, [jsonEncode(r), for (final p in packs) ...packageLines(p, '${r['brand']}').$2].join('\n'), const [], [for (final p in packs) ...?p['without'] as List?].join(' '));
  if (left.isEmpty) return r;
  final note = '[not written yet: ${left.join(', ')}]';
  if (k == DocKind.mou) r['ours'] = [...r['ours'] as List, note];
  if (packs.isNotEmpty) packs.last['items'] = [...packs.last['items'] as List, note];
  return r;
}

/// Puts right what the AI tends to get wrong in an MOU or a proposal: the spelling of the brand, GST, bold and
/// the brand's side. Things that were said but not written come back as a yellow part.
void tidyDeal(DocKind k, Json r, String said, Known known) {
  final given = '${r['brand'] ?? ''}'.trim(), english = Bot.canRead(said);
  final brand = known.brand.isNotEmpty ? known.brand : known.brands.where((b) => b.toLowerCase() == given.toLowerCase()).firstOrNull ?? (given == given.toLowerCase() ? titleCase(given) : given);
  r['brand'] = brand;
  final names = [if (brand.isNotEmpty) brand, ...known.names, '“Instagram Reels”', '“Instagram Stories”', '“Instagram Post”', 'Instagram reels', 'Instagram posts', 'Instagram stories', 'Instagram reel', 'Instagram post', 'Instagram story', 'kiosk', 'LED screen', 'brand wall', 'Media team', 'shout-out', 'shout-outs', 'VIP passes', 'Monetary Sponsorship', 'In-kind sponsorship', 'T-shirts', 'Glamour Nova'];
  final withTax = rx(r'\binclu\w*(?: of)?(?: the)?(?: \d+ ?%)? ?gst\b|\bgst (?:is )?included\b').hasMatch(said);
  final heard = '$said ${known.promised.join(' ')}';
  String line(String x) {
    if (given.isNotEmpty && brand.isNotEmpty) x = x.replaceAll(rx('(?<![a-z])${RegExp.escape(given)}(?![a-z])'), brand);
    if (english && !withTax) x = x.replaceAll(rx(r' ?\(?\binclu[^().]*\bgst\)?'), '');
    x = x.replaceAllMapped(RegExp(r'(?<![\d,./-])\b(?!20[2-4]\d\b)(\d{4,8})\b(?= [a-zA-Z])'), (m) => inr(int.parse(m[1]!)).substring(1));
    // Details that come with the sample wording but were not said here.
    if (english) {
      for (final (word, tail) in _borrowed) {
        if (!rx(word).hasMatch(heard)) x = x.replaceAll(rx(tail), '');
      }
    }
    x = x.replaceAll('** **', ' ').replaceAll(rx(r'\bled\b'), 'LED').replaceAll(rx(r'\bour \*{0,2}media team\*{0,2}'), 'the **Media team**');
    if (brand.isNotEmpty) x = x.replaceAllMapped(rx(r'\btheir\b(?= (?:logo|ad|video|advertisement|brand|products?|flyers|pamphlets)\b)'), (_) => '**$brand**');
    if (!RegExp(r'[.!?\]]\*{0,2}$').hasMatch(x)) x = '$x.';
    return x.contains('**') ? x : mark(x, names, places: false);
  }
  List<String> lines(Object? l) => [for (final x in l is List ? l : const []) if ('$x'.trim().isNotEmpty) line('$x'.trim())];
  for (final f in ['ours', 'theirs', 'notes']) {
    if (r[f] is List) r[f] = lines(r[f]);
  }
  final packs = [for (final p in r['packages'] is List ? r['packages'] as List : const []) if (p is Map) p];
  for (final p in packs) {
    p['items'] = lines(p['items']);
    // A kiosk or handing out flyers is something the brand is allowed to do, not something it gives.
    p['gives'] = [for (final x in lines(p['gives'])) if (!rx(r'\b(?:kiosks?|stalls?|distribut\w*|logo|reels?|standees?|space|pamphlets?|flyers?)\b').hasMatch(flat(x))) x.replaceFirst(RegExp(r'\.$'), '')];
    if (english) p['gst_included'] = withTax;
  }
  complete(k, r, said, known);
  // What the AI itself heard is a second list to compare with.
  final list = [for (final x in r.remove('heard') as List? ?? const []) '$x'];
  // Choosing puts new packages in place of the old ones.
  final done = [for (final p in r['packages'] is List ? r['packages'] as List : const []) if (p is Map) p];
  final left = english ? missed(said, [jsonEncode(r), for (final p in done) ...packageLines(p, brand).$2].join('\n'), list, [for (final p in done) ...?p['without'] as List?].join(' ')) : const <String>[];
  if (left.isEmpty) return;
  final note = '[not written yet: ${left.join(', ')}]';
  if (k == DocKind.mou) r['ours'] = [...?r['ours'] as List?, note];
  if (done.isNotEmpty) done.last['items'] = [...done.last['items'] as List, note];
}

const _things = ['medal', 'certificate', 'bib', 'shirt', 'kiosk', 'standee', 'reel', 'story|stories', 'poster', 'banner', 'backdrop', 'hoarding', 'website', 'brochure', 'brand wall', 'led', 'shout', 'pamphlet', 'flyer', 'coupon', 'voucher', 'hamper', 'vip', 'pass|passes', 'mascot', 'gate', 'lanyard', 'photograph|photo', 'aftermovie|after-movie|after movie', 'raw', 'webinar', 'seminar', 'announcement', 'table', 'chair', 'electric', 'sampl\\w*', 'mailer|sms', 'bottle', 'merchandise'];
/// Deliverables that were said but are nowhere in the document. The usual words are looked for, so it cannot see everything.
List<String> missed(String said, String out, [List<String> heard = const [], String without = '']) {
  final left = [for (final t in _things) if (rx('\\b(?:$t)s?\\b').firstMatch(said) case final m? when !rx('\\b(?:$t)s?\\b').hasMatch('$out $without')) m[0]!.toLowerCase()];
  List<String> plain(String x) => stems(flat(x).replaceAll(rx(r'\bt[- ]?shirts?\b'), 'shirt'));
  final has = plain(out).toSet();
  for (final h in heard) {
    // The amount and the titles have their own checks.
    if (rx(r'\b(?:pay|pays|paying|rupees|rs|amount|gst|lakhs?|thousand|title|partner|co-powered)\b').hasMatch(h)) continue;
    final w = plain(h).where((x) => x.length > 2 && !_plain.contains(x) && !RegExp(r'\d').hasMatch(x)).toList();
    if (w.isNotEmpty && !w.any(has.contains) && !left.any(h.toLowerCase().contains)) left.add(h.trim().replaceAll(RegExp(r'[\[\]*]|\.$'), ''));
  }
  return left;
}

final _plain = stems('the one two and for near with from give gives provide will they their brand sponsor stage fest marathon event during').toSet();
/// (the word that must have been said, the detail to take out when it was not)
const _borrowed = [
  ('artist|reveal', r' as part of the \*{0,2}artist reveal announcement\*{0,2}'), ('marathon', r' (?:in|at|during|across) (?:the )?\*{0,2}marathon\*{0,2} and (?:the )?\*{0,2}fest\*{0,2}'), ('sampl', r' for \*{0,2}product sampling\*{0,2} and distribution'),
  ('media team', r',? shot by (?:the )?\*{0,2}media team\*{0,2}'), ('flagship', r' to \*{0,2}aarohan flagship events\*{0,2}'),
];

Future<List?> changeOnline(Store s, DocKind k, List<Block> blocks, String said, Known known, {String? permissionId, String? sponsorId}) async {
  final text = Bot.canRead(said) ? tidyFacts(said) : said;
  // Terms and conditions are never sent, so they cannot be changed.
  final lines = [for (final (n, b) in blocks.indexed) if (b.isText && !b.lock) {'n': n, 't': b.t, 'x': b.x}];
  try {
    final r = await s.api.call('write-document', {'kind': k.name, 'said': text, 'lines': lines, 'permission_id': permissionId, 'sponsor_id': sponsorId});
    final edits = [for (final e in (r['edits'] as List).whereType<Map>()) e['op'] == 'insert' ? {'op': 'insert', 'after': e['n'], 't': e['t'], 'x': e['x']} : e];
    final source = [said, text, ...blocks.map((b) => b.x), known.need, known.events, ...known.names, ...known.brands, ...known.promised].join('\n');
    if (!Bot.canRead(said)) return [for (final e in edits) {...e, 'x': markUnsaid('${e['x'] ?? ''}', source)}];
    if (invented(edits.map((e) => e['x'] ?? '').join('\n'), source)) return null;
    return edits;
  } catch (_) {
    return null;
  }
}

final _number = RegExp(r'\d[\d,]*(?:\.\d+)?'), _dayMonth = rx('\\b(\\d{1,2}) (${months.join('|')})\\b'), _clock = rx(r'\b(\d{1,2})(?:[:.](\d{2}))? ?([ap])\.?m\b\.?');

Set<String> _big(String x) => {for (final m in _number.allMatches(x)) m[0]!.replaceAll(',', '').split('.').first}.where((n) => n.length > 2).toSet();
Set<String> _days(String x) => {for (final m in _dayMonth.allMatches(x)) m[0]!.toLowerCase()};
String _time(Match m) => '${int.parse(m[1]!)}${m[2] == null || m[2] == '00' ? '' : ':${m[2]}'}${m[3]!.toLowerCase()}';
Set<String> _times(String x) => {
  for (final m in _clock.allMatches(x)) _time(m),
  // In "9 to 11 am" the 9 is in the morning too.
  for (final m in rx(r'\b(\d{1,2})(?:[:.](\d{2}))? (?:to|and|or|-) \d{1,2}(?:[:.]\d{2})? ?([ap])\.?m\b').allMatches(x)) _time(m),
};

/// True when [out] has an amount, a date or a time that is not in [known]. An online AI can make things up; a letter must not.
bool invented(String out, String known) =>
    _big(out).difference({..._big(known), '2027'}).isNotEmpty || _days(out).difference(_days(known)).isNotEmpty || _times(out).difference(_times(known)).isNotEmpty;

/// Hindi and Marathi figures may be spoken as words, so they cannot be compared. Those not found as digits
/// become a yellow [check 9 am] in the document, which stays until the person has looked at it.
String markUnsaid(String x, String known) {
  final said = known.replaceAllMapped(RegExp('[०-९]'), (m) => '${m[0]!.codeUnitAt(0) - 0x966}'), digits = {for (final m in RegExp(r'\d+').allMatches(said.replaceAll(',', ''))) m[0]!};
  String mark(Match m) => '[check ${m[0]}]';
  return x.splitMapJoin(RegExp(r'\[[^\]]*\]'), onMatch: (m) => m[0]!, onNonMatch: (t) => t.replaceAllMapped(
    RegExp('(?:Rs\\.? ?)?\\d[\\d,]*(?:[:.]\\d+)?(?: ?[ap]\\.?m\\b| (?:${months.join('|')})(?: \\d{4})?)?', caseSensitive: false), (m) {
      final n = RegExp(r'\d+').firstMatch(m[0]!.replaceAll(',', ''))![0]!;
      return digits.contains(n) || n == '2027' ? m[0]! : mark(m);
    }));
}

Object? _marked(Object? v, String known) => switch (v) {
  final String x => markUnsaid(x, known),
  final List l => [for (final x in l) _marked(x, known)],
  final Map m => {for (final e in m.entries) '${e.key}': _marked(e.value, known)},
  _ => v,
};
