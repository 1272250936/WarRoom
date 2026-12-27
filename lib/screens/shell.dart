import 'package:flutter/material.dart' hide Tab;
import '../data/models.dart';
import '../data/store.dart';
import '../docs/doc.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import '../ui_state.dart';
import 'finance.dart';
import 'home.dart';
import 'perms.dart';
import 'marathon.dart';
import 'pr.dart';
import 'speak.dart';
import 'sponsors.dart';

List<Tab> tabsFor(Role r) => switch (r) {
  Role.superAdmin || Role.admin => const [Tab.home, Tab.perms, Tab.finance, Tab.sponsors],
  Role.sponsor => const [Tab.home, Tab.sponsors, Tab.pr], Role.pr => const [Tab.home, Tab.pr], Role.member => const [Tab.home, Tab.perms, Tab.finance],
  Role.marathonAdmin => const [Tab.home, Tab.marathon, Tab.calls], Role.marathon => const [Tab.home, Tab.calls],
};
const _look = {Tab.home: ('home', 'Home'), Tab.perms: ('perm', 'Permissions'), Tab.finance: ('money', 'Finance'), Tab.sponsors: ('spon', 'Sponsors'), Tab.pr: ('pr', 'PR work'), Tab.marathon: ('team', 'Marathon'), Tab.calls: ('phone', 'My calls')};

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  final scrolls = {for (final t in Tab.values) t: ScrollController()};
  @override
  void dispose() {
    for (final s in scrolls.values) {
      s.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store, ui = context.ui, tabs = tabsFor(s.role), safe = MediaQuery.paddingOf(context), c = context.c, admin = s.role.isAdmin;
    final tab = tabs.contains(ui.tab) || ui.tab == Tab.pr && admin ? ui.tab : Tab.home;
    void go(Tab t) {
      if (t != tab) return ui.go(t);
      final sc = scrolls[t]!;
      if (sc.hasClients) sc.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    }
    Widget button(Tab t) {
      final on = t == tab || t == Tab.sponsors && tab == Tab.pr && admin;
      return Tap(label: t == Tab.sponsors && admin ? 'Sponsors and PR' : _look[t]!.$2, selected: on, onTap: () => go(t), child: AnimatedContainer(duration: const Duration(milliseconds: 220), width: 58, height: 58, alignment: Alignment.center, decoration: BoxDecoration(color: on ? Colors.white : Colors.white.withValues(alpha: 0), shape: BoxShape.circle), child: Ic(_look[t]!.$1, size: 26, color: on ? Pal.onViolet : Colors.white)));
    }
    final buttons = [for (final t in tabs) button(t)];
    final kinds = DocKind.of(s.role);
    if (kinds.isNotEmpty) buttons.insert(2, Tap(label: admin ? 'Speak a letter, MOU or proposal' : 'Speak an MOU or proposal', scale: 0.93, onTap: () => openSpeak(context, ui.draft?.kind ?? kinds.first, permissionId: ui.draft?.permissionId, sponsorId: ui.draft?.from), child: Container(width: 58, height: 58, alignment: Alignment.center, decoration: const BoxDecoration(color: Pal.accent, shape: BoxShape.circle), child: const Ic('mic', size: 26, color: Colors.white))));
    return PopScope(
      canPop: tab == Tab.home, onPopInvokedWithResult: (did, _) => did ? null : ui.go(Tab.home),
      child: AnnotatedRegion(value: bars(Theme.of(context).brightness == Brightness.dark), child: Scaffold(resizeToAvoidBottomInset: false, body: Stack(children: [
        RefreshIndicator(onRefresh: s.refresh, color: c.btnText, backgroundColor: c.btn, edgeOffset: safe.top, child: ListView(
          key: PageStorageKey(tab), controller: scrolls[tab], physics: const AlwaysScrollableScrollPhysics(), padding: EdgeInsets.fromLTRB(16, safe.top + 10, 16, safe.bottom + 112 + MediaQuery.viewInsetsOf(context).bottom),
          children: [switch (tab) { Tab.home => const HomeTab(), Tab.perms => const PermsTab(), Tab.finance => const FinanceTab(), Tab.sponsors => const SponsorsTab(), Tab.pr => const PrTab(), Tab.marathon => const MarathonTab(), Tab.calls => const CallsTab() }])),
        Positioned(left: 0, right: 0, bottom: 0, height: safe.bottom + 96, child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: const [0, 0.85], colors: [c.bg.withValues(alpha: 0), c.bg]))))),
        if (s.offline) Positioned(left: 0, right: 0, bottom: safe.bottom + 98, child: Center(child: Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6), decoration: BoxDecoration(color: c.fill, borderRadius: BorderRadius.circular(16)), child: T('Offline', size: 14.5, w: 500, color: c.mut)))),
        Positioned(left: 0, right: 0, bottom: safe.bottom + 14, child: Center(child: Semantics(container: true, label: 'Main', explicitChildNodes: true, child: Container(
          padding: const EdgeInsets.all(7), decoration: BoxDecoration(color: c.bar, borderRadius: BorderRadius.circular(37), boxShadow: const [BoxShadow(color: Color(0x4D121228), blurRadius: 30, offset: Offset(0, 12))]),
          child: Row(mainAxisSize: MainAxisSize.min, children: [for (final (i, b) in buttons.indexed) ...[if (i > 0) const SizedBox(width: 6), b]]))))),
      ]))));
  }
}
