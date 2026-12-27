import 'package:flutter/material.dart' hide Tab;
import '../data/models.dart';
import '../data/store.dart';
import '../docs/doc.dart';
import '../format.dart';
import '../ui/kit.dart';
import '../ui/sheet.dart';
import '../ui/theme.dart';

const _serif = 'Tinos', _ink = Color(0xFF111111);

/// The real signature table. Tap a box to change the person. The space above each name stays empty.
class SigTable extends StatelessWidget {
  const SigTable(this.sigs, this.onTap, {super.key});
  final List<Sig> sigs;
  final void Function(int) onTap;
  int get _across => sigs.length < sigsAcross ? sigs.length : sigsAcross;
  /// Text gets smaller only when the longest word would not fit its column.
  double _fit(BuildContext context, double width) {
    var longest = 1.0;
    for (final s in sigs) {
      for (final (t, size, w) in [(s.name, 14.0, FontWeight.w700), (s.title, 13.0, FontWeight.w400), (s.org, 13.0, FontWeight.w400)]) {
        for (final word in t.split(RegExp(r'\s+'))) {
          final p = TextPainter(text: TextSpan(text: word, style: TextStyle(fontFamily: _serif, fontSize: size, fontWeight: w, letterSpacing: 0)), textDirection: TextDirection.ltr, textScaler: MediaQuery.textScalerOf(context))..layout();
          if (p.width > longest) longest = p.width;
          p.dispose();
        }
      }
    }
    return ((width / _across - 13) / longest).clamp(0.6, 1.0);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) => _table(context, _fit(context, box.maxWidth)));

  Widget _table(BuildContext context, double small) {
    final labels = sigs.any((s) => s.label.isNotEmpty), al = labels ? TextAlign.left : TextAlign.center;
    Widget line(String t, double size, {FontWeight w = FontWeight.w400, Color c = _ink}) => Text(t, textAlign: al, style: TextStyle(fontFamily: _serif, fontSize: size * small, height: 1.22, letterSpacing: 0, fontWeight: w, color: c));
    return Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [for (final (n, row) in sigLines(sigs).indexed) FractionallySizedBox(widthFactor: row.length / _across, child: Container(
      decoration: BoxDecoration(border: Border.all(color: _ink)),
      child: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final (k, s) in row.indexed) Expanded(child: Tap(
        label: '${s.label.isEmpty ? '' : '${s.label}: '}${s.name.isEmpty ? 'Choose who signs' : s.name}. Change', onTap: () => onTap(n * sigsAcross + k),
        child: Container(
          decoration: BoxDecoration(border: k == 0 ? null : const Border(left: BorderSide(color: _ink))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (labels) Container(height: MediaQuery.textScalerOf(context).scale(13.5 * small) * 1.22 + 10, padding: const EdgeInsets.fromLTRB(6, 4, 4, 4), decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _ink))), child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: line(s.label, 13.5, w: FontWeight.w700))),
            const SizedBox(height: 44),
            Padding(padding: const EdgeInsets.fromLTRB(6, 0, 4, 8), child: Column(crossAxisAlignment: labels ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
              line(s.name.isNotEmpty ? s.name : s.ext ? 'Sponsor name' : 'Choose', 14, w: FontWeight.w700, c: s.name.isEmpty ? const Color(0xFF5438D8) : _ink), if (s.title.isNotEmpty) line(s.title, 13), if (s.org.isNotEmpty) line(s.org, 13),
            ])),
          ]))))]))))]));
  }
}

/// The words that can stand above a column in a permission letter.
const sigHeadings = ['Reviewed by', 'Approved by'];

/// Changes one box: its person, and with [headings] the words above it. Gives back the new list, or nothing if it was closed.
Future<List<Sig>?> changeSig(BuildContext context, List<Sig> sigs, int i, {required bool headings}) async {
  final old = sigs[i], store = context.read;
  List<Sig> put(Sig s) => [...sigs]..[i] = s;
  if (old.ext) {
    List<Sig>? out;
    await showForm(context, title: 'Signs for the sponsor', fields: [Fld('n', 'Name', Kind.text, value: old.name), Fld('t', 'Company', Kind.text, value: old.title)], save: (v) async {
      out = put(Sig(label: old.label, name: v['n'], title: v['t'], ext: true));
      return '';
    }, extra: (context) => [TextLink(sigs.length > 1 ? 'Remove this column' : 'Leave this signature out', onTap: () {
      out = [...sigs]..removeAt(i);
      Navigator.pop(context);
    })]);
    return out;
  }
  var label = old.label;
  final pick = await showSheet<Object>(context, 'Who signs?', (context) => StatefulBuilder(builder: (context, again) => Column(children: [
    const SizedBox(height: 8),
    // The sheet stays open, so the heading and the person can be chosen together.
    if (headings) Segments({for (final h in sigHeadings) h: h}, label, (v) => again(() => label = v)),
    Group([
      for (final p in store.activeSigners) RowItem(lead: Tile(Tint.violet, text: initials(p.name)), title: p.name, sub: '${p.title}, ${p.org}', right: p.id == old.signer ? const Ic('ok') : null, onTap: () => Navigator.pop(context, p)),
      if (store.role.isSuper) RowItem(lead: const Tile(Tint.grey, icon: 'plus'), title: 'Someone new', onTap: () => Navigator.pop(context, 'new')),
    ]),
    TextLink(sigs.length > 1 ? 'Remove this column' : 'Leave this signature out', onTap: () => Navigator.pop(context, 'out')),
  ])));
  if (pick is Signer) return put(Sig.of(pick, label));
  if (pick == 'out') return [...sigs]..removeAt(i);
  if (pick == 'new' && context.mounted) {
    final p = await signerForm(context);
    return p == null ? null : put(Sig.of(p, label));
  }
  return label == old.label ? null : put(old.withLabel(label));
}

/// Three lines of columns.
const maxSigs = 3 * sigsAcross;

/// Adds an empty column at the end. Tapping it then chooses the person.
List<Sig> addColumn(List<Sig> sigs, DocKind kind) => [...sigs, Sig(label: kind == DocKind.letter ? 'Approved by' : '')];

/// Sits right under the table, on the white page. It is not part of the document.
class AddColumn extends StatelessWidget {
  const AddColumn(this.onTap, {super.key});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Center(child: Tap(onTap: onTap, child: Container(
    margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.fromLTRB(12, 10, 16, 10), decoration: BoxDecoration(color: Pal.violet, borderRadius: BorderRadius.circular(22)),
    child: const Row(mainAxisSize: MainAxisSize.min, children: [Ic('plus', size: 18, color: Pal.onViolet), SizedBox(width: 7), Flexible(child: T('Add a column', size: 16, w: 500, color: Pal.onViolet))]))));
}

/// For the super admin only. Admins choose from the list.
Future<Signer?> signerForm(BuildContext context, [Signer? p]) async {
  final s = context.read;
  Signer? out;
  await showForm(context, title: p == null ? 'Add a person' : 'Edit person', fields: [
    Fld('name', 'Name, with title such as Dr.', Kind.text, value: p?.name, need: true), Fld('title', 'Position', Kind.text, value: p?.title, need: true), Fld('org', 'Aarohan, MIT-WPU or department', Kind.text, value: p?.org ?? 'Aarohan', need: true),
  ], save: (v) async {
    var id = p?.id;
    id == null ? id = await s.add('signers', v) : await s.change('signers', id, v);
    out = s.signers.firstWhere((x) => x.id == id);
    return 'Person saved';
  }, extra: p == null ? null : (context) => [TextLink('Remove from this list', onTap: () {
    Navigator.pop(context);
    attempt(() => s.change('signers', p.id, {'active': false}), ok: 'Removed from the list', undo: () => s.change('signers', p.id, {'active': true}));
  })]);
  return out;
}
