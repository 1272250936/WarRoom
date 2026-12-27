import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Tab;
import '../contacts/dial.dart';
import '../contacts/sheet.dart';
import '../data/backend.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../format.dart';
import '../ui/kit.dart';
import '../ui/sheet.dart';
import '../ui/theme.dart';
import '../ui_state.dart';

Tint resultTint(CallResult r) => switch (r) {
  CallResult.probable => Tint.yellow,
  CallResult.registered => Tint.mint,
  CallResult.rejected => Tint.coral,
};

List<Runner> mine(Store s) =>
    s.runners.where((r) => r.assignedTo == s.me?.id).toList();

/// Those not tried yet come first, in the order of the sheet. No answer goes to the end.
List<Runner> toCall(List<Runner> l) {
  final left = l.where((r) => r.result == null);
  return [
    ...left.where((r) => r.calledAt == null),
    ...left.where((r) => r.calledAt != null).toList()
      ..sort((a, b) => a.calledAt!.compareTo(b.calledAt!)),
  ];
}

// ---------- calling ----------
bool _dialling = false;
Future<void> startCall(BuildContext context, Runner r) async {
  if (_dialling) return;
  _dialling = true;
  final s = context.read;
  // Noted before the call, so the question is asked afterwards even if the phone closes the app meanwhile.
  s.setCalling(r.id);
  try {
    if (!await dial(r.phone)) {
      s.setCalling(null);
      toast('This phone could not place the call');
    }
  } finally {
    _dialling = false;
  }
}

bool _asking = false;

/// Back from a call: what came of it?
Future<void> askAfterCall(BuildContext context) async {
  final s = context.read, r = s.runner(s.calling);
  if (s.calling == null || _asking) return;
  s.setCalling(null);
  if (r == null) return;
  _asking = true;
  try {
    await answerSheet(context, r, after: true);
  } finally {
    _asking = false;
  }
}

Future<void> answerSheet(
  BuildContext context,
  Runner r, {
  bool after = false,
}) async {
  final s = context.read;
  final said = await showSheet<String>(
    context,
    r.name,
    (sheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 0, 2, 14),
          child: T(
            after ? 'How did the call go?' : phoneText(r.phone),
            size: 18,
            color: sheet.c.mut,
          ),
        ),
        if (!after) ...[
          BigButton(
            'Call',
            icon: 'phone',
            onTap: () => Navigator.pop(sheet, 'call'),
          ),
          const SizedBox(height: 14),
        ],
        Group([
          for (final (x, icon) in const [
            (CallResult.registered, 'ok'),
            (CallResult.probable, 'star'),
            (CallResult.rejected, 'x'),
          ])
            RowItem(
              lead: Tile(resultTint(x), icon: icon),
              title: x.label,
              right: r.result == x ? const Ic('ok', size: 20) : null,
              onTap: () => Navigator.pop(sheet, x.name),
            ),
          if (r.result == null)
            RowItem(
              lead: const Tile(Tint.grey, icon: 'redo'),
              title: 'No answer, call later',
              onTap: () => Navigator.pop(sheet, 'later'),
            ),
        ]),
      ],
    ),
  );
  if (said == null) return;
  if (said == 'call') {
    if (context.mounted) await startCall(context, r);
    return;
  }
  toast(
    said == 'later'
        ? 'Kept for later'
        : 'Marked ${CallResult.values.byName(said).label.toLowerCase()}',
  );
  // Shown at once. The server follows, now or when there is internet again.
  try {
    await s.mark(r.id, said);
  } catch (e) {
    toast(oops(e).message);
  }
}

class RunnerRow extends StatelessWidget {
  const RunnerRow(this.r, {super.key, this.by = false});
  final Runner r;

  /// Shows who has the contact, for the admin.
  final bool by;
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    return RowItem(
      title: r.name,
      sub: [
        phoneText(r.phone),
        if (by && r.assignedTo != null) s.who(r.assignedTo),
        if (!by && r.result == null && r.calledAt != null) 'No answer',
      ].join(' · '),
      onTap: () => answerSheet(context, r),
      right: RoundButton(
        'phone',
        label: 'Call ${r.name}',
        solid: true,
        onTap: () => startCall(context, r),
      ),
    );
  }
}

/// A list of any length, 50 at a time, so the phone stays quick.
class RunnerList extends StatefulWidget {
  const RunnerList(this.all, {super.key, this.by = false, required this.none});
  final List<Runner> all;
  final bool by;
  final String none;
  @override
  State<RunnerList> createState() => _RunnerListState();
}

class _RunnerListState extends State<RunnerList> {
  int show = 50;
  String find = '';
  @override
  Widget build(BuildContext context) {
    final q = find.trim().toLowerCase(),
        figures = q.replaceAll(RegExp(r'[\s+()-]'), ''),
        number = RegExp(r'^\d+$').hasMatch(figures);
    final l = q.isEmpty
        ? widget.all
        : widget.all
              .where(
                (r) =>
                    r.name.toLowerCase().contains(q) ||
                    number && r.phone.contains(figures),
              )
              .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.all.length > 7 || find.isNotEmpty)
          SearchBox(
            find,
            'Search a name or number',
            (v) => setState(() {
              find = v;
              show = 50;
            }),
          ),
        if (l.isEmpty)
          Empty('medal', q.isEmpty ? widget.none : 'Nobody found')
        else
          Group([
            for (final r in l.take(show))
              RunnerRow(r, key: ValueKey(r.id), by: widget.by),
          ]),
        if (l.length > show)
          TextLink(
            'Show more',
            danger: false,
            onTap: () => setState(() => show += 50),
          ),
      ],
    );
  }
}

// ---------- one person's own calls ----------
class CallsTab extends StatelessWidget {
  const CallsTab({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store,
        ui = context.ui,
        l = mine(s),
        left = toCall(l),
        at = ui.callFilter;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Head('My calls'),
        if (l.isEmpty)
          Empty(
            'medal',
            s.role.leads
                ? 'Give yourself contacts to call'
                : 'No contacts yet. The marathon admin gives them',
          )
        else ...[
          Counts<int>(
            [
              (0, left.length, 'To call'),
              for (final r in CallResult.values)
                (r.index + 1, l.where((x) => x.result == r).length, r.label),
            ],
            at == null ? 0 : at.index + 1,
            (v) => ui.set(
              () => ui.callFilter = v == null || v == 0
                  ? null
                  : CallResult.values[v - 1],
            ),
          ),
          if (s.offline && s.unsent > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: T.sub(
                '${s.unsent} ${s.unsent == 1 ? 'answer is' : 'answers are'} kept on this phone and sent when you are online.',
                color: context.c.mut,
              ),
            ),
          RunnerList(
            at == null ? left : l.where((r) => r.result == at).toList(),
            key: ValueKey(at),
            none: at == null ? 'All called' : 'Nobody here yet',
          ),
        ],
      ],
    );
  }
}

// ---------- the marathon admin ----------
class MarathonTab extends StatelessWidget {
  const MarathonTab({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store,
        all = s.runners,
        free = all
            .where((r) => r.assignedTo == null && r.result == null)
            .length;
    final have = <String, List<Runner>>{for (final p in callers(s)) p.id: []};
    for (final r in all) {
      if (r.assignedTo != null) (have[r.assignedTo!] ??= []).add(r);
    }
    final team = have.entries.toList()
      ..sort((a, b) => s.who(a.key).compareTo(s.who(b.key)));
    team.removeWhere(
      (e) => e.value.isEmpty && s.role.isSuper && e.key == s.me!.id,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Head(
          'Marathon',
          button: RoundButton(
            'plus',
            label: 'Upload Excel or PDF',
            solid: true,
            onTap: () => uploadSheet(context),
          ),
        ),
        if (all.isEmpty)
          Drop(
            'docs',
            'Upload Excel or PDF',
            top: 0,
            onTap: () => uploadSheet(context),
          )
        else ...[
          Counts<CallResult>(
            [
              for (final r in CallResult.values)
                (r, all.where((x) => x.result == r).length, r.label),
            ],
            null,
            (r) => r == null ? null : push(context, ResultPage(r)),
          ),
          Box(
            pad: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                T('$free', size: 34, w: 600, height: 1.05, spacing: -1),
                const SizedBox(height: 2),
                T(
                  'of ${all.length} contacts not given yet',
                  color: context.c.mut,
                ),
                if (free > 0) ...[
                  const SizedBox(height: 14),
                  BigButton(
                    'Give contacts',
                    onTap: () => giveForm(context, free),
                  ),
                ],
              ],
            ),
          ),
        ],
        if (team.isNotEmpty) ...[
          const Section('Team'),
          Group([for (final e in team) _TeamRow(e.key, e.value)]),
        ] else
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
            child: T.sub(
              'The super admin adds the marathon team under Users.',
              color: context.c.mut,
            ),
          ),
        if (free > 0 && free < all.length)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextLink(
              'Delete the contacts not given yet',
              onTap: () => _delete(context, free),
            ),
          ),
        if (all.isNotEmpty)
          TextLink(
            'Delete the whole list',
            onTap: () => _deleteAll(context, all),
          ),
      ],
    );
  }

  Future<void> _deleteAll(BuildContext context, List<Runner> all) async {
    final s = context.read, said = all.where((r) => r.result != null).length;
    final lost = said == 0
        ? ''
        : ' $said ${said == 1 ? 'answer is' : 'answers are'} lost too, also the registered ones.';
    if (await confirm(
      context,
      'Delete all ${all.length} contacts?',
      'Every name and number is deleted from the database, for the whole team.$lost This cannot be undone.',
      'Delete',
    ))
      await attempt(() => s.deleteRunnerList(), ok: 'Deleted');
  }

  Future<void> _delete(BuildContext context, int free) async {
    final s = context.read;
    if (await confirm(
      context,
      'Delete $free contacts?',
      'Only the contacts nobody has yet. This cannot be undone.',
      'Delete',
    ))
      await attempt(() => s.deleteRunners(), ok: 'Deleted');
  }
}

/// Everyone who can be given contacts, the person using the app included.
List<Person> callers(Store s) => [
  for (final p in s.people)
    if (p.active && (p.role.marathonOnly || p.id == s.me?.id)) p,
];

class _TeamRow extends StatelessWidget {
  const _TeamRow(this.id, this.l);
  final String id;
  final List<Runner> l;
  @override
  Widget build(BuildContext context) {
    final s = context.store,
        done = l.where((r) => r.result != null).length,
        name = s.who(id);
    return RowItem(
      lead: Tile(Tint.sky, text: initials(name)),
      title: id == s.me!.id ? '$name (you)' : name,
      sub: l.isEmpty ? 'No contacts yet' : '$done of ${l.length} answered',
      under: l.isEmpty
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Bar(done / l.length, height: 6),
            ),
      right: l.isEmpty ? null : const Ic('ch', size: 18),
      onTap: l.isEmpty ? null : () => push(context, CallerPage(id)),
    );
  }
}

/// What one person has, and taking back what is not answered.
class CallerPage extends StatelessWidget {
  const CallerPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) {
    final s = context.store,
        l = s.runners.where((r) => r.assignedTo == id).toList(),
        left = toCall(l),
        name = s.who(id);
    return PushedPage(
      title: name,
      onRefresh: s.refresh,
      resizeToAvoidBottomInset: false,
      children: [
        Head(name),
        Facts([
          Fact('To call', '${left.length}'),
          for (final r in CallResult.values)
            Fact(r.label, '${l.where((x) => x.result == r).length}'),
        ]),
        const Section('To call'),
        RunnerList(left, none: 'All called'),
        if (left.isNotEmpty)
          TextLink(
            'Take back these ${left.length}',
            onTap: () async {
              if (await confirm(
                context,
                'Take back ${left.length} contacts?',
                'They can then be given to someone else. Answers stay.',
                'Take back',
              ))
                await attempt(() => s.takeBackRunners(id), ok: 'Taken back');
            },
          ),
      ],
    );
  }
}

class ResultPage extends StatelessWidget {
  const ResultPage(this.result, {super.key});
  final CallResult result;
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    return PushedPage(
      title: result.label,
      onRefresh: s.refresh,
      resizeToAvoidBottomInset: false,
      children: [
        Head(result.label),
        RunnerList(
          s.runners.where((r) => r.result == result).toList(),
          by: true,
          none: 'Nobody here yet',
        ),
      ],
    );
  }
}

/// The super admin's way in, from Home.
class MarathonPage extends StatelessWidget {
  const MarathonPage({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store, l = mine(s);
    return PushedPage(
      title: 'Marathon',
      onRefresh: s.refresh,
      children: [
        const MarathonTab(),
        if (l.isNotEmpty) ...[
          const Section('For you'),
          Group([
            RowItem(
              lead: const Tile(Tint.mint, icon: 'phone'),
              title: 'My calls',
              sub: '${toCall(l).length} to call',
              right: const Ic('ch', size: 18),
              onTap: () => push(context, const CallsPage()),
            ),
          ]),
        ],
      ],
    );
  }
}

class CallsPage extends StatelessWidget {
  const CallsPage({super.key});
  @override
  Widget build(BuildContext context) => PushedPage(
    title: 'My calls',
    onRefresh: context.store.refresh,
    resizeToAvoidBottomInset: false,
    children: const [CallsTab()],
  );
}

Future<void> giveForm(BuildContext context, int free) {
  final s = context.read,
      me = s.me!.id,
      l = callers(s)
        ..sort((a, b) => (a.id == me ? 1 : 0) - (b.id == me ? 1 : 0));
  return showForm(
    context,
    title: 'Give contacts',
    button: 'Give',
    fields: [
      Fld(
        'amount',
        'How many? $free left',
        Kind.number,
        value: free < 100 ? free : 100,
        need: true,
      ),
      Fld(
        'person',
        'To whom?',
        Kind.select,
        need: true,
        options: {for (final p in l) p.id: p.id == me ? 'Me' : p.name},
      ),
    ],
    save: (v) async {
      final n = v['amount'] as num;
      if (n != n.roundToDouble())
        throw FieldOops('amount', 'Enter a whole number');
      if (n > free) throw FieldOops('amount', 'Only $free left');
      final got = await s.giveRunners(v['person'], n.toInt());
      return '$got ${got == 1 ? 'contact' : 'contacts'} given to ${v['person'] == me ? 'you' : s.who(v['person'])}';
    },
  );
}

// ---------- the Excel sheet ----------
/// Replaced in tests.
Future<Uint8List?> Function() pickSheetFile = () async {
  try {
    return await (await FilePicker.pickFile(type: FileType.any))?.readAsBytes();
  } finally {
    // The phone makes a copy to read from. It is full of numbers, so it does not stay.
    unawaited(FilePicker.clearTemporaryFiles().catchError((_) {}));
  }
};
Future<List<(Sheet, Columns)>> Function(Uint8List) readSheetFile = (b) =>
    compute(analyse, b);

bool _reading = false;
Future<void> uploadSheet(BuildContext context) async {
  if (_reading) return;
  _reading = true;
  try {
    final b = await pickSheetFile();
    if (b == null) return;
    if (b.length > 20 * 1024 * 1024)
      throw SheetOops('That file is too big. Use one under 20 MB');
    toast('Reading the list');
    final l = await readSheetFile(b);
    hideToast();
    if (context.mounted) unawaited(push(context, SheetPage(l)));
  } on SheetOops catch (e) {
    toast(e.message);
  } catch (_) {
    toast('That file could not be opened');
  } finally {
    _reading = false;
  }
}

/// What was found in the sheet, to check before it is added.
class SheetPage extends StatefulWidget {
  const SheetPage(this.sheets, {super.key});
  final List<(Sheet, Columns)> sheets;
  @override
  State<SheetPage> createState() => _SheetPageState();
}

class _SheetPageState extends State<SheetPage> {
  late final sheets = [...widget.sheets];

  /// One sheet, or all of them together when null.
  late int? one = sheets.length == 1 ? 0 : null;
  late Found found = _find();
  bool busy = false;
  int done = 0;
  Found _find() => contactsIn(one == null ? sheets : [sheets[one!]]);

  String title(int i) {
    final (s, c) = sheets[one!];
    final t = c.titles.elementAtOrNull(i) ?? '',
        x =
            s.rows
                .skip(c.first)
                .map((r) => r.elementAtOrNull(i) ?? '')
                .where((x) => x.isNotEmpty)
                .firstOrNull ??
            '';
    return t.isNotEmpty
        ? t
        : x.isNotEmpty
        ? 'Like “$x”'
        : 'Column ${i + 1}';
  }

  Future<void> choose(bool phone) async {
    final (s, c) = sheets[one!];
    final wide = s.rows.fold(0, (n, r) => r.length > n ? r.length : n);
    final used = [
      for (var i = 0; i < wide; i++)
        if ((c.titles.elementAtOrNull(i) ?? '').isNotEmpty ||
            s.rows
                .skip(c.first)
                .any((r) => (r.elementAtOrNull(i) ?? '').isNotEmpty))
          i,
    ];
    final i = await showSheet<int>(
      context,
      phone ? 'Phone number column' : 'Name column',
      (sheet) => Group([
        for (final i in used)
          RowItem(
            title: title(i),
            big: false,
            right: (phone ? c.phone == i : c.names.contains(i))
                ? const Ic('ok')
                : null,
            onTap: () => Navigator.pop(sheet, i),
          ),
        if (!phone)
          RowItem(
            title: 'No names',
            big: false,
            right: c.names.isEmpty ? const Ic('ok') : null,
            onTap: () => Navigator.pop(sheet, -1),
          ),
      ]),
    );
    if (i == null || !mounted) return;
    setState(() {
      sheets[one!] = (
        s,
        c.change(s, phone: phone ? i : null, name: phone ? null : i),
      );
      found = _find();
    });
  }

  Future<void> add(List<Contact> l) async {
    final s = context.read;
    setState(() {
      busy = true;
      done = 0;
    });
    try {
      final n = await s.addRunners(l, (d) {
        if (mounted) setState(() => done = d);
      });
      if (mounted) Navigator.pop(context);
      toast('$n ${n == 1 ? 'contact' : 'contacts'} added');
    } catch (e) {
      // What was added stays. Trying again adds only the rest.
      toast(oops(e).message);
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final have = {for (final r in context.store.runners) r.phone},
        fresh = found.contacts.where((c) => !have.contains(c.phone)).toList(),
        here = found.contacts.length - fresh.length;
    Widget field(String label, String value, VoidCallback f) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
            child: T(label, size: 16, w: 500),
          ),
          PickBox(value, onTap: busy ? null : f),
        ],
      ),
    );
    return PopScope(
      canPop: !busy,
      child: PushedPage(
        title: 'Check the list',
        bottom: [
          BigButton(
            busy
                ? '$done of ${fresh.length} added'
                : fresh.isEmpty
                ? 'Nothing new to add'
                : 'Add ${fresh.length} ${fresh.length == 1 ? 'contact' : 'contacts'}',
            busy: busy,
            onTap: fresh.isEmpty ? null : () => add(fresh),
          ),
        ],
        children: [
          const Head('Check the list'),
          Facts([
            Fact('New contacts', '${fresh.length}'),
            if (here > 0) Fact('Already in the app', '$here'),
            if (found.twice > 0) Fact('Repeated', '${found.twice}'),
            if (found.bad > 0) Fact('No good number', '${found.bad}'),
          ]),
          const SizedBox(height: 18),
          if (sheets.length > 1)
            field(
              'Sheet',
              one == null
                  ? 'All ${sheets.length} sheets'
                  : sheets[one!].$1.name,
              () async {
                final i = await showSheet<int>(
                  context,
                  'Sheet',
                  (sheet) => Group([
                    RowItem(
                      title: 'All ${sheets.length} sheets',
                      big: false,
                      right: one == null ? const Ic('ok') : null,
                      onTap: () => Navigator.pop(sheet, -1),
                    ),
                    for (final (i, x) in sheets.indexed)
                      RowItem(
                        title: x.$1.name,
                        big: false,
                        right: one == i ? const Ic('ok') : null,
                        onTap: () => Navigator.pop(sheet, i),
                      ),
                  ]),
                );
                if (i == null || !mounted) return;
                setState(() {
                  one = i < 0 ? null : i;
                  found = _find();
                });
              },
            ),
          if (one != null) ...[
            field(
              'Name column',
              sheets[one!].$2.names.isEmpty
                  ? 'No names'
                  : sheets[one!].$2.names.map(title).join(' + '),
              () => choose(false),
            ),
            field(
              'Phone number column',
              title(sheets[one!].$2.phone),
              () => choose(true),
            ),
          ],
          if (found.contacts.isNotEmpty) ...[
            const Section('First few', top: 8),
            Group([
              for (final c in (fresh.isEmpty ? found.contacts : fresh).take(5))
                RowItem(title: c.name, sub: phoneText(c.phone)),
            ]),
          ],
        ],
      ),
    );
  }
}
