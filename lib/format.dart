/// The clock, replaceable in tests.
DateTime Function() now = DateTime.now;
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime get today => dateOnly(now());
DateTime plusDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);
int daysLeft(DateTime d) => DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(today.year, today.month, today.day)).inDays;

String _two(int n) => '$n'.padLeft(2, '0');
String iso(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';
String dmy(DateTime d, String sep) => [_two(d.day), _two(d.month), '${d.year}'].join(sep);

const _mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
String weekday(DateTime d) => _days[d.weekday - 1];
String dayMonth(DateTime d) => '${d.day} ${_mon[d.month - 1]}';
String fullDate(DateTime d) => '${dayMonth(d)} ${d.year}';
String monthYear(DateTime d) => '${_mon[d.month - 1]} ${d.year}';

String dueLabel(DateTime d) {
  final n = daysLeft(d);
  if (n < 0) return '${-n}d late';
  if (n == 0) return 'Today';
  if (n == 1) return 'Tomorrow';
  return n < 8 ? '$n days' : dayMonth(d);
}

String relDay(DateTime d) => switch (daysLeft(d)) { 0 => 'Today', -1 => 'Yesterday', _ => dayMonth(d) };

/// Rupees with Indian grouping: 1,23,000.
String inr(num n) {
  final p = n.abs().toStringAsFixed(2).split('.');
  final w = p[0], cut = w.length > 3 ? w.length - 3 : 0;
  final head = w.substring(0, cut).replaceAllMapped(RegExp(r'\B(?=(\d{2})+$)'), (_) => ',');
  return '${n < 0 ? '−' : ''}₹${head.isEmpty ? '' : '$head,'}${w.substring(cut)}${p[1] == '00' ? '' : '.${p[1]}'}';
}

/// Short form for lists: 17.6K, 2.7L, 1.2Cr. Never rounds up to more money than there is.
String inrShort(num n) {
  final a = n.abs();
  String f(num x, String u) {
    final t = ((x * 10) + 1e-6).floor() / 10;
    return '${t == t.roundToDouble() ? t.toInt() : t}$u';
  }
  final s = a >= 1e7 ? f(a / 1e7, 'Cr') : a >= 1e5 ? f(a / 1e5, 'L') : a >= 1e3 ? f(a / 1e3, 'K') : '${a.round()}';
  return '${n < 0 ? '−' : ''}₹$s';
}

String firstName(String n) => n.split(' ').first;
String initials(String n) {
  final w = n.replaceFirst(RegExp(r'^(Dr|Prof|Mr|Mrs|Ms)\.? '), '').split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
  return w.take(2).map((x) => x.substring(0, 1)).join().toUpperCase();
}

/// True when every word typed is somewhere in [fields].
bool matches(String typed, List<Object?> fields) {
  final all = fields.join(' ').toLowerCase();
  return typed.toLowerCase().split(RegExp(r'\s+')).every(all.contains);
}
