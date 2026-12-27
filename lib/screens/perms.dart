import 'package:flutter/material.dart' hide Tab;
import '../data/models.dart';
import '../data/store.dart';
import '../docs/doc.dart';
import '../format.dart';
import '../ui/kit.dart';
import '../ui/sheet.dart';
import '../ui/theme.dart';
import '../ui_state.dart';
import 'cards.dart';
import 'speak.dart';

class PermsTab extends StatelessWidget {
  const PermsTab({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store, ui = context.ui, typed = ui.permSearch.trim();
    // Name, who gives it, event and who follows up.
    bool has(Permission p) => matches(typed, [p.title, p.authority, s.eventNames(p), s.who(p.ownerId)]);
    final all = s.perms.where(has).toList(), got = s.approved.where(has).toList(), no = all.where((p) => p.status == PermStatus.rejected).toList().reversed.toList();
    const left = [PermStatus.toget, PermStatus.pending];
    final list = all.where((p) => p.status.open && (ui.permFilter == null || p.status == ui.permFilter)).toList();
    final sets = switch (ui.permSort) {
      PermSort.date => [('', list)],
      PermSort.event => [for (final e in s.events) (e.name, list.where((p) => p.eventIds.contains(e.id)).toList())],
      PermSort.status => [for (final k in left) (k.label, list.where((p) => p.status == k).toList())],
    }.where((x) => x.$2.isNotEmpty).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Head('Permissions', button: s.role.isAdmin ? RoundButton('plus', label: 'Add a permission', solid: true, onTap: () => permForm(context)) : null),
      Segments({PermView.working: 'Working on ${all.length - got.length - no.length}', PermView.approved: 'Approved ${got.length}', PermView.rejected: 'Rejected ${no.length}'}, ui.permView, (v) => ui.set(() => ui.permView = v)),
      if (s.perms.isNotEmpty) SearchBox(ui.permSearch, 'Search permissions', (v) => ui.set(() => ui.permSearch = v)),
      if (ui.permView == PermView.rejected) ...[
        if (no.isEmpty) Empty('pass', typed.isEmpty ? 'None rejected' : 'Nothing found') else Group([for (final p in no) PermRow(p)]),
      ] else if (ui.permView == PermView.approved) ...[
        if (got.isEmpty) Empty('pass', typed.isEmpty ? 'None approved yet' : 'Nothing found') else Group([for (final p in got) PermRow(p)]),
      ] else ...[
        Counts<PermStatus>([for (final k in left) (k, all.where((p) => p.status == k).length, k.label)], ui.permFilter, (v) => ui.set(() => ui.permFilter = v)),
        Padding(padding: const EdgeInsets.only(bottom: 10), child: Row(children: [
          T('Sort by', size: 15, color: context.c.mut), const SizedBox(width: 4),
          for (final (k, n) in const [(PermSort.date, 'Date'), (PermSort.event, 'Event'), (PermSort.status, 'Status')]) Flexible(child: Tap(selected: ui.permSort == k, onTap: () => ui.set(() => ui.permSort = k), child: Container(
            alignment: Alignment.center, constraints: const BoxConstraints(minHeight: 44), padding: const EdgeInsets.symmetric(horizontal: 13), decoration: BoxDecoration(color: ui.permSort == k ? context.c.card : null, borderRadius: BorderRadius.circular(22)),
            child: FittedBox(fit: BoxFit.scaleDown, child: T(n, size: 15, w: 500))))),
        ])),
        if (sets.isEmpty) Empty('pass', typed.isEmpty ? 'Nothing here' : 'Nothing found'),
        for (final (i, (n, l)) in sets.indexed) ...[if (n.isNotEmpty) Section(n, top: i == 0 ? 0 : 22), Group([for (final p in l) PermRow(p)])],
      ],
    ]);
  }
}

class PermPage extends StatelessWidget {
  const PermPage(this.id, {super.key});
  final String id;

  Future<void> move(BuildContext context, Permission p, PermStatus to) async {
    final store = context.read, was = p.status.name;
    final ok = await attempt(() => store.change('permissions', p.id, {'status': to.name}), ok: 'Marked ${to.label.toLowerCase()}', undo: () => store.change('permissions', p.id, {'status': was}));
    if (ok && to == PermStatus.approved && p.signed == null && context.mounted) await addPhoto(context, 'permissions', p.id, 'signed copy');
  }

  Future<void> delete(BuildContext context, Permission p) async {
    final store = context.read, sure = await showSheet<bool>(context, 'Delete this permission?', (sheet) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      T(p.signed == null ? 'This cannot be undone.' : 'Its signed copy will be deleted too. This cannot be undone.', color: sheet.c.mut),
      const SizedBox(height: 20),
      BigButton('Delete', danger: true, onTap: () => Navigator.pop(sheet, true)),
      const SizedBox(height: 8),
      BigButton('Keep it', quiet: true, onTap: () => Navigator.pop(sheet)),
    ]));
    if (sure != true) return;
    final ok = await attempt(() => store.deletePermission(p.id), ok: 'Deleted');
    if (ok && context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store, p = s.perm(id), admin = s.role.isAdmin, boss = s.role.isSuper;
    if (p == null) return const PushedPage(title: '', children: [Empty('pass', 'Not found')]);
    return PushedPage(
      title: p.title, header: true, onRefresh: s.refresh,
      action: admin ? RoundButton('pen', label: 'Edit permission', onTap: () => permForm(context, p)) : null,
      bottom: !admin ? null : switch (p.status) {
        // With a signed copy there is already an answer.
        PermStatus.toget when p.signed == null => [BigButton('Letter sent', onTap: () => move(context, p, PermStatus.pending))],
        PermStatus.toget || PermStatus.pending => [BigButton('Rejected', danger: true, onTap: () => move(context, p, PermStatus.rejected)), BigButton('Mark approved', onTap: () => move(context, p, PermStatus.approved))],
        PermStatus.rejected => [if (boss) BigButton('Delete', danger: true, onTap: () => delete(context, p)), BigButton('Apply again', onTap: () => move(context, p, PermStatus.toget))],
        PermStatus.approved => boss ? [BigButton('Delete', danger: true, onTap: () => delete(context, p))] : null,
      },
      children: [
        DetailHead(art: eventLook(s.eventNames(p)).$1, chip: p.status.open ? Chp.due(p.due, onHeader: true) : Chp(p.status.label, onHeader: true), child: HeadTitle(p.title)),
        Steps([PermStatus.toget.label, PermStatus.pending.label, PermStatus.approved.label], p.status == PermStatus.rejected ? 1 : p.status.index, rejected: p.status == PermStatus.rejected, onTap: admin ? (i) => move(context, p, PermStatus.values[i]) : null),
        Facts([Fact('Deadline', fullDate(p.due)), Fact('Following up', firstName(s.who(p.ownerId)) == 'Nobody' ? 'Nobody yet' : firstName(s.who(p.ownerId))), Fact('Authority', p.authority, wide: true), Fact(p.eventIds.length > 1 ? 'Events' : 'Event', s.eventNames(p), wide: true)]),
        if (admin) Padding(padding: const EdgeInsets.only(top: 10), child: Tap(onTap: () => openSpeak(context, DocKind.letter, permissionId: p.id), child: Box(pad: const EdgeInsets.all(18), child: const Row(children: [Ic('mic'), SizedBox(width: 10), Expanded(child: T('Write the letter', size: 20, w: 600))])))),
        const Section('Signed copy'),
        Attachment(table: 'permissions', id: p.id, path: p.signed, word: 'signed copy', can: admin),
        if (boss && p.status.open) Padding(padding: const EdgeInsets.only(top: 14), child: TextLink('Delete this permission', onTap: () => delete(context, p))),
      ]);
  }
}

Future<void> permForm(BuildContext context, [Permission? p]) {
  final s = context.read;
  return showForm(context, title: p == null ? 'New permission' : 'Edit permission', fields: [
    Fld('title', 'What do you need?', Kind.text, value: p?.title, need: true),
    Fld('authority', 'Who gives it?', Kind.text, value: p?.authority, need: true),
    Fld('event_ids', 'Events', Kind.many, value: p?.eventIds, need: true, options: eventOptions(s, p?.eventIds ?? const []), none: s.events.isEmpty ? 'Add an event first' : 'Choose one or more'),
    Fld('due', 'Deadline', Kind.date, value: p?.due ?? plusDays(today, 7)),
    Fld('owner_id', 'Who follows up?', Kind.select, value: p?.ownerId ?? (p == null ? s.me?.id : ''), options: {...peopleOptions(s), if (p?.ownerId != null) p!.ownerId!: s.who(p.ownerId)}),
  ], save: (v) async {
    final row = {...v, 'due': iso(v['due']), 'owner_id': orNull(v['owner_id'])};
    p == null ? await s.add('permissions', row) : await s.change('permissions', p.id, row);
    return 'Permission saved';
  });
}
