import 'fixed.dart';

// How Aarohan writes MOUs and proposals, taken from the team's own documents of 2026 and 2027.
// The bots only say what was agreed. This file puts it in the house order and wording, the same way every time.

RegExp _rx(String p) => RegExp(p, caseSensitive: false);
String _flat(String x) => x.replaceAll('**', '');

// ---------- MOU: terms and conditions ----------
/// The terms that differ when the sponsor pays money, word for word from this year's MOU with a paying sponsor.
/// [terms] itself is for sponsors who give products.
const _paid = <int, String>{
  4: '**Non-Refundable Fees:** All sponsorship fees paid to Aarohan are **strictly non-refundable** under any circumstances, including partial or full cancellation of the Brand’s participation by the Brand.',
  5: '**Ancillary Costs:** The sponsorship fee covers only the deliverables explicitly listed. All logistical, travel, accommodation, and operational costs related to the Sponsor’s physical presence (e.g., booth setup, staffing, logistics) are the **sole responsibility of the Sponsor**.',
  8: '**Event Cancellation/Rescheduling:** In the event of a postponement, the sponsorship will automatically transfer to the new dates. If the event is entirely canceled due to Force Majeure, Aarohan is **not obligated to refund the sponsorship fee**, as funds are allocated to pre-event marketing and logistics. Aarohan will, at its discretion, offer alternative digital deliverables or rollover credits for the subsequent edition.',
  9: '**Termination for Cause by Aarohan:** Aarohan may **terminate this MOU immediately** with written notice if the Sponsor breaches any term (including payment delays), engages in conduct that harms the reputation of Aarohan or its host institution, or violates the fest’s code of conduct. Upon such termination, Aarohan shall **retain all fees paid** and is released from all further obligations.',
  10: '**Termination by Sponsor:** If the Sponsor chooses to terminate this agreement for any reason other than a direct, uncured material breach by Aarohan, the Sponsor **forfeits all payments made** and remains liable for any outstanding balances outlined in the financial schedule.',
};
final moneyTerms = <String>[for (final (i, t) in terms.indexed) _paid[i] ?? t];

final _amount = _rx(r'(?:Rs\.? ?|₹ ?)\d|\[amount\]');
/// True for "Monetary Sponsorship of Rs.50,000", not for "vouchers worth Rs.500".
bool isMoney(String x) {
  final t = _flat(x);
  return _rx(r'^(?:an? )?(?:monetary|cash) (?:sponsorship|contribution)').hasMatch(t) || _amount.hasMatch(t) && !_rx(r'\b(?:worth|vouchers?|coupons?|discounts?|hampers?|products?|in-kind)\b').hasMatch(t);
}

List<String> termsFor(Iterable<String> theirs) => theirs.any(isMoney) ? moneyTerms : terms;

/// Every sponsorship amount the team writes leaves GST out, unless GST was said to be included.
String withGst(String x) {
  if (!isMoney(x) || _rx(r'\binclu[^.]*\bgst\b|excluding 18% GST').hasMatch(x)) return x;
  if (_rx(r'\bgst\b').hasMatch(x)) return x.replaceFirst(_rx(r',? ?\(?(?:plus|\+|and|excluding|excl\.?|exclusive of|without)[^.)(]*?gst(?: extra)?\)?'), ' (excluding 18% GST)');
  return x.replaceFirstMapped(_rx(r'(?:\[check )?(?:(?:Rs\.? ?|₹ ?)\d[\d,]*(?:\.\d+)?(?:/-)?|\[amount)\]?\*{0,2}'), (m) => '${m[0]} (excluding 18% GST)');
}

// ---------- proposal: one package ----------
/// The owner's order of importance for what Aarohan gives, and how each point is recognised: reels, posts and
/// the kiosk first, the media coverage last. The amount and the title stand before all of these.
final _order = <(String, RegExp)>[
  ('reel', _rx(r'^(?!.*after-?\s?movie).*\breels?\b')), ('post', _rx(r'\bposts?\b(?![- ]event)')), ('kiosk', _rx(r'\b(?:kiosks?|stalls?|booths?)\b')), ('zone', _rx(r'\bexperience zones?\b|\bsampling\b')),
  ('other', RegExp('^\$')), // Something special that was agreed.
  ('logo', _rx(r'\blogo\b.*\b(?:posters?|banners?|backdrops?|bibs?|merchandise)\b|^(?:posters|banners|backdrops?)\b')), ('wall', _rx(r'\bbrand wall\b')), ('led', _rx(r'^(?!.*(?:video|advert)).*\bled\b')), ('video', _rx(r'\b(?:video|advertisement)\b.*')),
  ('standee', _rx(r'\bstandees?\b')), ('slot', _rx(r'\b(?:slot|minutes)\b')), ('shout', _rx(r'\bshout-?\s?outs?\b')), ('story', _rx(r'\bstor(?:y|ies)\b')), ('movie', _rx(r'after-?\s?movie')), ('flyer', _rx(r'\b(?:flyers?|pamphlets?|coupons?|vouchers?)\b')),
  ('photo', _rx(r'\bphotographs?\b')), ('seminar', _rx(r'\b(?:seminars?|webinars?)\b')), ('vip', _rx(r'\bvip\b|\bpasses\b')), ('print', _rx(r'\b(?:hoardings?|brochures?|certificates?)\b')), ('web', _rx(r'\bwebsite\b')), ('raw', _rx(r'\braw\b')),
  ('digital', _rx(r'\bdigital media\b|\bwhatsapp\b|\bsms\b|\bmailers?\b')), ('media', _rx(r'\belectronic media\b|\bmedia partners?\b|\bpost[- ]event\b|\bmedia coverage\b')),
];
final _coverage = _rx(r'\b(?:digital|electronic|print|news|press)\b[^.]{0,30}\bcoverage\b|\bcoverage\b[^.]{0,30}\b(?:media|news|press)\b|\bmedia coverage\b|\binclusion of (?:electronic|digital) media\b');
Set<String> _topics(String x) => {for (final (k, r) in _order) if (r.hasMatch(_flat(x))) k};
int _at(String k) => _order.indexWhere((o) => o.$1 == k);

/// Where a point of Aarohan's stands. Smaller comes first.
int placeOf(String x) {
  final f = _flat(x);
  if (f.startsWith('[not written yet')) return 99;
  if (isMoney(x) || _rx(r'^in-kind\b|^.{0,80} will provide \d').hasMatch(f)) return -2;
  if (_rx(r'\brecognised as\b|\bpromoted as\b|^promotion of the brand as\b').hasMatch(f)) return -1;
  // "Digital media coverage with reels and posts" is coverage.
  if (_coverage.hasMatch(f)) return _rx(r'\bdigital\b').hasMatch(f) && !_rx(r'\belectronic\b').hasMatch(f) ? _at('digital') : _at('media');
  final t = _topics(x), i = _order.indexWhere((o) => t.contains(o.$1));
  return i < 0 ? _at('other') : i;
}

/// Whether [x] is one of the usual things that Aarohan gives.
bool usual(String x) => _topics(x).isNotEmpty;

/// Where a point of the sponsor's stands: the money, then the goods, then the rest.
int placeOfTheirs(String x) => isMoney(x) ? 0 : _rx(r'^(?:in-kind|\d)').hasMatch(_flat(x)) ? 1 : _rx(r'\blogo and creatives\b|^coordination with\b').hasMatch(_flat(x)) ? 3 : 2;

/// [l] by importance. Points of the same kind keep the order they were said in.
List<String> inOrder(Iterable<String> l, [int Function(String) place = placeOf]) =>
    [for (final (_, x) in l.indexed.toList()..sort((a, b) => place(a.$2) != place(b.$2) ? place(a.$2) - place(b.$2) : a.$1 - b.$1)) x];

/// What Aarohan gives in nearly every package. [big] points are in this year's titled packages and those of Rs.50,000 or more.
List<(String, bool, String)> _usual(String b, String at, String during, bool big, bool fest) => [
  ('logo', false, '$b logo on **posters, banners** and **backdrops** of $at.'),
  ('kiosk', true, '**Kiosk set-up** for $b at $at for **branding and promotions**.'),
  ('post', false, 'Dedicated **“Post”** for $b on all social media platforms.'),
  ('reel', false, big ? 'Two dedicated **“Instagram Reels”** for the brand, shot by the **Media team**.' : 'A **collaborative reel** for $b.'),
  ('movie', true, 'Feature of the brand in the **after-movie reel** of $at.'),
  ('story', false, 'Multiple **“Instagram Stories”** for the brand during $during.'),
  ('standee', false, '**Two dedicated standees** for $b during $during.'),
  if (fest) ('led', true, '**Special logo presence** of the brand on the **LED screen** during the fest.'),
  ('wall', false, 'A prominent display of $b on the **brand wall**.'),
  ('shout', false, '**Multiple shout-outs** for the brand during $during.'),
  ('flyer', false, 'Distribution of **flyers, pamphlets** and **discount coupons** of the brand.'),
  ('raw', true, 'Access to all **raw media files** for future promotions.'),
  ('vip', true, '**Special VIP passes** for brand representatives.'),
  ('media', false, '**Inclusion of electronic media**, **coverage by media partners**, and **Pre, During and Post event branding**.'),
];

String _s(Object? v) => v is String ? v.trim() : '';
List<String> _l(Object? v) => v is List ? [for (final x in v) if (_s(x).isNotEmpty) _s(x)] : [];
String _end(String x) => '${x.replaceFirst(RegExp(r'[.\s]+$'), '')}.';
String _cap(String x) => x.replaceFirstMapped(RegExp(r'^\*{0,2}[a-z]'), (m) => m[0]!.toUpperCase());

/// The name and the points of one package.
///
/// [p] has: name, sponsor ("Co-Powered By"), partner ("Nutrition Partner"), covers (fest, marathon or both), amount,
/// gst_included, gives (products from the brand), items (what was said Aarohan gives), without, and only (nothing else is to be added).
(String, List<String>) packageLines(Map p, String brand, {bool many = false}) {
  final said = _s(p['name']).replaceFirst(_rx(r'^package \d+:?\s*'), ''), items = _l(p['items']);
  if (!p.containsKey('amount')) return (said, items); // The person's own words.
  final b = '**$brand**', covers = _s(p['covers']), marathon = covers == 'marathon', both = covers == 'both';
  final at = both ? 'the **Run for Peace Marathon** and **Aarohan Fest**' : marathon ? 'the **Run for Peace Marathon**' : '**Aarohan Fest**', during = both ? 'the marathon and the fest' : marathon ? 'the marathon' : 'the fest';
  final sponsor = _s(p['sponsor']).replaceFirst(_rx(r'\s*sponsor$'), '').replaceFirst(_rx('^official '), ''), partner = _s(p['partner']), amount = _flat(_s(p['amount'])).replaceFirst(RegExp(r'[.,\s]+$'), ''), gives = _l(p['gives']);
  final worth = int.tryParse(amount.split('.0').first.replaceAll(RegExp(r'\D'), '')) ?? 0, big = sponsor.isNotEmpty || worth >= 50000;
  final base = (sponsor.isNotEmpty && !_flat(said).toLowerCase().contains(sponsor.toLowerCase()) ? '$sponsor Package' : said.isEmpty ? 'Sponsorship Package' : said).replaceFirst(_rx(r'\s*\((?:marathon|fest|marathon (?:&|and) fest)\)$'), '');
  final name = '$base${both ? ' (Marathon & Fest)' : marathon && !_rx('marathon').hasMatch(base) ? ' (Marathon)' : ''}';
  final no = {for (final x in _l(p['without'])) ..._topics(x)}, have = {for (final x in items) ..._topics(x)};
  final points = [
    ...items.map((x) => _cap(_end(x))),
    if (p['only'] != true) for (final (k, large, x) in _usual(b, at, during, big, !marathon)) if ((big || !large) && !have.contains(k) && !no.contains(k)) x,
  ];
  return (name, [
    if (amount.isNotEmpty || gives.isEmpty) '**${many ? 'Estimated Investment' : 'Monetary Sponsorship'} of ${amount.isEmpty ? '[amount]' : amount}** (${p['gst_included'] == true ? 'Including GST' : 'Excluding 18% GST'}).',
    for (final x in gives) _end(amount.isEmpty ? '**In-Kind Sponsorship** of $x from $b' : '$b will provide $x'),
    if (sponsor.isNotEmpty) '$b will be promoted as the **“$sponsor”** Sponsor of $at.',
    'Promotion of the brand as the **“${partner.isEmpty ? '[partner title]' : _rx('^official').hasMatch(partner) ? partner : 'Official $partner'}”** of $during.',
    ...inOrder(points),
  ]);
}
