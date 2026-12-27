import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'data/models.dart';
import 'data/store.dart';
import 'format.dart';

/// Someone's own open work, one day before and on the day, at 9 in the morning.
typedef Reminder = ({DateTime at, String title, String body, String open});

List<Reminder> remindersFor(Store s) {
  final me = s.me?.id, out = <Reminder>[];
  void add(DateTime due, String title, String open) {
    for (final (d, said) in [(plusDays(due, -1), 'Due tomorrow'), (due, 'Due today')]) {
      final at = DateTime(d.year, d.month, d.day, 9);
      if (at.isAfter(now())) out.add((at: at, title: title, body: said, open: open));
    }
  }
  if (me == null) return out;
  for (final p in s.perms.where((p) => p.status.open && p.ownerId == me)) {
    add(p.due, p.title, 'perm:${p.id}');
  }
  for (final r in s.prs.where((r) => r.status != PrStatus.done && r.ownerId == me)) {
    add(r.due, '${r.name} for ${s.brand(r.sponsorId)}', 'pr:${r.id}');
  }
  for (final t in s.todos.where((t) => !t.done && t.due != null)) {
    add(t.due!, t.title, 'todo:${t.id}');
  }
  out.sort((a, b) => a.at.compareTo(b.at));
  // iPhones keep at most 64 waiting notifications.
  return out.take(60).toList();
}

class Reminders {
  Reminders(this.store, this.open);
  final Store store;
  final void Function(String) open;
  final _n = FlutterLocalNotificationsPlugin();
  Timer? _wait;
  bool _ready = false, _asked = false;
  String _last = '';

  Future<void> start() async {
    if (kIsWeb) return; // A website cannot set reminders for later.
    try {
      tzdata.initializeTimeZones();
      await _n.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('ic_notify'), iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false)),
        onDidReceiveNotificationResponse: (r) => r.payload == null ? null : open(r.payload!));
      _ready = true;
      final from = await _n.getNotificationAppLaunchDetails();
      if (from?.didNotificationLaunchApp ?? false) {
        final p = from!.notificationResponse?.payload;
        if (p != null) open(p);
      }
    } catch (e) {
      debugPrint('Notifications are not available');
      return;
    }
    store.addListener(_soon);
    _soon();
  }

  void _soon() {
    _wait?.cancel();
    _wait = Timer(const Duration(seconds: 2), _plan);
  }

  Future<void> _plan() async {
    if (!_ready) return;
    final all = remindersFor(store), key = all.map((r) => '${r.at}${r.title}${r.open}').join('|');
    if (key == _last) return;
    try {
      if (all.isNotEmpty && !_asked) {
        _asked = true;
        await _n.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
        await _n.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()?.requestPermissions(alert: true, sound: true);
      }
      await _n.cancelAll();
      for (final (i, r) in all.indexed) {
        await _n.zonedSchedule(
          id: i, title: r.title, body: r.body, payload: r.open, scheduledDate: tz.TZDateTime.from(r.at, tz.UTC), androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          notificationDetails: const NotificationDetails(android: AndroidNotificationDetails('deadlines', 'Deadlines', channelDescription: 'One day before and on the day', importance: Importance.high, priority: Priority.high), iOS: DarwinNotificationDetails()));
      }
      _last = key;
    } catch (e) {
      debugPrint('Reminders could not be set');
    }
  }
}
