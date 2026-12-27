import 'package:flutter/material.dart' hide Tab;
import '../data/models.dart';
import '../data/store.dart';
import '../format.dart';
import '../ui/kit.dart';
import '../ui/sheet.dart';
import '../ui/theme.dart';
import 'cards.dart';

class FinanceTab extends StatelessWidget {
  const FinanceTab({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store, admin = s.role.isAdmin, live = s.live, old = s.events.where((e) => e.archived).toList();
    final n = live.fold<num>(0, (a, e) => a + s.sum(e.id, true)), o = live.fold<num>(0, (a, e) => a + s.sum(e.id, false)), most = [n, o, 1].reduce((a, b) => a > b ? a : b);
    Widget money(String l, num v) => LayoutBuilder(builder: (context, b) => Container(
      width: b.maxWidth * (0.42 + 0.22 * v / most), constraints: const BoxConstraints(minHeight: 40, minWidth: 124), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6), margin: const EdgeInsets.only(top: 8), decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(20)),
      child: Row(children: [T(l, size: 16.5, w: 500), const SizedBox(width: 8), Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: T(inrShort(v), size: 16.5, w: 600)))])));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Head('Finance', button: admin ? RoundButton('plus', label: 'Add an event', solid: true, onTap: () => eventForm(context)) : null),
      Hero0(art: 'coins', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const T('Balance'), FittedBox(fit: BoxFit.scaleDown, child: T(inrShort(s.liveBalance), size: 50, w: 600, height: 1.1, spacing: -1.8)), if (admin) ...[const SizedBox(height: 8), money('In', n), money('Out', o)],
      ])),
      const Section('Events'),
      if (live.isEmpty) const Empty('coins', 'No events yet') else Group([for (final e in live) eventRow(context, s, e)]),
      if (admin && old.isNotEmpty) ...[const Section('Archived'), Group([for (final e in old) RowItem(lead: const Tile(Tint.grey, icon: 'box'), title: e.name, sub: '${e.year}', right: const Ic('ch', size: 18), onTap: () => openEvent(context, e.id))])],
    ]);
  }

  Widget eventRow(BuildContext context, Store s, Event e) {
    final (art, tint) = eventLook(e.name);
    final spent = s.sum(e.id, false);
    return RowItem(lead: Tile(tint, art: art), title: e.name, right: T(inrShort(e.balance), size: 18, w: 600), onTap: () => openEvent(context, e.id),
      under: s.role.isAdmin && e.budget > 0 ? Padding(padding: const EdgeInsets.only(top: 7), child: Semantics(label: '${(spent / e.budget * 100).round()}% of budget spent', child: SizedBox(width: 150, child: Bar(spent / e.budget, height: 6, over: spent > e.budget)))) : null);
  }
}

class EventPage extends StatefulWidget {
  const EventPage(this.id, {super.key});
  final String id;
  @override
  State<EventPage> createState() => _EventPageState();
}

class _EventPageState extends State<EventPage> {
  String show = 'all';
  @override
  Widget build(BuildContext context) {
    final s = context.store, e = s.event(widget.id), admin = s.role.isAdmin;
    if (e == null) return const PushedPage(title: '', children: [Empty('coins', 'Not found')]);
    final n = s.sum(e.id, true), o = s.sum(e.id, false), part = e.budget > 0 ? o / e.budget : 0.0;
    final list = s.txs.where((t) => t.eventId == e.id && (show == 'all' || t.isIn == (show == 'in'))).toList(), days = {for (final t in list) t.date};
    return PushedPage(
      title: e.name, header: true, onRefresh: s.refresh,
      action: admin ? RoundButton('pen', label: 'Edit event', onTap: () => eventForm(context, e)) : null,
      bottom: admin && !e.archived ? [BigButton('In', quiet: true, icon: 'in', onTap: () => txForm(context, e.id, true)), BigButton('Out', icon: 'out', onTap: () => txForm(context, e.id, false))] : null,
      children: [
        DetailHead(art: eventLook(e.name).$1, min: 210, chip: Chp(e.name, onHeader: true), child: HeadAmount(inr(e.balance))),
        if (!admin) Facts([Fact('When', e.when.isEmpty ? 'Not set' : e.when, wide: true)])
        else ...[
          Facts([Fact('In', inrShort(n)), Fact('Out', inrShort(o)), Fact('Budget', e.budget > 0 ? inrShort(e.budget) : 'Not set')], columns: 3),
          if (e.budget > 0) Padding(padding: const EdgeInsets.only(top: 10), child: Box(pad: const EdgeInsets.fromLTRB(16, 14, 16, 18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T.sub('${(part * 100).round()}% of budget spent', color: context.c.mut), const SizedBox(height: 9), Bar(part.toDouble(), over: part > 1)]))),
          const Section('Money in and out'),
          Segments(const {'all': 'All', 'in': 'In', 'out': 'Out'}, show, (v) => setState(() => show = v)),
          if (list.isEmpty) const Empty('coins', 'No entries yet'),
          for (final d in days) ...[
            Padding(padding: const EdgeInsets.fromLTRB(4, 8, 4, 7), child: T(relDay(d), size: 15, w: 500, color: context.c.mut)),
            Group([for (final t in list.where((t) => t.date == d)) RowItem(
              lead: Tile(t.isIn ? Tint.mint : Tint.grey, icon: t.isIn ? 'in' : 'out'), title: t.note, big: false, onTap: () => push(context, TxPage(t.id)),
              right: Row(mainAxisSize: MainAxisSize.min, children: [if (!t.isIn && t.bill == null) Padding(padding: const EdgeInsets.only(right: 9), child: Semantics(label: 'No bill yet', child: Ic('cam', size: 20, color: context.c.mut))), T(inr(t.amount), w: 600)]))]),
            const SizedBox(height: 6),
          ],
          TextLink(e.archived ? 'Bring this event back' : 'Archive this event', danger: false, onTap: () => attempt(() => s.change('events', e.id, {'archived': !e.archived}), ok: e.archived ? 'Event is back' : 'Event archived', undo: () => s.change('events', e.id, {'archived': e.archived}))),
        ],
      ]);
  }
}

class TxPage extends StatelessWidget {
  const TxPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) {
    final s = context.store, t = s.tx(id);
    if (t == null) return const PushedPage(title: '', children: [Empty('coins', 'Not found')]);
    return PushedPage(title: t.note, header: true, action: RoundButton('pen', label: 'Edit entry', onTap: () => txForm(context, t.eventId, t.isIn, t)), children: [
      DetailHead(art: 'coins', chip: Chp(t.isIn ? 'Money in' : 'Money out', onHeader: true), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [HeadAmount(inr(t.amount), clear: 134), const SizedBox(height: 6), T(t.note, size: 19)])),
      Facts([Fact('Event', s.event(t.eventId)?.name ?? ''), Fact('Date', fullDate(t.date))]),
      Section(t.isIn ? 'Receipt' : 'Bill'),
      Attachment(table: 'transactions', id: t.id, path: t.bill, word: t.isIn ? 'receipt' : 'bill photo', can: s.role.isAdmin),
    ]);
  }
}

Future<void> eventForm(BuildContext context, [Event? e]) {
  final s = context.read;
  return showForm(context, title: e == null ? 'New event' : 'Edit event', fields: [
    Fld('name', 'Event name', Kind.text, value: e?.name, need: true),
    Fld('when_text', 'When', Kind.text, value: e?.when),
    Fld('budget', 'Budget in rupees', Kind.number, value: e == null || e.budget == 0 ? null : e.budget),
  ], save: (v) async {
    e == null ? await s.add('events', {...v, 'year': plusDays(today, 184).year}) : await s.change('events', e.id, v);
    return 'Event saved';
  });
}

Future<void> txForm(BuildContext context, String eventId, bool isIn, [Tx? t]) {
  final s = context.read;
  var saved = t?.id;
  return showForm(context, title: t != null ? 'Edit entry' : isIn ? 'Add income' : 'Add expense', fields: [
    Fld('amount', 'Amount in rupees', Kind.number, value: t?.amount, need: true),
    Fld('note', isIn ? 'Where is it from?' : 'What was it for?', Kind.text, value: t?.note, need: true),
    Fld('date', 'Date', Kind.date, value: t?.date ?? today),
    Fld('event_id', 'Event', Kind.select, value: t?.eventId ?? eventId, options: eventOptions(s, [eventId])),
    if (t == null) Fld('photo', isIn ? 'Receipt' : 'Bill photo', Kind.photo, file: true),
  ], save: (v) async {
    final photo = v.remove('photo') as Picked?, row = {...v, 'date': iso(v['date'])};
    // If the photo fails after the entry is saved, trying again must not add the entry twice.
    saved == null ? saved = await s.add('transactions', {...row, 'type': isIn ? 'in' : 'out'}) : await s.change('transactions', saved!, row);
    if (photo != null) await s.attach('transactions', saved!, photo);
    return t != null ? 'Entry saved' : isIn ? 'Income added' : 'Expense added';
  });
}
