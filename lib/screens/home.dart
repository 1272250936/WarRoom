import 'package:flutter/material.dart' hide Tab;
import '../config.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../format.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import '../ui_state.dart';
import 'account.dart';
import 'cards.dart';
import 'marathon.dart';
import 'notes.dart';
import '../update.dart';
import 'search.dart';
import 'writer.dart';

class HomeTab extends StatelessWidget {
  const HomeTab({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store, ui = context.ui, role = s.role, me = s.me!;
    // Admins and members see permissions. The PR and sponsor teams see PR work.
    final next = <(DateTime, Widget)>[
      if (role.perms) for (final p in s.perms.where((p) => p.status.open)) (p.due, PermRow(p, key: ValueKey(p.id)))
      else for (final r in s.prs.where((r) => r.status != PrStatus.done)) (r.due, PrRow(r, key: ValueKey(r.id))),
    ];
    final days = [for (var i = -1; i < 6; i++) plusDays(today, i)], day = days.contains(ui.day) ? ui.day : null;
    final late = next.where((x) => daysLeft(x.$1) < 0).length, list = day == null ? next.take(3).toList() : next.where((x) => x.$1 == day).toList(), got = s.approved;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Tap(label: 'Your account', onTap: () => push(context, const AccountPage()), child: Container(width: 50, height: 50, alignment: Alignment.center, decoration: BoxDecoration(color: context.c.soft, shape: BoxShape.circle), child: MediaQuery.withNoTextScaling(child: T(initials(me.name), w: 600)))),
        Expanded(child: Column(children: [T('Hello, ${firstName(me.name)}', size: 18, w: 600, lines: 1), T('${weekday(today)}, ${dayMonth(today)}', size: 15, color: context.c.mut, lines: 1)])),
        SizedBox(width: 50, child: role.marathonOnly ? null : RoundButton('find', label: 'Search', onTap: () => push(context, const SearchPage()))),
      ]),
      const SizedBox(height: 16),
      ValueListenableBuilder(valueListenable: newVersion, builder: (context, there, _) => !there ? const SizedBox.shrink() : const Padding(padding: EdgeInsets.only(bottom: 16), child: Group([RowItem(title: 'A new version is ready', right: TextLink('Update', danger: false, onTap: openUpdate))]))),
      const Countdown(),
      if (role.marathonOnly) ...const [MarathonHome(), NotesShortcut()] else ...[
      Row(children: [for (final (i, d) in days.indexed) ...[if (i > 0) const SizedBox(width: 6), Expanded(child: DayButton(d, chosen: day == null ? d == today : d == day, dot: next.any((x) => x.$1 == d), onTap: () => ui.set(() => ui.day = day == d ? null : d)))]]),
      if (role.perms) Padding(padding: const EdgeInsets.only(top: 14), child: Box(child: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, k) in const [PermStatus.toget, PermStatus.pending, PermStatus.approved].indexed) ...[
          if (i > 0) Container(width: 1, color: context.c.fill),
          Expanded(child: Tap(onTap: () => ui.openPerms(k), child: Padding(padding: const EdgeInsets.fromLTRB(14, 12, 6, 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T('${s.perms.where((p) => p.status == k).length}', size: 27, w: 600, height: 1.1), const SizedBox(height: 4), FittedBox(fit: BoxFit.scaleDown, child: Dot(permTint(k), k.label, lines: 1))])))),
        ],
      ])))),
      Section(day == null ? 'Up next' : weekday(day), action: day != null ? 'Show all' : late > 0 ? '$late late' : null, onTap: day == null ? null : () => ui.set(() => ui.day = null)),
      if (list.isEmpty) Empty('cup', day == null ? 'All done' : 'A free day') else Group([for (final x in list) x.$2]),
      const NotesShortcut(),
      if (role.finance || role == Role.sponsor) Padding(padding: const EdgeInsets.only(top: 16), child: Row(children: [
        if (role.finance) Expanded(child: Shortcut(art: 'coins', label: 'Balance', value: inrShort(s.liveBalance), onTap: () => ui.go(Tab.finance))),
        if (role.isAdmin) ...[const SizedBox(width: 12), Expanded(child: Shortcut(art: 'pen', label: 'Letters, MOUs', value: 'Write', onTap: () => push(context, const WriterPage())))],
        if (role == Role.sponsor) ...[
          Expanded(child: Shortcut(art: 'gift', label: 'Sponsors', value: '${s.sponsors.where((x) => x.status == SponStatus.confirmed).length}', onTap: () => ui.go(Tab.sponsors))), const SizedBox(width: 12),
          Expanded(child: Shortcut(art: 'pen', label: 'MOUs', value: 'Write', onTap: () => push(context, const WriterPage()))),
        ],
      ])),
      if (role.perms && got.isNotEmpty) ...[
        Section('Permissions we have', action: 'See all', onTap: () => ui.openPerms(PermStatus.approved)),
        SingleChildScrollView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, child: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, p) in got.take(6).indexed) ...[if (i > 0) const SizedBox(width: 10), SizedBox(width: 166, child: GotCard(p))],
        ]))),
      ],
      if (role.isSuper) Padding(padding: const EdgeInsets.only(top: 16), child: Shortcut(art: 'medal', label: 'Marathon calls', value: s.runners.isEmpty ? 'Start' : '${s.runners.where((r) => r.result == CallResult.registered).length} registered', onTap: () => push(context, const MarathonPage()))),
      ],
    ]);
  }
}

/// Everyone's way to their meetings and to-dos.
class NotesShortcut extends StatelessWidget {
  const NotesShortcut({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store, n = s.todos.where((t) => !t.done).length;
    return Padding(padding: const EdgeInsets.only(top: 16), child: Shortcut(art: 'pass', label: 'Meetings and to-do list', value: n == 0 ? 'Open' : '$n to do', onTap: () => push(context, const NotesPage())));
  }
}

/// What matters to someone who only calls for the marathon.
class MarathonHome extends StatelessWidget {
  const MarathonHome({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store, ui = context.ui, lead = s.role.leads, l = mine(s), all = lead ? s.runners : l;
    int of(CallResult r) => all.where((x) => x.result == r).length;
    void open(CallResult r) => lead ? push(context, ResultPage(r)) : ui.openCalls(r);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Shortcut(art: 'horn', label: 'To call', value: '${toCall(l).length}', onTap: () => ui.openCalls())), const SizedBox(width: 12),
        Expanded(child: Shortcut(art: 'medal', label: 'Registered', value: '${of(CallResult.registered)}', onTap: () => open(CallResult.registered))),
      ]),
      if (lead) Padding(padding: const EdgeInsets.only(top: 12), child: Shortcut(art: 'pass', label: 'Contacts not given yet', value: '${all.where((r) => r.assignedTo == null && r.result == null).length}', onTap: () => ui.go(Tab.marathon))),
    ]);
  }
}

class Countdown extends StatelessWidget {
  const Countdown({super.key});
  @override
  Widget build(BuildContext context) {
    final run = daysLeft(marathon) >= 0, n = daysLeft(run ? marathon : fest);
    return Hero0(art: run ? 'medal' : 'star', artHeight: 122, child: FractionallySizedBox(widthFactor: 0.62, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Semantics(header: true, child: T(run ? 'Run for Peace' : 'Aarohan Fest', size: 31, w: 600, height: 1, spacing: -0.9)), const SizedBox(height: 8),
      Text.rich(TextSpan(children: n > 0 ? [TextSpan(text: '$n ${n == 1 ? 'day' : 'days'}', style: const TextStyle(fontWeight: FontWeight.w600)), const TextSpan(text: ' to go')] : [TextSpan(text: n == 0 ? 'Today' : 'This year is done', style: const TextStyle(fontWeight: FontWeight.w600))]), style: const TextStyle(fontSize: 17)),
    ])));
  }
}

class DayButton extends StatelessWidget {
  const DayButton(this.day, {super.key, required this.chosen, required this.dot, required this.onTap});
  final DateTime day;
  final bool chosen, dot;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Tap(label: '${weekday(day)} ${dayMonth(day)}${dot ? ', has a deadline' : ''}', selected: chosen, onTap: onTap, child: Container(
      height: 70, padding: const EdgeInsets.only(top: 9, bottom: 7), decoration: BoxDecoration(color: chosen ? c.btn : null, borderRadius: BorderRadius.circular(25), border: Border.all(width: 1.5, color: chosen ? c.btn : day == today ? c.ink : c.line)),
      child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.15, child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(color: dot ? Pal.accent : null, shape: BoxShape.circle)),
        FittedBox(child: T(weekday(day).substring(0, 3), size: 14, height: 1.1, color: chosen ? c.btnText.withValues(alpha: 0.8) : c.mut)),
        T('${day.day}', w: 600, height: 1.15, color: chosen ? c.btnText : c.ink),
      ]))));
  }
}
