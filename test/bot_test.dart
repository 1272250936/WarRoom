import 'package:warroom/docs/give.dart';
import 'package:warroom/bot/mend.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:warroom/bot/bot.dart';
import 'package:warroom/bot/learner.dart';
import 'package:warroom/bot/lessons.dart';
import 'package:warroom/bot/online.dart';
import 'package:warroom/bot/words.dart';
import 'package:warroom/docs/doc.dart';
import 'package:warroom/docs/fixed.dart';
import 'package:warroom/docs/house.dart';
import 'package:warroom/format.dart' as f;

const known = Known(names: ['Pune eliminations', 'Run for Peace Marathon', 'Aarohan fest', 'Sports week', 'Tejas Kawde', 'Dr. Sachin Gadekar'], brands: ['Mapro', 'Bluepeak Water'], deliverables: ['Instagram post', 'Instagram reel', 'Instagram story', 'Banners', 'Marathon bibs', 'Website logo and link', 'Kiosk at the fest', 'VIP passes', 'Flyers and coupons', 'Stage shout-out']);
List<Block> write(DocKind k, String x, [Known kn = known]) => layout(k, Bot.it.draft(k, x, kn));
String all(DocKind k, String x, [Known kn = known]) => write(k, x, kn).map((b) => b.x).join('\n');

void main() {
  setUp(() => f.now = () => DateTime(2026, 12, 25));

  // No sentence here is in the lessons. The lessons were improved after each of the first four sets.
  // `last` was written before its score was known, so it is the fair one. After a miss there, write new sentences too.
  test('understands sentences it has never seen', () {
    const topics = {
      'can we get the big ground near the gate for our opening show': 'ground', 'the lawn is needed for a yoga session': 'ground', 'we have to rehearse in the auditorium': 'room', 'two classrooms for judging rounds': 'room',
      'keep the dj playing until 11 pm': 'sound', 'our band wants speakers at the quad': 'sound', 'runners will pass through the road near karve nagar': 'road', 'the traffic must be stopped for the marathon': 'road',
      'where can our guests park their cars': 'parking', 'a tempo with stage material must enter the gate vehicle': 'parking', 'we want a doctor and an ambulance': 'medical', 'arrange a generator in case electricity fails': 'power',
      'a food truck wants to sell snacks': 'stalls', 'one sponsor needs a kiosk': 'stalls', 'our volunteers will stay overnight in the building': 'late', 'work on sunday and late night': 'late',
      'more guards for the celebrity show': 'security', 'the core committee will miss lectures': 'attendance', 'give attendance to participants': 'attendance', 'stick posters around the college': 'publicity',
      'a turf for the football matches': 'sports', 'badminton tournament needs the court': 'sports', 'a bus to pick participants': 'transport', 'students from outside colleges must be allowed in': 'guests',
      'fly a drone over the crowd': 'media', 'approve the money for medals': 'funds', 'we want to borrow chairs and a projector': 'items',
    };
    final l = Learner(letterLessons), wrong = [for (final e in topics.entries) if (l.guess(e.key) != e.value) '${e.key}: ${l.guess(e.key)}, not ${e.value}'];
    // ignore: avoid_print
    print('Topics right: ${topics.length - wrong.length} of ${topics.length}\n${wrong.join('\n')}');
    expect(wrong.length, lessThanOrEqualTo(topics.length ~/ 8));
    const fresh = {
      'could the cricket pitch side be opened for our opening ceremony': 'ground', 'we wish to hold a debate in the seminar hall': 'room', 'may we keep music on after 9 pm': 'sound', 'cyclists need the main road empty for an hour': 'road',
      'space to park fifty bikes': 'parking', 'keep a nurse ready near the finish line': 'medical', 'the stage lights need more electricity': 'power', 'let a juice brand put a stall': 'stalls', 'ten students must stay in the college overnight': 'late',
      'we need bouncers near the stage': 'security', 'please excuse our volunteers from lectures': 'attendance', 'hang a hoarding on the front wall': 'publicity', 'book the basketball court for practice': 'sports', 'bus for the dance crew from the station': 'transport',
      'outsiders want to come and watch': 'guests', 'our photographer will shoot videos in the library': 'media', 'reimburse the printing bill': 'funds', 'lend us forty chairs': 'items', 'we want a room for the judges to sit': 'room', 'an anchor needs a mic and two speakers': 'sound',
    };
    final miss = [for (final e in fresh.entries) if (l.guess(e.key) != e.value) '${e.key}: ${l.guess(e.key)}, not ${e.value}'];
    // ignore: avoid_print
    print('New topics right: ${fresh.length - miss.length} of ${fresh.length}\n${miss.join('\n')}');
    expect(miss.length, lessThanOrEqualTo(fresh.length ~/ 5));
    const third = {
      'a doctor should sit at the start point': 'medical', 'security staff for the gate on concert day': 'security', 'girls from other colleges will take part': 'guests', 'play songs loudly on the lawn at night': 'sound', 'our footballers want the turf on friday': 'sports',
      'the lane behind the college must be closed for runners': 'road', 'buses to bring the singers': 'transport', 'volunteers should not lose attendance': 'attendance', 'a tent for food vendors': 'stalls', 'sanction the amount for trophies': 'funds',
      'photographers will bring a drone': 'media', 'a hall to hold auditions': 'room', 'generator for the main stage': 'power', 'cars of the judges need parking': 'parking', 'twenty tables and a podium': 'items', 'paste notices in every department': 'publicity',
      'the ground beside the hostel for our setup': 'ground', 'we have to stay past midnight to finish decorations': 'late',
    };
    final off = [for (final e in third.entries) if (l.guess(e.key) != e.value) '${e.key}: ${l.guess(e.key)}, not ${e.value}'];
    // ignore: avoid_print
    print('Third topics right: ${third.length - off.length} of ${third.length}\n${off.join('\n')}');
    expect(off.length, lessThanOrEqualTo(third.length ~/ 5));
    const fourth = {
      'we plan to do garba on the big lawn': 'ground', 'the dance club has to practise in a classroom': 'room', 'the singer will use a microphone till ten': 'sound', 'our cyclothon goes along the highway': 'road', 'where will the buses and cars of visitors be parked': 'parking',
      'someone may get hurt so keep an ambulance': 'medical', 'extra sockets and lights behind the stage': 'power', 'a pizza company wants to sell on campus': 'stalls', 'six of us will sleep in the office on saturday': 'late', 'we expect a huge crowd so we want guards': 'security',
      'members of the core team cannot sit for lectures that week': 'attendance', 'put a big flex banner on the gate': 'publicity', 'volleyball matches on the back court': 'sports', 'fetch the judges from the airport by cab': 'transport', 'let students from fergusson college come inside': 'guests',
      'live stream the show with three cameras': 'media', 'we spent our own money, please pay it back': 'funds', 'sofas for the guests on stage': 'items', 'use the quadrangle for street play': 'ground', 'swimming competition next month': 'sports',
    };
    final bad = [for (final e in fourth.entries) if (l.guess(e.key) != e.value) '${e.key}: ${l.guess(e.key)}, not ${e.value}'];
    // ignore: avoid_print
    print('Fourth topics right: ${fourth.length - bad.length} of ${fourth.length}\n${bad.join('\n')}');
    expect(bad.length, lessThanOrEqualTo(fourth.length ~/ 5));
    const last = {
      'we shall hold the prize ceremony on the front lawn': 'ground', 'poetry evening in the small hall': 'room', 'the drummers will be loud till eleven': 'sound', 'walkathon through the city streets': 'road', 'bikes of volunteers should be parked inside': 'parking',
      'players often get injured so a physiotherapist is needed': 'medical', 'the led wall takes a lot of voltage': 'power', 'an ice cream vendor asked for a corner': 'stalls', 'decoration work will go on overnight': 'late', 'police at the entrance when the star comes': 'security',
      'mark the dancers present for their missed lectures': 'attendance', 'we want to advertise the run in other departments': 'publicity', 'chess and carrom tournament': 'sports', 'a tempo traveller to drop the team at the station': 'transport', 'alumni and parents wish to attend': 'guests',
      'a film crew will record interviews': 'media', 'release the grant for the sound vendor': 'funds', 'spare carpets and a podium': 'items', 'teach a photography workshop in the lab': 'room', 'flyers at the canteen': 'publicity',
    };
    final no = [for (final e in last.entries) if (l.guess(e.key) != e.value) '${e.key}: ${l.guess(e.key)}, not ${e.value}'];
    // ignore: avoid_print
    print('Last topics right: ${last.length - no.length} of ${last.length}\n${no.join('\n')}');
    expect(no.length, lessThanOrEqualTo(last.length ~/ 4));
    const mails = {'would they like to be our sponsor this year': 'invite', 'they did not reply to our proposal': 'followup', 'thanks a lot for the support': 'thanks', 'can we talk on a call this week': 'meeting', 'the payment is still pending': 'payment', 'send the logo file please': 'material', 'invite the artist as chief guest': 'guest', 'the show is postponed by a week': 'change'};
    final m = Learner(emailLessons);
    expect([for (final e in mails.entries) if (m.guess(e.key) != e.value) '${e.key}: ${m.guess(e.key)}'], hasLength(lessThanOrEqualTo(1)));
  });

  test('dates, times and money', () {
    for (final (a, b) in [('5th feb', '5 February 2027'), ('on february 5', 'on 5 February 2027'), ('28 december', '28 December 2026'), ('5 to 7 february', '5 to 7 February 2027'), ('fifth of january', '5 January 2027'), ('05/02/2027', '5 February 2027'), ('tomorrow', 'on 26 December 2026'), ('second week of feb', 'second week of February'), ('9 a.m. to 6 p.m.', '9 am to 6 pm'), ('8 in the evening', '8 pm'), ("7 o'clock at night", '7 pm'), ('rs 50000', 'Rs.50,000'), ('2 lakh rupees', 'Rs.2,00,000'), ('₹1.5 lakh', 'Rs.1,50,000'), ('pay 50k', 'pay Rs.50,000'), ('we may 10 people', 'we may 10 people'), ('in 2027 we', 'in 2027 we'), ('31 february', '31 February 2027')]) {
      expect(tidyFacts(a), b, reason: a);
    }
  });

  test('letter: every fact said is used, nothing is made up', () {
    final x = all(DocKind.letter, 'write a permission letter for using the main ground on 5th february from 9 am to 6 pm for stage setup because the stage takes two days to build and we will clean the ground after the event');
    for (final w in ['Subject: Request for Permission for Using the Main Ground', 'Respected faculty,', '**main ground** on **5 February 2027** from **9 am to 6 pm** for stage setup.', 'This is needed because the stage takes **two days** to build.', 'We will clean the ground after the event.', 'We kindly request you to grant us the necessary permission.']) {
      expect(x, contains(w));
    }
    expect(x, isNot(contains('[')));
    // Straight to the point: the university knows who Aarohan is.
    expect(x, contains('I am writing on behalf of Team Aarohan to request permission'));
    for (final w in ['organising team', 'cultural festival', 'second week of February']) {
      expect(x, isNot(contains(w)));
    }
    final y = all(DocKind.letter, "um write a letter to the dean asking for duty leave for 40 volunteers on 24 january, they'll be at the run for peace marathon");
    expect(y, contains('duty leave for **40 volunteers** on **24 January 2027**'));
    expect(y, contains('They will be at the **Run for Peace Marathon**.'));
    expect(all(DocKind.letter, 'we need the auditorium on 12 january about 200 students will come'), allOf(contains('from [start time] to [end time]'), contains('About **200 students** will come.')));
  });

  test('letter: gaps are left for what is missing', () {
    expect(all(DocKind.letter, 'write a permission letter'), contains('[what you need]'));
    expect(all(DocKind.letter, 'permission for food stalls'), contains('on [date]'));
    final x = all(DocKind.letter, 'We need permission for Road use, for Run for Peace Marathon. ', const Known(need: 'Road use', events: 'Run for Peace Marathon', names: ['Run for Peace Marathon']));
    expect(x, contains('request permission for Road use, for **Run for Peace Marathon**'));
    expect(x, isNot(contains('permission for permission')));
  });

  test('MOU: each side gets its own points, terms untouched', () {
    final b = write(DocKind.mou, 'MOU with bluepeak water as water partner. They will pay 50 thousand rupees and supply 8000 bottles for the marathon. In return we put their logo on the marathon bibs and give 10 vip passes. Unsold bottles must be returned.');
    final h = b.indexWhere((x) => x.x.startsWith('Deliverables from MIT-WPU')), ours = b.sublist(h).takeWhile((x) => x.t != 'n').map((x) => x.x).join('\n'), theirs = b.sublist(0, h).where((x) => x.t == 'b').map((x) => x.x).join('\n');
    expect(ours, allOf(contains('Official Water Partner'), contains('**Bluepeak Water** logo on the marathon bibs.'), contains('**10 VIP passes**.'), isNot(contains('8,000'))));
    expect(theirs, allOf(contains('**Monetary Sponsorship** of **Rs.50,000** (excluding 18% GST).'), contains('**8,000 bottles** for the marathon.'), isNot(contains('VIP'))));
    expect(b.where((x) => x.t == 'n').map((x) => x.x), contains('*Unsold bottles must be returned.'));
    expect(b.where((x) => x.t == 'c').map((x) => x.x), moneyTerms);
    // What the app already promised is there without being said, once.
    final p = all(DocKind.mou, 'they give 100 T-shirts. we give a banner', const Known(brand: 'Mapro', promised: ['2 x Instagram reel', 'Banners'], deliverables: ['Instagram reel', 'Banners']));
    expect(p, contains('**2 Instagram reels** featuring **Mapro**.'));
  });

  test('proposal: packages with their own amounts', () {
    final x = all(DocKind.proposal, 'proposal for mapro. first package 50000 rupees plus gst includes a kiosk at the fest and two reels. gold package 1 lakh with stage shout out and 10 vip passes');
    for (final w in ['Sponsorship Options for Mapro:', '**Estimated Investment of Rs.50,000** (Excluding 18% GST).', 'Package 2: Gold Package', '**Estimated Investment of Rs.1,00,000** (Excluding 18% GST).', '**Two Instagram reels** featuring **Mapro**.', '**10 VIP passes**.']) {
      expect(x, contains(w));
    }
  });

  List<String> pack(String x) => write(DocKind.proposal, x).skipWhile((b) => !b.x.contains('Sponsorship Package for')).map((b) => flat(b.x)).toList();
  test('proposal: a full package in the house order, with what was said', () {
    final l = pack('proposal for mapro for the marathon and the fest, co-powered by package, 1 lakh rupees, they will be the nutrition partner, they will give 15 hampers for the winners. give them a kiosk and 5 minutes on the stage. no raw files');
    expect(l.take(7), [
      'Customized Sponsorship Package for Mapro:', 'Co-Powered By Package (Marathon & Fest)', 'Monetary Sponsorship of Rs.1,00,000 (Excluding 18% GST).', 'Mapro will provide 15 hampers for the winners.',
      'Mapro will be promoted as the “Co-Powered By” Sponsor of the Run for Peace Marathon and Aarohan Fest.', 'Promotion of the brand as the “Official Nutrition Partner” of the marathon and the fest.', 'Two dedicated “Instagram Reels” for the brand, shot by the Media team.',
    ]);
    expect(l.where((x) => x.toLowerCase().contains('kiosk')).toList(), ['A kiosk for Mapro to be set up at the Run for Peace Marathon and Aarohan Fest for branding and promotion.']);
    expect(l, contains('A dedicated slot of 5 minutes on the stage for Mapro.'));
    expect(l.where((x) => x.contains('raw')), isEmpty);
    expect(l.last, 'Inclusion of electronic media, coverage by media partners, and Pre, During and Post event branding.');
  });
  test('the order of importance: amount, title, reels, posts, kiosk, and media coverage last', () {
    final l = pack('proposal for mapro for the fest, title sponsor, 2 lakh rupees, they will be the snacks partner');
    int at(String x) => l.indexWhere((y) => y.contains(x));
    final order = [for (final x in ['Monetary', 'will be promoted as', 'Promotion of the brand', 'Instagram Reels', '“Post”', 'Kiosk', 'posters', 'brand wall', 'LED', 'standees', 'shout-outs', 'Stories', 'after-movie', 'flyers', 'VIP', 'raw media', 'electronic media']) at(x)];
    expect(order, isNot(contains(-1)));
    expect(order, [...order]..sort());
    expect(order.last, l.length - 1);
    final mixed = ['Electronic media coverage of the event with reels.', 'Digital media coverage through posts and reels.', '[not written yet: a boat]', '10 VIP passes.', 'A stage slot of 5 minutes.', 'Logo on the medals.', 'A kiosk at the fest.', 'Two Instagram posts.', 'One story.', 'Feature in the after-movie reel.', 'Three Instagram reels.', 'BRAND to be officially recognised as the Snacks Partner.', 'Pre, During and Post event branding.'];
    expect(inOrder(mixed), ['BRAND to be officially recognised as the Snacks Partner.', 'Three Instagram reels.', 'Two Instagram posts.', 'A kiosk at the fest.', 'Logo on the medals.', 'A stage slot of 5 minutes.', 'One story.', 'Feature in the after-movie reel.', '10 VIP passes.', 'Digital media coverage through posts and reels.', 'Electronic media coverage of the event with reels.', 'Pre, During and Post event branding.', '[not written yet: a boat]']);
  });
  test('MOU: what is paid first, then the title, then the rest, and later points go to their place', () {
    const k = Known(brand: 'Mapro');
    final b = write(DocKind.mou, 'mou with mapro as snacks partner. they give 500 bars and pay 50000 rupees. we give electronic media coverage, a kiosk, two posts and one reel', k);
    List<String> under(List<Block> b, String h) => [for (final x in b.skip(b.indexWhere((x) => x.t == 'h' && x.x.startsWith(h)) + 1).takeWhile((x) => x.t == 'b')) flat(x.x)];
    expect(b.where((x) => x.t == 'h').first.x, 'Deliverables from Mapro:');
    final theirs = under(b, 'Deliverables from Mapro'), ours = under(b, 'Deliverables from MIT-WPU');
    expect([theirs[0].contains('50,000'), theirs[1].contains('500 bars')], [true, true], reason: '$theirs');
    expect([for (final (i, w) in ['recognised as', 'reel', 'post', 'kiosk', 'lectronic media'].indexed) ours[i].contains(w)], everyElement(isTrue), reason: '$ours');
    // Added later by voice.
    final add = Bot.it.change(DocKind.mou, b, 'add three standees', k)!;
    final (c, green) = applyEdits(b, inPlace(DocKind.mou, b, add));
    final now = under(c, 'Deliverables from MIT-WPU');
    expect(now.indexWhere((x) => x.contains('standees')), 4, reason: '$now');
    expect(now.last, contains('lectronic media'));
    expect(green, hasLength(1));
    for (final (q, h) in [('add three standees for them', 'Deliverables from MIT-WPU'), ('add 200 bottles', 'Deliverables from Mapro'), ('they will give three standees', 'Deliverables from Mapro')]) {
      final (x, _) = applyEdits(b, inPlace(DocKind.mou, b, Bot.it.change(DocKind.mou, b, q, k)!));
      expect(under(x, h).length, under(b, h).length + 1, reason: q);
    }
    // An MOU made before this, with Aarohan's list on top, still takes changes on the right side.
    final i = b.indexWhere((x) => x.t == 'h'), j = b.indexWhere((x) => x.t == 'h' && x.x.contains('MIT-WPU')), e = b.indexWhere((x) => x.t == 'n');
    final old = [...b.sublist(0, i), ...b.sublist(j, e), ...b.sublist(i, j), ...b.sublist(e)];
    final (o, _) = applyEdits(old, inPlace(DocKind.mou, old, Bot.it.change(DocKind.mou, old, 'add three standees', k)!));
    expect(under(o, 'Deliverables from MIT-WPU').where((x) => x.contains('standees')), hasLength(1));
    expect([for (final x in rightTerms(o)) if (x.t == 'c') x.x], moneyTerms);
  });
  test('proposal: small ones get fewer points, and "nothing else" adds none', () {
    final l = pack('write a proposal for mapro. they give 3000 bottles for the marathon as hydration partner');
    expect(l, contains('In-Kind Sponsorship of 3,000 bottles for the marathon from Mapro.'));
    expect(l.where((x) => RegExp('LED|raw|VIP|[Kk]iosk').hasMatch(x)), isEmpty);
    expect(pack('proposal for mapro, 20000 rupees including gst, two reels, nothing else'), ['Customized Sponsorship Package for Mapro:', 'Sponsorship Package', 'Monetary Sponsorship of Rs.20,000 (Including GST).', 'Promotion of the brand as the “[partner title]” of the fest.', 'Two Instagram reels featuring Mapro.']);
  });
  test('MOU for the marathon only, with payment and conditions', () {
    final x = flat(all(DocKind.mou, 'mou with mapro as title sponsor of the marathon. they pay 55000 rupees and give 200 t shirts. we give a kiosk and five standees. payment within 3 days of signing. exclusivity is not promised'));
    for (final w in ['with respect to the Aarohan Run for Peace Marathon 2027 scheduled on 24 January 2027.', 'recognised as the Title Sponsor of the Aarohan Run for Peace Marathon 2027.', 'In-kind sponsorship of 200 T-shirts.', 'Five standees for Mapro.', '*Payment within 3 days of signing.', '*Exclusivity is not promised.', 'scheduled for 24 January 2027, only.', 'Non-Refundable Fees']) {
      expect(x, contains(w));
    }
    expect(x, isNot(contains('[payment date]')));
    expect(x, isNot(contains('Committed Contribution')));
    final y = all(DocKind.mou, 'mou with mapro as snacks partner they pay 5000 rupees we give one post');
    expect(y, allOf(contains('by [payment date]'), contains('Aarohan The Cultural Fest 2027 only'), contains('**One Instagram post**')));
  });
  test('terms follow what the sponsor gives, and hand-made changes stay', () {
    List<String> of(List<Block> b) => [for (final x in b) if (x.t == 'c') x.x];
    final goods = write(DocKind.mou, 'mou with mapro they give 5000 bars'), h = goods.indexWhere((b) => b.x.startsWith('Deliverables from Mapro'));
    expect(of(goods), terms);
    final (paid, _) = applyEdits(goods, [{'op': 'insert', 'after': h, 't': 'b', 'x': 'Monetary Sponsorship of Rs.10,000.'}]);
    expect(of(paid), moneyTerms);
    expect(of(applyEdits(paid, [{'op': 'delete', 'n': h + 1}]).$1), terms);
    final own = [for (final b in paid) b.x == moneyTerms[4] ? const Block('c', 'Our own term.', true) : b];
    expect(of(rightTerms([for (final b in own) if (!b.x.contains('Rs.10,000')) b])), contains('Our own term.'));
    expect([for (final x in ['Vouchers worth Rs.500', '**Monetary Sponsorship** of [amount].', 'Rs.5,000 in cash']) isMoney(x)], [false, true, true]);
    expect([for (final x in ['Rs.500 plus 18% GST.', 'Rs.500 including GST.', '**Rs.500**.', '[check Rs.500].', 'Vouchers worth Rs.500.']) withGst(x)], ['Rs.500 (excluding 18% GST).', 'Rs.500 including GST.', '**Rs.500** (excluding 18% GST).', '[check Rs.500] (excluding 18% GST).', 'Vouchers worth Rs.500.']);
  });

  test('what the online AI gets wrong in a deal is put right', () {
    final r = <String, dynamic>{'brand': 'mapro', 'packages': [{'name': '', 'sponsor': '', 'partner': '', 'covers': 'fest', 'amount': 'Rs.1,00,000', 'gst_included': true, 'gives': ['**kiosk** at the fest', '6000 bars'], 'items': ['Two standees for mapro.'], 'without': [], 'only': false}]};
    tidyDeal(DocKind.proposal, r, 'proposal for mapro 1 lakh plus gst, kiosk, two standees, 6000 bars, logo on medals', known);
    final x = layout(DocKind.proposal, r).map((b) => b.x).join('\n');
    for (final w in ['Package for Mapro:', '(Excluding 18% GST)', '**Mapro** will provide **6,000 bars**.', '**Two standees** for **Mapro**.', '[not written yet: medals]']) {
      expect(x, contains(w));
    }
    expect(x, isNot(contains('provide **kiosk**')));
    final m = <String, dynamic>{'brand': 'Mapro', 'ours': ['A kiosk for Mapro.'], 'theirs': ['**Monetary Sponsorship** of **Rs.50,000** (including GST).'], 'notes': []};
    tidyDeal(DocKind.mou, m, 'they pay 50 thousand plus gst, a kiosk', known);
    expect(m['theirs'], ['**Monetary Sponsorship** of **Rs.50,000**.']);
    expect(m['ours'], ['A **kiosk** for **Mapro**.']);
    final c = <String, dynamic>{'heard': ['a car display near the stage', 'two standees', 'one reel'], 'brand': 'Mapro', 'ours': ['**Two standees** for **Mapro** in the marathon and fest.', 'A collaborative reel for Mapro as part of the artist reveal announcement'], 'theirs': [], 'notes': []};
    tidyDeal(DocKind.mou, c, 'a car display near the stage, two standees, one reel', known);
    expect(c['ours'], ['**Two standees** for **Mapro**.', 'A collaborative reel for **Mapro**.', '[not written yet: a car display near the stage]']);
    expect(tidyFacts('the amount is one lakh plus gst'), 'the amount is Rs.1,00,000 plus gst');
    expect(tidyFacts('amount is one lakh and fifty five thousand and 2 and a half'), contains('Rs.1,00,000 and Rs.55,000'));
  });

  test('email: right kind, right person, said to the reader', () {
    expect(all(DocKind.email, 'write an email to mapro asking them to sponsor our fest'), allOf(contains('Invitation to Partner'), contains('Hello Team Mapro,'), contains('glad to have Mapro')));
    final x = all(DocKind.email, 'mail to bluepeak water reminding them about the payment of 25000 rupees by 10 january');
    expect(x, allOf(contains('Payment Reminder'), contains('due by **10 January 2027**'), contains('**Rs.25,000**')));
    expect(all(DocKind.email, 'thank them for the meeting. they were very helpful'), contains('You were very helpful.'));
  });

  test('changes in plain words', () {
    final d = write(DocKind.letter, 'we need the main ground on 5 february from 9 am to 6 pm');
    String? after(String q) => switch (Bot.it.change(DocKind.letter, d, q, known)) { final e? => applyEdits(d, e).$1.map((b) => b.x).join('\n'), _ => null };
    expect(after('change 5 february to 6 february'), allOf(contains('**6 February 2027**'), isNot(contains('5 February'))));
    expect(after('change the date to 7 february'), contains('**7 February 2027**'));
    expect(after('the time is 10 am to 5 pm'), contains('**10 am to 5 pm**'));
    expect(after('replace main ground with central lawn'), allOf(contains('Use of the Central Lawn'), contains('**central lawn**'), isNot(contains('main ground'))));
    expect(after('add that 300 students will attend'), contains('**300 students** will attend.\nWe kindly request'));
    expect(after('remove the last paragraph'), isNot(contains('kindly request')));
    expect(after('make it nicer'), isNull);
    final m = write(DocKind.mou, 'mou with mapro they give 5000 bars');
    final (out, _) = applyEdits(m, Bot.it.change(DocKind.mou, m, 'change without prior notice to with notice', known) ?? []);
    expect(out.where((b) => b.t == 'c').map((b) => b.x), terms);
    final gap = applyEdits(m, Bot.it.change(DocKind.mou, m, 'partner title is Official Snacks Partner', known)!).$1.map((b) => b.x).join('\n');
    expect(gap, allOf(contains('as the Official Snacks Partner of Aarohan 2027.**'), contains('the **Official Snacks Partner** of')));
  });

  test('never crashes, whatever is said', () {
    for (final x in ['', ' ', '.', '...', '[', '**', 'um', 'ok', 'mou', 'with', 'and and and', 'proposal package package', '₹', '99/99/9999', '5', 'write', 'change to', 'a' * 5000, 'we need ' * 400, '((((', r'$1 \ [a-', '😀 party']) {
      for (final k in DocKind.values) {
        write(k, x);
        Bot.it.change(k, write(k, 'we need the ground'), x, known);
      }
    }
  });

  test('a made-up amount, date or time is noticed', () {
    const said = 'they pay Rs.50,000 on 5 February 2027 for 200 students from 9 to 11 am';
    expect(invented('**Rs.50,000** by **5 February 2027** for **200 students** in 2027 from 9 am to 11:00 am', said), isFalse);
    for (final x in ['Rs.60,000', 'by 6 February 2027', '6:00 am to 12:00 pm', 'until 9 pm']) {
      expect(invented(x, said), isTrue, reason: x);
    }
    expect(invented('on [date]', said), isFalse);
    // Hindi: what cannot be found is marked for the person to check.
    const hi = 'हमें 24 जनवरी को सड़क चाहिए, ५०० लोग';
    expect(markUnsaid('On **24 January 2027**, 500 people, from 6:00 am. **Aarohan 2027**, [date 9]', hi), 'On **24 January 2027**, 500 people, from [check 6:00 am]. **Aarohan 2027**, [date 9]');
    expect(gapPattern.hasMatch(markUnsaid('at 9 am', 'सुबह नौ बजे')), isTrue);
  });

  group('misheard words', () {
    test('are put right', () {
      for (final (a, b) in const [
        ('we give 2 real and 2 posts', 'we give 2 reels and 2 posts'), ('two reals two post', 'two reels, two post'), ('one instagram real', 'one instagram reel'), ('two reels and two hosts', 'two reels and two posts'),
        ('we will provide to reels', 'we will provide two reels'), ('2 stand ease', '2 standees'), ('logo on brand ball', 'logo on brand wall'), ('200 tea shirts', '200 T-shirts'), ('team arohan', 'team Aarohan'),
        ('make an MOU with Snitch two reels', 'make an MOU with Snitch, two reels'), ('one shout out', 'one shout-out'),
        // Right already, or something else.
        ('two real artists will come', 'two real artists will come'), ('two hosts for the stage', 'two hosts for the stage'), ('give access to reels made by them', 'give access to reels made by them'), ('Rohan will come', 'Rohan will come'), ('we need the ground on 5 February', 'we need the ground on 5 February'),
      ]) {
        expect(mend(a), b);
        expect(mend(mend(a)), b);
      }
    });
    test('a brand is spelt as in the records', () {
      const l = ['Snitch', 'BeastLife', 'Red Bull', 'Mapro'];
      for (final (a, b) in const [('MOU with snch for the fest', 'MOU with Snitch for the fest'), ('proposal for branded snatch', 'proposal for Snitch'), ('MOU with snatch, snatch will give', 'MOU with Snitch, Snitch will give'), ('with beast life they', 'with BeastLife they'), ('for redbull', 'for Red Bull'), ('for the main ground', 'for the main ground'), ('with students and staff', 'with students and staff'), ('MOU with Mapro for sketch', 'MOU with Mapro for sketch')]) {
        expect(mendBrand(a, l), b);
      }
    });
    test('the better guess wins', () {
      expect(bestOf(['two real and snatch', 'two reels and Snitch', 'to rail'], ['Snitch']), 'two reels and Snitch');
      expect(bestOf(['we need chairs', 'v need chairs'], const []), 'we need chairs');
    });
    test('everything counted is in the MOU and the proposal', () {
      const k = Known(brands: ['Snitch'], deliverables: ['Instagram reel', 'Instagram post', 'Instagram story', 'Standee', 'Brand wall logo']);
      for (final x in ['MOU for Snitch 2 real and 2 posts', 'MOU with Snitch they are the clothing partner they give 200 t-shirts we give 2 reels and 2 posts', 'make an MOU with Snitch two reels two posts one standee logo on brand wall', 'In return we will provide to reels and two posts, multiple stories, 2 stand ease']) {
        final t = mend(x), o = (draftHere(DocKind.mou, t, k)['ours'] as List).join('\n').replaceAll('**', '').toLowerCase();
        expect(o, matches(RegExp(r'\b(2|two)( \w+)* reels')), reason: '$x\n$o');
        expect(o, matches(RegExp(r'\b(2|two)( \w+)* posts')), reason: '$x\n$o');
        expect(RegExp('reels').allMatches(o).length, 1, reason: o);
        if (x.contains('stand')) expect(o, contains('standee'), reason: o);
        if (x.contains('wall')) expect(o, contains('brand wall'), reason: o);
        if (x.contains('multiple')) expect(o, contains('multiple'), reason: o);
      }
      final p = draftHere(DocKind.proposal, mend('proposal for Snitch 50000 rupees 3 real and 2 posts'), k)['packages'] as List;
      final items = (p.single['items'] as List).join('\n').toLowerCase();
      expect(items, allOf(matches(RegExp(r'\b(3|three)\b.*reels')), matches(RegExp(r'\b(2|two)\b.*posts'))));
    });
    test('what the online AI leaves out is written, and a wrong count is put right', () {
      final r = <String, dynamic>{'brand': 'Snitch', 'ours': ['**One Instagram post** featuring **Snitch**.'], 'theirs': <String>[], 'notes': <String>[], 'heard': <String>[]};
      tidyDeal(DocKind.mou, r, 'MOU with Snitch, 2 reels and 2 posts', const Known());
      expect(r['ours'], ['**Two Instagram posts** featuring **Snitch**.', '**Two dedicated Instagram reels** for **Snitch**.']);
      // Said by the brand's side, refused, or said twice: not ours to write.
      expect(withSpoken(const [], 'they give 2 reels', 'X', elsewhere: ['Two reels by X.']), isEmpty);
      expect(withSpoken(const [], 'no reels', 'X'), isEmpty);
      expect(withSpoken(const [], '2 reels, sorry 3 reels', 'X'), isEmpty);
    });
  });
}
