import 'package:flutter/material.dart' hide Tab;
import '../data/models.dart';
import '../data/store.dart';
import '../format.dart';
import '../ui/kit.dart';
import '../ui/sheet.dart';
import '../ui/theme.dart';
import '../ui_state.dart';
import 'cards.dart';
import 'sponsors.dart';

class PrTab extends StatelessWidget {
  const PrTab({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store, ui = context.ui, open = s.prs.where((r) => r.status != PrStatus.done).toList(), done = s.prs.where((r) => r.status == PrStatus.done).toList().reversed.toList();
    final sets = [('Late', open.where((r) => daysLeft(r.due) < 0)), ('This week', open.where((r) => daysLeft(r.due) >= 0 && daysLeft(r.due) < 8)), ('Later', open.where((r) => daysLeft(r.due) > 7))].where((x) => x.$2.isNotEmpty).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Head('PR work', button: s.role.sponsors ? RoundButton('plus', label: 'Add PR work', solid: true, onTap: () => prForm(context)) : null),
      const BrandsOrPr(),
      Segments({false: 'To do ${open.length}', true: 'Posted ${done.length}'}, ui.prDone, (v) => ui.set(() => ui.prDone = v)),
      if (ui.prDone) done.isEmpty ? const Empty('horn', 'Nothing posted yet') : Group([for (final r in done) PrRow(r)])
      else if (open.isEmpty) const Empty('horn', 'All posted')
      else for (final (i, (n, l)) in sets.indexed) ...[Section(n, top: i == 0 ? 6 : 22), Group([for (final r in l) PrRow(r)])],
    ]);
  }
}

class PrPage extends StatelessWidget {
  const PrPage(this.id, {super.key});
  final String id;

  Future<void> move(BuildContext context, PrItem r, PrStatus to) async {
    final s = context.read, was = r.status.name;
    final ok = await attempt(() => s.change('pr_items', r.id, {'status': to.name}), ok: 'Marked ${to.label.toLowerCase()}', undo: () => s.change('pr_items', r.id, {'status': was}));
    if (ok && to == PrStatus.done && r.link == null && context.mounted) await linkForm(context, r);
  }

  Future<void> linkForm(BuildContext context, PrItem r) {
    final s = context.read;
    return showForm(context, title: 'Post link', fields: [Fld('post_link', 'Paste the link', Kind.link, value: r.link, need: true)], save: (v) async {
      await s.change('pr_items', r.id, v);
      return 'Link saved';
    });
  }

  Future<void> assign(BuildContext context, PrItem r) {
    final s = context.read;
    return showForm(context, title: 'Who does it?', fields: [Fld('owner_id', 'Name', Kind.select, value: r.ownerId ?? '', options: prPeople(s, r))], save: (v) async {
      await s.change('pr_items', r.id, {'owner_id': orNull(v['owner_id'])});
      return 'Saved';
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store, r = s.pr(id), can = s.role.prStatus;
    if (r == null) return const PushedPage(title: '', children: [Empty('horn', 'Not found')]);
    final who = s.who(r.ownerId);
    return PushedPage(
      title: r.name, header: true, onRefresh: s.refresh, action: s.role.sponsors ? RoundButton('pen', label: 'Edit PR work', onTap: () => prForm(context, r)) : null,
      bottom: !can ? null : switch (r.status) { PrStatus.todo => [BigButton('Start', onTap: () => move(context, r, PrStatus.doing))], PrStatus.doing => [BigButton('Mark posted', onTap: () => move(context, r, PrStatus.done))], PrStatus.done => null },
      children: [
        DetailHead(art: 'horn', chip: r.status == PrStatus.done ? const Chp('Posted', onHeader: true) : Chp.due(r.due, onHeader: true), child: HeadTitle('${r.name} for ${s.brand(r.sponsorId)}')),
        Steps([for (final k in PrStatus.values) k.label], r.status.index, onTap: can ? (i) => move(context, r, PrStatus.values[i]) : null),
        Box(pad: const EdgeInsets.symmetric(vertical: 7), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (r.details.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(16, 9, 16, 9), child: T(r.details, size: 19, height: 1.3)),
          Facts([Fact('Due', fullDate(r.due)), Fact('Doing it', who == 'Nobody yet' ? who : firstName(who))]),
        ])),
        if (r.link != null) Padding(padding: const EdgeInsets.only(top: 10), child: Tap(onTap: () => openLink(r.link!), child: Facts([Fact('Post link', r.link!, wide: true)]))),
        if (can) Drop('team', r.ownerId == null ? 'Choose who does it' : 'Change who does it', onTap: () => assign(context, r)),
        if (can) Drop('link', r.link == null ? 'Add the post link' : 'Change the link', onTap: () => linkForm(context, r))
        else ...[
          if (r.link == null) const Padding(padding: EdgeInsets.only(top: 10), child: Facts([Fact('Post link', 'Not posted yet', wide: true)])),
          Padding(padding: const EdgeInsets.fromLTRB(4, 10, 4, 0), child: T.sub('Only the PR team and admins can update this.', color: context.c.mut)),
        ],
      ]);
  }
}

Map<String, String> prPeople(Store s, PrItem? r) => {...peopleOptions(s, Role.pr), if (r?.ownerId != null) r!.ownerId!: s.who(r.ownerId)};

Future<void> prForm(BuildContext context, [PrItem? r]) {
  final s = context.read;
  return showForm(context, title: r == null ? 'New PR work' : 'Edit PR work', fields: [
    Fld('sponsor_id', 'Brand', Kind.select, value: r?.sponsorId, need: true, none: 'Confirm a sponsor first', options: {for (final x in s.sponsors.where((x) => x.status == SponStatus.confirmed || x.id == r?.sponsorId)) x.id: x.name}),
    Fld('type', 'Type', Kind.select, value: r?.type, options: {for (final t in prTypes) t: t}),
    Fld('name', 'Name, such as Kiosk at the fest', Kind.text, value: r?.name), Fld('details', 'Details', Kind.area, value: r?.details),
    Fld('due', 'Due date', Kind.date, value: r?.due ?? plusDays(today, 7)),
    Fld('owner_id', 'Who does it?', Kind.select, value: r?.ownerId ?? '', options: prPeople(s, r)),
    if (r == null) const Fld('count', 'How many?', Kind.number, value: 1, need: true),
  ], save: (v) async {
    // Each one is its own work, so each can be given to someone and marked posted.
    final n = v.remove('count') as num? ?? 1;
    if (n != n.round() || n > 50) throw FieldOops('count', 'Enter a whole number up to 50');
    final row = {...v, 'due': iso(v['due']), 'owner_id': orNull(v['owner_id']), 'name': v['name'] == '' ? v['type'] : v['name']};
    if (r == null) {
      await s.addPrItems([for (var i = 0; i < n; i++) row]);
    } else {
      await s.change('pr_items', r.id, row);
    }
    return n > 1 ? '${n.round()} added' : 'PR work saved';
  });
}
