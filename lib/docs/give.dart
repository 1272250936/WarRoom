import 'doc.dart' show DocKind;
import '../data/models.dart' show Json;

// Deliverables chosen from the list, in the wording of the team's own MOUs and proposals.
// The app writes these itself, so a chosen item is always in the document, with the right count.

RegExp _rx(String p) => RegExp(p, caseSensitive: false);
String _flat(String x) => x.replaceAll('**', '');

const _words = ['no', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten', 'eleven', 'twelve'];
String _count(int n) => n < _words.length ? '${_words[n][0].toUpperCase()}${_words[n].substring(1)}' : '$n';

const _fest = '**Aarohan Fest**', _run = 'the **Run for Peace Marathon**';
/// The name in the list: how a written line is recognised as the same thing, the line for one, and the line for more.
/// {b} is the brand and {n} the count. With no line for more, the count is added at the end.
const _lines = <String, (String, String, String?)>{
  'instagram post': (r'\bposts?\b(?![- ]event)', '**One Instagram post** featuring {b}.', '**{n} Instagram posts** featuring {b}.'),
  'instagram reel': (r'^(?!.*after-? ?movie).*\breels?\b', '**One dedicated Instagram reel** for {b}.', '**{n} dedicated Instagram reels** for {b}.'),
  'instagram story': (r'\bstor(?:y|ies)\b', '**One dedicated Instagram story** for {b}.', '**{n} dedicated Instagram stories** for {b}.'),
  'online shout-out': (r'(?=.*\b(?:online|social media|instagram)\b).*\bshout-?\s?outs?\b', '**One online shout-out** for {b} on Aarohan’s social media.', '**{n} online shout-outs** for {b} on Aarohan’s social media.'),
  'aftermovie feature': (r'after-? ?movie', 'Feature of {b} in the **after-movie reel**.', null),
  'whatsapp groups': ('whatsapp', 'Promotion of {b} in Aarohan’s **WhatsApp groups**.', null),
  'sms and mailers': (r'\b(?:sms|mailers?)\b', 'Promotion of {b} through **SMS and mailers**.', null),
  'banners': (r'\bbanners?\b', '{b} logo on **banners**.', '{b} logo on **{n} banners**.'),
  'posters': (r'\bposters?\b', '{b} logo on **posters**.', '{b} logo on **{n} posters**.'),
  'backdrops': (r'\bbackdrops?\b', '{b} logo on **backdrops**.', '{b} logo on **{n} backdrops**.'),
  'marathon bibs': (r'\bbibs?\b', '{b} logo on the participant **bibs** of $_run.', null),
  'brand wall logo': (r'\bbrand wall\b', '{b} logo presence on the **brand wall**.', null),
  'led screen logo': (r'^(?!.*(?:video|advert)).*\bled\b', '**Special logo presence** of {b} on the **LED screen** during the fest.', null),
  'standee': (r'\bstandees?\b', '**One dedicated standee** for {b}.', '**{n} dedicated standees** for {b}.'),
  'hoarding logo': (r'\bhoardings?\b', '{b} logo on the **hoarding**.', '{b} logo on **{n} hoardings**.'),
  'brochure logo': (r'\bbrochures?\b', '{b} logo in the **brochure**.', null),
  'certificate logo': (r'\bcertificates?\b', '{b} logo on the **certificates**.', null),
  'event pass logo': (r'^(?!.*\bvip\b).*\bpass(?:es)?\b', '{b} logo on the **event passes**.', null),
  'website logo and link': (r'\bwebsite\b', '{b} logo and link on the **Aarohan website**.', null),
  'kiosk at the fest': (r'^(?=.*\b(?:kiosks?|stalls?)\b)(?:(?=.*\bfest\b)|(?!.*\bmarathon\b))', 'A **kiosk** for {b} to be set up at $_fest for branding and promotion.', '**{n} kiosks** for {b} to be set up at $_fest for branding and promotion.'),
  'kiosk at the marathon': (r'^(?=.*\b(?:kiosks?|stalls?)\b)(?=.*\bmarathon\b)', 'A **kiosk** for {b} to be set up at $_run for branding and promotion.', '**{n} kiosks** for {b} to be set up at $_run for branding and promotion.'),
  'brand experience zone': (r'\bexperience zones?\b', '**Brand experience zone** for {b}, as per MIT-WPU guidelines.', '**{n} brand experience zones** for {b}, as per MIT-WPU guidelines.'),
  'stage shout-out': (r'^(?!.*\b(?:online|social media|instagram)\b).*\bshout-?\s?outs?\b', '**One stage shout-out** for {b}.', '**{n} stage shout-outs** for {b}.'),
  'brand promotion slot': (r'\b(?:promotion|dedicated) slots?\b|\bslots?\b.*\bpromotions?\b', 'A dedicated slot for **brand promotion** of {b}.', '**{n} dedicated slots** for **brand promotion** of {b}.'),
  'video ad on led screen': (r'\b(?:video ad|advertisement|video)\b', '**Video advertisement** of {b} on the main stage **LED screen**.', '**{n} video advertisements** of {b} on the main stage **LED screen**.'),
  'flyers and coupons': (r'\b(?:flyers?|coupons?|pamphlets?)\b', 'Distribution of **flyers and discount coupons** of {b}.', null),
  'model photographs': (r'\bphoto\w*\b', '**Model photographs** featuring {b}.', '**{n} model photographs** featuring {b}.'),
  'vip passes': (r'\bvip\b', '**Special VIP passes** for {b} representatives.', '**{n} special VIP passes** for {b} representatives.'),
  'raw media files': (r'\braw\b', 'Access to all **raw media files** for future promotions.', null),
  'media partner coverage': (r'\bmedia partners?\b', '**Coverage by media partners** for {b}.', null),
  'seminar or webinar': (r'\b(?:seminars?|webinars?)\b', 'A **seminar or webinar** for {b}.', '**{n} seminars or webinars** for {b}.'),
};

String _write(String name, int n, String brand) {
  final (_, one, more) = _lines[name.trim().toLowerCase()] ?? ('', '**${name.trim()}** for {b}.', '**$n x ${name.trim()}** for {b}.');
  final x = n == 1 ? one : more ?? one.replaceFirst(RegExp(r'\.$'), ' (x $n).');
  return x.replaceFirst('{n}', x.startsWith('**{n}') ? _count(n) : _count(n).toLowerCase()).replaceFirst('{b}', '**$brand**');
}

bool _same(String name, String line) => switch (_lines[name.trim().toLowerCase()]) {
  final l? => _rx(l.$1).hasMatch(_flat(line)),
  _ => _flat(line).toLowerCase().contains(name.trim().toLowerCase()),
};

bool _says(String line, int n) => _rx('\\b(?:$n${n < _words.length ? '|${_words[n]}' : ''})\\b').hasMatch(_flat(line));

/// [lines] with every chosen item in it. What was said about an item is kept, as it can hold more detail.
/// If its count differs from the count chosen, a yellow part asks which one is right.
List<String> withChosen(List<String> lines, Map<String, int> chosen, String brand) {
  final said = [...lines], out = [...lines], b = brand.isEmpty ? '[brand name]' : brand, prints = <String>[];
  for (final MapEntry(key: name, value: n) in chosen.entries) {
    final i = said.indexWhere((x) => _same(name, x));
    if (i >= 0) {
      if (n > 1 && !_says(said[i], n)) out[i] = '${out[i].replaceFirst(RegExp(r'\.$'), '')} [check: $n x ${name.trim()} chosen].';
    } else if (n == 1 && const ['banners', 'posters', 'backdrops'].contains(name.trim().toLowerCase())) {
      prints.add(name.trim().toLowerCase());
    } else {
      out.add(_write(name, n, b));
    }
  }
  if (prints.isEmpty) return out;
  // One point for all the prints, as in the team's own documents.
  final all = prints.length == 1 ? prints.single : '${prints.sublist(0, prints.length - 1).join(', ')} and ${prints.last}';
  return out..insert(said.length, '**$b** logo on all **$all**.');
}

const _spoken = {'Instagram reel': 'reels?', 'Instagram post': r'posts?(?![- ]event)', 'Instagram story': 'stor(?:y|ies)', 'Standee': 'standees?'};
const _adj = r'(?:\s+(?:dedicated|collaborative|collab|instagram|insta|social media|branded|separate|special|sponsored))*';
int? _number(String x) => int.tryParse(x) ?? switch (_words.indexOf(x.toLowerCase())) { final i when i > 0 => i, _ => null };

/// How many reels, posts, stories and standees were said. One said twice or as "no reels" is left to the reader.
Map<String, int> spokenCounts(String said) => {
  for (final MapEntry(key: name, value: word) in _spoken.entries)
    if (_rx('\\b$word\\b').allMatches(said).length == 1)
      if (_rx('(?<!\\b(?:no|not|without|instead of|minus)\\s)\\b(\\d{1,3}|${_words.skip(1).join('|')})$_adj\\s+$word\\b').firstMatch(said) case final m?)
        if (_number(m[1]!) case final n? when n > 0) name: n,
};

/// [lines] with everything counted in [said] in them, with the count that was said.
List<String> withSpoken(List<String> lines, String said, String brand, {Iterable<String> elsewhere = const []}) {
  final out = [...lines], b = brand.isEmpty ? '[brand name]' : brand;
  for (final MapEntry(key: name, value: n) in spokenCounts(said).entries) {
    if (elsewhere.any((x) => _same(name, x))) continue; // The brand gives it.
    final at = [for (final (i, x) in out.indexed) if (_same(name, x)) i];
    if (at.isEmpty) {
      out.add(_write(name, n, b));
    } else if (at.length == 1) {
      final x = out[at.single], flat = _flat(x), m = _rx('\\b(\\d{1,3}|${_words.skip(1).join('|')})(?:[\\s“"]+[a-z-]+){0,3}?[\\s“"]+${_spoken[name]}\\b').firstMatch(flat);
      if (m != null && _number(m[1]!) == n || m == null && n == 1) continue;
      // A plain point is written again. One with details gets a yellow part.
      out[at.single] = flat.split(' ').length <= 8 && !_rx(r'\band\b').hasMatch(flat) ? _write(name, n, b) : '${x.replaceFirst(RegExp(r'\.$'), '')} [check: $n ${name.toLowerCase()} said].';
    }
  }
  return out;
}

/// Puts the chosen deliverables into an MOU or a proposal. In a proposal the choices are the package,
/// so the usual points are not added to it as well.
void addChosen(DocKind k, Json r, Map<String, int> chosen) {
  if (chosen.isEmpty) return;
  final brand = '${r['brand'] ?? ''}'.trim();
  List<String> all(Object? l) => withChosen([for (final x in l is List ? l : const []) '$x'], chosen, brand);
  if (k == DocKind.mou) r['ours'] = all(r['ours']);
  if (k == DocKind.proposal) {
    final packs = [for (final p in r['packages'] is List ? r['packages'] as List : const []) if (p is Map) Json.from(p)];
    r['packages'] = [for (final p in packs.isEmpty ? [<String, dynamic>{'amount': ''}] : packs) {...p, 'items': all(p['items']), 'only': true}];
  }
}
