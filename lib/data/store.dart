import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import '../docs/doc.dart';
import '../format.dart';
import 'backend.dart';
import 'models.dart';

/// A call result on its way to the server.
class _Mark {
  _Mark(this.answer);
  final String answer;
  final String at = DateTime.now().toUtc().toIso8601String();
  bool sent = false;
  Oops? refused;
  Json get on => {'called_at': at, if (answer != 'later') 'result': answer};
}

/// All the records the person's role can see, kept on the phone so they can be read with no internet.
class Store extends ChangeNotifier {
  Store(this.api, {this.cacheDir});
  final Backend api;
  Directory? cacheDir;

  Person? me;
  bool ready = false, offline = false;
  final Map<String, List<Json>> _raw = {};
  Role get role => me?.role ?? Role.member;

  List<Person> people = [];
  List<Event> events = [];
  List<Tx> txs = [];
  List<Permission> perms = [];
  List<Sponsor> sponsors = [];
  Map<String, String> brands = {};
  List<Deliverable> deliverables = [];
  List<PrItem> prs = [];
  List<Signer> signers = [];
  List<Doc> docs = [];
  /// People to call for the marathon, in the order of the Excel sheet.
  List<Runner> runners = [];

  List<Meeting> meetings = [];
  /// Open ones first, the nearest date on top.
  List<Todo> todos = [];
  Meeting? meeting(String? id) => meetings.where((m) => m.id == id).firstOrNull;

  /// The events a permission is for, in the usual order.
  List<Event> eventsOf(Permission p) => events.where((e) => p.eventIds.contains(e.id)).toList();
  String eventNames(Permission p) => eventsOf(p).map((e) => e.name).join(', ');
  Event? event(String? id) => events.where((e) => e.id == id).firstOrNull;
  Permission? perm(String? id) => perms.where((e) => e.id == id).firstOrNull;
  Sponsor? sponsor(String? id) => sponsors.where((e) => e.id == id).firstOrNull;
  PrItem? pr(String? id) => prs.where((e) => e.id == id).firstOrNull;
  Tx? tx(String? id) => txs.where((e) => e.id == id).firstOrNull;
  Doc? doc(String? id) => docs.where((e) => e.id == id).firstOrNull;
  String brand(String? id) => brands[id] ?? '';
  String who(String? id) => people.where((p) => p.id == id).firstOrNull?.name ?? 'Nobody yet';
  List<Event> get live => events.where((e) => !e.archived).toList();
  List<Signer> get activeSigners => signers.where((s) => s.active).toList();
  num sum(String? eventId, bool isIn) => txs.where((t) => t.isIn == isIn && (eventId == null || t.eventId == eventId)).fold<num>(0, (a, t) => a + t.amount);
  num get liveBalance => live.fold<num>(0, (a, e) => a + e.balance);
  List<Permission> get approved => perms.where((p) => p.status == PermStatus.approved).toList()..sort((a, b) => b.due.compareTo(a.due));

  // ---------- loading ----------
  static const _tables = {
    'admin': ['profiles', 'events', 'transactions', 'permissions', 'sponsors', 'deliverables', 'pr_items', 'signers', 'documents'],
    'sponsor': ['people()', 'sponsors', 'deliverables', 'pr_items', 'signers', 'documents'],
    'pr': ['people()', 'sponsor_names()', 'pr_items'],
    'member': ['people()', 'event_balances()', 'permissions'],
    'marathon_admin': ['people()', 'marathon_contacts'],
    'marathon': ['people()', 'marathon_contacts'],
  };

  // ---------- where the saved copy is: a file on the phone, or the browser's own store on the website ----------
  static const _web = 'warroom-records';
  Future<String?> _readSaved() async => kIsWeb ? (await SharedPreferences.getInstance()).getString(_web) : await _file?.readAsString();
  Future<void> _save(String x) async {
    if (kIsWeb) {
      await (await SharedPreferences.getInstance()).setString(_web, x);
      return;
    }
    if (_file == null) return;
    final tmp = File('${_file!.path}.tmp');
    await tmp.writeAsString(x, flush: true);
    await tmp.rename(_file!.path);
  }

  Future<void> _dropSaved() async {
    if (kIsWeb) {
      await (await SharedPreferences.getInstance()).remove(_web);
    } else if (await _file?.exists() ?? false) {
      await _file!.delete();
    }
  }

  File? get _file => cacheDir == null ? null : File('${cacheDir!.path}/warroom-records.json');

  Future<void> start() async {
    try {
      if (!kIsWeb) cacheDir ??= await getApplicationSupportDirectory();
    } catch (_) {}
    if (api.userId != null) {
      await _readCache();
      if (me != null) {
        ready = true;
        notifyListeners();
      }
      await refresh();
    }
    ready = true;
    notifyListeners();
  }

  Future<void> login(String username, String password) async {
    await api.login(username, password);
    try {
      await _load();
    } catch (_) {
      await logout();
      rethrow;
    }
  }

  Future<void> choosePassword(String password) async {
    await api.setPassword(password);
    notifyListeners();
    await refresh();
  }

  Future<void> _load() async {
    final mine = (await api.rows('profiles')).where((p) => p['id'] == api.userId).firstOrNull;
    if (mine == null || mine['active'] != true) {
      await logout();
      throw Oops('This account is switched off. Ask the super admin');
    }
    // If the role changed, records from the old role are dropped before anything is shown.
    if (me != null && me!.role != Role.of(mine['role'])) _raw.clear();
    me = Person(mine);
    _raw['me'] = [mine];
    await _sendMarks();
    final sent = {for (final e in _marks.entries) if (e.value.sent) e.key: e.value};
    final names = [..._tables[role.isAdmin ? 'admin' : role.key]!, if (role.isSuper) 'marathon_contacts', 'meetings', 'todos'];
    final got = await Future.wait(names.map(_fetch));
    for (var i = 0; i < names.length; i++) {
      _raw[names[i]] = got[i];
    }
    // What was sent before this reading is in it now.
    _marks.removeWhere((id, m) => identical(sent[id], m));
    offline = false;
    _build();
    await _writeCache();
  }

  Future<List<Json>> _fetch(String n) async {
    if (n.endsWith('()')) return api.rpc(n.substring(0, n.length - 2));
    try {
      return await api.rows(n);
    } on Oops catch (e) {
      // Trouble with these must not keep anyone from everything else.
      if ((n == 'marathon_contacts' && role.isSuper || n == 'meetings' || n == 'todos') && e.code != 'offline') return _raw[n] ?? const [];
      rethrow;
    }
  }

  bool _busy = false;
  /// Reads everything again. With no internet, the saved copy stays on screen.
  Future<void> refresh() async {
    if (_busy || api.userId == null) return;
    _busy = true;
    try {
      await _load();
    } on Oops catch (e) {
      offline = e.code == 'offline';
      notifyListeners();
    } finally {
      _busy = false;
    }
  }

  /// Puts one changed row in place without reading everything again.
  void _put(String table, Json row) {
    final l = [...?_raw[table]], i = l.indexWhere((r) => r['id'] == row['id']);
    i < 0 ? l.add(row) : l[i] = row;
    _raw[table] = l;
    _build();
    unawaited(_writeCache());
  }

  void _build() {
    List<T> of<T>(String t, T Function(Json) f) => (_raw[t] ?? const []).map(f).toList();
    people = of(role.isAdmin ? 'profiles' : 'people()', Person.new)..sort((a, b) => a.name.compareTo(b.name));
    txs = of('transactions', Tx.new)..sort((a, b) => b.date.compareTo(a.date) != 0 ? b.date.compareTo(a.date) : b.created.compareTo(a.created));
    events = of(role.isAdmin ? 'events' : 'event_balances()', Event.new);
    if (role.isAdmin) {
      for (final e in events) {
        e.balance = sum(e.id, true) - sum(e.id, false);
      }
    }
    // Events have no date column, so a stable order comes from year, then the order the build file lists them.
    const order = ['Pune eliminations', 'Run for Peace Marathon', 'Aarohan fest', 'Sports week'];
    int at(Event e) => order.contains(e.name) ? order.indexOf(e.name) : 99;
    events.sort((a, b) => a.year != b.year ? b.year - a.year : at(a) != at(b) ? at(a) - at(b) : a.name.compareTo(b.name));
    perms = of('permissions', Permission.new)..sort((a, b) => a.due.compareTo(b.due));
    sponsors = of('sponsors', Sponsor.new)..sort((a, b) => a.status.index != b.status.index ? a.status.index - b.status.index : a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    brands = {for (final r in _raw[role == Role.pr ? 'sponsor_names()' : 'sponsors'] ?? const <Json>[]) r['id']: r['name']};
    deliverables = of('deliverables', Deliverable.new);
    prs = of('pr_items', PrItem.new)..sort((a, b) => a.due.compareTo(b.due) != 0 ? a.due.compareTo(b.due) : a.name.compareTo(b.name));
    signers = of('signers', Signer.new);
    runners = [for (final r in _raw['marathon_contacts'] ?? const <Json>[]) Runner(_marks[r['id']] == null ? r : {...r, ..._marks[r['id']]!.on})]..sort((a, b) => a.seq - b.seq);
    meetings = of('meetings', Meeting.new)..sort((a, b) => b.date.compareTo(a.date) != 0 ? b.date.compareTo(a.date) : a.title.compareTo(b.title));
    final never = DateTime(9999);
    todos = of('todos', Todo.new)..sort((a, b) => a.done != b.done ? (a.done ? 1 : -1) : (a.due ?? never).compareTo(b.due ?? never) != 0 ? (a.due ?? never).compareTo(b.due ?? never) : a.created.compareTo(b.created));
    docs = of('documents', Doc.fromJson)..sort((a, b) => b.updated.compareTo(a.updated));
    notifyListeners();
  }

  // ---------- the saved copy ----------
  Future<void> _readCache() async {
    try {
      final j = jsonDecode((await _readSaved())!) as Json;
      if (j['user'] != api.userId) return;
      _raw.clear();
      (j['rows'] as Json).forEach((k, v) => _raw[k] = List<Json>.from(v));
      me = Person(_raw['me']!.first);
      ((j['marks'] ?? const {}) as Map).forEach((k, v) => _marks['$k'] = _Mark('$v'));
      calling = j['calling'];
      _build();
    } catch (_) {/* no saved copy yet */}
  }

  Future<void> _saving = Future.value();
  Future<void> _writeCache() => _saving = _saving.then((_) async {
    if (me == null) return;
    try {
      await _save(jsonEncode({'user': me!.id, 'rows': _raw, 'calling': calling, 'marks': {for (final e in _marks.entries) if (!e.value.sent) e.key: e.value.answer}}));
    } catch (_) {/* reading offline is a bonus, never a reason to fail */}
  });

  Future<void> logout() async {
    me = null;
    _raw.clear();
    _marks.clear();
    _again?.cancel();
    calling = null;
    _build();
    await _saving;
    try {
      await _dropSaved();
    } catch (_) {}
    await api.logout();
    notifyListeners();
  }

  // ---------- changes ----------
  Future<String> add(String table, Json row) async {
    final r = await api.insert(table, row);
    _put(table, r);
    return r['id'];
  }

  Future<void> change(String table, String id, Json change) async => _put(table, await api.update(table, id, change));

  /// Deletes a permission (super admin only) and every copy uploaded for it. The files go first: if that
  /// fails the permission stays, so it can be tried again and no file is left behind on the server.
  Future<void> deletePermission(String id) async {
    await api.deleteFolder('signed-copies', id);
    await api.delete('permissions', id);
    _raw['permissions'] = [for (final r in _raw['permissions'] ?? const <Json>[]) if (r['id'] != id) r];
    // Letters written for it are kept.
    _raw['documents'] = [for (final d in _raw['documents'] ?? const <Json>[]) d['permission_id'] == id ? {...d, 'permission_id': null} : d];
    _build();
    unawaited(_writeCache());
  }

  /// Deletes a meeting or a to-do of one's own.
  Future<void> remove(String table, String id) async {
    await api.delete(table, id);
    _raw[table] = [for (final r in _raw[table] ?? const <Json>[]) if (r['id'] != id) r];
    if (table == 'meetings') _raw['todos'] = [for (final t in _raw['todos'] ?? const <Json>[]) t['meeting_id'] == id ? {...t, 'meeting_id': null} : t];
    _build();
    unawaited(_writeCache());
  }

  /// Deletes a document for good. Super admin only.
  Future<void> deleteDoc(String id) async {
    await api.delete('documents', id);
    _raw['documents'] = [for (final d in _raw['documents'] ?? const <Json>[]) if (d['id'] != id) d];
    _build();
    unawaited(_writeCache());
  }

  // ---------- marathon calls ----------
  /// The contact being called, kept so the question can still be asked if the phone closed the app meanwhile.
  String? calling;
  final Map<String, _Mark> _marks = {};
  Timer? _again;
  Runner? runner(String? id) => runners.where((r) => r.id == id).firstOrNull;
  /// Results that are only on this phone so far.
  int get unsent => _marks.values.where((m) => !m.sent).length;

  void setCalling(String? id) {
    calling = id;
    unawaited(_writeCache());
  }

  /// Notes what came of a call. Right after a call there is often no internet for a moment, so it is
  /// kept on the phone first and sent when it can be. True when the server has it.
  Future<bool> mark(String id, String answer) async {
    final m = _marks[id] = _Mark(answer);
    _build();
    unawaited(_writeCache());
    await _sendMarks();
    if (m.refused != null) throw m.refused!;
    return m.sent;
  }

  Future<void>? _sending;
  /// Sends what is waiting, one at a time and never twice at once.
  Future<void> _sendMarks() async {
    while (_sending != null) {
      await _sending;
    }
    if (unsent == 0) return;
    final done = Completer<void>();
    _sending = done.future;
    try {
      for (final MapEntry(key: id, value: m) in _marks.entries.where((e) => !e.value.sent).toList()) {
        try {
          if (me == null) return;
          await api.run('marathon_result', {'contact': id, 'answer': m.answer});
          m.sent = true;
          offline = false;
        } on Oops catch (e) {
          // Only a clear no ends it. Anything else may pass, so the answer is kept and tried again.
          if (!e.message.startsWith('This contact is not')) {
            if (e.code == 'offline') offline = true;
            _again?.cancel();
            _again = Timer(const Duration(seconds: 15), _sendMarks);
            break;
          }
          // The server said no, such as when the contact was taken back.
          m.refused = e;
          if (identical(_marks[id], m)) _marks.remove(id);
        }
      }
    } finally {
      _sending = null;
      done.complete();
    }
    if (me == null) return;
    _build();
    unawaited(_writeCache());
  }
  Future<void> sendWaiting() => _sendMarks();

  Future<void> _readRunners() async {
    _raw['marathon_contacts'] = await api.rows('marathon_contacts');
    _build();
    unawaited(_writeCache());
  }

  /// Adds contacts in parts, in order. Those already in the app are left out, so it can be tried again after a break.
  Future<int> addRunners(List<({String name, String phone})> l, void Function(int done) progress) async {
    var added = 0;
    for (var i = 0; i < l.length; i += 500) {
      added += (await api.run('add_marathon_contacts', {'contacts': [for (final c in l.skip(i).take(500)) {'name': c.name, 'phone': c.phone}]}) as num).toInt();
      progress(i + 500 < l.length ? i + 500 : l.length);
    }
    await _readRunners();
    return added;
  }

  Future<int> giveRunners(String person, int amount) => _runners('give_marathon_contacts', {'person': person, 'amount': amount});
  Future<int> takeBackRunners(String person) => _runners('take_back_marathon_contacts', {'person': person});
  Future<int> deleteRunners() => _runners('delete_marathon_contacts', const {});
  /// The whole list, with every answer.
  Future<int> deleteRunnerList() async {
    final n = await _runners('delete_marathon_list', const {});
    if (runners.isNotEmpty) {
      // The new list could not be read just now. The names and numbers must not stay on the phone.
      _raw['marathon_contacts'] = [];
      _build();
      notifyListeners();
    }
    await _writeCache();
    return n;
  }
  Future<int> _runners(String f, Json args) async {
    final n = (await api.run(f, args) as num).toInt();
    try {
      await _readRunners();
    } catch (_) {/* it was done; the list follows at the next refresh */}
    return n;
  }

  Future<void> addPrItems(List<Json> rows) async {
    await api.insertMany('pr_items', rows);
    _raw['pr_items'] = await api.rows('pr_items');
    _build();
    unawaited(_writeCache());
  }


  Future<void> manageUser(Json body) async {
    await api.call('manage-users', body);
    _raw['profiles'] = await api.rows('profiles');
    // What a deleted person was following up belongs to nobody now, as on the server.
    if (body['action'] == 'delete') {
      for (final t in ['permissions', 'pr_items']) {
        _raw[t] = [for (final r in _raw[t] ?? const <Json>[]) r['owner_id'] == body['id'] ? {...r, 'owner_id': null} : r];
      }
    }
    _build();
    unawaited(_writeCache());
  }

  /// Uploads a photo or PDF and links it to its record.
  Future<void> attach(String table, String id, Picked f) async {
    final bucket = table == 'transactions' ? 'bills' : 'signed-copies';
    final path = '$id/${now().millisecondsSinceEpoch}.${f.ext}';
    await api.upload(bucket, path, f.bytes, f.mime);
    await change(table, id, {table == 'transactions' ? 'bill_path' : 'signed_path': path});
  }
}

class Picked {
  Picked(this.bytes, this.ext);
  final Uint8List bytes;
  final String ext;
  String get mime => switch (ext) { 'pdf' => 'application/pdf', 'png' => 'image/png', 'webp' => 'image/webp', _ => 'image/jpeg' };
}

class StoreScope extends InheritedNotifier<Store> {
  const StoreScope({super.key, required Store store, required super.child}) : super(notifier: store);
}

extension StoreContext on BuildContext {
  /// Rebuilds the widget when records change.
  Store get store => dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;
  /// For button presses, without rebuilding.
  Store get read => getInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}
