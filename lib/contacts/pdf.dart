import 'dart:io' show zlib, RawZLibFilter;
import 'dart:math';
import 'dart:typed_data';
import 'package:archive/archive.dart' show Inflate, InputMemoryStream, OutputMemoryStream;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'sheet.dart';

// Reads the table out of a PDF that was made on a computer. A PDF has no rows or columns, only letters
// at places on a page, so the rows and columns are worked out from where the letters stand.
// When letters cannot be read for certain it says so: a wrong digit would mean calling a stranger.

class _Name {
  const _Name(this.v);
  final String v;
}

class _Ref {
  const _Ref(this.n);
  final int n;
}

class _Word {
  const _Word(this.v);
  final String v;
}

/// Text in the file, one character per byte.
class _Bytes {
  const _Bytes(this.v);
  final String v;
}

class _Stream {
  _Stream(this.dict, this.raw);
  final Map<String, Object?> dict;
  final Uint8List raw;
}

/// Splits PDF code into numbers, names, words and the rest.
class _Lexer {
  _Lexer(this.b, [this.at = 0]);
  final Uint8List b;
  int at;
  static bool space(int c) => c == 32 || c == 10 || c == 13 || c == 9 || c == 12 || c == 0;
  static bool mark(int c) => c == 0x28 || c == 0x29 || c == 0x3C || c == 0x3E || c == 0x5B || c == 0x5D || c == 0x7B || c == 0x7D || c == 0x2F || c == 0x25;
  static int hex(int c) => c >= 48 && c < 58 ? c - 48 : c >= 65 && c < 71 ? c - 55 : c >= 97 && c < 103 ? c - 87 : -1;
  static const end = _Word('');

  void skip() {
    while (at < b.length) {
      if (space(b[at])) {
        at++;
      } else if (b[at] == 0x25) {
        while (at < b.length && b[at] != 10 && b[at] != 13) {
          at++;
        }
      } else {
        return;
      }
    }
  }

  /// The next thing. [refs] is off inside page content, where "1 0 R" does not exist.
  Object? next({bool refs = true}) {
    skip();
    if (at >= b.length) return end;
    final c = b[at];
    if (c == 0x2F) {
      at++;
      final s = StringBuffer();
      while (at < b.length && !space(b[at]) && !mark(b[at])) {
        if (b[at] == 0x23 && at + 2 < b.length && hex(b[at + 1]) >= 0 && hex(b[at + 2]) >= 0) {
          s.writeCharCode(hex(b[at + 1]) * 16 + hex(b[at + 2]));
          at += 3;
        } else {
          s.writeCharCode(b[at++]);
        }
      }
      return _Name('$s');
    }
    if (c == 0x28) return _text();
    if (c == 0x3C && at + 1 < b.length && b[at + 1] == 0x3C) {
      at += 2;
      final m = <String, Object?>{};
      while (true) {
        final k = next(refs: refs);
        if (k is! _Name) {
          if (identical(k, end) || k is _Word && k.v == '>>') return m;
          continue;
        }
        final v = next(refs: refs);
        if (v is _Word && v.v == '>>') return m;
        m[k.v] = v;
      }
    }
    if (c == 0x3C) {
      at++;
      final d = <int>[];
      while (at < b.length && b[at] != 0x3E) {
        final h = hex(b[at++]);
        if (h >= 0) d.add(h);
      }
      at++;
      if (d.length.isOdd) d.add(0);
      return _Bytes(String.fromCharCodes([for (var i = 0; i < d.length; i += 2) d[i] * 16 + d[i + 1]]));
    }
    if (c == 0x3E && at + 1 < b.length && b[at + 1] == 0x3E) {
      at += 2;
      return const _Word('>>');
    }
    if (c == 0x5B) {
      at++;
      final l = <Object?>[];
      while (true) {
        final v = next(refs: refs);
        if (identical(v, end) || v is _Word && v.v == ']') return l;
        l.add(v);
      }
    }
    if (mark(c)) {
      at++;
      return _Word(String.fromCharCode(c));
    }
    final from = at;
    while (at < b.length && !space(b[at]) && !mark(b[at])) {
      at++;
    }
    final w = String.fromCharCodes(b, from, at), n = c < 0x3A ? num.tryParse(w) : null;
    if (n == null) return w == 'null' ? null : w == 'true' ? true : w == 'false' ? false : _Word(w);
    if (refs && n is int && n >= 0) {
      final back = at, m = RegExp(r'^\s+\d+\s+R(?![A-Za-z])').firstMatch(String.fromCharCodes(b, at, min(at + 24, b.length)));
      if (m != null) {
        at = back + m.end;
        return _Ref(n);
      }
    }
    return n;
  }

  _Bytes _text() {
    final s = StringBuffer();
    var deep = 1;
    at++;
    while (at < b.length) {
      final c = b[at++];
      if (c == 0x5C && at < b.length) {
        final e = b[at++];
        if (e >= 48 && e < 56) {
          var v = e - 48;
          for (var i = 0; i < 2 && at < b.length && b[at] >= 48 && b[at] < 56; i++) {
            v = v * 8 + b[at++] - 48;
          }
          s.writeCharCode(v & 255);
        } else if (e == 13) {
          if (at < b.length && b[at] == 10) at++;
        } else if (e != 10) {
          s.writeCharCode(switch (e) { 0x6E => 10, 0x72 => 13, 0x74 => 9, 0x62 => 8, 0x66 => 12, _ => e });
        }
        continue;
      }
      if (c == 0x28) deep++;
      if (c == 0x29 && --deep == 0) break;
      s.writeCharCode(c);
    }
    return _Bytes('$s');
  }
}

SheetOops _cannot() => SheetOops('This PDF could not be read. Use the Excel file it was made from');

/// The objects a PDF is made of.
/// The website has no zlib of its own. Set in tests to try that way.
bool plainInflate = kIsWeb;

class _File {
  _File(this.b) {
    final head = RegExp(r'(\d+)\s+\d+\s+obj\b|\btrailer\b'), all = String.fromCharCodes(b);
    var at = 0;
    while (true) {
      final m = head.matchAsPrefix(all, at) ?? head.allMatches(all, at).firstOrNull;
      if (m == null) break;
      final x = _Lexer(b, m.end), v = x.next();
      at = x.at;
      if (m[1] == null) {
        if (v is Map<String, Object?>) _trailer(v);
        continue;
      }
      final n = int.parse(m[1]!);
      if (v is Map<String, Object?>) {
        x.skip();
        if (all.startsWith('stream', x.at)) {
          var from = x.at + 6;
          if (from < b.length && b[from] == 13) from++;
          if (from < b.length && b[from] == 10) from++;
          // The length given can be wrong or stand elsewhere. The end mark is the truth.
          final said = v['Length'];
          var to = said is int && from + said <= b.length && RegExp(r'\s*endstream').matchAsPrefix(all, from + said) != null ? from + said : all.indexOf('endstream', from);
          if (to < 0) to = b.length;
          objects[n] = _Stream(v, Uint8List.sublistView(b, from, to));
          at = to;
          if (v['Type'] case _Name(v: 'XRef')) _trailer(v);
          if (v['Type'] case _Name(v: 'ObjStm')) _packed.add(n);
          continue;
        }
      }
      objects[n] = v;
    }
    if (locked) throw SheetOops('This PDF is locked. Use one without a password, or the Excel file');
    for (final n in _packed) {
      final s = objects[n];
      if (s is! _Stream) continue;
      final d = bytes(s), first = get(s.dict['First']) as int, count = get(s.dict['N']) as int, x = _Lexer(d);
      final list = [for (var i = 0; i < count; i++) (x.next(refs: false), x.next(refs: false))];
      for (final (id, off) in list) {
        if (id is int && off is int && objects[id] is! _Stream) objects[id] = _Lexer(d, first + off).next();
      }
    }
  }
  final Uint8List b;
  final objects = <int, Object?>{};
  final _packed = <int>[];
  Object? root;
  bool locked = false;
  void _trailer(Map<String, Object?> t) {
    root = t['Root'] ?? root;
    if (t['Encrypt'] != null) locked = true;
  }

  Object? get(Object? v) {
    for (var i = 0; v is _Ref && i < 20; i++) {
      v = objects[v.n];
    }
    return v;
  }

  Map<String, Object?> dict(Object? v) => switch (get(v)) { final Map<String, Object?> m => m, final _Stream s => s.dict, _ => const {} };
  List<Object?> list(Object? v) => switch (get(v)) { final List<Object?> l => l, null => const [], final x => [x] };
  double number(Object? v, [double or = 0]) => switch (get(v)) { final num n => n.toDouble(), _ => or };
  String? name(Object? v) => switch (get(v)) { final _Name n => n.v, _ => null };

  Uint8List bytes(_Stream s) {
    var d = s.raw;
    final how = list(s.dict['Filter'] ?? s.dict['F']), extra = list(s.dict['DecodeParms'] ?? s.dict['DP']);
    for (final (i, f) in how.indexed) {
      switch (name(f)) {
        case 'FlateDecode' || 'Fl':
          d = _predict(_inflate(d), dict(extra.elementAtOrNull(i)));
        case 'ASCII85Decode' || 'A85':
          d = _a85(d);
        case 'ASCIIHexDecode' || 'AHx':
          d = Uint8List.fromList((_Lexer(Uint8List.fromList([0x3C, ...d, 0x3E])).next() as _Bytes).v.codeUnits);
        case 'LZWDecode' || 'LZW':
          d = _predict(_lzw(d, number(dict(extra.elementAtOrNull(i))['EarlyChange'], 1).toInt()), dict(extra.elementAtOrNull(i)));
        default:
          throw _cannot();
      }
    }
    return d;
  }

  static Uint8List _inflate(Uint8List d) {
    if (plainInflate) {
      final out = OutputMemoryStream();
      try {
        // Two bytes of header come first.
        Inflate.stream(InputMemoryStream(Uint8List.sublistView(d, 2)), output: out);
      } catch (_) {/* what was read until here is used */}
      if (out.length == 0) throw _cannot();
      return Uint8List.fromList(out.getBytes());
    }
    try {
      return Uint8List.fromList(zlib.decode(d));
    } catch (_) {
      // Some files have a few bytes too many or a bad check sum at the end.
      final f = RawZLibFilter.inflateFilter(), out = BytesBuilder();
      try {
        f.process(d, 0, d.length);
        for (var x = f.processed(flush: false); x != null; x = f.processed(flush: false)) {
          out.add(x);
        }
      } catch (_) {}
      if (out.isEmpty) throw _cannot();
      return out.takeBytes();
    }
  }

  Uint8List _predict(Uint8List d, Map<String, Object?> p) {
    if (number(p['Predictor'], 1) < 10) return d;
    final wide = (number(p['Columns'], 1) * number(p['Colors'], 1) * number(p['BitsPerComponent'], 8) / 8).ceil(), left = max(1, number(p['Colors'], 1) * number(p['BitsPerComponent'], 8) ~/ 8);
    final out = Uint8List(d.length ~/ (wide + 1) * wide);
    for (var r = 0; (r + 1) * (wide + 1) <= d.length; r++) {
      final how = d[r * (wide + 1)];
      for (var i = 0; i < wide; i++) {
        final o = r * wide + i, a = i >= left ? out[o - left] : 0, up = r > 0 ? out[o - wide] : 0, c = r > 0 && i >= left ? out[o - wide - left] : 0;
        final pa = (up - c).abs(), pb = (a - c).abs(), pc = (a + up - 2 * c).abs();
        out[o] = d[r * (wide + 1) + 1 + i] + switch (how) { 1 => a, 2 => up, 3 => (a + up) >> 1, 4 => pa <= pb && pa <= pc ? a : pb <= pc ? up : c, _ => 0 };
      }
    }
    return out;
  }

  static Uint8List _a85(Uint8List d) {
    final out = BytesBuilder(), five = <int>[];
    void put() {
      final n = five.length;
      if (n < 2) return;
      while (five.length < 5) {
        five.add(84);
      }
      final v = five.fold(0, (a, x) => a * 85 + x);
      out.add([for (var i = 0; i < n - 1; i++) v >> (24 - 8 * i) & 255]);
      five.clear();
    }
    for (final c in d) {
      if (c == 0x7E) break;
      if (c == 0x7A && five.isEmpty) out.add(const [0, 0, 0, 0]);
      if (c < 33 || c > 117) continue;
      five.add(c - 33);
      if (five.length == 5) put();
    }
    put();
    return out.takeBytes();
  }

  static Uint8List _lzw(Uint8List d, int early) {
    final out = BytesBuilder();
    var table = <List<int>>[], bits = 9, hold = 0, have = 0;
    List<int>? last;
    void clear() {
      table = [for (var i = 0; i < 258; i++) i < 256 ? [i] : const []];
      bits = 9;
      last = null;
    }
    clear();
    for (final x in d) {
      hold = (hold << 8 | x) & 0xFFFFFFFF;
      have += 8;
      if (have < bits) continue;
      final c = hold >> (have - bits) & ((1 << bits) - 1);
      have -= bits;
      if (c == 256) {
        clear();
        continue;
      }
      if (c == 257) break;
      final before = last;
      if (c > table.length || c == table.length && before == null) throw _cannot();
      final now = c < table.length ? table[c] : [...before!, before.first];
      out.add(now);
      if (before != null) table.add([...before, now.first]);
      last = now;
      bits = table.length + early >= 2048 ? 12 : table.length + early >= 1024 ? 11 : table.length + early >= 512 ? 10 : 9;
    }
    return out.takeBytes();
  }

  /// Every page with what it uses.
  List<(Map<String, Object?>, Map<String, Object?>)> pages() {
    final out = <(Map<String, Object?>, Map<String, Object?>)>[], seen = <int>{};
    void walk(Object? v, Map<String, Object?> res) {
      if (v is _Ref && !seen.add(v.n)) return;
      final d = dict(v), r = d['Resources'] == null ? res : dict(d['Resources']);
      if (d['Kids'] != null) {
        for (final k in list(d['Kids'])) {
          walk(k, r);
        }
      } else if (d['Contents'] != null) {
        out.add((d, r));
      }
    }
    root ??= objects.entries.where((e) => name(dict(e.value)['Type']) == 'Catalog').map((e) => _Ref(e.key)).firstOrNull;
    walk(dict(root)['Pages'], const {});
    return out;
  }
}

/// A letter that cannot be read for certain.
const unknown = '\uFFFD';

/// Turns the codes of one font into letters and widths.
class _Font {
  _Font(_File f, Map<String, Object?> d) {
    final kind = f.name(d['Subtype']);
    two = kind == 'Type0';
    if (kind == 'Type3') scale = f.number(f.list(d['FontMatrix']).firstOrNull, 0.001).abs();
    if (f.get(d['ToUnicode']) case final _Stream s) _map(f.bytes(s));
    if (two) {
      final x = f.dict(f.list(d['DescendantFonts']).firstOrNull);
      usual = f.number(x['DW'], 1000);
      final w = f.list(x['W']);
      for (var i = 0; i + 1 < w.length;) {
        final from = f.number(w[i]).toInt(), n = f.get(w[i + 1]);
        if (n is List) {
          for (final (k, v) in n.indexed) {
            wide[from + k] = f.number(v);
          }
          i += 2;
        } else {
          for (var c = from; c <= f.number(n) && c < 65536 && i + 2 < w.length; c++) {
            wide[c] = f.number(w[i + 2]);
          }
          i += 3;
        }
      }
      return;
    }
    final info = f.dict(d['FontDescriptor']), from = f.number(d['FirstChar']).toInt();
    usual = f.number(info['MissingWidth'], d['Widths'] == null ? 540 : 0);
    for (final (i, w) in f.list(d['Widths']).indexed) {
      wide[from + i] = f.number(w);
    }
    final enc = f.get(d['Encoding']), inside = info.keys.any((k) => k.startsWith('FontFile')) || kind == 'Type3';
    // A font with its own secret order of letters, and no key to it.
    final secret = enc == null && inside && (f.number(info['Flags']).toInt() & 4 != 0 || kind == 'Type3');
    const more = '€\uFFFD‚ƒ„…†‡ˆ‰Š‹Œ\uFFFDŽ\uFFFD\uFFFD‘’“”•–—˜™š›œ\uFFFDžŸ';
    for (var c = 32; c < 256; c++) {
      letters.putIfAbsent(c, () => secret ? unknown : c >= 128 && c < 160 ? more[c - 128] : String.fromCharCode(c));
    }
    if (enc is Map) {
      var c = 0;
      for (final x in f.list(enc['Differences'])) {
        final v = f.get(x);
        if (v is num) {
          c = v.toInt();
        } else if (v is _Name) {
          if (!sure.contains(c)) letters[c] = _glyph(v.v);
          c++;
        }
      }
    }
  }
  bool two = false;
  double scale = 0.001, usual = 0;
  final letters = <int, String>{}, wide = <int, double>{};
  /// Codes the file itself explains.
  final sure = <int>{};

  static const _names = {
    'space': ' ', 'zero': '0', 'one': '1', 'two': '2', 'three': '3', 'four': '4', 'five': '5', 'six': '6', 'seven': '7', 'eight': '8', 'nine': '9', 'plus': '+', 'hyphen': '-', 'minus': '-', 'endash': '–', 'emdash': '—', 'period': '.', 'comma': ',', 'colon': ':', 'semicolon': ';',
    'slash': '/', 'parenleft': '(', 'parenright': ')', 'quotesingle': "'", 'quoteright': '’', 'quoteleft': '‘', 'quotedbl': '"', 'underscore': '_', 'at': '@', 'ampersand': '&', 'numbersign': '#', 'asterisk': '*', 'bar': '|', 'nbspace': ' ', 'fi': 'fi', 'fl': 'fl',
  };
  static String _glyph(String n) {
    if (n.length == 1) return n;
    if (_names[n] case final x?) return x;
    if (RegExp(r'^uni([0-9A-F]{4})$').firstMatch(n) case final m?) return String.fromCharCode(int.parse(m[1]!, radix: 16));
    return RegExp(r'^([A-Za-z])(acute|grave|circumflex|dieresis|tilde|ring|cedilla|caron|macron|dotaccent|ogonek|breve)$').firstMatch(n)?[1] ?? unknown;
  }

  void _map(Uint8List b) {
    int code(String s) => s.codeUnits.fold(0, (a, c) => a << 8 | c);
    String text(String s) => String.fromCharCodes([for (var i = 0; i + 1 < s.length; i += 2) s.codeUnitAt(i) << 8 | s.codeUnitAt(i + 1)]).replaceAll('\u0000', '');
    void set(int c, String s) {
      if (s.isEmpty) return;
      letters[c] = s;
      sure.add(c);
    }
    final x = _Lexer(b);
    for (var v = x.next(refs: false); !identical(v, _Lexer.end); v = x.next(refs: false)) {
      if (v is! _Word || v.v != 'beginbfchar' && v.v != 'beginbfrange') continue;
      final range = v.v == 'beginbfrange';
      while (true) {
        final a = x.next(refs: false);
        if (a is! _Bytes) break;
        final to = range ? x.next(refs: false) : a, s = x.next(refs: false), from = code(a.v);
        if (to is! _Bytes) break;
        for (var c = from; c <= code(to.v) && c < from + 65536; c++) {
          if (s is List) {
            if (s.elementAtOrNull(c - from) case final _Bytes y) set(c, text(y.v));
          } else if (s is _Bytes) {
            final t = text(s.v);
            if (t.isNotEmpty) set(c, t.substring(0, t.length - 1) + String.fromCharCode(t.codeUnitAt(t.length - 1) + c - from));
          }
        }
      }
    }
  }

  Iterable<(int, String, double)> read(String s) sync* {
    for (var i = 0; i + (two ? 1 : 0) < s.length; i += two ? 2 : 1) {
      final c = two ? s.codeUnitAt(i) << 8 | s.codeUnitAt(i + 1) : s.codeUnitAt(i);
      yield (c, letters[c] ?? unknown, (wide[c] ?? usual) * scale);
    }
  }
}

/// A letter on the page. [dir] is 0 for normal text, then quarter turns.
class _Letter {
  _Letter(this.t, this.x, this.y, this.w, this.size, this.dir);
  final String t;
  double x, y;
  final double w, size;
  final int dir;
}

typedef _M = (double, double, double, double, double, double);
_M _by(_M m, _M n) => (m.$1 * n.$1 + m.$2 * n.$3, m.$1 * n.$2 + m.$2 * n.$4, m.$3 * n.$1 + m.$4 * n.$3, m.$3 * n.$2 + m.$4 * n.$4, m.$5 * n.$1 + m.$6 * n.$3 + n.$5, m.$5 * n.$2 + m.$6 * n.$4 + n.$6);
const _M _same = (1, 0, 0, 1, 0, 0);

class _State {
  _M m = _same;
  _Font? font;
  double size = 0, gap = 0, word = 0, stretch = 1, lead = 0, rise = 0;
  bool seen = true;
  _State copy() => _State()..m = m..font = font..size = size..gap = gap..word = word..stretch = stretch..lead = lead..rise = rise..seen = seen;
}

class _Reader {
  _Reader(this.f);
  final _File f;
  final _fonts = <Object, _Font>{};
  /// Letters laid invisibly over a scan. They are guesses, so they are not used.
  int hidden = 0;
  List<_Letter> out = [];

  List<_Letter> page(Map<String, Object?> p, Map<String, Object?> res) {
    out = [];
    final all = BytesBuilder();
    for (final c in f.list(p['Contents'])) {
      if (f.get(c) case final _Stream s) all..add(f.bytes(s))..addByte(10);
    }
    _run(all.takeBytes(), res, _State(), 0);
    return out;
  }

  void _run(Uint8List code, Map<String, Object?> res, _State g, int deep) {
    final x = _Lexer(code), saved = <_State>[], a = <Object?>[];
    var tm = _same, line = _same;
    double n(int i) => i < a.length && a[i] is num ? (a[i] as num).toDouble() : 0;
    _M m() => (n(0), n(1), n(2), n(3), n(4), n(5));
    void move(double dx, double dy) => tm = line = _by((1, 0, 0, 1, dx, dy), line);
    void show(Object? s) {
      final font = g.font;
      if (s is! _Bytes || font == null) return;
      for (final (c, t, w) in font.read(s.v)) {
        final p = _by((g.size * g.stretch, 0, 0, g.size, 0, g.rise), _by(tm, g.m)), flat = p.$1.abs() >= p.$2.abs();
        final go = (w * g.size + g.gap + (c == 32 && !font.two ? g.word : 0)) * g.stretch, len = sqrt(p.$1 * p.$1 + p.$2 * p.$2) * w;
        if (!g.seen) {
          if (t.trim().isNotEmpty) hidden++;
        } else if (t.isNotEmpty) {
          out.add(_Letter(t, p.$5, p.$6, len, sqrt(p.$3 * p.$3 + p.$4 * p.$4), flat ? (p.$1 >= 0 ? 0 : 2) : p.$2 > 0 ? 1 : 3));
        }
        tm = _by((1, 0, 0, 1, go, 0), tm);
      }
    }
    for (var v = x.next(refs: false); !identical(v, _Lexer.end); v = x.next(refs: false)) {
      if (v is! _Word) {
        a.add(v);
        continue;
      }
      switch (v.v) {
        case 'q':
          saved.add(g.copy());
        case 'Q':
          if (saved.isNotEmpty) g = saved.removeLast();
        case 'cm':
          g.m = _by(m(), g.m);
        case 'BT':
          tm = line = _same;
        case 'Tf':
          g.size = n(1);
          if (a.firstOrNull case final _Name k) {
            final r = f.dict(res['Font'])[k.v];
            g.font = r == null ? null : _fonts[r is _Ref ? r.n : r] ??= _Font(f, f.dict(r));
          }
        case 'gs':
          if (a.firstOrNull case final _Name k) {
            final l = f.list(f.dict(f.dict(res['ExtGState'])[k.v])['Font']);
            if (l.length == 2) {
              g.font = _Font(f, f.dict(l[0]));
              g.size = f.number(l[1]);
            }
          }
        case 'Td':
          move(n(0), n(1));
        case 'TD':
          g.lead = -n(1);
          move(n(0), n(1));
        case 'Tm':
          tm = line = m();
        case 'T*':
          move(0, -g.lead);
        case 'Tc':
          g.gap = n(0);
        case 'Tw':
          g.word = n(0);
        case 'Tz':
          g.stretch = n(0) / 100;
        case 'TL':
          g.lead = n(0);
        case 'Ts':
          g.rise = n(0);
        case 'Tr':
          g.seen = n(0) != 3;
        case 'Tj':
          show(a.firstOrNull);
        case "'":
          move(0, -g.lead);
          show(a.firstOrNull);
        case '"':
          g.word = n(0);
          g.gap = n(1);
          move(0, -g.lead);
          show(a.elementAtOrNull(2));
        case 'TJ':
          for (final s in a.firstOrNull is List ? a.first as List : const []) {
            s is num ? tm = _by((1, 0, 0, 1, -s / 1000 * g.size * g.stretch, 0), tm) : show(s);
          }
        case 'Do':
          if (a.firstOrNull case final _Name k) {
            final o = f.get(f.dict(res['XObject'])[k.v]);
            if (o is _Stream && f.name(o.dict['Subtype']) == 'Form' && deep < 12) {
              final t = [for (final z in f.list(o.dict['Matrix'])) f.number(z)], inner = g.copy();
              if (t.length == 6) inner.m = _by((t[0], t[1], t[2], t[3], t[4], t[5]), g.m);
              _run(f.bytes(o), o.dict['Resources'] == null ? res : f.dict(o.dict['Resources']), inner, deep + 1);
            }
          }
        case 'ID':
          // A small picture in the middle of the page code.
          var i = x.at + 1;
          while (i + 2 < code.length && !(_Lexer.space(code[i - 1]) && code[i] == 0x45 && code[i + 1] == 0x49 && _Lexer.space(code[i + 2]))) {
            i++;
          }
          x.at = min(i + 2, code.length);
      }
      a.clear();
    }
  }
}

// ---------- from letters to rows ----------
class _Bit {
  _Bit(this.text, this.from, this.to);
  String text;
  double from, to;
  double get mid => (from + to) / 2;
}

class _Line {
  _Line(this.y, this.size, this.words);
  final double y, size;
  final List<_Bit> words;
  /// Words that stand close together, as in one box of the table.
  late final List<_Bit> parts = _parts();
  List<_Bit> _parts() {
    final out = <_Bit>[];
    for (final w in words) {
      if (out.isNotEmpty && w.from - out.last.to < size * 0.7) {
        out.last
          ..text = '${out.last.text} ${w.text}'
          ..to = max(out.last.to, w.to);
      } else {
        out.add(_Bit(w.text, w.from, w.to));
      }
    }
    return out;
  }
  bool get phone => parts.any((p) => phoneOf(p.text) != null) || words.any((p) => phoneOf(p.text) != null);
}

List<_Line> _lines(List<_Letter> all) {
  // Sideways pages are turned the way most of the letters stand. Stamps across the page are left out.
  final turns = [0, 0, 0, 0];
  for (final l in all) {
    turns[l.dir]++;
  }
  final dir = turns.indexOf(turns.reduce(max)), l = all.where((l) => l.dir == dir && l.size > 0.5).toList();
  for (final a in l) {
    final (x, y) = switch (dir) { 1 => (a.y, -a.x), 2 => (-a.x, -a.y), 3 => (-a.y, a.x), _ => (a.x, a.y) };
    a.x = x;
    a.y = y;
  }
  l.sort((a, b) => b.y.compareTo(a.y));
  final rows = <List<_Letter>>[];
  for (final a in l) {
    if (rows.isNotEmpty && (rows.last.first.y - a.y).abs() < max(rows.last.first.size, a.size) * 0.4) {
      rows.last.add(a);
    } else {
      rows.add([a]);
    }
  }
  final out = <_Line>[];
  for (final r in rows) {
    r.sort((a, b) => a.x.compareTo(b.x));
    final words = <_Bit>[];
    var open = false;
    _Letter? last;
    for (final a in r) {
      // Bold is sometimes the same letter drawn twice.
      if (last != null && last.t == a.t && a.t.trim().isNotEmpty && a.x - last.x < a.size * 0.12) continue;
      if (a.t.trim().isEmpty) {
        open = false;
        continue;
      }
      if (open && a.x - words.last.to < a.size * 0.17) {
        words.last
          ..text += a.t
          ..to = a.x + a.w;
      } else {
        words.add(_Bit(a.t, a.x, a.x + a.w));
      }
      open = true;
      last = a;
    }
    if (words.isNotEmpty) out.add(_Line(r.first.y, r.first.size, words));
  }
  return out;
}

/// A gap between two columns, where almost no row has anything.
class _Cut {
  _Cut(this.from, this.to);
  final double from, to;
  double get mid => (from + to) / 2;
}

/// Finds the gaps. Columns that stand very close are told apart by their words starting or ending at one line.
List<_Cut> _between(List<_Line> l) {
  // Titles often stand in the middle of a column, away from what is under them. Rows with people have figures.
  final people = l.where((x) => x.words.any((w) => RegExp(r'\d').hasMatch(w.text))).toList();
  if (people.isNotEmpty) l = people;
  final rows = l.where((x) => x.parts.length > 1).toList(), use = rows.isNotEmpty && rows.length * 3 >= l.where((x) => x.phone).length ? rows : l;
  if (use.isEmpty) return const [];
  final from = use.expand((x) => x.words).map((p) => p.from).reduce(min), to = use.expand((x) => x.words).map((p) => p.to).reduce(max);
  if (!(to - from).isFinite || to - from > 20000) throw _cannot();
  final few = use.length >= 20 ? max(1, use.length ~/ 50) : 0, big = use.map((x) => x.size).reduce(max);
  List<_Cut> gaps(Iterable<_Bit> bits, double least) {
    const fine = 4;
    final n = List.filled(((to - from) * fine).ceil() + 2, 0), out = <_Cut>[];
    for (final p in bits) {
      for (var i = ((p.from - from) * fine).floor(); i <= ((p.to - from) * fine).floor(); i++) {
        n[i]++;
      }
    }
    for (var i = 0; i < n.length;) {
      var j = i;
      while (j < n.length && n[j] <= few) {
        j++;
      }
      if (i > 0 && j < n.length - 1 && (j - i) / fine >= least) out.add(_Cut(from + i / fine, from + j / fine));
      i = j + 1;
    }
    return out;
  }
  final out = gaps(use.expand((x) => x.parts), 1.5);
  // Between words that stand close, only a straight edge makes a column.
  for (final g in gaps(use.expand((x) => x.words), 0.75)) {
    if (out.any((o) => o.from <= g.to && o.to >= g.from)) continue;
    var both = 0, starts = 0, ends = 0, split = 0, words = 0;
    for (final x in use) {
      final a = x.words.where((w) => w.to <= g.from + 0.5).lastOrNull, b = x.words.where((w) => w.from >= g.to - 0.5).firstOrNull;
      if (a == null || b == null) continue;
      both++;
      if (b.from - g.to < big * 0.06) starts++;
      if (g.from - a.to < big * 0.06) ends++;
      if (!RegExp(r'\d').hasMatch(a.text + b.text)) words++;
      // "98765 43210" is one number.
      if (phoneOf(a.text) == null && phoneOf(b.text) == null && phoneOf('${a.text} ${b.text}') != null) split++;
    }
    // The same word before every name, such as "Dr.", is part of the name.
    if (words * 2 > both && ends * 10 >= both * 6) continue;
    if (both >= 4 && max(starts, ends) * 10 >= both * 6 && split * 2 < both) out.add(g);
  }
  return out..sort((a, b) => a.from.compareTo(b.from));
}

/// The words of a line that belong together, each with its column.
List<(int, _Bit)> _boxes(_Line l, List<_Cut> cuts) {
  final groups = <List<_Bit>>[];
  for (final (i, w) in l.words.indexed) {
    final before = i == 0 ? null : l.words[i - 1];
    final rest = l.words.skip(i).map((x) => x.text).join(' ');
    if (before == null || w.from - before.to >= l.size * 0.7 || cuts.any((c) => before.to <= c.from + 0.4 && w.from >= c.to - 0.4) ||
        // A long name that runs up to the number.
        cuts.any((c) => c.from < w.from + 1 && c.to > before.to - 1 || c.from >= before.to && c.to <= w.from) && RegExp(r'^[+\d][\d\s()+-]{8,}').hasMatch(rest) && phoneOf(rest) != null && !RegExp(r'^[\d+\s-]+$').hasMatch(before.text)) {
      groups.add([w]);
    } else {
      groups.last.add(w);
    }
  }
  return [
    for (final g in groups)
      () {
        final b = _Bit(g.map((w) => w.text).join(' '), g.first.from, g.last.to);
        // The column that most of it stands in.
        var best = 0, most = -1.0;
        for (var c = 0; c <= cuts.length; c++) {
          final part = min(b.to, c == cuts.length ? double.infinity : cuts[c].mid) - max(b.from, c == 0 ? double.negativeInfinity : cuts[c - 1].mid);
          if (part > most) (best, most) = (c, part);
        }
        return (best, b);
      }(),
  ];
}

class _Row {
  _Row(this.line, this.boxes);
  final _Line line;
  final List<(int, _Bit)> boxes;
  /// Lines of the same row: a long name goes on above or below.
  late final parts = [this];
}

List<List<String>> _rows(List<_Line> l, List<_Cut> cuts) {
  final all = [for (final x in l) _Row(x, _boxes(x, cuts))];
  bool phone(_Row r) => r.line.phone;
  final at = [for (final (i, r) in all.indexed) if (phone(r)) i], steps = [for (var i = 1; i < at.length; i++) all[at[i - 1]].line.y - all[at[i]].line.y]..sort();
  final step = steps.isEmpty ? 0.0 : steps[steps.length ~/ 2] * 0.93;
  double gap(int i) => all[i].line.y - all[i + 1].line.y;
  bool near(int i) => i >= 0 && i + 1 < all.length && gap(i) < min(step, all[i].line.size * 2);
  bool loose(int i) => i >= 0 && i < all.length && !phone(all[i]) && all[i].boxes.length == 1;
  final own = <int, int>{};
  for (var i = 0; i < all.length; i++) {
    if (!loose(i)) continue;
    // The run of loose lines this one is in, and the rows above and below it.
    var a = i, b = i;
    while (loose(a - 1)) {
      a--;
    }
    while (loose(b + 1)) {
      b++;
    }
    final up = a > 0 && phone(all[a - 1]) ? a - 1 : null, down = b + 1 < all.length && phone(all[b + 1]) ? b + 1 : null;
    if (up != null || down != null) {
      // Close lines stay together. When all are close, they part at the widest gap.
      var cut = -1;
      for (var k = max(0, a - 1); k <= b && k + 1 < all.length; k++) {
        if (cut < 0 || gap(k) > gap(cut) + 0.2) cut = k;
      }
      bool close(int x, int y) => [for (var k = x; k < y; k++) near(k)].every((x) => x);
      for (var k = a; k <= b; k++) {
        final u = up != null && close(up, k), d = down != null && close(k, down);
        if (u && (!d || k <= cut)) {
          own[k] = up;
        } else if (d) {
          own[k] = down;
        }
      }
    }
    i = b;
  }
  // Titles on two lines.
  if (at.isNotEmpty) {
    for (var i = at.first - 2; i >= 0; i--) {
      final figures = RegExp(r'\d');
      if (!near(i) || [i, i + 1].any((k) => (own[k] ?? at.first - 1) != at.first - 1 || all[k].line.words.any((w) => figures.hasMatch(w.text)))) break;
      own[i] = at.first - 1;
    }
  }
  own.forEach((k, v) => all[v].parts.add(all[k]));
  return [
    for (final (i, r) in all.indexed)
      // A heading across the table is not a person.
      if (!own.containsKey(i) && !(!phone(r) && r.boxes.length == 1 && r.parts.length == 1 && cuts.any((c) => r.boxes.first.$2.from < c.from && r.boxes.first.$2.to > c.to)))
        () {
          final row = List.filled(cuts.length + 1, '');
          for (final p in r.parts..sort((a, b) => b.line.y.compareTo(a.line.y))) {
            for (final (c, b) in p.boxes) {
              row[c] = row[c].isEmpty ? b.text : '${row[c]} ${b.text}';
            }
          }
          return row;
        }(),
  ];
}

/// Leaves out what a program prints on every page, such as the date and "1/5".
void _dropEdges(List<List<_Line>> pages) {
  if (pages.length < 2) return;
  String key(_Line l) => '${l.words.map((w) => w.text).join(' ').replaceAll(RegExp(r'\d+'), '#')} ${l.y.round()}';
  final n = <String, int>{};
  for (final p in pages) {
    for (final k in p.map(key).toSet()) {
      n[k] = (n[k] ?? 0) + 1;
    }
  }
  for (final p in pages) {
    // Only the outermost two lines, and never titles, which have no figures.
    final edge = {...p.take(2), ...p.reversed.take(2)};
    p.removeWhere((l) => edge.contains(l) && !l.phone && n[key(l)]! >= 2 && n[key(l)]! * 2 >= pages.length && l.words.any((w) => RegExp(r'\d').hasMatch(w.text)) && !RegExp(r'^\d+$').hasMatch(l.words.first.text));
  }
}

List<Sheet> readPdf(Uint8List b) {
  try {
    final f = _File(b), r = _Reader(f), pages = [for (final (p, res) in f.pages()) _lines(r.page(p, res))]..removeWhere((l) => l.isEmpty);
    _dropEdges(pages);
    final all = [for (final p in pages) ...p], letters = all.expand((l) => l.words).map((w) => w.text).join();
    if (letters.length < 10) throw SheetOops('This PDF is a scan or a picture, so its numbers cannot be read safely. Use the Excel file');
    if (unknown.allMatches(letters).length * 50 > letters.length) throw SheetOops('The letters in this PDF cannot be read. Use the Excel file it was made from');
    int good(List<List<String>> rows) => rows.where((r) => r.any((c) => phoneOf(c) != null)).length;
    // Usually one table runs over all the pages.
    final cuts = _between(all), one = [for (final p in pages) ..._rows(p, cuts)];
    final apart = [for (final p in pages) _rows(p, _between(p))];
    if (pages.length < 2 || good(one) >= apart.fold(0, (n, p) => n + good(p))) return [Sheet('PDF', one)];
    return [for (final (i, p) in apart.indexed) Sheet('Page ${i + 1}', p)];
  } on SheetOops {
    rethrow;
  } catch (_) {
    throw _cannot();
  }
}
