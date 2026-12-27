import 'dart:math';

const _skip = {'the', 'a', 'an', 'of', 'to', 'for', 'and', 'in', 'on', 'at', 'is', 'are', 'be', 'it', 'this', 'that', 'with', 'from', 'by', 'or', 'as', 'write', 'letter', 'permission', 'please', 'mail', 'email', 'draft', 'make', 'i', 'am', 'aarohan', 'event', 'fest', 'request', 'we', 'us', 'our', 'they', 'them', 'their', 'you', 'your', 'he', 'she', 'need', 'want', 'like', 'would', 'could', 'can', 'will', 'may', 'must', 'should', 'let', 'have', 'has', 'near', 'some', 'two', 'three', 'ten'};

/// "Speakers" and "speaker" count as the same word.
String stem(String w) {
  if (w.length > 4 && w.endsWith('ies')) return '${w.substring(0, w.length - 3)}y';
  if (RegExp(r'(s|x|ch|sh)es$').hasMatch(w)) return w.substring(0, w.length - 2);
  if (w.length > 5 && w.endsWith('ed')) return w.substring(0, w.length - 2);
  if (w.length > 5 && w.endsWith('ing')) return w.substring(0, w.length - 3);
  if (w.length > 3 && w.endsWith('s') && !w.endsWith('ss')) return w.substring(0, w.length - 1);
  return w;
}

List<String> stems(String x) => [for (final m in RegExp(r"[a-z]+").allMatches(x.toLowerCase())) stem(m[0]!)];

/// How much a word never seen with a meaning still counts for it. Small, so that one telling word can decide.
const _smooth = 0.05;

/// A small text classifier (naive Bayes). It learns from examples which words go with which meaning.
class Learner {
  Learner(Map<String, List<String>> lessons, {this.keepSmall = false}) {
    lessons.forEach((label, lines) {
      final c = _count[label] = {};
      for (final l in lines) {
        for (final f in _features(l)) {
          c[f] = (c[f] ?? 0) + (l.contains(' ') ? 1 : 3); // A lesson of one word names the topic, so it counts more.
          _all.add(f);
        }
      }
      _total[label] = c.values.fold(0, (a, b) => a + b);
    });
  }
  /// Small words ("we", "they", "because") matter for who does what, but not for topics.
  final bool keepSmall;
  final _count = <String, Map<String, int>>{}, _total = <String, int>{}, _all = <String>{};

  List<String> _features(String x) {
    final w = stems(x).where((w) => keepSmall || !_skip.contains(w)).toList();
    return [...w, for (var i = 1; i < w.length; i++) '${w[i - 1]} ${w[i]}'];
  }

  /// The most likely meaning, or null when no word is familiar or two meanings are too close.
  String? guess(String x, {double sure = 0.45}) {
    final f = _features(x).where(_all.contains).toList();
    if (f.isEmpty) return null;
    final score = {for (final l in _count.keys) l: f.fold<double>(0, (a, w) => a + log(((_count[l]![w] ?? 0) + _smooth) / (_total[l]! + _smooth * _all.length)))};
    final top = score.values.reduce(max), sum = score.values.fold<double>(0, (a, v) => a + exp(v - top));
    return 1 / sum < sure ? null : score.keys.firstWhere((l) => score[l] == top);
  }
}
