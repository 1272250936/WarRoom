/// Keeps every word while the phone is listening.
///
/// The phone sends its best guess again and again: "we", "we need", "we need the ground". After a pause
/// many phones start over and send only the new words. Those must be added to the earlier ones, not replace them.
class Heard {
  Heard(this.onText);
  /// Gets each finished part, once.
  final void Function(String) onText;
  DateTime Function() clock = DateTime.now;
  /// The part still being guessed.
  String now = '';
  List<String> _saved = const [];
  DateTime _last = DateTime(2000);
  /// The phone sent only a small piece: it may be starting over.
  bool _restart = false;

  static List<String> _words(String x) => [for (final w in x.trim().split(RegExp(r'\s+'))) w.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}]', unicode: true), '')];
  static bool _at(List<String> all, List<String> part, int from) {
    if (from < 0 || from + part.length > all.length) return false;
    for (var i = 0; i < part.length; i++) {
      if (all[from + i] != part[i]) return false;
    }
    return true;
  }

  /// How many words are the same, in the same order.
  static int _same(List<String> a, List<String> b) {
    var row = List.filled(b.length + 1, 0);
    for (final x in a) {
      final next = List.filled(b.length + 1, 0);
      for (var j = 0; j < b.length; j++) {
        next[j + 1] = x == b[j] ? row[j] + 1 : (row[j + 1] > next[j] ? row[j + 1] : next[j]);
      }
      row = next;
    }
    return row.last;
  }

  /// A new round of listening. What earlier rounds gave is already handed over.
  void fresh() {
    keep();
    _saved = const [];
  }

  void take(String text, {bool last = false}) {
    text = text.trim();
    final gap = clock().difference(_last);
    if (text.isNotEmpty) {
      _last = clock();
      _take(text, gap);
    }
    if (last) keep();
  }

  void _take(String text, Duration gap) {
    var w = _words(text);
    if (_saved.isNotEmpty) {
      // Some phones repeat everything since the start, or send the same end twice.
      if (_saved.length > 2 && _at(w, _saved, 0)) {
        text = text.split(RegExp(r'\s+')).skip(_saved.length).join(' ');
        if (text.isEmpty) return;
        w = _words(text);
      } else if (now.isEmpty && _at(_saved, w, _saved.length - w.length)) {
        return;
      }
    }
    if (now.isNotEmpty) {
      final o = _words(now), grew = _at(w, o, 0), paused = _restart || gap > const Duration(milliseconds: 900);
      if (!grew) {
        final shrunk = w.length * 2 <= o.length;
        // A piece of what is already there adds nothing.
        if (shrunk && [for (var i = 0; i + w.length <= o.length; i++) i].any((i) => _at(o, w, i))) {
          _restart = true;
          return;
        }
        final short = w.length < o.length ? w.length : o.length, alike = _same(o, w.take(o.length).toList()) * 3 >= short * 2;
        if (shrunk && (paused || o.length > 3) || paused && !alike) keep();
      }
    }
    now = text;
    _restart = false;
  }

  /// Hands over the part being guessed.
  void keep() {
    final t = now.trim();
    now = '';
    _restart = false;
    if (t.isEmpty) return;
    _saved = [..._saved, ..._words(t)];
    onText(t);
  }
}
