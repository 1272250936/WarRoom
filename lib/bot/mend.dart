import 'bot.dart' show Bot;
import 'words.dart' show rx;

// Phones do not know the team's words. "Two reels" often arrives as "two real" and "Snitch" as "snatch".
// This puts such words right while the person speaks, so they can see it in the text box.

const _num = r'(?:\d{1,3}|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|multiple|several)';
const _adj = r'(?:(?:dedicated|collaborative|collab|instagram|insta|branded|separate|special|sponsored) )*';
const _things = r'(?:reels?|posts?|stor(?:y|ies)|standees?|kiosks?|banners?|posters?|backdrops?|shout-?outs?|hoardings?|vip passes|certificates?|flyers)';
const _end = '(?=\\s*(?:\$|[,.;]|(?:and|or|for|on|from|during|with|plus|in|at|of|to|also|we|they|featuring|$_num)\\b))';

final _fixes = <(RegExp, String Function(Match))>[
  (rx(r'\b(instagram|insta) (?:real|reel|rail|rill|rule|wheel|deal|riyal)(s?)\b'), (m) => '${m[1]} reel${m[2]}'),
  (rx(r'\b(instagram|insta) (?:host|pose|posed|boast|toast|coast|past)(s?)\b'), (m) => '${m[1]} post${m[2]}'),
  (rx('\\b($_num|a) ($_adj)(?:reals|riyals|rails|rills|reales|real|riyal)$_end'), (m) => '${m[1]} ${m[2]}${_one(m[1]!) ? 'reel' : 'reels'}'),
  (rx(r'\b(?:reals|riyals)\b'), (_) => 'reels'),
  // Only next to reels or stories: "two hosts" alone can be two people.
  (rx('(\\breels? and |\\breels?,? |\\bstor(?:y|ies) and )($_num) (?:hosts?|poses?|posed|boasts?|toasts?|coasts?)$_end'), (m) => '${m[1]}${m[2]} ${_one(m[2]!) ? 'post' : 'posts'}'),
  (rx('\\b($_num) (?:hosts?|poses?|posed|boasts?|toasts?|coasts?)(?= and $_num ${_adj}reels?\\b)'), (m) => '${m[1]} ${_one(m[1]!) ? 'post' : 'posts'}'),
  (rx('(?<=\\b(?:give|provide|get|them|and|with|do) )(?:to|too) (?=${_adj}(?:reels|posts|stories|standees)\\b)'), (_) => 'two '),
  (rx('\\b($_num|a) (?:stand ?(?:ease|ies|ees|ee|is|he|e)|standys?|standies|standing)$_end'), (m) => '${m[1]} ${_one(m[1]!) ? 'standee' : 'standees'}'),
  (rx(r'\b(?:key ?osks?|ki ?osk|kiosque|kyosk|chaosk|key ask)\b'), (m) => m[0]!.toLowerCase().endsWith('s') ? 'kiosks' : 'kiosk'),
  (rx(r'\bbrand (?:ball|hall|vol|fall|wol)\b'), (_) => 'brand wall'),
  (rx(r"\b(?:led|l e d|lady|let)(?:'?s)? (?:screen|scream|green)\b"), (_) => 'LED screen'),
  (rx(r'\b(?:shout ?out|short ?out|shot ?out)(s?)\b'), (m) => 'shout-out${m[1]}'),
  (rx(r'\b(marathon|participant|runner) (?:bips|babes|bids|beeps)\b'), (m) => '${m[1]} bibs'),
  (rx(r'\b(?:tea|tee|t)[ -]?shirt(s?)\b'), (m) => 'T-shirt${m[1]}'),
  (rx(r'\b(?:arohan|aarohun|aarohaan|arohaan|aroha|a rohan|aa rohan|arrohan)\b'), (_) => 'Aarohan'),
  (rx(r'\brohan (?=fest|festival|2027|team)'), (_) => 'Aarohan '),
  (rx(r'\b(?:m\.? o\.? u|emo u|memo you|m o you)\b\.?'), (_) => 'MOU'),
  (rx(r'\bg s t\b'), (_) => 'GST'),
  (rx(r'\bco[ -]?powered (?:buy|bye|bi)\b'), (_) => 'co-powered by'),
];
bool _one(String n) => const ['1', 'one', 'a'].contains(n.toLowerCase());

/// Puts misheard words right, and a comma between things said in one breath: "two reels two posts".
String mend(String x) {
  if (!Bot.canRead(x)) return x;
  for (final (r, f) in _fixes) {
    x = x.replaceAllMapped(r, f);
  }
  x = x.replaceAllMapped(rx('\\b($_things) (?=$_num $_adj$_things\\b)'), (m) => '${m[1]}, ');
  // "MOU with Snitch two reels": the brand's name ends where the list begins.
  x = x.replaceAllMapped(rx('\\b((?:mou|proposal|agreement) (?:with|for) (?:the )?(?:brand )?)([a-z][\\w&\'-]*(?: [a-z][\\w&\'-]*)?) (?=$_num $_adj$_things\\b)'), (m) => rx(r'\b(?:and|give|gives|with|we|get|the|for)$').hasMatch(m[2]!) ? m[0]! : '${m[1]}${m[2]}, ');
  return x;
}

int _far(String a, String b) {
  var row = [for (var j = 0; j <= b.length; j++) j];
  for (var i = 1; i <= a.length; i++) {
    final next = [i];
    for (var j = 1; j <= b.length; j++) {
      final swap = row[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1), less = row[j] + 1, more = next[j - 1] + 1;
      next.add([swap, less, more].reduce((p, q) => p < q ? p : q));
    }
    row = next;
  }
  return row.last;
}

const _plain = {'them', 'this', 'that', 'their', 'these', 'those', 'fest', 'festival', 'marathon', 'aarohan', 'students', 'volunteers', 'event', 'brand', 'post', 'posts', 'reel', 'reels', 'story', 'stories', 'main', 'stage', 'ground', 'team', 'name', 'which', 'will', 'they', 'with', 'from', 'your', 'food', 'clothing', 'title', 'official', 'partner', 'sponsor'};

/// Spells a brand as in the records when it was heard nearly right, such as "MOU with snatch" for Snitch.
/// Only where a brand is expected, and only when one brand fits.
String mendBrand(String x, List<String> brands) {
  if (!Bot.canRead(x) || brands.any((b) => b.length > 2 && rx('(?<![a-z])${RegExp.escape(b)}(?![a-z])').hasMatch(x))) return x;
  for (final m in rx(r'\b(?:with|for|brand(?:ed)?(?: name)?(?: is)?|sponsor|company|named|called) (?!brand)').allMatches(x)) {
    final after = [for (final w in RegExp(r"[A-Za-z0-9&'’-]+").allMatches(x, m.end).take(4)) w];
    if (after.isEmpty || after.first.start != m.end) continue;
    final fits = <(String, String)>{};
    for (final b in brands) {
      final n = b.split(' ').length;
      // "red bull" for Redbull and the other way round.
      for (final k in {n, n + 1, if (n > 1) n - 1}) {
        if (k > after.length) continue;
        final said = x.substring(m.end, after[k - 1].end), a = said.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), ''), c = b.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
        if (a.length < 4 || c.length < 4 || a[0] != c[0] || _plain.contains(said.toLowerCase())) continue;
        if (_far(a, c) <= (a.length > 5 || c.length > 5 ? 2 : 1)) fits.add((said, b));
      }
    }
    if ({for (final f in fits) f.$2}.length != 1) continue;
    final (said, b) = fits.reduce((p, q) => _far(p.$1.toLowerCase(), p.$2.toLowerCase()) <= _far(q.$1.toLowerCase(), q.$2.toLowerCase()) ? p : q);
    return x.replaceAll(rx('(?:\\bbranded )?(?<![a-z])${RegExp.escape(said)}(?![a-z])'), b);
  }
  return x;
}

final _ours = rx('\\b(?:$_things|brand wall|led screen|bibs?|medals?|t-shirts?|mou|proposal|aarohan|marathon|fest|sponsorship|gst|logo|partner|permission|auditorium|ground)\\b');
/// The phone gives a few guesses for the same words. The one with more of the team's own words and names wins.
String bestOf(List<String> guesses, List<String> names) {
  if (guesses.isEmpty) return '';
  int score(String x) => _ours.allMatches(x).length + 2 * names.where((n) => n.length > 2 && rx('(?<![a-z])${RegExp.escape(n)}(?![a-z])').hasMatch(x)).length;
  var best = guesses.first;
  final long = best.split(' ').length;
  for (final g in guesses.skip(1)) {
    if ((g.split(' ').length - long).abs() <= 2 && score(g) > score(best)) best = g;
  }
  return best;
}
