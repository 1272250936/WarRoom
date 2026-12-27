import 'package:flutter/material.dart' hide Tab;
import '../data/store.dart';
import '../docs/doc.dart';
import '../ui/kit.dart';
import '../ui/sheet.dart';
import '../ui/theme.dart';
import 'account.dart';
import 'editor.dart';
import 'speak.dart';

const docLook = {DocKind.letter: (Tint.violet, 'pass'), DocKind.mou: (Tint.yellow, 'cup'), DocKind.proposal: (Tint.sky, 'gift'), DocKind.email: (Tint.pink, 'pen')};

class DocRow extends StatelessWidget {
  const DocRow(this.d, {super.key, this.bin = false});
  final Doc d;
  /// Shows a bin instead of the arrow.
  final bool bin;
  @override
  Widget build(BuildContext context) => RowItem(lead: Tile(docLook[d.kind]!.$1, art: docLook[d.kind]!.$2), title: d.title, sub: '${d.kind.tab} · ${d.isFinal ? 'Final' : 'Draft'}', right: bin ? RoundButton('bin', label: 'Delete ${d.title}', fill: context.c.fill, onTap: () => delete(context)) : const Ic('ch', size: 18), onTap: () => push(context, EditorPage(d.id)));

  Future<void> delete(BuildContext context) async {
    final s = context.read, sure = await showSheet<bool>(context, d.isFinal ? 'Delete this document?' : 'Delete this draft?', (sheet) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      T('${d.title}. This cannot be undone.', color: sheet.c.mut),
      const SizedBox(height: 20),
      BigButton('Delete', danger: true, onTap: () => Navigator.pop(sheet, true)),
      const SizedBox(height: 8),
      BigButton('Keep it', quiet: true, onTap: () => Navigator.pop(sheet)),
    ]));
    if (sure == true) await attempt(() => s.deleteDoc(d.id), ok: 'Deleted');
  }
}

class WriterPage extends StatelessWidget {
  const WriterPage({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    return PushedPage(title: 'Write', onRefresh: s.refresh, action: !s.role.isAdmin ? null : RoundButton('sign', label: 'People who sign and letterhead', onTap: () => push(context, const SetupPage())), children: [
      const Head('Write'),
      Group([for (final k in DocKind.of(s.role)) RowItem(lead: Tile(docLook[k]!.$1, art: docLook[k]!.$2), title: k.label, sub: k.hint, right: const Ic('ch', size: 18), onTap: () => openSpeak(context, k))]),
      const Section('Your documents'),
      if (s.docs.isEmpty) const Empty('pen', 'No documents yet') else Group([for (final d in s.docs) DocRow(d, bin: s.role.isSuper)]),
    ]);
  }
}
