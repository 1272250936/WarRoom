import 'dart:typed_data';
import 'package:flutter/material.dart' hide Tab;
import '../data/models.dart';
import '../data/store.dart';
import '../format.dart';
import '../letterhead.dart';
import '../ui/kit.dart';
import '../ui/sheet.dart';
import '../ui/theme.dart';
import '../ui_state.dart';
import 'cards.dart';
import 'signing.dart';
import 'sponsors.dart';

Future<void> logOut(BuildContext context) async {
  final s = context.read;
  // Answers to calls that are only on this phone would be lost.
  if (s.unsent > 0) {
    await s.sendWaiting();
    if (s.unsent > 0) return toast('Go online first. ${s.unsent} call ${s.unsent == 1 ? 'answer is' : 'answers are'} not sent yet');
    if (!context.mounted) return;
  }
  Navigator.of(context).popUntil((r) => r.isFirst);
  ui.clear();
  forgetLinks();
  Letterhead.forget();
  hideToast();
  await s.logout();
}

class AccountPage extends StatelessWidget {
  const AccountPage({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store, me = s.me;
    if (me == null) return const Scaffold();
    const go = Ic('ch', size: 18);
    return PushedPage(title: 'Account', header: true, children: [
      DetailHead(min: 250, child: Center(child: Column(children: [
        Container(width: 92, height: 92, alignment: Alignment.center, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle), child: MediaQuery.withNoTextScaling(child: T(initials(me.name), size: 32, w: 600))),
        const SizedBox(height: 12), T(me.name, size: 33, w: 600, height: 1.05, spacing: -0.7, align: TextAlign.center), const SizedBox(height: 4), T(me.role.label, size: 18),
      ]))),
      if (me.role.isAdmin) ...[Group([
        RowItem(lead: const Tile(Tint.sky, icon: 'team'), title: 'Users', sub: '${s.people.where((p) => p.active).length} people', right: go, onTap: () => push(context, const UsersPage())),
        RowItem(lead: const Tile(Tint.violet, icon: 'sign'), title: 'Who signs', sub: '${s.activeSigners.length} people and the letterhead', right: go, onTap: () => push(context, const SetupPage())),
        RowItem(lead: const Tile(Tint.pink, icon: 'star'), title: 'Deliverables', sub: '${s.deliverables.where((d) => d.active).length} items', right: go, onTap: () => push(context, const DeliverablesPage())),
      ])],
      const Section('Look'),
      ValueListenableBuilder(valueListenable: look, builder: (_, m, _) => Segments(const {ThemeMode.light: 'Light', ThemeMode.dark: 'Dark', ThemeMode.system: 'Auto'}, m, setLook)),
      const SizedBox(height: 8),
      BigButton('Log out', quiet: true, onTap: () => logOut(context)),
    ]);
  }
}

class UsersPage extends StatelessWidget {
  const UsersPage({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store, can = s.role.isSuper, l = [...s.people]..sort((a, b) => a.role != b.role ? a.role.index - b.role.index : a.name.compareTo(b.name));
    final on = l.where((p) => p.active).toList(), off = l.where((p) => !p.active).toList();
    Widget row(Person p) => RowItem(lead: Tile(p.active ? roleTint(p.role) : Tint.grey, text: initials(p.name)), title: p.name, sub: p.username.isEmpty ? p.role.label : '${p.role.label} · ${p.username}', onTap: can && !p.role.isSuper ? () => userForm(context, p) : null, right: can && !p.role.isSuper ? const Ic('ch', size: 18) : null);
    return PushedPage(title: 'Users', onRefresh: s.refresh, children: [
      Head('Users', button: can ? RoundButton('plus', label: 'Create a user', solid: true, onTap: () => userForm(context)) : null),
      Group([for (final p in on) row(p)]),
      if (off.isNotEmpty) ...[const Section('No access'), Group([for (final p in off) row(p)])],
      if (!can) Padding(padding: const EdgeInsets.fromLTRB(4, 10, 4, 0), child: T.sub('Only the super admin can change users.', color: context.c.mut)),
    ]);
  }
}

Future<void> userForm(BuildContext context, [Person? p]) {
  final s = context.read, page = context;
  return showForm(context, title: p == null ? 'Create a user' : 'Edit user', button: p == null ? 'Create user' : 'Save', fields: [
    Fld('name', 'Name', Kind.text, value: p?.name, need: true),
    if (p == null) const Fld('username', 'Username', Kind.user, need: true),
    Fld('password', p == null ? 'Password' : 'New password (leave empty to keep)', Kind.password, need: p == null),
    Fld('role', 'Logs in as', Kind.select, value: p?.role.key ?? 'member', options: {for (final r in Role.values.where((r) => !r.isSuper)) r.key: r.label}),
  ], save: (v) async {
    if (v['password'] == '') v.remove('password');
    if (p == null) {
      final u = v['username'] as String;
      if (s.people.any((x) => x.username == u)) throw FieldOops('username', 'Someone already uses this username');
    }
    await s.manageUser({'action': p == null ? 'create' : 'update', 'id': ?p?.id, ...v});
    return p == null ? '${firstName(v['name'])} can now log in' : 'User saved';
  }, extra: p == null ? null : (context) => [TextLink(p.active ? 'Remove access' : 'Give access back', danger: p.active, onTap: () {
    Navigator.pop(context);
    final (now, back) = p.active ? ('remove', 'restore') : ('restore', 'remove');
    attempt(() => s.manageUser({'action': now, 'id': p.id}), ok: p.active ? 'Access removed' : 'Access is back', undo: () => s.manageUser({'action': back, 'id': p.id}));
  }), TextLink('Delete user', danger: true, onTap: () {
    Navigator.pop(context);
    deleteUser(page, p);
  })]);
}

/// For good, unlike removing access. The entries, work and documents they added stay.
Future<void> deleteUser(BuildContext context, Person p) async {
  final s = context.read, sure = await showSheet<bool>(context, 'Delete ${p.name}?', (sheet) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    T('Their login is deleted. What they added stays. This cannot be undone.', color: sheet.c.mut),
    const SizedBox(height: 20),
    BigButton('Delete', danger: true, onTap: () => Navigator.pop(sheet, true)),
    const SizedBox(height: 8),
    BigButton('Keep', quiet: true, onTap: () => Navigator.pop(sheet)),
  ]));
  if (sure == true) await attempt(() => s.manageUser({'action': 'delete', 'id': p.id}), ok: '${firstName(p.name)} was deleted');
}

/// Who signs, and the letterhead.
class SetupPage extends StatefulWidget {
  const SetupPage({super.key});
  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  Uint8List? page;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final p = await Letterhead.get(context.read);
    if (mounted) setState(() => page = p);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store, can = s.role.isSuper;
    return PushedPage(title: 'Who signs', children: [
      Head('Who signs', button: can ? RoundButton('plus', label: 'Add a person', solid: true, onTap: () => signerForm(context)) : null),
      Group([for (final (i, p) in s.activeSigners.indexed) RowItem(lead: Tile(const [Tint.violet, Tint.sky, Tint.pink, Tint.mint][i % 4], text: initials(p.name)), title: p.name, sub: '${p.title}, ${p.org}', onTap: can ? () => signerForm(context, p) : null)]),
      if (!can) Padding(padding: const EdgeInsets.fromLTRB(4, 10, 4, 0), child: T.sub('Only the super admin can change who signs.', color: context.c.mut)),
      const Section('Letterhead'),
      ClipRRect(borderRadius: BorderRadius.circular(24), child: AspectRatio(aspectRatio: 210 / 297, child: page == null ? ColoredBox(color: context.c.card) : Image.memory(page!, fit: BoxFit.fill, cacheWidth: 1000, gaplessPlayback: true, semanticLabel: 'Your letterhead page'))),
      Drop('cam', 'Replace', onTap: () async {
        final f = await pickPhoto(context, 'Letterhead, an A4 page');
        if (f == null) return;
        // Word can read only these two kinds of picture.
        if (f.ext == 'webp') return toast('Choose a JPG or PNG picture');
        await attempt(() => Letterhead.replace(s, f), ok: 'Letterhead replaced');
        await load();
      }),
    ]);
  }
}
