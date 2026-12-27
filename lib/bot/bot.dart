import '../data/models.dart' show Json;
import '../data/store.dart';
import '../docs/doc.dart';
import '../docs/house.dart' show usual, withGst;
import 'learner.dart';
import 'lessons.dart';
import 'wording.dart';
import 'words.dart';

/// What the app already knows, so the bot can use the right names.
class Known {
  const Known({this.need = '', this.events = '', this.brand = '', this.contact = '', this.names = const [], this.brands = const [], this.deliverables = const [], this.promised = const [], this.chosen = const {}});
  /// With [picks] (an MOU or a proposal), the choices already hold what an MOU was promised.
  factory Known.from(Store s, {String? permissionId, String? sponsorId, Map<String, int> picks = const {}, bool mou = false}) {
    final p = s.perm(permissionId), x = s.sponsor(sponsorId);
    return Known(need: p?.title ?? '', events: p == null ? '' : s.eventNames(p), brand: x?.name ?? '', contact: x?.contact ?? '', names: [for (final e in s.events) e.name, for (final g in s.activeSigners) g.name], brands: [for (final b in s.sponsors) b.name],
      deliverables: [for (final d in s.deliverables) if (d.active) d.name], promised: sponsorId == null || mou ? const [] : promisedList(s.prs.where((r) => r.sponsorId == sponsorId)), chosen: {for (final e in picks.entries) if (s.deliverables.where((d) => d.id == e.key).firstOrNull case final d?) d.name: e.value, if (mou) ...otherPromises(s, sponsorId)});
  }
  /// The permission this letter is for, and its events.
  final String need, events;
  final String brand, contact;
  /// Events and people, for spelling. Brands and deliverables from the records.
  final List<String> names, brands, deliverables, promised;
  /// Deliverables chosen on the Speak page, with how many.
  final Map<String, int> chosen;
  /// What a sponsor was promised that is no longer in the list, so it cannot be shown there.
  static Map<String, int> otherPromises(Store s, String? sponsorId) {
    final m = <String, int>{};
    for (final r in s.prs) {
      if (sponsorId != null && r.sponsorId == sponsorId && !s.deliverables.any((d) => d.active && d.name == r.name)) m[r.name] = (m[r.name] ?? 0) + 1;
    }
    return m;
  }
}

/// Drafts Aarohan's documents on the phone itself: no internet, no cost, nothing leaves the app.
/// It works out what was asked, uses only the facts it was given, and leaves [a gap] for what is missing.
class Bot {
  Bot._();
  static final it = Bot._();
  final _topic = Learner(letterLessons), _part = Learner(partLessons, keepSmall: true), _side = Learner(sideLessons, keepSmall: true), _mail = Learner(emailLessons);

  static bool canRead(String text) => !hindi.hasMatch(text);

  /// Gives the content of a document in the shape [layout] takes.
  Json draft(DocKind k, String text, [Known known = const Known()]) {
    final names = [...known.names, ...known.brands, 'Aarohan', if (known.brand.isNotEmpty) known.brand]..sort((a, b) => b.length.compareTo(a.length));
    final t = tidyFacts(formal(text, names));
    return switch (k) {
      DocKind.letter => _letter(t, text, known, names),
      DocKind.mou => _mou(t, known, names),
      DocKind.proposal => _proposal(t, known, names),
      DocKind.email => _email(t, known, names),
    };
  }

  // ---------- permission letter ----------
  static final _order = rx(r'^(?:please )?(?:can you |could you |i want you to |we would like you to |i want |we require |we would like )?(?:please )?(?:to )?(?:write|make|draft|create|prepare|generate|give|send)?(?: me| us)?(?: a| an| the| one)?(?: [a-z]+)? ?(?:letter|application|e-?mail|mail|message|mou|agreement|proposal)\b(?: (?:to|with) (?:the )?(?:dean|director|principal|registrar|police|security|estate|faculty|sir|madam|university|college|head|hod|authority|management|student affairs|office|department|of )[a-z ]*?(?= (?:for|to|asking|requesting|about|regarding|that|saying|because|on)\b|$))?(?: (?:asking|requesting|saying|stating|telling)(?: them| him| her)?(?: that)?| that| about| regarding)?[ ,:.]*');
  static final _need = rx(r"\b(?:(?:asking |ask |request(?:ing)? |seeking |grant (?:us )?|give us |require |need |want |have |get )?(?:the )?(?:necessary )?permission (?=(?:for|to)\b)|(?:we |i )?(?:would like|request|require|need|want|wish)(?: you)?(?: to have| to get)? |(?:please )?(?:kindly )?(?:allow|let|permit) us (?=to\b)?|(?:please )?(?:kindly )?(?:grant|provide|give|book|reserve|arrange)(?: us)? |looking for |asking for )(.+)$");

  Json _letter(String t, String said, Known known, List<String> names) {
    var ask = '';
    final why = <String>[], how = <String>[], assure = <String>[];
    void sort(String c) => (switch (_part.guess(c)) { 'why' => why, 'assure' => assure, _ => how }).add(c);
    for (var c in clauses(t)) {
      final told = _order.firstMatch(c);
      if (told != null && told.end > 0 && rx(r'\b(letter|application|mail|mou|proposal|message)\b').hasMatch(told[0]!)) {
        c = c.substring(told.end).trim();
        if (c.isEmpty) continue;
        if (ask.isEmpty && rx(r'^(for|to) ').hasMatch(c)) {
          ask = c;
          continue;
        }
      }
      final m = ask.isEmpty && !rx(r'^(because|so that|since|as the)\b').hasMatch(c) ? _need.firstMatch(c) : null;
      if (m != null) {
        ask = m[1]!;
      } else if (ask.isEmpty && told != null && told.end > 0) {
        ask = c;
      } else {
        sort(c);
      }
    }
    // A bare phrase such as "main ground on 5 February" is the request itself.
    if (ask.isEmpty && known.need.isNotEmpty) ask = known.need;
    if (ask.isEmpty && how.isNotEmpty) ask = how.removeAt(0);
    ask = ask.replaceFirst(RegExp(r'[.!?,\s]+$'), '').replaceFirst(rx(r'^(?:the |a )?(?:necessary )?permission (?=(?:for|to)\b)'), '').trim();

    final topic = _topic.guess('$ask ${known.need} $said') ?? '', w = letterWording[topic] ?? letterWording['']!;
    var full = ask;
    if (ask.isEmpty) {
      full = 'for [what you need]';
    } else if (!rx(r'^(for|to) ').hasMatch(ask)) {
      final acts = rx(r'^(?:[a-z]+ing|use|booking|entry|permission)\b').hasMatch(ask) || rx(r'\b(use|booking|entry|set-?up|stay)\b').hasMatch(ask);
      full = w.$1 && !acts ? 'for the use of ${rx(r'^(the|a|an|our|some|two|three|\d)').hasMatch(ask) || !placeRx.hasMatch(ask) ? '' : 'the '}$ask' : 'for $ask';
    }
    final all = [full, ...why, ...how].join(' '), event = known.events.isNotEmpty ? known.events : names.where((n) => n != 'Aarohan' && !known.brands.contains(n) && rx(RegExp.escape(n)).hasMatch(all) && n.split(' ').length > 1 && !_person(n)).firstOrNull ?? '';
    if (!dateRx.hasMatch(all) && ask.isNotEmpty && topic != 'funds' && topic != 'items') full += ' on [date]';
    if (w.$2 && !timeRx.hasMatch(all) && ask.isNotEmpty) full += ' from [start time] to [end time]';
    if (event.isNotEmpty && !all.contains(event)) full += ', for $event';

    final subject = titleCase(full.replaceFirst(rx(r'(?:,? (?:on|from|between|till|until|by|during|for) (?=\[|\d|(?:first|second|third|fourth|last) week)|, | because ).*$'), '').trim());
    return {
      'subject': 'Request for Permission $subject'.replaceFirst('Permission For', 'Permission for').replaceFirst('Permission To', 'Permission to'),
      'paras': [
        'I am writing on behalf of Team Aarohan to request permission ${mark(full, names)}.',
        if (why.isNotEmpty) why.map((x) => mark(_because(x), names)).join(' '),
        if (how.isNotEmpty) how.map((x) => mark(sentence(x), names)).join(' '),
        [...assure.map((x) => mark(sentence(x), names)), w.$4].join(' '),
        'We kindly request you to grant us the necessary permission.',
      ],
    };
  }

  static bool _person(String n) => rx(r'^(dr|prof|mr|mrs|ms)\b').hasMatch(n);
  static String _because(String x) {
    final m = rx(r'^(?:because|since|as)\s+(.+)$').firstMatch(x);
    if (m != null) return sentence('This is needed because ${m[1]}');
    final s = rx(r'^so that\s+(.+)$').firstMatch(x);
    return s != null ? sentence('This is needed so that ${s[1]}') : sentence(x);
  }

  // ---------- lists of what each side gives ----------
  static const _nums = 'one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|fifteen|twenty';
  static final _verb = rx(r"^(?:(?:and|also|then|plus|in return|from (?:our|their) side|on (?:our|their) side)[, ]+)*(?:(?:we|they|aarohan|the brand|the sponsor|the company|it|our team|their team|sponsor|brand)\s+)?(?:(?:will|shall|would|can|are|is|also|have to|has to|must|agree to|agrees to|like to)\s+)*(?:(?:be )?(?:give|gives|giving|provide|provides|providing|post|posts|posting|put|putting|offer|offers|offering|get|gets|supply|supplies|share|shares|send|sends|display|displays|make|makes|do|does|include|includes|including|sponsor|sponsors|sponsoring|pay|pays|paying|contribute|contributes|want|wants|require|requires)\s+)(?:(?:us|them|the brand|aarohan|for|to them|to us)\s+)?");
  /// "two reels, a kiosk and banners" becomes three items.
  List<String> _items(String x, Known k) {
    x = x.replaceFirst(RegExp(r'[.!?]+$'), '');
    // Names from our own list that hold "and", such as "Flyers and coupons", stay whole.
    for (final d in k.deliverables.where((d) => d.contains(' and '))) {
      x = x.replaceAllMapped(rx(RegExp.escape(d)), (m) => m[0]!.replaceAll(' and ', ' \u0002 '));
    }
    return [for (final p in x.split(rx(r',(?!\d)\s*(?:and |plus )?|\s+(?:and|plus|along with|as well as)\s+(?!conditions|promotion|sales|branding|link)'))) if (p.trim().isNotEmpty) p.replaceAll('\u0002', 'and').replaceFirst(_verb, '').trim()].where((p) => p.length > 1).toList();
  }

  String? _known(String item, Known k) {
    final w = stems(item).toSet();
    final hit = k.deliverables.where((d) => stems(d).where((x) => x != 'and' && x != 'at' && x != 'the').every(w.contains)).toList()..sort((a, b) => b.length.compareTo(a.length));
    if (hit.isNotEmpty) return hit.first;
    // "two reels" means Instagram reels.
    return k.deliverables.where((d) => w.contains(stems(d).last) && w.length <= 2).firstOrNull;
  }

  String _ours(String item, String brand, Known k, [String covers = 'fest']) {
    final b = '**$brand**', d = _known(item, k), low = item.toLowerCase();
    final q = rx('^(?:an? |the )?(\\d+|$_nums)\\b').firstMatch(item)?[1];
    if (low.contains('kiosk')) return '${q == null || q == '1' || q.toLowerCase() == 'one' ? 'A **kiosk**' : '**${cap(q)} kiosks**'} for $b to be set up at ${covers == 'both' && !rx(r'\b(?:marathon|fest)\b').hasMatch(low) ? 'the **Run for Peace Marathon** and Aarohan Fest' : low.contains('marathon') || covers == 'marathon' ? 'the **Run for Peace Marathon**' : 'Aarohan Fest'} for branding and promotion.';
    if (rx(r'^(?:\w+ ){0,2}standees?$').hasMatch(low)) return mark(sentence('$item for $brand'), [brand]);
    final slot = rx(r'^(?:an? )?(\w+)[ -]minutes?(?: slot)?\b ?(.*)$').firstMatch(item);
    if (slot != null) return 'A dedicated slot of **${slot[1]} minutes**${slot[2]!.isEmpty ? '' : ' ${slot[2]}'} for $b.';
    if (d != null && const ['Instagram reel', 'Instagram post', 'Instagram story'].contains(d)) {
      final many = q == null ? rx(r'\b(?:reels|posts|stories)\b').hasMatch(low) : q != '1' && q.toLowerCase() != 'one';
      final name = !many ? d : d == 'Instagram story' ? 'Instagram stories' : '${d}s';
      return '**${q != null ? '${cap(q)} ' : !many ? 'One ' : rx(r'\b(?:multiple|several|many)\b').hasMatch(low) ? 'Multiple ' : ''}$name** featuring $b.';
    }
    if (rx(r'\blogo\b').hasMatch(low)) return mark(sentence('${rx(r'^(?:the |their )?logo').hasMatch(low) ? '$brand logo' : cap(item)}${item.replaceFirst(rx(r'^(?:the |their )?logo'), '') == item ? ' of $brand' : item.replaceFirst(rx(r'^(?:the |their )?logo'), '')}'), [brand]);
    if (d != null && low.split(' ').length <= d.split(' ').length + 1 && q == null) return '**$d** for $b.';
    return mark(sentence(item.replaceAll(rx(r'\btheir\b'), '$brand’s')), [brand]);
  }

  String _theirs(String item) {
    final money = moneyRx.firstMatch(item);
    if (money != null && rx(r'^(?:an? |the )?(?:monetary |cash |total |amount |sum |sponsorship |of |worth )*Rs').hasMatch(item)) return withGst(mark(sentence('Monetary Sponsorship of ${item.substring(money.start)}'), const []).replaceFirst('Monetary Sponsorship', '**Monetary Sponsorship**'));
    if (rx('^(?:\\d|(?:$_nums)\\b)').hasMatch(item)) return mark('In-kind sponsorship of ${sentence(item)}', const []).replaceFirst('In-kind sponsorship', '**In-kind sponsorship**');
    return mark(sentence(item), const []);
  }

  static final _brandRx = rx(r'\b(?:mou|agreement|proposal|deal|partnership|association|tie-?up)?\s*\b(?:with|for|between aarohan and|between us and)\s+(?:the )?(?:brand |company )?([A-Za-z0-9&][\w&.’-]*(?:\s+(?!for\b|as\b|they\b|we\b|who\b|is\b|will\b|to\b|the\b|and\b|on\b|at\b|in\b|that\b|from\b|gives?\b)[A-Za-z0-9&][\w&.’-]*){0,3})');
  String _brand(String t, Known k) {
    if (k.brand.isNotEmpty) return k.brand;
    final inRecords = k.brands.where((b) => rx('(?<![a-z])${RegExp.escape(b)}(?![a-z])').hasMatch(t)).toList()..sort((a, b) => b.length.compareTo(a.length));
    if (inRecords.isNotEmpty) return inRecords.first;
    final first = clauses(t).firstOrNull ?? '';
    if (!rx(r'\b(mou|agreement|proposal|partnership|sponsor)').hasMatch(first)) return '';
    final m = _brandRx.firstMatch(first)?[1]?.replaceFirst(RegExp(r'[.,]+$'), '') ?? '';
    return m.isEmpty || rx(r'^(a|an|our|their|them|us|aarohan|sponsor|brand)\b').hasMatch(m) ? '' : titleCase(m);
  }

  static final _partner = rx(r'\b(?:as )?(?:the |our |an? )?(?:official )?((?:(?!as|the|our|an?|official|is|are|be|with|for|will)[a-z]+[ -]){1,2}partner|title sponsor|presenting sponsor|associate sponsor|co-?powered by sponsor|powered by sponsor)\b');

  Json _mou(String t, Known k, List<String> names) {
    final brand = _brand(t, k), b = brand.isEmpty ? '[brand name]' : brand;
    final pm = _partner.firstMatch(t), partner = pm == null ? '' : 'Official ${titleCase(pm[1]!)}';
    // Only when the whole MOU is for the marathon, not when one item is.
    final run = rx(r'\b(?:mou|agreement|sponsor|partner)\b[^.]{0,40}\b(?:for|of) (?:the )?(?:aarohan )?(?:run for peace )?marathon\b|\bmarathon only\b|\bonly (?:for )?the (?:run for peace )?marathon\b').hasMatch(t) && !rx(r'\bfest\b').hasMatch(t);
    final ours = <String>[], theirs = <String>[], notes = <String>[];
    String side = '';
    for (var c in clauses(t)) {
      final told = _order.firstMatch(c);
      if (told != null && told.end > 0 && told[0]!.trim().isNotEmpty) {
        c = c.substring(told.end).trim();
        final m = _brandRx.firstMatch(c);
        if (m != null && m.start == 0) c = c.substring(m.end).trim();
      }
      if (pm != null) c = c.replaceFirst(rx('(?:(?:they|$b|it) (?:are|is|will be) )?${RegExp.escape(pm[0]!.trim())}(?: (?:of|for) the (?:run for peace )?(?:marathon|fest))?'), '').trim();
      c = c.replaceFirst(RegExp(r'^[,.\s]+'), '');
      if (c.length < 3) continue;
      c = c.replaceFirst(rx(r'^in return,? '), '');
      final low = c.toLowerCase(), they = rx('^(?:in return |also )?(?:they|the brand|the sponsor|the company|sponsor|brand|${RegExp.escape(b)})\\b|\\bfrom their side\\b').hasMatch(low) || rx('^${RegExp.escape(b)}\\b').hasMatch(c);
      final us = rx(r'^(?:in return |also |from our side )?(?:we|aarohan|our team)\b|\bfrom our side\b').hasMatch(low);
      final note = rx(r'\b(if|unsold|unused|return(?:ed)?|damaged?|loss|handed over|hand over|must|deadline|in case|before|no later than|responsib|exclusivity|not promised|not allowed|no [a-z ]+ allowed|within \w+ (?:days?|weeks?)|payment (?:will|should|in|within|by))\b').hasMatch(low) && !rx(r'^(we|they|aarohan)\b.*\b(give|provide|post)\b').hasMatch(low);
      if (note) {
        notes.add(mark(sentence(c), [if (brand.isNotEmpty) brand]));
        continue;
      }
      // "They will get two reels" is something Aarohan gives.
      final gets = rx(r'\b(they|the brand|the sponsor|brand)\b.*\b(get|gets|receive|want|wants)\b').hasMatch(low);
      side = gets ? 'ours' : they ? 'theirs' : us ? (rx(r'^(we|aarohan)\b.*\b(get|receive|want|require|would like)\b').hasMatch(low) ? 'theirs' : 'ours') : _side.guess(c) ?? (side.isEmpty ? 'ours' : side);
      // "Three standees" with nobody named is for the brand, as are things "for them".
      if (!they && !us && !gets && c.split(' ').length <= 7 && !rx(r'\b(?:will|should|is|are|be|give|pay|provide|supply)\b').hasMatch(low) && (usual(c) || rx(r'\bfor (?:them|the brand|the sponsor)$').hasMatch(low))) side = 'ours';
      if (side == 'notes') {
        notes.add(mark(sentence(c), [if (brand.isNotEmpty) brand]));
        side = '';
        continue;
      }
      if (brand.isNotEmpty) c = c.replaceFirst(rx('^${RegExp.escape(brand)}(?= )'), 'they');
      for (final i in _items(c, k)) {
        side == 'ours' ? ours.add(_ours(i, b, k, run ? 'marathon' : 'fest')) : theirs.add(_theirs(i));
      }
    }
    final had = ours.join(' ').toLowerCase();
    return {'scope': run ? 'marathon' : 'fest', 'brand': brand, 'partner': partner, 'ours': [for (final p in k.promised) if (!had.contains(p.replaceFirst(RegExp(r'^\d+ x '), '').toLowerCase().replaceFirst(RegExp(r'y$'), ''))) _ours(p.replaceFirst(' x ', ' '), b, k), ...ours], 'theirs': theirs, 'notes': notes};
  }

  // ---------- proposal ----------
  static final _pack = rx(r'(?:^|[,.;]?\s+)(?:and )?(?:the |a |an )?((?:first|second|third|fourth|gold|silver|bronze|platinum|diamond|title(?: sponsor)?|presenting(?: sponsor)?|associate(?: sponsor)?|powered by|co-?powered by|main|basic|premium|marathon|fest)(?: (?:marathon|fest))?) (?:package|option|sponsor(?:ship)?)\b(?: (?:is|for|of|at|includes?|has|with|costs?|will be))*[: ]*');
  Json _proposal(String t, Known k, List<String> names) {
    final brand = _brand(t, k), b = brand.isEmpty ? '[brand name]' : brand, packs = <Map<String, Object>>[];
    final hits = _pack.allMatches(t).toList();
    // Said once, it goes for every package.
    final shared = _partner.firstMatch(t);
    Map<String, Object> pack(String name, String body) {
      final low = name.toLowerCase(), sponsor = const {'co-powered by': 'Co-Powered By', 'copowered by': 'Co-Powered By', 'powered by': 'Powered By', 'title': 'Title', 'title sponsor': 'Title', 'presenting': 'Presenting', 'presenting sponsor': 'Presenting', 'associate': 'Associate', 'associate sponsor': 'Associate'}[low.replaceFirst(RegExp(r' (?:marathon|fest)$'), '')] ?? '';
      final where = '$name $body', marathon = rx(r'\bmarathon\b').hasMatch(where), fest = rx(r'\bfest\b').hasMatch(where), money = moneyRx.firstMatch(body)?[0], without = <String>[], gives = <String>[], items = <String>[];
      final only = rx(r"\b(?:nothing else|no other|only (?:these|this)|just (?:these|this)|that is all)\b").hasMatch(body), own = _partner.firstMatch(body);
      // "co-powered by partner" is the sponsor title again, not a partner title.
      final pm = [own, shared].whereType<RegExpMatch>().where((m) => rx('partner\$').hasMatch(m[1]!)).firstOrNull;
      if (own != null) body = body.replaceFirst(rx('(?:(?:they|it|the brand|${RegExp.escape(b)}) (?:are|is|will be|to be) |as )?${RegExp.escape(own[0]!.trim())}(?: (?:of|for) the (?:marathon|fest))?'), '. ');
      body = body.replaceAll(rx(r"[,.]?\s*\b(?:and )?(?:nothing else|no other [a-z]+|only (?:these|this)|just (?:these|this)|that is all)\b"), '.');
      body = body.replaceAllMapped(rx(r'[,.]?\s*\b(?:and |but )?(?:no|without|do not (?:give|add|include)|not giving)(?: an?| any| the)? ([a-z -]+?)(?=[,.]|$| and | with | but )'), (m) {
        without.add(m[1]!);
        return '. ';
      });
      body = body.replaceAll(rx(r'(?:(?:they|the brand|brand) )?(?:(?:will|would|can) )?(?:(?:pay|pays|paying|give|gives|sponsor)(?: us)? )?(?:for |of |at |worth |costs? |priced at )?(?:an? )?(?:investment |amount |price |monetary sponsorship |sponsorship )?(?:of |is )*Rs\.[\d,]+(?:\.\d+)?(?: ?(?:plus|excluding|including|inclusive of|with|and|without|\+)? ?(?:\d+ ?(?:%|percent) ?)?gst)?'), ' ').trim();
      for (var c in clauses(body)) {
        final told = _order.firstMatch(c);
        if (told != null && told[0]!.trim().isNotEmpty) {
          c = c.substring(told.end).trim();
          final m = _brandRx.firstMatch(c);
          if (m != null && m.start == 0) c = c.substring(m.end).trim();
        }
        c = c.replaceFirst(rx(r'^(?:[,.\s]+|(?:(?:for|in|of) the (?:run for peace )?(?:marathon|fest)(?: and (?:the )?(?:marathon|fest))?(?=[,.]|$)))+'), '');
        final they = rx('^(?:they|the brand|the company|brand|${RegExp.escape(b)}) (?:will |can |would )?(?:also )?(?:give|gives|provide|provides|supply|supplies|sponsor|sponsors|send|sends|bring|brings)\\b').hasMatch(c);
        if (brand.isNotEmpty && they) c = c.replaceFirst(rx('^${RegExp.escape(brand)}(?= )'), 'they');
        c = c.replaceFirst(rx(r'^(?:[,.\s]+|(?:it |this |which )?(?:includes?|including|with|for|of|has|they get|they will get|is)\s+)+'), '');
        for (final i in _items(c, k).where((i) => !rx(r'^(?:package|option|packages|options|it|and|for|they|the brand|the (?:marathon|fest)|marathon|fest)$').hasMatch(i))) {
          they ? gives.add(mark(i, const [])) : items.add(_ours(i, b, k, marathon && fest ? 'both' : marathon ? 'marathon' : 'fest'));
        }
      }
      return {'name': sponsor.isNotEmpty || const ['first', 'second', 'third', 'fourth', 'marathon', 'fest', ''].contains(low) ? '' : '$name Package', 'sponsor': sponsor, 'partner': pm == null ? '' : titleCase(pm[1]!), 'covers': marathon && fest ? 'both' : marathon ? 'marathon' : 'fest',
        'amount': money ?? '', 'gst_included': rx(r'\binclu\w*(?: of)?(?: \d+ ?%)? ?gst\b').hasMatch(t), 'gives': gives, 'items': items, 'without': without, 'only': only};
    }
    if (hits.length < 2) {
      // The amount or the marathon may be said before the package is named.
      packs.add(pack(hits.isEmpty ? '' : titleCase(hits.first[1]!), hits.isEmpty ? t : '${t.substring(0, hits.first.start)}. ${t.substring(hits.first.end)}'));
    } else {
      for (final (i, m) in hits.indexed) {
        packs.add(pack(titleCase(m[1]!), t.substring(m.end, i + 1 < hits.length ? hits[i + 1].start : t.length)));
      }
    }
    return {'brand': brand, 'packages': packs};
  }

  // ---------- email ----------
  static final _toWho = rx(r'\b(?:e-?mail|mail|write|message|invite|thank|remind|ask|tell) (?:to |an? (?:e-?mail|mail) to )?((?:dr\.?|prof\.?|mr\.?|mrs\.?|ms\.?) [a-z]+(?: [a-z]+)?)\b');
  Json _email(String t, Known k, List<String> names) {
    final brand = _brand(t, k), kind = _mail.guess(t, sure: 0.4) ?? '', w = emailWording[kind] ?? emailWording['']!;
    final who = names.where((n) => _person(n) && rx('\\bto ${RegExp.escape(n)}|(?:invite|thank|remind|ask) ${RegExp.escape(n)}').hasMatch(t)).firstOrNull ?? _toWho.firstMatch(t)?[1] ?? (k.contact.isNotEmpty ? k.contact.split(' ').first : brand.isNotEmpty ? 'Team $brand' : '');
    final own = <String>[];
    for (var c in clauses(t)) {
      final told = _order.firstMatch(c);
      final ordered = told != null && rx(r'\b(e-?mail|mail|message|letter)\b').hasMatch(told[0]!);
      if (ordered) c = c.substring(told.end).trim();
      // "to Mapro asking them to sponsor us" only says what kind of email this is; the wording covers it.
      final order = ordered || rx(r'^(?:please )?(?:ask|tell|thank|remind|invite|follow up|say|request|inform|apologi[sz]e|e-?mail|write to|pitch)\b').hasMatch(c);
      if (order) {
        final facts = [dateRx, timeRx, moneyRx].any((r) => r.hasMatch(c));
        final that = rx(r'\b(?:that|saying|telling them|tell them|inform them)\s+(?:that )?(.+)$').firstMatch(c)?[1];
        if (that != null) {
          own.add(_reader(that));
        } else if (facts && kind != 'thanks') {
          final d = [for (final r in [dateRx, timeRx]) ?r.firstMatch(c)?[0]], m = moneyRx.firstMatch(c)?[0];
          if (d.isNotEmpty) own.add(kind == 'payment' ? 'The payment is due by ${d.join(', ')}' : '${kind == 'meeting' ? 'The proposed time' : 'The date'} is ${d.join(', ')}');
          if (m != null) own.add('The amount is $m');
        } else if (kind.isEmpty && c.split(' ').length > 2) {
          own.add(_reader(c.replaceFirst(rx(r'^(?:to [A-Z]\w+ )?(?:for|to|about) '), 'This is about ')));
        }
        continue;
      }
      own.add(_reader(c));
    }
    final b = brand.isEmpty ? 'your organisation' : brand;
    String fill(String x) => x.replaceAll('{b}', b);
    final mine = own.where((x) => x.trim().isNotEmpty).map((x) => mark(sentence(x), names, places: false)).join(' ');
    return {'subject': fill(w.$1), 'to': who.isEmpty ? 'Hello,' : 'Hello ${titleCase(who)},', 'paras': [if (w.$2.isNotEmpty) fill(w.$2), if (mine.isNotEmpty) mine, if (w.$3.isNotEmpty && !(kind == 'meeting' && dateRx.hasMatch(t))) fill(w.$3), fill(w.$4)]};
  }

  /// Turns words about the reader into words to the reader: "their logo" becomes "your logo".
  static String _reader(String x) {
    const swap = {r'\bthey are\b': 'you are', r'\bthey have\b': 'you have', r'\bthey\b': 'you', r'\btheir\b': 'your', r'\bthem\b': 'you', r'\btheirs\b': 'yours'};
    swap.forEach((a, b) => x = x.replaceAll(rx(a), b));
    return x;
  }

  // ---------- "Add or change anything" ----------
  /// Edits in the shape [applyEdits] takes, or null when the request is not understood.
  List<Json>? change(DocKind k, List<Block> blocks, String said, [Known known = const Known()]) {
    final names = [...known.names, ...known.brands, 'Aarohan', if (known.brand.isNotEmpty) known.brand]..sort((a, b) => b.length.compareTo(a.length));
    final q = tidyFacts(formal(said, names)).replaceFirst(rx(r'^(?:please |can you |could you |now )+'), '').replaceFirst(RegExp(r'[.!?]+$'), '').trim();
    final open = [for (final (i, b) in blocks.indexed) if (b.isText && !b.lock && !const ['date', 'dr', 'ttl'].contains(b.t)) i];
    Json rep(int n, String x) => {'op': 'replace', 'n': n, 'x': x};
    /// The words of [what], even when parts of them are bold.
    RegExp find(String what) => rx('\\*{0,2}${flat(what).split(' ').map(RegExp.escape).join(r'\*{0,2} \*{0,2}')}\\*{0,2}');
    List<Json> swap(RegExp r, String to, {bool all = true}) {
      final out = <Json>[];
      for (final i in open) {
        final x = blocks[i].x;
        if (!r.hasMatch(x)) continue;
        final to0 = blocks[i].t == 'sub' ? titleCase(to.replaceAll('*', '')) : to;
        out.add(rep(i, x.replaceAllMapped(r, (m) {
          final to = to0, s = m[0]!, stars = '**'.allMatches(s).length;
          // Keeps the bold marks in pairs.
          if (to.startsWith('**') && stars > 0) return stars == 2 ? to : s.startsWith('**') ? to.substring(0, to.length - 2) : to.substring(2);
          return stars == 2 ? '**$to**' : stars == 1 ? (s.startsWith('**') ? '**$to' : '$to**') : to.startsWith('**') && '**'.allMatches(x.substring(0, m.start)).length.isOdd ? to.replaceAll('**', '') : to;
        })));
        if (!all) break;
      }
      return out;
    }
    const gaps = {'date': r'\[(?:date|day)[^\]]*\]', 'time': r'\[(?:start |end )?time[^\]]*\]', 'amount': r'\[amount[^\]]*\]', 'brand': r'\[brand[^\]]*\]', 'partner': r'\[partner[^\]]*\]', 'venue': r'\[(?:venue|place)[^\]]*\]', 'package': r'\[package[^\]]*\]'};
    List<Json>? thing(String name, String to) {
      name = name.toLowerCase().replaceFirst(RegExp(r'^the '), '').replaceFirst(RegExp(r' (name|title)$'), '');
      if (name == 'subject') {
        final i = blocks.indexWhere((b) => b.t == 'sub');
        return i < 0 ? null : [rep(i, 'Subject: ${cap(to)}')];
      }
      if (name == 'greeting') {
        final i = blocks.indexWhere((b) => b.t == 'p');
        return i < 0 ? null : [rep(i, '${cap(to)},')];
      }
      final span = rx(r'\[start time\]\*{0,2} to \*{0,2}\[end time\]');
      if (name == 'time' && to.contains(' to ') && open.any((i) => span.hasMatch(blocks[i].x))) return swap(span, '**$to**');
      if (gaps[name] != null) {
        final g = swap(rx(gaps[name]!), '**$to**', all: name != 'time');
        if (g.isNotEmpty) return g;
      }
      final now = switch (name) { 'date' => dateRx, 'time' => timeRx, 'amount' || 'price' || 'money' => moneyRx, 'venue' || 'place' || 'location' => placeRx, _ => null };
      if (now == null) return null;
      // The first one in the document is the one meant, everywhere it is written.
      for (final i in open) {
        final hit = now.allMatches(flat(blocks[i].x)).where((m) => !(name == 'date' && m[0]!.toLowerCase().contains('week of'))).firstOrNull;
        if (hit != null) return swap(find(hit[0]!), to);
      }
      return null;
    }

    var m = rx(r'^(?:replace|change|correct|update|make|set|move|shift) (.+?) (?:to|with|into|as|by) (.+)$').firstMatch(q);
    if (m != null) {
      final what = m[1]!.replaceAll(RegExp(r'''["“”']'''), ''), to = m[2]!.replaceAll(RegExp(r'''["“”']'''), '');
      if (what.toLowerCase() != 'it') {
        final from = rx(r'^(?:the )?(?:date|time|amount|venue|place|name|brand) from (.+)$').firstMatch(what)?[1] ?? what;
        final byName = thing(from, to);
        if (byName != null && byName.isNotEmpty) return byName;
        final hits = swap(find(from), to);
        if (hits.isNotEmpty) return hits;
        final bare = swap(find(from.replaceFirst(rx(r'^the '), '')), to);
        if (bare.isNotEmpty) return bare;
      }
    }
    m = rx(r'^(?:the )?(date|time|amount|brand(?: name)?|partner(?: title)?|venue|place|subject|package(?: name)?) (?:is|will be|should be|=|:) (.+)$').firstMatch(q);
    if (m != null) {
      final r = thing(m[1]!, m[2]!);
      if (r != null && r.isNotEmpty) return r;
    }
    m = rx(r'^(?:make )?(.+?) (?:in )?bold$|^bold (?:the )?(.+)$').firstMatch(q);
    if (m != null) {
      final w = (m[1] ?? m[2])!;
      final hits = [for (final i in open) if (rx(RegExp.escape(w)).hasMatch(blocks[i].x) && !find(w).allMatches(blocks[i].x).every((h) => h[0]!.contains('**'))) rep(i, blocks[i].x.replaceAllMapped(rx('(?<!\\*)${RegExp.escape(w)}(?!\\*)'), (h) => '**${h[0]}**'))];
      if (hits.isNotEmpty) return hits;
    }
    m = rx(r'^(?:remove|delete|take out|cut|drop|erase) (.+)$').firstMatch(q);
    if (m != null) {
      final what = m[1]!, paras = [for (final i in open) if (!const ['sub', 'h', 's'].contains(blocks[i].t)) i];
      final n = rx(r'^(?:the )?(last|first|second|third|fourth|fifth) (?:paragraph|para|line|point)$').firstMatch(what)?[1]?.toLowerCase();
      if (n != null) {
        // The greeting is not counted as a paragraph.
        final list = k == DocKind.letter || k == DocKind.email ? paras.skip(1).toList() : paras, i = n == 'last' ? list.length - 1 : const ['first', 'second', 'third', 'fourth', 'fifth'].indexOf(n);
        return i >= 0 && i < list.length ? [{'op': 'delete', 'n': list[i]}] : null;
      }
      final about = what.replaceFirst(rx(r'^(?:the )?(?:whole )?(?:line|point|part|paragraph|para|sentence)s? (?:about|on|with|that says|saying) '), ''), line = about != what;
      final hit = open.where((i) => find(about).hasMatch(blocks[i].x) || find(about.replaceFirst(rx(r'^the '), '')).hasMatch(blocks[i].x)).toList();
      if (hit.isNotEmpty) {
        final i = hit.first, x = blocks[i].x;
        if (blocks[i].t == 'b' || blocks[i].t == 'n') return [{'op': 'delete', 'n': i}];
        if (line) {
          // Only the sentence that says it, when the paragraph has others.
          final parts = x.split(RegExp(r'(?<=[.!?]\*{0,2})\s+')), keep = parts.where((p) => !find(about).hasMatch(p)).toList();
          return [keep.isEmpty ? {'op': 'delete', 'n': i} : rep(i, keep.join(' '))];
        }
        final left = x.replaceFirst(find(about).hasMatch(x) ? find(about) : find(about.replaceFirst(rx(r'^the '), '')), '').replaceAll(RegExp(r'\s{2,}'), ' ').replaceAll(RegExp(r'\s+(?=[,.])'), '').trim();
        return [left.isEmpty ? {'op': 'delete', 'n': i} : rep(i, left)];
      }
      return null;
    }
    m = rx(r'^(?:add|include|mention|insert|write|put)(?: that| a line(?: saying| that)?| a point(?: saying| that)?)? (.+)$').firstMatch(q);
    if (m != null || rx(r'^(?:we|they|the|there|this|our|it|all|please|unsold)\b').hasMatch(q)) return _add(k, blocks, m?[1] ?? q, known, names);
    return null;
  }

  List<Json> _add(DocKind k, List<Block> blocks, String x, Known known, List<String> names) {
    int lastOf(bool Function(Block) f) => blocks.lastIndexWhere(f);
    Json ins(int after, String t, String x) => {'op': 'insert', 'after': after, 't': t, 'x': x};
    if (k == DocKind.mou) {
      final r = _mou(x.replaceFirst(rx(r' (?:to|in|under) (?:our|their) (?:side|list|points|deliverables)$'), ''), known, names), out = <Json>[];
      int end(int head) {
        var i = head + 1;
        while (i < blocks.length && blocks[i].t == 'b') {
          i++;
        }
        return i - 1;
      }
      for (final l in r['notes'] as List) {
        out.add(ins(lastOf((b) => b.t == 'n'), 'n', '*$l'));
      }
      if (sides(blocks) case (final us, final them)?) {
        final toUs = rx(r'\b(?:to|in|under) our (?:side|list|points|deliverables)$').hasMatch(x), toThem = rx(r'\b(?:to|in|under) their (?:side|list|points|deliverables)$').hasMatch(x);
        // What was already promised is in the document, so only new points are added.
        final was = known.promised.length, ours = (r['ours'] as List).skip((r['ours'] as List).length >= was ? was : 0).toList(), theirs = r['theirs'] as List;
        for (final l in [if (!toThem) ...ours, if (toUs) ...theirs]) {
          out.add(ins(end(us), 'b', '$l'));
        }
        for (final l in [if (!toUs) ...theirs, if (toThem) ...ours]) {
          out.add(ins(end(them), 'b', '$l'));
        }
      }
      if (out.isNotEmpty) return out;
    }
    if (k == DocKind.proposal) {
      final at = lastOf((b) => b.t == 'b'), brand = known.brand.isEmpty ? '[brand name]' : known.brand;
      return [for (final i in _items(x, known)) ins(at, 'b', _ours(i, brand, known))];
    }
    // Before the closing request, which stays last.
    final last = lastOf((b) => b.t == 'p' && !b.lock);
    return [ins(last > 0 ? last - 1 : blocks.length - 1, 'p', mark(sentence(x), names))];
  }
}
