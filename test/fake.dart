import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:warroom/data/backend.dart';
import 'package:warroom/data/models.dart';
import 'package:warroom/format.dart';

/// Invented sample records, for tests only. Nothing here goes into the app.
Map<String, List<Json>> sample() {
  String at(int n) => iso(plusDays(today, n));
  const sizes = {'u1': 'super', 'u2': 'admin', 'u3': 'sponsor', 'u4': 'pr', 'u5': 'pr', 'u6': 'member', 'u7': 'marathon_admin', 'u8': 'marathon', 'u9': 'marathon'}, names = ['Tejas Kawde', 'Ananya Rao', 'Rohan Patil', 'Isha Nair', 'Kabir Shah', 'Meera Joshi', 'Arjun Mehta', 'Sana Sheikh', 'Dev Kale'];
  return {
    'profiles': [for (final (i, e) in sizes.entries.indexed) {'id': e.key, 'name': names[i], 'username': 'user${e.key}', 'role': e.value, 'active': true}],
    'events': [for (final (i, (n, b, w)) in [('Pune eliminations', 90000, ''), ('Run for Peace Marathon', 350000, '24 January 2027'), ('Aarohan fest', 1200000, 'Second week of February 2027'), ('Sports week', 0, '')].indexed) {'id': 'e$i', 'name': n, 'year': 2027, 'when_text': w, 'budget': b, 'archived': false}],
    'transactions': [for (final (i, (e, t, a, n, d, b)) in [('e0', 'out', 18000, 'Auditorium sound and lights', -6, 'x.jpg'), ('e0', 'in', 42000, 'Team entry fees', -9, null), ('e1', 'in', 150000, 'Title sponsor, first part', -12, null), ('e1', 'out', 74000, 'T-shirts, advance', -1, null), ('e1', 'out', 21500.5, 'Medals, advance', 0, 'y.pdf'), ('e2', 'in', 200000, 'University grant', -15, null), ('e2', 'out', 85000, 'Stage vendor, advance', -7, null)].indexed) {'id': 't$i', 'event_id': e, 'type': t, 'amount': a, 'note': n, 'date': at(d), 'bill_path': b, 'created_at': '$i'}],
    'permissions': [for (final (i, (e, t, a, s, d, o)) in [('e1', 'Road use for the 10 km route', 'Pune Traffic Police', 'pending', 3, 'u2'), ('e1', 'Ambulance and first aid on route', 'City hospital', 'toget', -1, 'u6'), ('e2', 'Main ground booking', 'University estate office', 'approved', -10, 'u1'), ('e2', 'Loudspeaker use after 8 pm', 'Local police station', 'toget', 1, 'u1'), ('e0', 'Auditorium for eliminations', 'Dean of Student Affairs', 'approved', -14, null), ('e2', 'Fire safety certificate', 'Pune Fire Brigade', 'pending', 16, 'u6'), ('e3', 'Football turf, five evenings', 'Sports department', 'rejected', 6, 'u3')].indexed) {'id': 'p$i', 'event_ids': [e], 'title': t, 'authority': a, 'status': s, 'due': at(d), 'owner_id': o, 'signed_path': i == 2 ? 'p2/1.jpg' : null}],
    'sponsors': [for (final (i, (n, s, c, e, p, x)) in [('Bluepeak Water', 'confirmed', 'Neha Kulkarni', 'neha@bluepeak.example', '+91 555 010 2210', 'Water partner for the marathon. 8,000 bottles.'), ('Tarang Audio', 'confirmed', 'Vikram Desai', '', '', ''), ('Mapro', 'approached', '', '', '', 'Pitch sent.'), ('BeastLife', 'toapproach', '', '', '', ''), ('Kettle and Co', 'declined', 'Sara Khan', '', '', '')].indexed) {'id': 's$i', 'name': n, 'status': s, 'contact': c, 'email': e, 'phone': p, 'year': 2027, 'notes': x}],
    'deliverables': [for (final (i, (g, t, n)) in [('Social media', 'Post', 'Instagram post'), ('Social media', 'Reel', 'Instagram reel'), ('Social media', 'Story', 'Instagram story'), ('Social media', 'Other', 'WhatsApp groups'), ('Branding', 'Banner', 'Banners'), ('Branding', 'Banner', 'Marathon bibs'), ('Branding', 'Other', 'Website logo and link'), ('On ground', 'Other', 'Kiosk at the fest'), ('On ground', 'Reel', 'Video ad on LED screen'), ('Extras', 'Other', 'VIP passes')].indexed) {'id': 'd$i', 'grp': g, 'type': t, 'name': n, 'active': true}],
    'pr_items': [for (final (i, (s, t, n, d, o, w, k, l)) in [('s0', 'Reel', 'Instagram reel', 'Runner hydration tips, 30 seconds. Tag the brand.', 'u4', 2, 'doing', null), ('s0', 'Banner', 'Marathon bibs', 'Logo on every bib.', 'u5', 12, 'todo', null), ('s1', 'Post', 'Instagram post', 'Partner announcement with logo.', 'u4', -2, 'todo', null), ('s1', 'Story', 'Instagram story', '', null, 1, 'todo', null), ('s0', 'Story', 'Instagram story', 'Thank you story.', 'u4', -5, 'done', 'https://instagram.com/p/1')].indexed) {'id': 'r$i', 'sponsor_id': s, 'name': n, 'type': t, 'details': d, 'owner_id': o, 'due': at(w), 'status': k, 'post_link': l}],
    'signers': [for (final (i, (n, t, o)) in [('Tejas Kawde', 'Student Coordinator', 'Aarohan'), ('Pritam Bonde', 'Student Coordinator', 'Aarohan'), ('Dr. Sachin Gadekar', 'Faculty Coordinator', 'Aarohan'), ('Dr. Hitesh Joshi', 'Director of Student Affairs', 'MIT-WPU')].indexed) {'id': 'h$i', 'name': n, 'title': t, 'org': o, 'active': true}],
    'documents': [],
    'marathon_contacts': [],
    'meetings': [],
    'todos': [],
  };
}

/// Stands in for the server. The real role rules are tested on the real SQL in tools/tests.
class FakeServer implements Backend {
  FakeServer(this.uid);
  String? uid;
  bool choose = false, off = false;
  final db = sample();
  final log = <String>[];
  Map<String, Object? Function(Json)> functions = {};
  int _n = 0;
  final auth = StreamController<String>.broadcast();
  void _net() {
    if (off) throw Oops('No internet. Try again when you are online', 'offline');
  }

  @override
  String? get userId => uid;
  @override
  bool get mustChoosePassword => choose;
  @override
  Stream<String> get authEvents => auth.stream;
  @override
  Future<void> login(String username, String password) async {
    _net();
    final p = db['profiles']!.where((p) => p['username'] == username).firstOrNull;
    if (p == null || password != 'password1') throw Oops('That username or password is not right');
    uid = p['id'];
  }

  @override
  Future<void> logout() async => uid = null;
  @override
  Future<void> setPassword(String password) async => choose = false;
  @override
  Future<List<Json>> rows(String t) async {
    _net();
    final role = db['profiles']!.firstWhere((p) => p['id'] == uid, orElse: () => {})['role'];
    if (t == 'meetings' || t == 'todos') return [for (final r in db[t]!) if (r['created_by'] == uid) {...r}];
    return [for (final r in db[t]!) if (t != 'marathon_contacts' || role != 'marathon' || r['assigned_to'] == uid) {...r}];
  }

  @override
  Future<List<Json>> rpc(String n) async {
    _net();
    return switch (n) {
      'people' => [for (final p in db['profiles']!) {...p}..remove('username')],
      'sponsor_names' => [for (final s in db['sponsors']!) {'id': s['id'], 'name': s['name']}],
      'event_balances' => [for (final e in db['events']!) {...e, 'balance': db['transactions']!.where((t) => t['event_id'] == e['id']).fold<num>(0, (a, t) => a + (t['type'] == 'in' ? t['amount'] : -(t['amount'] as num)))}..remove('budget')],
      _ => throw 'no $n',
    };
  }

  static const _start = {'permissions': {'status': 'toget'}, 'pr_items': {'status': 'todo', 'details': ''}, 'sponsors': {'status': 'toapproach'}, 'events': {'archived': false}};
  /// Contacts for the marathon, given to nobody.
  void contacts(int n, {String? to}) {
    for (var i = 0; i < n; i++) {
      final k = db['marathon_contacts']!.length;
      db['marathon_contacts']!.add({'id': 'c$k', 'seq': k + 1, 'name': 'Runner ${k + 1}', 'phone': '+91${9800000000 + k}', 'result': null, 'assigned_to': to, 'called_at': null});
    }
  }

  /// Set to make the next answers fail, and in what way.
  Oops? refuse;
  @override
  Future<Object?> run(String f, Json a) async {
    _net();
    log.add('run $f');
    final l = db['marathon_contacts']!, role = db['profiles']!.firstWhere((p) => p['id'] == uid)['role'], lead = role == 'super' || role == 'marathon_admin';
    if (f != 'marathon_result' && !lead) throw Oops('Only the marathon admin can do this');
    switch (f) {
      case 'add_marathon_contacts':
        var n = 0;
        for (final c in a['contacts'] as List) {
          if (l.any((x) => x['phone'] == c['phone'])) continue;
          l.add({'id': 'c${l.length}', 'seq': l.length + 1, 'name': c['name'], 'phone': c['phone'], 'result': null, 'assigned_to': null, 'called_at': null});
          n++;
        }
        return n;
      case 'give_marathon_contacts':
        final next = l.where((c) => c['assigned_to'] == null && c['result'] == null).take(a['amount']).toList();
        for (final c in next) {
          c['assigned_to'] = a['person'];
        }
        if (next.isEmpty) throw Oops('No contacts are left to give');
        return next.length;
      case 'take_back_marathon_contacts':
        final x = l.where((c) => c['assigned_to'] == a['person'] && c['result'] == null).toList();
        for (final c in x) {
          c['assigned_to'] = null;
        }
        return x.length;
      case 'delete_marathon_contacts':
        final n = l.length;
        l.removeWhere((c) => c['assigned_to'] == null && c['result'] == null);
        return n - l.length;
      case 'delete_marathon_list':
        final n = l.length;
        l.clear();
        return n;
      case 'marathon_result':
        if (refuse != null) throw refuse!;
        final c = l.where((c) => c['id'] == a['contact'] && (lead || c['assigned_to'] == uid)).firstOrNull;
        if (c == null) throw Oops('This contact is not with you any more');
        c['called_at'] = '2026-12-24T08:00:00Z';
        if (a['answer'] != 'later') c['result'] = a['answer'];
        return null;
    }
    throw 'no $f';
  }

  @override
  Future<Json> insert(String t, Json r) async {
    _net();
    final row = <String, dynamic>{'id': 'n${_n++}', ...?_start[t], if (t == 'meetings' || t == 'todos') 'created_by': uid, if (t == 'todos') 'done': false, ...r};
    db[t]!.add(row);
    log.add('insert $t');
    return {...row};
  }

  @override
  Future<void> insertMany(String t, List<Json> l) async {
    for (final r in l) {
      await insert(t, r);
    }
  }

  @override
  Future<Json> update(String t, String id, Json c) async {
    _net();
    log.add('update $t ${c.keys.join(',')}');
    return {...db[t]!.firstWhere((r) => r['id'] == id)..addAll(c)};
  }

  bool filesStuck = false;
  @override
  Future<void> delete(String t, String id) async {
    _net();
    log.add('delete $t');
    final n = db[t]!.length;
    db[t]!.removeWhere((r) => r['id'] == id);
    if (db[t]!.length == n) throw Oops('That did not work. Try again');
  }

  @override
  Future<void> deleteFolder(String b, String f) async {
    _net();
    if (filesStuck) throw Oops('The file could not be deleted. Try again');
    log.add('delete $b/$f');
  }

  @override
  Future<Json> call(String f, Json b) async {
    _net();
    log.add('call $f');
    if (functions[f] == null) throw Oops('off');
    return Json.from(functions[f]!(b) as Map);
  }

  @override
  Future<void> upload(String b, String p, Uint8List x, String m) async => log.add('upload $b');
  @override
  Future<Uint8List> download(String b, String p) async => throw Oops('x');
  @override
  Future<String> signedUrl(String b, String p) async => 'https://files.example/$p';
  @override
  Future<String?> newestFile(String b) async => null;
}

Future<void> loadFonts() async {
  Future<void> f(String name, List<String> files) async {
    final l = FontLoader(name);
    for (final x in files) {
      l.addFont(File('assets/fonts/$x').readAsBytes().then((b) => ByteData.sublistView(b)));
    }
    await l.load();
  }
  await f('Outfit', ['Outfit_400Regular.ttf', 'Outfit_500Medium.ttf', 'Outfit_600SemiBold.ttf']);
  await f('Tinos', ['Tinos_400Regular.ttf', 'Tinos_700Bold.ttf']);
}
