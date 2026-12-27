import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Tab;
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config.dart';
import 'data/backend.dart';
import 'data/store.dart';
import 'notify.dart';
import 'screens/login.dart';
import 'screens/marathon.dart';
import 'screens/notes.dart';
import 'screens/perms.dart';
import 'screens/pr.dart';
import 'screens/shell.dart';
import 'ui/kit.dart';
import 'ui/theme.dart';
import 'ui_state.dart';
import 'update.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final (n, f) in const [('Outfit', 'Outfit-OFL'), ('Tinos', 'Tinos-LICENSE')]) {
      yield LicenseEntryWithLineBreaks([n], await rootBundle.loadString('assets/fonts/$f.txt'));
    }
  });
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await loadLook();
  if (supabaseUrl.isEmpty || supabaseAnonKey.isEmpty) return runApp(const WarRoom(home: NotConnectedPage()));
  await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseAnonKey);
  final store = Store(SupabaseBackend());
  runApp(StoreScope(store: store, child: const WarRoom(home: Start())));
  unawaited(lookForUpdate());
  await store.start();
  await Reminders(store, openFromReminder).start();
}

final _nav = GlobalKey<NavigatorState>();

/// Opens the record a notification was about.
void openFromReminder(String what) {
  final [kind, id, ...] = what.split(':');
  final c = _nav.currentContext;
  if (c == null || c.read.me == null) return;
  push(_nav.currentState!.overlay!.context, switch (kind) { 'perm' => PermPage(id), 'todo' => const NotesPage(), _ => PrPage(id) });
}

class WarRoom extends StatelessWidget {
  const WarRoom({super.key, required this.home});
  final Widget home;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(valueListenable: look, builder: (context, mode, _) => UiScope(ui: ui, child: MaterialApp(
    title: appName, debugShowCheckedModeBanner: false, navigatorKey: _nav, theme: theme(false), darkTheme: theme(true), themeMode: mode, home: home,
    builder: (context, child) => Framed(child: ToastHost(child: DefaultTextStyle.merge(style: TextStyle(fontFamily: 'Outfit', color: context.c.ink), child: child!))))));
}

/// On a computer the app keeps the width of a phone. On an iPhone the website leaves room for the bar at the bottom.
class Framed extends StatelessWidget {
  const Framed({super.key, required this.child, this.web = kIsWeb});
  final Widget child;
  final bool web;
  static const _widest = 560.0;
  @override
  Widget build(BuildContext context) {
    if (!web) return child;
    final m = MediaQuery.of(context), wide = m.size.width > _widest, w = wide ? _widest : m.size.width, low = defaultTargetPlatform == TargetPlatform.iOS && m.viewInsets.bottom == 0 && m.padding.bottom < 16;
    return ColoredBox(color: context.c.bg, child: Center(child: SizedBox(width: w, child: MediaQuery(data: m.copyWith(size: Size(w, m.size.height), padding: low ? m.padding.copyWith(bottom: 16) : null), child: ClipRect(child: child)))));
  }
}

/// Login, "choose a password" or the app, and reads the records again when the app comes back.
class Start extends StatefulWidget {
  const Start({super.key});
  @override
  State<Start> createState() => _StartState();
}

class _StartState extends State<Start> with WidgetsBindingObserver {
  StreamSubscription<String>? _auth;
  bool _left = false, _opened = false;
  void _askAfterCall() {
    final o = _nav.currentState?.overlay?.context;
    if (o != null && context.read.me != null) askAfterCall(o);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _auth = context.read.api.authEvents.listen((e) {
      final s = context.read;
      // Logged out elsewhere, or access was removed.
      if (e == 'signedOut' && s.me != null) {
        _nav.currentState?.popUntil((r) => r.isFirst);
        ui.clear();
        s.logout();
      }
    }, onError: (_) {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _auth?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A question on top of the app, such as "allow calls?", does not count as having left it.
    if (state == AppLifecycleState.paused || kIsWeb && state == AppLifecycleState.hidden) _left = true;
    if (state != AppLifecycleState.resumed) return;
    if (_left) _askAfterCall();
    _left = false;
    context.read.refresh();
    lookForUpdate();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    if (!s.ready) return const Scaffold(body: Center(child: Art('logo', height: 112)));
    if (s.api.userId != null && s.me != null && s.api.mustChoosePassword) return const ChoosePasswordPage();
    if (!_opened) {
      _opened = true;
      // The phone may have closed the app during a call.
      if (s.calling != null) WidgetsBinding.instance.addPostFrameCallback((_) => _askAfterCall());
    }
    return s.me == null ? const LoginPage() : const Shell();
  }
}
