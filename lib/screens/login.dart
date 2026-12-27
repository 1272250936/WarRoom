import 'package:flutter/material.dart' hide Tab;
import '../config.dart';
import '../data/backend.dart';
import '../data/store.dart';
import '../ui/kit.dart';
import '../ui/sheet.dart';
import '../ui/theme.dart';
import 'account.dart';

/// The violet top shared by the login and "choose a password" screens.
class _Gate extends StatelessWidget {
  const _Gate({required this.title, required this.children});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final p = MediaQuery.paddingOf(context);
    return AnnotatedRegion(value: bars(false), child: Scaffold(body: SingleChildScrollView(padding: EdgeInsets.only(bottom: p.bottom + 24), child: AutofillGroup(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(padding: EdgeInsets.fromLTRB(24, p.top + 34, 24, 30), decoration: const BoxDecoration(color: Pal.violet, borderRadius: BorderRadius.vertical(bottom: Radius.circular(40))), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Art('logo', height: 112), const SizedBox(height: 20), Semantics(header: true, child: T.title(title, color: Pal.onViolet)),
      ])),
      Padding(padding: const EdgeInsets.fromLTRB(20, 10, 20, 0), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)),
    ])))));
  }
}

Widget _label(String t) => Padding(padding: const EdgeInsets.fromLTRB(6, 13, 6, 6), child: T(t, size: 15.5, w: 500));
Widget _error(BuildContext context, String t) => t.isEmpty ? const SizedBox(height: 20) : Padding(padding: const EdgeInsets.fromLTRB(6, 12, 6, 14), child: Semantics(liveRegion: true, child: T(t, size: 15.5, color: context.c.danger)));

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final user = TextEditingController(), pass = TextEditingController();
  bool busy = false, show = false;
  String bad = '';
  @override
  void dispose() {
    user.dispose();
    pass.dispose();
    super.dispose();
  }

  Future<void> go() async {
    if (busy) return;
    if (user.text.trim().isEmpty || pass.text.isEmpty) return setState(() => bad = 'Enter your username and password');
    setState(() {
      busy = true;
      bad = '';
    });
    final s = context.read;
    try {
      await s.login(user.text.trim().toLowerCase(), pass.text);
      toast('Logged in as ${s.role.label}');
    } catch (e) {
      if (mounted) setState(() => bad = oops(e).message);
    }
    if (mounted) {
      pass.clear();
      setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _Gate(title: appName, children: [
    _label('Username'), Input(user, label: 'Username', kind: Kind.user, newPassword: false),
    _label('Password'), Input(pass, label: 'Password', kind: Kind.password, newPassword: false, hide: !show, onDone: go, suffix: PeekButton(show, () => setState(() => show = !show))),
    _error(context, bad), BigButton('Log in', onTap: go, busy: busy), const SizedBox(height: 6), TextLink('Forgot password?', danger: false, onTap: () => toast('Ask the super admin for a new password')),
  ]);
}

class PeekButton extends StatelessWidget {
  const PeekButton(this.shown, this.onTap, {super.key});
  final bool shown;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Tap(label: shown ? 'Hide the password' : 'Show the password', onTap: onTap, child: Padding(padding: const EdgeInsets.fromLTRB(10, 12, 18, 10), child: T(shown ? 'Hide' : 'Show', size: 15.5, w: 500, color: context.c.mut)));
}

/// After the first login, and after the super admin gave a new password.
class ChoosePasswordPage extends StatefulWidget {
  const ChoosePasswordPage({super.key});
  @override
  State<ChoosePasswordPage> createState() => _ChoosePasswordPageState();
}

class _ChoosePasswordPageState extends State<ChoosePasswordPage> {
  final pass = TextEditingController();
  bool busy = false, show = false;
  String bad = '';
  @override
  void dispose() {
    pass.dispose();
    super.dispose();
  }

  Future<void> go() async {
    if (busy) return;
    if (pass.text.length < 8) return setState(() => bad = 'Use at least 8 characters');
    setState(() {
      busy = true;
      bad = '';
    });
    final s = context.read;
    try {
      await s.choosePassword(pass.text);
      toast('Password saved');
    } catch (e) {
      if (mounted) setState(() => bad = oops(e).message);
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => _Gate(title: 'Choose your own password', children: [
    _label('New password'), Input(pass, label: 'New password', kind: Kind.password, hide: !show, onDone: go, suffix: PeekButton(show, () => setState(() => show = !show))),
    _error(context, bad), BigButton('Save', onTap: go, busy: busy), const SizedBox(height: 6), TextLink('Log out', danger: false, onTap: () => logOut(context)),
  ]);
}

/// Shown when the app was built without the address of its database.
class NotConnectedPage extends StatelessWidget {
  const NotConnectedPage({super.key});
  @override
  Widget build(BuildContext context) => const _Gate(title: appName, children: [SizedBox(height: 14), T('This copy is not connected to a database yet. Follow README.md to add env.json, then build it again.')]);
}
