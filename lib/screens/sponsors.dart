import 'package:flutter/material.dart' hide Tab;
import '../data/models.dart';
import '../data/store.dart';
import '../docs/doc.dart';
import '../format.dart';
import '../config.dart';
import '../ui/kit.dart';
import '../ui/sheet.dart';
import '../ui/theme.dart';
import '../ui_state.dart';
import 'cards.dart';
import 'speak.dart';

/// Admins switch between brands and PR work here. Other roles have separate tabs.
class BrandsOrPr extends StatelessWidget {
  const BrandsOrPr({super.key});
  @override
  Widget build(BuildContext context) => context.store.role.isAdmin ? Segments(const {Tab.sponsors: 'Brands', Tab.pr: 'PR work'}, context.ui.tab, ui.go) : const SizedBox();
}

class SponsorsTab extends StatelessWidget {
  const SponsorsTab({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store, ui = context.ui, l = s.sponsors.where((x) => ui.sponFilter == null || x.status == ui.sponFilter).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Head('Sponsors', button: RoundButton('plus', label: 'Add a sponsor', solid: true, onTap: () => sponsorForm(context))),
      const BrandsOrPr(),
      Counts<SponStatus>([for (final k in SponStatus.values) (k, s.sponsors.where((x) => x.status == k).length, k.label)], ui.sponFilter, (v) => ui.set(() => ui.sponFilter = v)),
      if (l.isEmpty) const Empty('gift', 'No brands here') else Group([for (final x in l) SponRow(x)]),
    ]);
  }
}

class SponsorPage extends StatelessWidget {
  const SponsorPage(this.id, {super.key});
  final String id;

  Future<void> move(BuildContext context, Sponsor x, SponStatus to) async {
    final s = context.read, was = x.status.name;
    final ok = await attempt(() => s.change('sponsors', x.id, {'status': to.name}), ok: 'Marked ${to.label.toLowerCase()}', undo: () => s.change('sponsors', x.id, {'status': was}));
    if (ok && to == SponStatus.confirmed && context.mounted) await push(context, DeliverPage(x.id));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store, x = s.sponsor(id);
    if (x == null) return const PushedPage(title: '', children: [Empty('gift', 'Not found')]);
    final work = s.prs.where((r) => r.sponsorId == id).toList()..sort((a, b) => (a.status == PrStatus.done) == (b.status == PrStatus.done) ? a.due.compareTo(b.due) : a.status == PrStatus.done ? 1 : -1);
    final done = work.where((r) => r.status == PrStatus.done).length;
    Widget quick(String icon, String label, VoidCallback f) => Expanded(child: Tap(onTap: f, child: Box(radius: 22, pad: const EdgeInsets.fromLTRB(6, 13, 6, 11), child: Column(children: [Ic(icon, size: 25), const SizedBox(height: 6), T(label, size: 15, w: 500, align: TextAlign.center)]))));
    List<Widget> spaced(List<Widget> l) => [for (final (i, w) in l.indexed) ...[if (i > 0) const SizedBox(width: 10), w]];
    return PushedPage(
      title: x.name, header: true, onRefresh: s.refresh, action: RoundButton('pen', label: 'Edit sponsor', onTap: () => sponsorForm(context, x)),
      bottom: switch (x.status) {
        SponStatus.toapproach => [BigButton('Declined', danger: true, onTap: () => move(context, x, SponStatus.declined)), BigButton('Mark approached', onTap: () => move(context, x, SponStatus.approached))],
        SponStatus.approached => [BigButton('Declined', danger: true, onTap: () => move(context, x, SponStatus.declined)), BigButton('Mark confirmed', onTap: () => move(context, x, SponStatus.confirmed))],
        SponStatus.declined => [BigButton('Try again', onTap: () => move(context, x, SponStatus.toapproach))],
        SponStatus.confirmed => null,
      },
      children: [
        DetailHead(art: 'gift', chip: Chp(x.status.label, onHeader: true), child: HeadTitle(x.name)),
        if (x.phone.isNotEmpty || x.email.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 12), child: Row(children: spaced([if (x.phone.isNotEmpty) quick('phone', 'Copy phone', () => copyText(x.phone)), if (x.email.isNotEmpty) quick('mail', 'Copy email', () => copyText(x.email))]))),
        Facts([Fact('Contact', x.contact.isEmpty ? 'Not added' : x.contact), Fact('Year', '${x.year}'), if (x.phone.isNotEmpty) Fact('Phone', x.phone, wide: true), if (x.email.isNotEmpty) Fact('Email', x.email, wide: true)],
          last: x.notes.isEmpty ? null : Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T.sub('Notes', color: context.c.mut), T(x.notes, height: 1.32)]))),
        if (s.role.writes) ...[const Section('Write'), Row(children: spaced([
          quick('hand', 'MOU', () => openSpeak(context, DocKind.mou, sponsorId: id)), quick('star', 'Proposal', () => openSpeak(context, DocKind.proposal, sponsorId: id)), if (s.role.isAdmin) quick('mail', 'Email', () => openSpeak(context, DocKind.email, sponsorId: id)),
        ]))],
        if (x.status == SponStatus.confirmed || work.isNotEmpty) ...[
          Section('Deliverables', action: x.status == SponStatus.confirmed ? 'Add' : null, onTap: x.status == SponStatus.confirmed ? () => push(context, DeliverPage(id)) : null),
          if (work.isEmpty) const Empty('horn', 'Nothing promised yet') else ...[
            Box(pad: const EdgeInsets.fromLTRB(16, 14, 16, 18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T.sub('$done of ${work.length} delivered', color: context.c.mut), const SizedBox(height: 9), Bar(done / work.length)])),
            const SizedBox(height: 12), Group([for (final r in work) PrRow(r)]),
          ],
        ],
      ]);
  }
}

Future<void> sponsorForm(BuildContext context, [Sponsor? x]) {
  final s = context.read;
  return showForm(context, title: x == null ? 'New sponsor' : 'Edit sponsor', fields: [
    Fld('name', 'Brand', Kind.text, value: x?.name, need: true), Fld('contact', 'Contact person', Kind.text, value: x?.contact), Fld('phone', 'Phone', Kind.phone, value: x?.phone),
    Fld('email', 'Email', Kind.email, value: x?.email), Fld('year', 'Year', Kind.number, value: x?.year ?? fest.year, need: true), Fld('notes', 'Notes', Kind.area, value: x?.notes),
  ], save: (v) async {
    final y = v['year'] = (v['year'] as num).round();
    if (y < 2014 || y > 2100) throw FieldOops('year', 'Enter a year, such as 2027');
    x == null ? await s.add('sponsors', v) : await s.change('sponsors', x.id, v);
    return 'Sponsor saved';
  });
}

/// "What does [brand] get?"
class DeliverPage extends StatelessWidget {
  const DeliverPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) {
    final s = context.store, ui = context.ui, x = s.sponsor(id), picks = ui.picks[id] ?? const <String, int>{}, n = picks.values.fold(0, (a, b) => a + b);
    void change(String d, int by) => ui.set(() => pick(ui.picks[id] ??= {}, d, by));
    return PushedPage(
      title: 'Deliverables', action: s.role.isAdmin ? RoundButton('pen', label: 'Edit the list', onTap: () => push(context, const DeliverablesPage())) : null,
      bottom: n == 0 ? null : [BigButton('Add $n ${n == 1 ? 'item' : 'items'}', onTap: () => send(context, s, picks, n))],
      children: [
        ...pickList(context, 'What does ${x?.name ?? 'the brand'} get?', picks, change, had: (d) => s.prs.where((r) => r.sponsorId == id && r.name == d.name).length),
      ]);
  }

  Future<void> send(BuildContext context, Store s, Map<String, int> picks, int n) => showForm(context, title: 'When and who?', button: 'Send to PR team', fields: [
    Fld('due', 'Due date', Kind.date, value: plusDays(today, 7).isAfter(fest) ? plusDays(today, 7) : fest),
    Fld('owner_id', 'Who does it?', Kind.select, value: '', options: peopleOptions(s, Role.pr)),
    const Fld('details', 'Note for the PR team', Kind.area),
  ], save: (v) async {
    final row = {'sponsor_id': id, 'due': iso(v['due']), 'owner_id': orNull(v['owner_id']), 'details': v['details']};
    await s.addPrItems([for (final e in picks.entries) for (final d in s.deliverables.where((d) => d.id == e.key)) for (var i = 0; i < e.value; i++) {...row, 'name': d.name, 'type': d.type}]);
    ui.set(() => ui.picks.remove(id));
    if (context.mounted) WidgetsBinding.instance.addPostFrameCallback((_) => context.mounted ? Navigator.of(context).maybePop() : null);
    return '$n sent to the PR team';
  });
}

void pick(Map<String, int> m, String d, int by) {
  m[d] = (m[d] ?? 0) + by;
  if (m[d]! <= 0) m.remove(d);
}

/// The whole list to choose from, with a plus to add what is missing. A new one is chosen at once.
List<Widget> pickList(BuildContext context, String title, Map<String, int> picks, void Function(String, int) change, {int Function(Deliverable)? had}) {
  final s = context.store;
  return [
    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Semantics(header: true, child: T.title(title)), const SizedBox(height: 6), T('Tap to add. Tap again for more.', size: 16, color: context.c.mut)])),
      const SizedBox(width: 10),
      RoundButton('plus', label: 'Add a deliverable', solid: true, onTap: () async {
        final d = await deliverableForm(context);
        if (d != null) change(d, 1);
      }),
    ]),
    for (final g in groups) ...[Section(g), Wrap(spacing: 8, runSpacing: 8, children: [for (final d in s.deliverables.where((d) => d.active && d.group == g)) PickChip(d, picks[d.id] ?? 0, had?.call(d) ?? 0, change)])],
  ];
}

class PickChip extends StatelessWidget {
  const PickChip(this.d, this.n, this.had, this.change, {super.key});
  final Deliverable d;
  final int n, had;
  final void Function(String, int) change;
  Widget round(String label, bool plus, Color fg) => Tap(label: label, min: 48, onTap: () => change(d.id, plus ? 1 : -1), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 10), child: Container(
    width: 28, height: 28, alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.6), shape: BoxShape.circle),
    child: Stack(alignment: Alignment.center, children: [Container(width: 11, height: 2.4, color: fg), if (plus) Container(width: 2.4, height: 11, color: fg)]))));
  @override
  Widget build(BuildContext context) {
    final on = n > 0, fg = on ? Pal.onViolet : context.c.ink;
    return Container(
      decoration: BoxDecoration(color: on ? Tint.violet.color : context.c.card, borderRadius: BorderRadius.circular(24)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Flexible(child: Tap(label: '${d.name}${on ? ', $n chosen' : ''}${had > 0 ? ', $had already' : ''}', selected: on, min: 48, onTap: () => change(d.id, 1), child: Padding(padding: EdgeInsets.fromLTRB(17, had > 0 ? 6 : 14, on ? 3 : 17, had > 0 ? 6 : 13), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          T(d.name, w: 500, height: 1.15, color: fg), if (had > 0) T('$had already', size: 13, color: fg.withValues(alpha: 0.72))])))),
        if (on) ...[round('One less ${d.name}', false, fg), T('$n', w: 600, color: fg), round('One more ${d.name}', true, fg), const SizedBox(width: 5)],
      ]));
  }
}

/// Gives back the id when something was saved.
Future<String?> deliverableForm(BuildContext context, [Deliverable? d]) async {
  final s = context.read;
  String? out;
  await showForm(context, title: d == null ? 'New deliverable' : 'Edit deliverable', fields: [
    Fld('name', 'Name', Kind.text, value: d?.name, need: true), Fld('grp', 'Group', Kind.select, value: d?.group ?? 'Extras', options: {for (final g in groups) g: g}), Fld('type', 'Type of work', Kind.select, value: d?.type ?? 'Other', options: {for (final t in prTypes) t: t}),
  ], save: (v) async {
    if (s.deliverables.any((x) => x.active && x.id != d?.id && x.name.toLowerCase() == (v['name'] as String).toLowerCase())) throw FieldOops('name', 'This is already in the list');
    // A name that was removed earlier comes back instead of being added twice.
    final old = s.deliverables.where((x) => !x.active && x.name.toLowerCase() == (v['name'] as String).toLowerCase()).firstOrNull;
    if (d == null && old != null && s.role.isAdmin) {
      await s.change('deliverables', out = old.id, {...v, 'active': true});
    } else {
      d == null ? out = await s.add('deliverables', v) : await s.change('deliverables', out = d.id, v);
    }
    return 'Saved';
  }, extra: d == null ? null : (context) => [TextLink('Remove from the list', onTap: () {
    Navigator.pop(context);
    attempt(() => s.change('deliverables', d.id, {'active': false}), ok: 'Removed', undo: () => s.change('deliverables', d.id, {'active': true}));
  })]);
  return out;
}

class DeliverablesPage extends StatelessWidget {
  const DeliverablesPage({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    return PushedPage(title: 'Deliverables list', onRefresh: s.refresh, children: [
      Head('Your list', button: RoundButton('plus', label: 'Add a deliverable', solid: true, onTap: () => deliverableForm(context))),
      for (final g in groups) ...[Section(g), Wrap(spacing: 8, runSpacing: 8, children: [for (final d in s.deliverables.where((d) => d.active && d.group == g)) Tap(min: 48, onTap: () => deliverableForm(context, d), child: Container(padding: const EdgeInsets.fromLTRB(17, 14, 17, 13), decoration: BoxDecoration(color: context.c.card, borderRadius: BorderRadius.circular(24)), child: T(d.name, w: 500, height: 1.15)))])],
    ]);
  }
}
