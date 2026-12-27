import '../docs/doc.dart' show runs;
import '../format.dart';

// Finding facts in spoken words, and tidying the words around them.
const months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const _mon = r'(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)';
const _count = 'one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|fifteen|twenty|thirty|forty|fifty|hundred|thousand';
const _ord = ['first', 'second', 'third', 'fourth', 'fifth', 'sixth', 'seventh', 'eighth', 'ninth', 'tenth', 'eleventh', 'twelfth', 'thirteenth', 'fourteenth', 'fifteenth', 'sixteenth', 'seventeenth', 'eighteenth', 'nineteenth', 'twentieth'];
const weekdays = ['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday'];
RegExp rx(String p) => RegExp(p, caseSensitive: false);

final _months = months.join('|');
final dateRx = rx('\\b(?:(?:\\d{1,2} (?:to|and|or) )?\\d{1,2} (?:$_months) \\d{4}|(?:first|second|third|fourth|last) week of (?:$_months)(?: \\d{4})?)\\b');
final timeRx = rx(r'\b(?:\d{1,2}(?::\d{2})?(?: [ap]m)? to )?\d{1,2}(?::\d{2})? [ap]m\b');
final moneyRx = rx(r'Rs\.[\d,]+(?:\.\d+)?');
final quantityRx = rx('\\b(?:\\d[\\d,]*\\+?|(?:$_count)(?: (?:$_count))*)(?: [a-z][a-z-]+){1,2}');
final placeRx = rx(r'\b(?:(?:main|central|open|football|cricket|college|university|campus|kothrud|seminar|conference|dome|front|back|girls|boys) )*(?:ground|lawn|auditorium|amphitheatre|seminar hall|conference room|hall|campus|main gate|gate|turf|basketball court|court|canteen|library|lobby|parking area|sports complex)\b(?: \d+)?|\broom \d+[a-z]?\b');
final _namedPlace = rx(r'\b(?:(?:main|central|open|football|cricket|seminar|conference|dome|girls|boys|kothrud) )+(?:ground|lawn|hall|room|campus|gate|theatre)\b(?: \d+)?|\b(?:auditorium|amphitheatre|basketball court|sports complex)\b|\broom \d+[a-z]?\b');
final hindi = RegExp(r'[\u0900-\u097F]');

DateTime _next(int d, int m) {
  final x = DateTime(today.year, m, d);
  return x.isBefore(today) ? DateTime(today.year + 1, m, d) : x;
}

/// Writes dates, times and money one way: "5 February 2027", "9 am", "Rs.50,000".
String tidyFacts(String x) {
  int mon(String s) => months.indexWhere((m) => m.toLowerCase().startsWith(s.toLowerCase().substring(0, 3))) + 1;
  int yr(String? y, int d, int m) => y != null ? (y.length == 2 ? 2000 + int.parse(y) : int.parse(y)) : _next(d, m).year;
  bool day(int d) => d >= 1 && d <= 31;
  String full(DateTime d) => '${d.day} ${months[d.month - 1]} ${d.year}';
  for (final (i, o) in _ord.indexed) {
    x = x.replaceAllMapped(rx('\\b$o (?:of )?(?=$_mon\\b)'), (_) => '${i + 1} ');
  }
  x = x.replaceAllMapped(rx('\\b(\\d{1,2})(?:st|nd|rd|th)? ?(to|and|or|-|till|until) ?(\\d{1,2})(?:st|nd|rd|th)?,? (?:of )?$_mon\\b(?:,? (20\\d{2}))?'), (m) {
    final a = int.parse(m[1]!), b = int.parse(m[3]!), k = mon(m[4]!);
    return day(a) && day(b) ? '$a ${m[2] == 'and' || m[2] == 'or' ? m[2] : 'to'} $b ${months[k - 1]} ${yr(m[5], b, k)}' : m[0]!;
  });
  x = x.replaceAllMapped(rx('(?<!\\b\\d{1,2} (?:to|and|or) )\\b(\\d{1,2})(?:st|nd|rd|th)?,? (?:of )?$_mon\\b(?:,? (20\\d{2}))?'), (m) {
    final d = int.parse(m[1]!), k = mon(m[2]!);
    return day(d) ? '$d ${months[k - 1]} ${yr(m[3], d, k)}' : m[0]!;
  });
  x = x.replaceAllMapped(rx('(?<!\\d |\\b(?:we|they|you|it|i|who|which|that|people|students|team|guests) )\\b$_mon (\\d{1,2})(?:st|nd|rd|th)?\\b(?!:|,?\\d| ?[ap]\\.?m| (?:km|people|students|volunteers))(?:,? (20\\d{2}))?'), (m) {
    final d = int.parse(m[2]!), k = mon(m[1]!);
    return day(d) ? '$d ${months[k - 1]} ${yr(m[3], d, k)}' : m[0]!;
  });
  x = x.replaceAllMapped(RegExp(r'\b(\d{1,2})[/-](\d{1,2})[/-](20\d{2}|\d{2})\b'), (m) {
    final d = int.parse(m[1]!), k = int.parse(m[2]!);
    return day(d) && k >= 1 && k <= 12 ? '$d ${months[k - 1]} ${yr(m[3], d, k)}' : m[0]!;
  });
  x = x.replaceAllMapped(rx('\\b(first|second|third|fourth|last) week of $_mon\\b'), (m) => '${m[1]!.toLowerCase()} week of ${months[mon(m[2]!) - 1]}');
  x = x.replaceAllMapped(rx(r'\b(?:on )?(day after tomorrow|tomorrow|today)\b'), (m) => 'on ${full(plusDays(today, const {'today': 0, 'tomorrow': 1}[m[1]!.toLowerCase()] ?? 2))}');
  x = x.replaceAllMapped(rx('\\b(?:on )?(?:this|next|coming) (${weekdays.join('|')})\\b|\\bon (${weekdays.join('|')})\\b'), (m) {
    final w = weekdays.indexOf((m[1] ?? m[2])!.toLowerCase()) + 1, gap = (w - today.weekday + 7) % 7;
    return 'on ${full(plusDays(today, gap == 0 ? 7 : gap))}';
  });
  // "9 a.m." and "9 o'clock in the evening"
  x = x.replaceAllMapped(rx(r"\b(\d{1,2})(?:[:.](\d{2}))? ?(?:o'?clock )?(?:([ap])\.? ?m\b\.?|in the (morning|afternoon|evening)|at (night))"), (m) => '${m[1]}${m[2] == null ? '' : ':${m[2]}'} ${m[3]?.toLowerCase() ?? (m[4]?.toLowerCase() == 'morning' ? 'a' : 'p')}m');
  // "one lakh", "fifty thousand", "two and a half lakh"
  const small = {'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, 'seven': 7, 'eight': 8, 'nine': 9, 'ten': 10, 'eleven': 11, 'twelve': 12, 'fifteen': 15, 'twenty': 20, 'twenty-five': 25, 'twenty five': 25, 'thirty': 30, 'thirty five': 35, 'forty': 40, 'forty five': 45, 'fifty': 50, 'fifty five': 55, 'sixty': 60, 'seventy': 70, 'seventy five': 75, 'eighty': 80, 'ninety': 90};
  final spoken = (small.keys.toList()..sort((a, b) => b.length.compareTo(a.length))).join('|');
  x = x.replaceAllMapped(rx('\\b($spoken)( and a half)? (lakhs?|thousand|crores?)\\b'), (m) => '${small[m[1]!.toLowerCase()]}${m[2] == null ? '' : '.5'} ${m[3]}');
  num of(String n, String? unit) => num.parse(n.replaceAll(',', '')) * switch (unit?.toLowerCase()[0]) { 'l' => 100000, 't' || 'k' => 1000, 'c' => 10000000, _ => 1 };
  String rs(String n, String? unit) => inr(of(n, unit)).replaceAll('₹', 'Rs.').trim();
  const n = r'(\d[\d,]*(?:\.\d+)?)', u = r'(?: ?(lakhs?|thousand|k|crores?))?';
  x = x.replaceAllMapped(rx('(?:\\brs\\.? ?|₹ ?|\\binr )$n$u\\b(?: rupees)?'), (m) => rs(m[1]!, m[2]));
  x = x.replaceAllMapped(rx('(?<![.\\d,])\\b$n$u ?(?:rupees|rs\\b\\.?|inr|/-)'), (m) => rs(m[1]!, m[2]));
  if (rx(r'\b(pay|cash|amount|package|investment|sponsorship|money|payment|budget)\b').hasMatch(x)) x = x.replaceAllMapped(rx('(?<![.\\d,])\\b$n ?(lakhs?|thousand|k|crores?)\\b(?! (?!plus\\b|as\\b|this\\b)[a-z]+s\\b)'), (m) => rs(m[1]!, m[2]));
  // 5000 bars, not a year, becomes 5,000 bars.
  return x.replaceAllMapped(RegExp(r'(?<![\d,./-])\b(?!20[2-4]\d\b)(\d{4,8})\b(?= [a-zA-Z])'), (m) => inr(int.parse(m[1]!)).substring(1));
}

const _formal = {"can't": 'cannot', "won't": 'will not', "n't": ' not', "'ll": ' will', "'re": ' are', "'ve": ' have', "i'm": 'I am', "it's": 'it is', "that's": 'that is', "there's": 'there is', "let's": 'let us'};
final _filler = rx(r'\b(?:um+|uh+|hmm+|you know|i mean|basically|actually|like i said|okay so|ok so|okay|ok|guys|yaar)\b,? ?');

/// Written language instead of spoken: no fillers, no short forms, names spelt as in the records.
String formal(String x, List<String> names) {
  x = x.replaceAll('’', "'").replaceAll(_filler, '');
  _formal.forEach((a, b) => x = x.replaceAll(rx("${a.startsWith("'") || a.startsWith('n') ? '' : r'\b'}${RegExp.escape(a)}\\b"), b));
  const swap = {r'\bwe want\b': 'we would like', r'\bwe wanna\b': 'we would like to', r'\bgonna\b': 'going to', r'\bwe need\b': 'we require', r'\bkids\b': 'students', r'\bget over\b': 'end', r'\ba lot of\b': 'many', r'\binsta\b': 'Instagram', r'\bi\b': 'I', r'\bt[ -]?shirts\b': 'T-shirts', r'\bt[ -]?shirt\b': 'T-shirt', r'\binstagram\b': 'Instagram', r'\bwhatsapp\b': 'WhatsApp', r'\bvip\b': 'VIP', r'\bled\b(?= screen| wall)': 'LED', r'\bmit\b': 'MIT', r'\baarohan\b': 'Aarohan', r'\bgst\b': 'GST', r'\bmou\b': 'MOU', r'\bpune\b': 'Pune'};
  swap.forEach((a, b) => x = x.replaceAll(rx(a), b));
  for (final n in names) {
    if (n.length > 1) x = x.replaceAll(rx('(?<![a-z])${RegExp.escape(n)}(?![a-z])'), n);
  }
  return x.replaceAll(RegExp(r'\s+'), ' ').replaceAllMapped(RegExp(r' ([,.])'), (m) => m[1]!).trim();
}

String cap(String x) => x.isEmpty ? x : x[0].toUpperCase() + x.substring(1);
String sentence(String x) {
  x = x.trim().replaceAll(RegExp(r'[,;\s]+$'), '');
  return x.isEmpty ? '' : '${cap(x)}${RegExp(r'[.!?]$').hasMatch(x) ? '' : '.'}';
}

/// Bold around dates, times, money, amounts and names, once each and never inside each other.
String mark(String x, List<String> names, {bool places = true}) {
  x = runs(x).map((r) => r.$1).join();
  final spans = <(int, int)>[];
  void take(RegExp r) {
    for (final m in r.allMatches(x)) {
      if (m.end > m.start && !spans.any((s) => m.start < s.$2 && m.end > s.$1) && !RegExp(r'\[[^\]]*$').hasMatch(x.substring(0, m.start))) spans.add((m.start, m.end));
    }
  }
  for (final n in names) {
    if (n.length > 1) take(rx('(?<![a-z])${RegExp.escape(n)}(?![a-z])'));
  }
  [dateRx, timeRx, moneyRx].forEach(take);
  // "Main ground" is a place worth marking, "the ground" is not.
  if (places) take(_namedPlace);
  for (final m in quantityRx.allMatches(x)) {
    // "200 students" but not "200 students will"
    final w = m[0]!.split(' '), end = w.length > 2 && rx(r'^(will|would|are|is|and|or|for|to|from|of|in|on|at|with|can|may|must|per|before|after|during|near|who|by|a|the|have|has|each|as|people|students|days?|hours?)$').hasMatch(w.last) && !rx(r'^\d|^(one|two|three|four|five|six|seven|eight|nine|ten)$').hasMatch(w.last) ? m[0]!.length - w.last.length - 1 : m[0]!.length;
    if (rx(r'^(one of|\d+ to|\d+ and|\d+ or)').hasMatch(m[0]!)) continue;
    if (!spans.any((s) => m.start < s.$2 && m.start + end > s.$1)) spans.add((m.start, m.start + end));
  }
  spans.sort((a, b) => b.$1.compareTo(a.$1));
  for (final (a, b) in spans) {
    x = '${x.substring(0, a)}**${x.substring(a, b)}**${x.substring(b)}';
  }
  return x;
}

const _small = {'a', 'an', 'the', 'of', 'for', 'to', 'in', 'on', 'at', 'and', 'or', 'with', 'from', 'by', 'near', 'after', 'before', 'during', 'until', 'km', 'am', 'pm'};
String titleCase(String x) {
  var gap = false; // Words in [brackets] stay as they are.
  return [for (final (i, w) in x.split(' ').indexed) () {
    if (w.startsWith('[')) gap = true;
    final out = gap || i > 0 && _small.contains(w.toLowerCase()) ? (gap ? w : w.toLowerCase()) : cap(w);
    if (w.contains(']')) gap = false;
    return out;
  }()].join(' ');
}

/// Splits spoken words into sentences. Dictation often has no full stops, so joining words count too.
List<String> clauses(String x) => x
    .replaceAllMapped(RegExp(r'\b(Rs|Dr|Mr|Mrs|Ms|Prof|No)\.(?=\s?\S)'), (m) => '${m[1]}\u0001')
    .split(rx(r"(?<=[.!?])\s+|\n+|;|,?\s+(?=(?:because|so that|the reason is|also we|and also|we will|we shall|we'll|we assure|we promise|they will|they'll|they give|they are giving|we give|we are giving|we provide|there will be|the purpose is|in return)\b|(?:about|around|nearly|over) \d[\d,]* [a-z]+ (?:will|are)\b)|,?\s+and (?=(?:we|they|aarohan|the brand|the sponsor|there|it|this)\b)"))
    .map((s) => s.replaceAll('\u0001', '.').replaceFirst(rx(r'^(?:and also|also|and|then|so|but)\b(?! that),? '), '').trim())
    .where((s) => RegExp(r'[A-Za-z0-9\u0900-\u097F]').hasMatch(s) && !rx(r'^in return[,.]?$').hasMatch(s)).toList();
