import 'package:flutter/material.dart' hide Tab;
import '../bot/bot.dart';
import '../bot/mend.dart';
import '../bot/online.dart';
import '../data/models.dart' show Sponsor;
import '../data/backend.dart';
import '../data/store.dart';
import '../docs/doc.dart';
import '../format.dart' show initials;
import '../docs/give.dart';
import '../speech.dart';
import '../ui/kit.dart';
import '../ui/sheet.dart';
import '../ui/theme.dart';
import '../ui_state.dart';
import 'editor.dart';
import 'signing.dart';
import 'sponsors.dart';
import 'writer.dart';

const _hints = {
  DocKind.letter: ['What', 'Why', 'When', 'Where'], DocKind.mou: ['Brand', 'Partner title', 'They give', 'We give'],
  DocKind.proposal: ['Brand', 'Amount', 'Packages'], DocKind.email: ['Who', 'What you want', 'By when'],
};

/// Opens Speak. Words already spoken for the same document are kept.
Future<void> openSpeak(BuildContext context, DocKind kind, {String? permissionId, String? sponsorId}) {
  final s = context.read, d = ui.draft;
  if (d == null || d.kind != kind || d.permissionId != permissionId || d.from != sponsorId || d.written) {
    final p = s.perm(permissionId);
    ui.draft = Draft(kind, permissionId: permissionId, sponsorId: sponsorId, sigs: defaultSigs(kind, s.activeSigners, s.sponsor(sponsorId)), picks: kind == DocKind.mou ? _promised(s, sponsorId) : null,
      text: p == null ? '' : 'We need permission for ${p.title}, for ${s.eventNames(p)}. ');
  }
  return push(context, const SpeakPage());
}

/// An MOU starts with what the sponsor was already promised in the app.
Map<String, int> _promised(Store s, String? sponsorId) => {for (final d in s.deliverables) if (d.active) if (s.prs.where((r) => sponsorId != null && r.sponsorId == sponsorId && r.name == d.name).length case final n when n > 0) d.id: n};
bool _deal(DocKind k) => k == DocKind.mou || k == DocKind.proposal;

class SpeakPage extends StatefulWidget {
  const SpeakPage({super.key});
  @override
  State<SpeakPage> createState() => _SpeakPageState();
}

class _SpeakPageState extends State<SpeakPage> {
  /// Each Speak page keeps its own, as another can be opened from the list of documents.
  late Draft mine = ui.draft!;
  late final words = TextEditingController(text: mine.text);
  late final mic = Dictation(best: (l) => bestOf(l, [for (final x in _brands) x, for (final e in store.events) e.name]), (t) {
    words.text = join(words.text, mendBrand(mend(t), _brands));
    words.selection = TextSelection.collapsed(offset: words.text.length);
  });
  late final Store store = context.read;
  List<String> get _brands => [if (store.sponsor(mine.sponsorId) case final x?) x.name else for (final x in store.sponsors) x.name];
  /// Changes when a request is stopped, so a late answer is ignored.
  int job = 0;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    words.addListener(() => setState(() {
      ui.draft = mine..text = words.text;
      // Emptied to say something new: that is a new document, not the last one again.
      if (words.text.trim().isEmpty && mine.wrote != '') mine.docId = null;
    }));
    mic.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    job++;
    // Written and not changed since: the next time starts fresh. The document is in the list.
    if (mine.written && identical(ui.draft, mine)) ui.draft = null;
    mic.dispose();
    words.dispose();
    super.dispose();
  }

  void kind(DocKind k) {
    final s = context.read, d = mine;
    if (k == d.kind) return;
    final picks = d.picks.isEmpty && k == DocKind.mou ? _promised(s, d.sponsorId) : d.picks;
    setState(() => mine = ui.draft = Draft(k, permissionId: k == DocKind.letter ? d.permissionId : null, sponsorId: k == DocKind.letter ? null : d.sponsorId, from: d.from, text: words.text, picks: picks, sigs: defaultSigs(k, s.activeSigners, s.sponsor(d.sponsorId))));
  }

  /// Words, or chosen deliverables, are enough to write from.
  bool get ready => words.text.trim().isNotEmpty || _deal(mine.kind) && mine.picks.isNotEmpty;

  Future<void> write() async {
    await mic.stop();
    if (!mounted) return;
    if (mend(words.text) case final t when t != words.text) words.text = t;
    final s = context.read, d = mine, my = ++job, text = words.text.trim(), sponsor = s.sponsor(d.sponsorId);
    if (text.isEmpty && !ready) return;
    FocusScope.of(context).unfocus();
    setState(() => busy = true);
    try {
      // The free online AI writes when it can. Otherwise the bot on the phone does. The bot knows English only, so Hindi and Marathi words are then kept as they were said.
      final known = Known.from(s, permissionId: d.permissionId, sponsorId: d.sponsorId, picks: _deal(d.kind) ? d.picks : const {}, mou: d.kind == DocKind.mou);
      // With choices only, there is nothing for an AI to work out.
      final online = text.isEmpty ? null : await draftOnline(s, d.kind, text, known, permissionId: d.permissionId, sponsorId: d.sponsorId);
      if (my != job || !mounted) return;
      final own = online == null && !Bot.canRead(text);
      final r = online ?? (own ? ownWords(d.kind, text, need: known.need, brand: known.brand, promised: known.promised) : draftHere(d.kind, text, known));
      if ('${r['brand'] ?? ''}'.trim().isEmpty) r['brand'] = sponsor?.name ?? '';
      if (own) addChosen(d.kind, r, known.chosen);
      final old = s.doc(d.docId ?? '');
      // Signatures changed inside the document stay.
      if (old != null && identical(d.sigs, d.signed)) d.sigs = old.sigs;
      final doc = Doc(kind: d.kind, title: titleFor(d.kind, r, sponsor?.name ?? ''), blocks: layout(d.kind, r), sigs: [for (final x in d.sigs) x.ext && x.title.isEmpty ? Sig(label: x.label, name: x.name, title: '${r['brand']}', ext: true) : x]);
      final row = {...doc.body(), 'permission_id': d.permissionId, 'sponsor_id': d.sponsorId};
      final String id;
      if (old != null) {
        await s.change('documents', id = old.id, {...row, 'updated_at': DateTime.now().toUtc().toIso8601String()});
      } else {
        id = await s.add('documents', {'kind': d.kind.name, ...row});
      }
      d.docId = id;
      d.wrote = text;
      d.signed = d.sigs;
      if (my != job || !mounted) return;
      // Speak stays underneath, so back returns to the words.
      push(context, EditorPage(id, ownWords: own, earlier: old));
      if (!own && d.kind == DocKind.proposal && r['packages'] is List && (r['packages'] as List).any((p) => p is Map && p['only'] != true)) toast('The usual points were added. Remove what you will not give');
      if (own) toast('Could not put this in English now, so your own words are in the standard layout');
    } catch (e) {
      if (my == job && mounted) {
        final o = oops(e);
        toast(o.code == 'offline' ? o.message : '${o.message}. Your words are still here');
      }
    } finally {
      if (mounted && my == job) setState(() => busy = false);
    }
  }

  /// The brand from the records, so its name is always spelt right.
  Future<void> brand() async {
    final d = mine, x = await showSheet<Object>(context, 'Which brand?', (sheet) => Column(children: [
      Group([for (final x in store.sponsors) RowItem(lead: Tile(Tint.violet, text: initials(x.name)), title: x.name, right: x.id == d.sponsorId ? const Ic('ok') : null, onTap: () => Navigator.pop(sheet, x))]),
      if (d.sponsorId != null) TextLink('Another brand', onTap: () => Navigator.pop(sheet, 'none')),
    ]));
    if (x == null || !mounted || d != mine) return;
    final to = x is Sponsor ? x : null;
    if (to?.id == d.sponsorId) return;
    setState(() => mine = ui.draft = Draft(d.kind, sponsorId: to?.id, from: d.from, text: words.text, picks: {if (d.kind == DocKind.mou) ..._promised(store, to?.id), ...d.picks},
      sigs: [for (final g in d.sigs) g.ext ? Sig(label: g.label, name: to?.contact ?? '', title: to?.name ?? '', ext: true) : g]));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final d = mine;
    final on = mic.state != Mic.idle, top = MediaQuery.paddingOf(context).top;
    return PushedPage(
      title: 'Speak', header: true, action: RoundButton('docs', label: 'Your documents', onTap: () => push(context, const WriterPage())),
      bottom: busy ? [Flexible(flex: 2, fit: FlexFit.tight, child: BigButton('Stop', quiet: true, onTap: () => setState(() {
        job++;
        busy = false;
      }))), const Flexible(flex: 3, fit: FlexFit.tight, child: BigButton('Writing…', busy: true))] : [BigButton('Write it', onTap: ready ? write : null)],
      children: [
        Container(
          margin: const EdgeInsets.only(bottom: 16), padding: EdgeInsets.fromLTRB(16, top + 66, 16, 24), decoration: const BoxDecoration(color: Pal.violet, borderRadius: BorderRadius.vertical(bottom: Radius.circular(38))),
          child: DefaultTextStyle.merge(style: const TextStyle(color: Pal.onViolet), child: Column(children: [
            Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [for (final k in DocKind.of(s.role)) Tap(selected: k == d.kind, onTap: busy ? null : () => kind(k), child: Container(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 12), decoration: BoxDecoration(color: k == d.kind ? Pal.onViolet : Colors.white.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(22)), child: T(k.tab, size: 15, w: 500, color: k == d.kind ? Colors.white : Pal.onViolet)))]),
            const SizedBox(height: 22),
            Tap(label: on ? 'Stop' : 'Start speaking', scale: 0.94, onTap: busy ? null : () => mic.toggle(ui.language), child: _Ripple(on: mic.state == Mic.listening, child: Container(width: 128, height: 128, alignment: Alignment.center, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
              child: on ? Container(width: 34, height: 34, decoration: BoxDecoration(color: Pal.record, borderRadius: BorderRadius.circular(9))) : const Art('mic', height: 90)))),
            const SizedBox(height: 12),
            Semantics(liveRegion: true, child: T(const {Mic.idle: 'Tap and speak', Mic.starting: 'Getting ready…', Mic.listening: 'Listening…', Mic.finishing: 'One moment…'}[mic.state]!, size: 21, w: 600)),
          ]))),
        Wrap(spacing: 7, runSpacing: 7, children: [for (final h in _hints[d.kind]!) Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: context.c.fill, borderRadius: BorderRadius.circular(16)), child: T(h, size: 15))]),
        const SizedBox(height: 12),
        Box(radius: 26, pad: const EdgeInsets.fromLTRB(18, 14, 18, 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Semantics(label: 'What you said', child: TextField(controller: words, enabled: !busy, minLines: 4, maxLines: 9, textCapitalization: TextCapitalization.sentences, style: TextStyle(fontSize: 18, height: 1.35, color: context.c.ink), decoration: InputDecoration.collapsed(hintText: 'Or type here', hintStyle: TextStyle(color: context.c.mut)))),
          if (mic.hearing.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: ExcludeSemantics(child: T(mic.hearing, color: context.c.mut))),
        ])),
        const SizedBox(height: 12),
        Segments(languages, ui.language, (v) {
          mic.stop();
          setState(() => ui.language = v);
        }),
        if (_deal(d.kind)) ...[
          if (s.sponsors.isNotEmpty) ...[
            const Section('Brand', top: 8),
            Group([RowItem(lead: const Tile(Tint.yellow, icon: 'hand'), title: s.sponsor(d.sponsorId)?.name ?? 'Choose the brand', right: const Ic('ch', size: 18), onTap: busy ? null : brand)]),
          ],
          const Section('We give'),
          if (d.picks.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: [for (final x in s.deliverables.where((x) => d.picks.containsKey(x.id))) PickChip(x, d.picks[x.id]!, 0, busy ? (_, _) {} : (id, by) => setState(() => pick(d.picks, id, by)))]),
          Drop('plus', 'Choose deliverables', top: d.picks.isEmpty ? 0 : 12, onTap: busy ? null : () async {
            await mic.stop();
            if (!context.mounted) return;
            await push(context, ChoosePage(d.picks));
            if (mounted) setState(() {});
          }),
        ],
        if (d.kind != DocKind.proposal) ...[
          Section('Who signs', top: _deal(d.kind) ? 22 : 8),
          Container(padding: const EdgeInsets.symmetric(horizontal: 14), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24)), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (d.sigs.isNotEmpty) SigTable(d.sigs, (i) async {
              final l = await changeSig(context, d.sigs, i, headings: d.kind == DocKind.letter);
              if (l != null && mounted) setState(() => d.sigs = l);
            }) else const SizedBox(height: 14),
            if (d.sigs.length < (d.kind == DocKind.email ? 1 : maxSigs)) AddColumn(() => setState(() => d.sigs = addColumn(d.sigs, d.kind))),
          ])),
        ],
      ]);
  }
}

/// The deliverables for one MOU or proposal. They go into the document, not to the PR team.
class ChoosePage extends StatefulWidget {
  const ChoosePage(this.picks, {super.key});
  final Map<String, int> picks;
  @override
  State<ChoosePage> createState() => _ChoosePageState();
}

class _ChoosePageState extends State<ChoosePage> {
  @override
  Widget build(BuildContext context) {
    final n = widget.picks.values.fold(0, (a, b) => a + b);
    return PushedPage(title: 'Deliverables', bottom: [BigButton(n == 0 ? 'Done' : 'Done, $n chosen', onTap: () => Navigator.pop(context))],
      children: pickList(context, 'What do we give?', widget.picks, (d, by) {
        if (mounted) setState(() => pick(widget.picks, d, by));
      }));
  }
}

/// Rings that spread while the phone is listening. Still when the phone asks for less motion.
class _Ripple extends StatefulWidget {
  const _Ripple({required this.on, required this.child});
  final bool on;
  final Widget child;
  @override
  State<_Ripple> createState() => _RippleState();
}

class _RippleState extends State<_Ripple> with SingleTickerProviderStateMixin {
  late final a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    run();
  }

  @override
  void didUpdateWidget(_Ripple old) {
    super.didUpdateWidget(old);
    run();
  }

  void run() => widget.on && !MediaQuery.disableAnimationsOf(context) ? (a.isAnimating ? null : a.repeat()) : a.reset();
  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _Rings(a, widget.on), child: widget.child);
}

class _Rings extends CustomPainter {
  _Rings(this.a, this.on) : super(repaint: a);
  final Animation<double> a;
  final bool on;
  @override
  void paint(Canvas canvas, Size s) {
    if (!on) return;
    for (final d in const [0.0, 0.5]) {
      final v = (a.value + d) % 1;
      canvas.drawCircle(s.center(Offset.zero), s.width / 2 * (1 + 0.5 * v), Paint()..color = Colors.white.withValues(alpha: 1 - v)..style = PaintingStyle.stroke..strokeWidth = 3);
    }
  }

  @override
  bool shouldRepaint(_Rings old) => old.on != on;
}
