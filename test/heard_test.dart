import 'package:flutter_test/flutter_test.dart';
import 'package:warroom/heard.dart';

void main() {
  /// Sends guesses as (seconds since the last one, words) and gives everything that was kept.
  String hear(List<(double, String)> guesses, {bool last = false}) {
    final out = <String>[];
    var t = DateTime(2027);
    final h = Heard(out.add)..clock = () => t;
    for (final (s, x) in guesses) {
      t = t.add(Duration(milliseconds: (s * 1000).round()));
      h.take(x);
    }
    if (last) h.take(guesses.last.$2, last: true);
    h.keep();
    return out.join(' | ');
  }

  test('guesses that grow are one sentence', () => expect(hear([(0, 'we'), (.2, 'we need'), (.2, 'we need the ground')]), 'we need the ground'));
  test('a pause to think keeps the words before it', () {
    expect(hear([(0, 'we need the main ground'), (4, 'on'), (.3, 'on 5 february'), (5, 'from'), (.2, 'from 9 am')]), 'we need the main ground | on 5 february | from 9 am');
    expect(hear([(0, 'permission'), (3, 'for'), (.2, 'for the road')]), 'permission | for the road');
    // The new part begins with the same word.
    expect(hear([(0, 'we need the main ground'), (4, 'we'), (.2, 'we will clean it')]), 'we need the main ground | we will clean it');
    // The whole new part comes at once and shares words with the old one.
    expect(hear([(0, 'we need the main ground'), (4, 'on the main ground we need chairs')]), 'we need the main ground | on the main ground we need chairs');
    expect(hear([(0, 'we'), (3, 'they'), (2, 'they need')]), 'we | they need');
    // The phone starts over without a gap.
    expect(hear([(0, 'we need the main ground'), (.2, 'for'), (.2, 'for stage setup')]), 'we need the main ground | for stage setup');
  });
  test('a corrected guess is not said twice', () {
    expect(hear([(0, 'we knead the ground'), (.3, 'we need the ground')]), 'we need the ground');
    expect(hear([(0, 'we need the main grand'), (2, 'We need the main ground.')]), 'We need the main ground.');
    expect(hear([(0, 'we need the main grand'), (2, 'we need the main ground on 5 february from nine')]), 'we need the main ground on 5 february from nine');
    expect(hear([(0, 'v'), (.2, 'we need')]), 'we need');
  });
  test('the end sent twice, or everything sent again, is kept once', () {
    expect(hear([(0, 'we need the main ground'), (4, 'on 5'), (.2, 'on 5 february')], last: true), 'we need the main ground | on 5 february');
    expect(hear([(0, 'we need the main ground'), (4, 'on 5 february'), (2, 'We need the main ground on 5 february')]), 'we need the main ground | on 5 february');
  });
  test('an empty end loses nothing', () => expect(hear([(0, 'we need the main ground'), (4, '')], last: true), 'we need the main ground'));
  test('Hindi', () => expect(hear([(0, 'हमें मैदान चाहिए'), (4, 'पाँच'), (.3, 'पाँच फरवरी को')]), 'हमें मैदान चाहिए | पाँच फरवरी को'));
}
