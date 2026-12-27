import 'package:flutter/material.dart' hide Tab;
import '../data/models.dart';
import '../data/store.dart';
import '../format.dart';
import '../ui/kit.dart';
import '../ui/sheet.dart';
import '../ui/theme.dart';

/// A person's own meeting pointers and to-dos. Nobody else can see them.
class NotesPage extends StatefulWidget {
  const NotesPage({super.key, this.meetings = false});
  final bool meetings;
  @override
  State<NotesPage> createState() => _NotesPageState();
}

class _NotesPageState extends State<NotesPage> {
  late bool meetings = widget.meetings;
  bool all = false;
  @override
  Widget build(BuildContext context) {
    final s = context.store, open = s.todos.where((t) => !t.done).toList(), done = s.todos.where((t) => t.done).toList();
    return PushedPage(title: meetings ? 'Meetings' : 'To do', onRefresh: s.refresh, children: [
      Head(meetings ? 'Meetings' : 'To do', button: RoundButton('plus', label: meetings ? 'Add a meeting' : 'Add a to-do', solid: true, onTap: () => meetings ? meetingForm(context) : todoForm(context))),
      Segments(const {false: 'To do', true: 'Meetings'}, meetings, (v) => setState(() => meetings = v)),
      Padding(padding: const EdgeInsets.fromLTRB(2, 0, 2, 12), child: T.sub('Only you can see this', color: context.c.mut)),
      if (meetings) ...[
        if (s.meetings.isEmpty) const Empty('mic', 'No meetings yet') else Group([for (final m in s.meetings) MeetingRow(m, key: ValueKey(m.id))]),
      ] else ...[
        if (open.isEmpty) Empty('cup', done.isEmpty ? 'Nothing to do yet' : 'All done') else Group([for (final t in open) TodoRow(t, key: ValueKey(t.id))]),
        if (done.isNotEmpty) ...[
          const Section('Done'),
          Group([for (final t in all ? done : done.take(5)) TodoRow(t, key: ValueKey(t.id))]),
          if (done.length > 5 && !all) TextLink('Show all ${done.length}', danger: false, onTap: () => setState(() => all = true)),
        ],
      ],
    ]);
  }
}

class TodoRow extends StatelessWidget {
  const TodoRow(this.t, {super.key, this.inMeeting = false});
  final Todo t;
  final bool inMeeting;
  @override
  Widget build(BuildContext context) {
    final s = context.store, c = context.c;
    Future<void> tick() => attempt(() => s.change('todos', t.id, {'done': !t.done}), ok: t.done ? 'Back in the list' : 'Done', undo: () => s.change('todos', t.id, {'done': t.done}));
    return RowItem(
      lead: Tap(label: t.done ? 'Not done: ${t.title}' : 'Done: ${t.title}', selected: t.done, onTap: tick, child: Container(
        width: 30, height: 30, margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 8), alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: t.done ? c.btn : null, border: Border.all(width: 2, color: t.done ? c.btn : c.mut)), child: t.done ? Ic('ok', size: 17, width: 3, color: c.btnText) : null)),
      title: t.title, whole: true, sub: inMeeting ? null : s.meeting(t.meetingId)?.title, big: !t.done, right: t.due == null || t.done ? null : Chp.due(t.due!), onTap: () => todoForm(context, t: t));
  }
}

class MeetingRow extends StatelessWidget {
  const MeetingRow(this.m, {super.key});
  final Meeting m;
  @override
  Widget build(BuildContext context) {
    final n = m.points.length;
    return RowItem(lead: const Tile(Tint.violet, icon: 'list'), title: m.title, sub: [fullDate(m.date), if (n > 0) '$n ${n == 1 ? 'point' : 'points'}'].join(' · '), right: const Ic('ch', size: 18), onTap: () => push(context, MeetingPage(m.id)));
  }
}

class MeetingPage extends StatelessWidget {
  const MeetingPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) {
    final s = context.store, m = s.meeting(id), c = context.c;
    if (m == null) return const PushedPage(title: '', children: [Empty('mic', 'Not found')]);
    final work = s.todos.where((t) => t.meetingId == id).toList();
    return PushedPage(title: m.title, onRefresh: s.refresh, action: RoundButton('pen', label: 'Edit meeting', onTap: () => meetingForm(context, m)), children: [
      Padding(padding: const EdgeInsets.only(bottom: 4), child: Semantics(header: true, child: T.title(m.title))),
      Padding(padding: const EdgeInsets.fromLTRB(2, 0, 2, 16), child: T(fullDate(m.date), color: c.mut)),
      if (m.points.isEmpty) const Empty('pen', 'No points yet') else Group([
        for (final p in m.points) RowItem(title: p, big: false, whole: true, right: RoundButton('plus', label: 'Make a to-do: $p', fill: c.fill, onTap: () => todoForm(context, title: p, meeting: id))),
      ]),
      Section('To do', action: 'Add', onTap: () => todoForm(context, meeting: id)),
      if (work.isEmpty) T.sub('Tap + on a point to make it a to-do.', color: c.mut) else Group([for (final t in work) TodoRow(t, key: ValueKey(t.id), inMeeting: true)]),
      const SizedBox(height: 8),
      TextLink('Delete this meeting', onTap: () async {
        if (!await confirm(context, 'Delete this meeting?', 'To-dos made from it stay.', 'Delete')) return;
        if (await attempt(() => s.remove('meetings', id), ok: 'Meeting deleted') && context.mounted) Navigator.pop(context);
      }),
    ]);
  }
}

Future<void> meetingForm(BuildContext context, [Meeting? m]) {
  final s = context.read;
  return showForm(context, title: m == null ? 'Add a meeting' : 'Edit meeting', fields: [
    Fld('title', 'Which team or meeting?', Kind.text, value: m?.title, need: true),
    Fld('date', 'Date', Kind.date, value: m?.date ?? today),
    Fld('points', 'What was important? One point on each line', Kind.area, value: m?.points.join('\n')),
  ], save: (v) async {
    if ((v['title'] as String).length > 200) throw FieldOops('title', 'Make it shorter');
    if ((v['points'] as String).length > 20000) throw FieldOops('points', 'That is too long');
    final row = {...v, 'date': iso(v['date'])};
    m == null ? await s.add('meetings', row) : await s.change('meetings', m.id, row);
    return 'Meeting saved';
  });
}

Future<void> todoForm(BuildContext context, {Todo? t, String? title, String? meeting}) {
  final s = context.read, page = context;
  return showForm(context, title: t == null ? 'Add a to-do' : 'Edit to-do', fields: [
    Fld('title', 'What is to be done?', Kind.text, value: t?.title ?? title, need: true),
    Fld('due', 'By when?', Kind.date, value: t?.due, none: 'No date'),
  ], save: (v) async {
    if ((v['title'] as String).length > 500) throw FieldOops('title', 'Make it shorter');
    final due = v['due'] as DateTime?, row = {...v, 'due': due == null ? null : iso(due)};
    t == null ? await s.add('todos', {...row, 'meeting_id': ?meeting}) : await s.change('todos', t.id, row);
    return 'Saved';
  }, extra: t == null ? null : (context) => [TextLink('Delete', onTap: () async {
    Navigator.pop(context);
    if (await confirm(page, 'Delete this to-do?', t.title, 'Delete')) await attempt(() => s.remove('todos', t.id), ok: 'Deleted');
  })]);
}
