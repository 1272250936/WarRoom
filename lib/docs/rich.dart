import 'package:flutter/material.dart';
import 'doc.dart';

/// A text field that shows bold and yellow gaps, and keeps **bold** marks in the saved text.
/// An invisible first letter lets the phone's Backspace key be noticed on an empty line.
class RichText0 extends TextEditingController {
  RichText0(String marked, {this.solo = false}) {
    put(marked);
  }
  static const zero = '\u200b';
  /// Table cells: Backspace and Enter do nothing special.
  final bool solo;
  late List<bool> _bold;
  bool _quiet = false;
  /// Bold for the next letters typed, after tapping B with nothing chosen.
  bool? _next;
  void Function()? onErase;
  void Function(String before, String after)? onSplit;
  void Function()? onEdit;
  void Function()? onFirst;

  void put(String marked, {int? caret}) {
    final t = StringBuffer(), b = <bool>[];
    for (final (x, isB) in runs(marked)) {
      t.write(x);
      b.addAll(List.filled(x.length, isB));
    }
    _bold = [false, ...b];
    _quiet = true;
    final text = zero + t.toString();
    super.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: caret == null ? text.length : (caret + 1).clamp(1, text.length)));
    _quiet = false;
  }

  String get words => text.replaceAll(zero, '');
  String get marked => _mark(1, text.length);
  String _mark(int from, int to) {
    final o = StringBuffer();
    var i = from;
    while (i < to) {
      var j = i;
      while (j < to && _bold[j] == _bold[i]) {
        j++;
      }
      final x = text.substring(i, j).replaceAll(zero, '');
      // Spaces stay outside the marks, so the saved text is tidy.
      if (_bold[i] && x.trim().isNotEmpty) {
        final a = x.length - x.trimLeft().length, z = x.trimRight().length;
        o.write('${x.substring(0, a)}**${x.substring(a, z)}**${x.substring(z)}');
      } else {
        o.write(x);
      }
      i = j;
    }
    return o.toString();
  }

  @override
  set value(TextEditingValue v) {
    if (_quiet || v.text == text) {
      // The caret never goes before the invisible letter.
      final s = v.selection;
      if (s.isValid && s.start == 0 && v.text.startsWith(zero)) v = v.copyWith(selection: TextSelection(baseOffset: s.baseOffset == 0 ? 1 : s.baseOffset, extentOffset: s.extentOffset == 0 ? 1 : s.extentOffset));
      if (v.selection != selection && v.text == text) _next = null;
      super.value = v;
      return;
    }
    final old = text, neu = v.text;
    var a = 0;
    while (a < old.length && a < neu.length && old[a] == neu[a]) {
      a++;
    }
    var z = 0;
    while (z < old.length - a && z < neu.length - a && old[old.length - 1 - z] == neu[neu.length - 1 - z]) {
      z++;
    }
    onFirst?.call();
    final same = _next ?? (a > 1 ? _bold[a - 1] : a < _bold.length - 1 && old.length > 1 && z > 0 && _bold[a]);
    _bold = [..._bold.sublist(0, a), ...List.filled(neu.length - a - z, same), ..._bold.sublist(old.length - z)];
    if (neu.length < old.length) _next = null;
    super.value = v;
    if (!neu.startsWith(zero)) {
      // The invisible letter was erased: Backspace at the very start.
      final rest = _mark(0, text.length);
      put(rest, caret: 0);
      if (!solo && rest.isEmpty && old == zero) return onErase?.call();
    }
    final nl = text.indexOf('\n');
    if (nl >= 0) {
      if (solo) {
        put(marked.replaceAll('\n', ' '), caret: nl);
      } else {
        final before = _mark(1, nl), after = _mark(nl + 1, text.length).replaceAll('\n', ' ').trim();
        put(before);
        return onSplit?.call(before, after);
      }
    }
    onEdit?.call();
  }

  void bold() {
    final s = selection;
    if (!s.isValid) return;
    if (s.isCollapsed) {
      _next = !(_next ?? (s.start > 1 && _bold[s.start - 1]));
      return;
    }
    onFirst?.call();
    final on = !_bold.sublist(s.start, s.end).every((x) => x);
    for (var i = s.start; i < s.end; i++) {
      _bold[i] = on;
    }
    notifyListeners();
    onEdit?.call();
  }

  /// Where the [nth] yellow gap is.
  TextSelection? gap(int nth) {
    final m = gapPattern.allMatches(text).skip(nth).firstOrNull;
    return m == null ? null : TextSelection(baseOffset: m.start, extentOffset: m.end);
  }

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final gaps = gapPattern.allMatches(text).toList(), c = value.composing;
    bool gapAt(int i) => gaps.any((g) => i >= g.start && i < g.end);
    bool comp(int i) => withComposing && c.isValid && !c.isCollapsed && i >= c.start && i < c.end;
    final out = <TextSpan>[];
    var i = 0;
    while (i < text.length) {
      var j = i + 1;
      final b = _bold[i], g = gapAt(i), u = comp(i);
      while (j < text.length && _bold[j] == b && gapAt(j) == g && comp(j) == u) {
        j++;
      }
      out.add(TextSpan(text: text.substring(i, j), style: TextStyle(fontWeight: b ? FontWeight.w700 : null, backgroundColor: g ? const Color(0xFFFFE06E) : null, decoration: u ? TextDecoration.underline : null)));
      i = j;
    }
    return TextSpan(style: style, children: out);
  }
}
