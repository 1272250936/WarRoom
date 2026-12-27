import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' hide Tab;
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../bot/bot.dart';
import '../bot/mend.dart';
import '../bot/online.dart';
import '../data/backend.dart';
import '../data/store.dart';
import '../docs/doc.dart';
import '../docs/export_docx.dart';
import '../docs/export_pdf.dart';
import '../docs/rich.dart';
import '../letterhead.dart';
import '../speech.dart';
import '../ui/kit.dart';
import '../ui/sheet.dart';
import '../ui/theme.dart';
import '../ui_state.dart';
import 'cards.dart' show ready;
import 'signing.dart';

/// One line on the page while it is being edited.
class _Line {
  _Line(this.block) {
    if (block.isText) text = RichText0(block.x);
    if (block.t == 'tbl') cells = [for (final r in [block.cols, ...block.rows]) [for (final c in r) RichText0(c, solo: true)]];
  }
  Block block;
  RichText0? text;
  List<List<RichText0>> cells = const [];
  final focus = FocusNode();
  final key = GlobalKey();
  bool green = false;

  Iterable<RichText0> get fields => text != null ? [text!] : cells.expand((r) => r);
  Block get now => text != null ? block.copy(x: text!.marked) : block.t == 'tbl' ? Block.table([for (final c in cells.first) c.marked], [for (final r in cells.skip(1)) [for (final c in r) c.marked]]) : block;
  void dispose() {
    for (final f in fields) {
      f.dispose();
    }
    focus.dispose();
  }
}

class EditorPage extends StatefulWidget {
  const EditorPage(this.id, {super.key, this.ownWords = false, this.earlier});
  /// What was here before it was written again. Undo brings it back.
  final Doc? earlier;
  final String id;
  /// The document was laid out from the person's own words.
  final bool ownWords;
  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> with WidgetsBindingObserver {
  late final Store store = context.read;
  late final Doc first = store.doc(widget.id)!;
  late List<_Line> lines = [for (final b in first.blocks) _line(b)];
  late List<Sig> sigs = first.sigs;
  late bool isFinal = first.isFinal;
  final undo = <String>[], redo = <String>[];
  final ask = TextEditingController(), scroll = ScrollController(), askFocus = FocusNode();
  late final mic = Dictation((t) => ask.text = join(ask.text, mend(t)));
  Uint8List? page;
  _Line? at;
  Timer? _later, _green;
  DateTime _typed = DateTime(2000);
  bool busy = false, dirty = false, saving = false, unsaved = false;
  int gapAt = -1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.earlier case final d?) undo.add(jsonEncode([[for (final b in d.blocks) b.toJson()], [for (final s in d.sigs) s.toJson()]]));
    mic.addListener(() => setState(() {}));
    Letterhead.get(store).then((p) => mounted ? setState(() => page = p) : null);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) unawaited(save());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _later?.cancel();
    _green?.cancel();
    if (dirty) unawaited(save());
    mic.dispose();
    for (final l in lines) {
      l.dispose();
    }
    ask.dispose();
    askFocus.dispose();
    scroll.dispose();
    super.dispose();
  }

  _Line _line(Block b) {
    final l = _Line(b);
    for (final f in l.fields) {
      f.onFirst = () => _before(l);
      f.onEdit = _changed;
    }
    l.text?.onSplit = (before, after) => _split(l, after);
    l.text?.onErase = () => _remove(l);
    l.focus.addListener(() {
      if (l.focus.hasFocus) at = l;
    });
    return l;
  }

  Doc get doc => Doc(id: widget.id, kind: first.kind, title: first.title, blocks: [for (final l in lines) l.now], sigs: sigs, isFinal: isFinal);

  // ---------- saving, undo ----------
  Future<void> save() async {
    _later?.cancel();
    if (saving || !dirty) return;
    saving = true;
    dirty = false;
    try {
      await store.change('documents', widget.id, {...doc.body(), 'updated_at': DateTime.now().toUtc().toIso8601String()});
      unsaved = false;
    } catch (e) {
      dirty = true;
      if (!unsaved) toast('Not saved yet. ${oops(e).message}');
      unsaved = true;
    }
    saving = false;
    if (!mounted) return;
    setState(() {});
    if (dirty) _later = Timer(Duration(seconds: unsaved ? 10 : 1), save);
  }

  void _changed() {
    dirty = true;
    if (isFinal) isFinal = false;
    setState(() {});
    _later?.cancel();
    _later = Timer(const Duration(milliseconds: 900), save);
  }

  String _snap() => jsonEncode([[for (final l in lines) l.now.toJson()], [for (final s in sigs) s.toJson()]]);
  void _mark() {
    final s = _snap();
    if (undo.isEmpty || undo.last != s) undo.add(s);
    if (undo.length > 60) undo.removeAt(0);
    redo.clear();
  }

  /// Typing without a pause is one step for undo.
  void _before(_Line l) {
    final t = DateTime.now();
    if (t.difference(_typed).inMilliseconds > 1400 || at != l) _mark();
    _typed = t;
  }

  void _put(List<Block> blocks, List<Sig> s, [Set<int> green = const {}]) {
    final old = lines;
    lines = [for (final b in blocks) _line(b)];
    for (final i in green) {
      lines[i].green = true;
    }
    sigs = s;
    at = null;
    _changed();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final l in old) {
        l.dispose();
      }
    });
  }

  void _step(List<String> from, List<String> to) {
    if (from.isEmpty) return;
    to.add(_snap());
    final j = jsonDecode(from.removeLast()) as List;
    _put([for (final b in j[0]) Block.fromJson(b)], [for (final s in j[1]) Sig.fromJson(s)]);
    _typed = DateTime(2000);
  }

  // ---------- lines ----------
  void _focus(_Line l, {int? caret}) => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    l.focus.requestFocus();
    if (caret != null) l.text?.selection = TextSelection.collapsed(offset: caret);
  });

  void _split(_Line l, String after) {
    final t = l.block.t, n = _line(Block(const ['b', 'c', 'n'].contains(t) ? t : const ['h', 's'].contains(t) ? 'b' : 'p', after, l.block.lock));
    n.text!.selection = const TextSelection.collapsed(offset: 1);
    lines.insert(lines.indexOf(l) + 1, n);
    _changed();
    _focus(n, caret: 1);
  }

  void _remove(_Line l) {
    final i = lines.indexOf(l);
    if (i < 0) return;
    _mark();
    lines.removeAt(i);
    at = null;
    _changed();
    final near = lines.take(i).toList().reversed.where((x) => x.text != null).firstOrNull ?? lines.where((x) => x.text != null).firstOrNull;
    if (near != null) _focus(near, caret: near.text!.text.length);
    WidgetsBinding.instance.addPostFrameCallback((_) => l.dispose());
  }

  void _newLine() {
    _mark();
    final last = lines.lastIndexWhere((l) => l.text != null), i = at != null ? lines.indexOf(at!) : last, t = i >= 0 ? lines[i].block.t : 'p';
    final n = _line(Block(const ['b', 'c', 'n'].contains(t) ? t : 'p'));
    lines.insert(i + 1, n);
    _changed();
    _focus(n, caret: 1);
  }

  bool _picked() {
    if (at?.text != null && lines.contains(at)) return true;
    toast('Tap a line first');
    return false;
  }

  void _kind(String t) {
    if (!_picked()) return;
    _mark();
    final l = at!;
    l.block = Block(l.block.t == t ? 'p' : t, l.block.x, l.block.lock);
    _changed();
  }

  void _nextGap() {
    final all = [for (final l in lines) for (final f in l.fields) for (var i = 0; f.gap(i) != null; i++) (l, f, i)];
    if (all.isEmpty) return;
    gapAt = (gapAt + 1) % all.length;
    final (l, f, i) = all[gapAt];
    if (f == l.text) l.focus.requestFocus();
    f.selection = f.gap(i)!;
    _show(l);
  }

  void _show(_Line l) => WidgetsBinding.instance.addPostFrameCallback((_) {
    final c = l.key.currentContext;
    if (c != null && c.mounted) Scrollable.ensureVisible(c, alignment: 0.35, duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(c) ? 0 : 300));
  });

  // ---------- "Add or change anything" ----------
  Future<void> change() async {
    await mic.stop();
    final q = ask.text.trim();
    if (!mounted || busy) return;
    if (q.isEmpty) return askFocus.requestFocus();
    FocusScope.of(context).unfocus();
    final before = [for (final l in lines) l.now], known = Known.from(store, permissionId: first.permissionId, sponsorId: first.sponsorId);
    // Simple changes are made on the phone at once. Anything else goes to the free online AI.
    List? edits = Bot.it.change(first.kind, before, q, known);
    if (edits == null) {
      setState(() => busy = true);
      edits = await changeOnline(store, first.kind, before, q, known, permissionId: first.permissionId, sponsorId: first.sponsorId);
      if (!mounted) return;
      setState(() => busy = false);
      final same = lines.length == before.length && lines.indexed.every((l) => jsonEncode(l.$2.now.toJson()) == jsonEncode(before[l.$1].toJson()));
      if (!same) return toast('You changed the document meanwhile. Try again');
    }
    if (edits == null) return toast('Try words like: change 5 February to 6 February, add…, or remove…');
    final (out, green) = applyEdits(before, inPlace(first.kind, before, edits));
    if (green.isEmpty && out.length == before.length) return toast('Nothing needed to change');
    _mark();
    _put(out, sigs, green);
    ask.clear();
    toast('Changed');
    if (green.isNotEmpty) _show(lines[green.first]);
    _green?.cancel();
    _green = Timer(const Duration(seconds: 4), () {
      for (final l in lines) {
        l.green = false;
      }
      if (mounted) setState(() {});
    });
  }

  // ---------- export ----------
  Future<void> export() async {
    FocusScope.of(context).unfocus();
    final was = [for (final l in lines) l.now], right = rightTerms(was);
    if (!identical(was, right)) {
      _mark();
      _put(right, sigs);
      toast('Terms changed to match what the sponsor gives');
    }
    unawaited(save());
    await showSheet(context, 'Export', (sheet) => StatefulBuilder(builder: (sheet, again) {
      final d = doc, n = gapCount(d.blocks);
      Widget card(String icon, String title, String sub, VoidCallback f, {bool on = false}) => Expanded(child: Tap(selected: on, onTap: f, child: Container(
        constraints: BoxConstraints(minHeight: sub.isEmpty ? 96 : 132), padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: on ? sheet.c.tile(Tint.mint) : sheet.c.card, borderRadius: BorderRadius.circular(26)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Ic(icon), const SizedBox(height: 12), Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T(title, size: 22, w: 600, height: 1.15), if (sub.isNotEmpty) T.sub(sub)])]))));
      Widget pair(Widget a, Widget b) => IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, const SizedBox(width: 12), b]));
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (n > 0) Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 8), child: T('$n yellow ${n == 1 ? 'part is' : 'parts are'} still empty.', size: 16, color: sheet.c.mut)),
        pair(card('perm', 'Word', 'Opens in Google Docs too', () => _file(sheet, 'docx')), card('docs', 'PDF', 'Ready to print', () => _file(sheet, 'pdf'))),
        const SizedBox(height: 12),
        pair(card('link', 'Copy text', '', () {
          Navigator.pop(sheet);
          copyText(plainText(d));
        }), card('ok', isFinal ? 'Final' : 'Mark final', '', on: isFinal, () {
          if (!isFinal && n > 0) return toast('Fill in the yellow parts first');
          if (!isFinal && sigs.any((s) => s.name.isEmpty)) return toast('Choose a name for every signature');
          final to = !isFinal;
          _changed();
          setState(() => isFinal = to);
          again(() {});
        })),
      ]);
    }));
  }

  Future<void> _file(BuildContext sheet, String ext) async {
    final box = sheet.findRenderObject() as RenderBox?, from = box == null ? null : box.localToGlobal(Offset.zero) & box.size, d = doc;
    Navigator.pop(sheet);
    if (ext == 'pdf' && RegExp(r'[\u0900-\u097F]').hasMatch(plainText(d))) return toast('Hindi and Marathi letters cannot go in the PDF. Use Word');
    toast(ext == 'pdf' ? 'Making the PDF…' : 'Making the Word file…');
    try {
      final paper = await Letterhead.get(store);
      final bytes = ext == 'docx' ? toDocx(d, letterhead: paper) : await toPdf(d, letterhead: paper, regular: await rootBundle.load('assets/fonts/Tinos_400Regular.ttf'), bold: await rootBundle.load('assets/fonts/Tinos_700Bold.ttf'));
      final name = d.title.replaceAll(RegExp(r'[^\p{L}\p{N} ]', unicode: true), '').trim(), file = '${name.isEmpty ? d.kind.tab : name.substring(0, name.length > 60 ? 60 : name.length)}.$ext', type = ext == 'pdf' ? 'application/pdf' : 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      if (kIsWeb) {
        hideToast();
        if (!mounted) return;
        return await ready(context, ext == 'pdf' ? 'The PDF is ready' : 'The Word file is ready', 'Save or share', () => SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, name: file, mimeType: type)], fileNameOverrides: [file])));
      }
      final dir = Directory('${(await getTemporaryDirectory()).path}/export');
      // Only the latest export stays on the phone.
      if (await dir.exists()) await dir.delete(recursive: true);
      await dir.create();
      final f = File('${dir.path}/$file');
      await f.writeAsBytes(bytes);
      hideToast();
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path, mimeType: type)], sharePositionOrigin: from));
    } catch (_) {
      toast(ext == 'pdf' ? 'The PDF could not be made. Try Word' : 'The Word file could not be made. Try PDF');
    }
  }

  Future<void> _sig(int i) async {
    final l = await changeSig(context, sigs, i, headings: first.kind == DocKind.letter);
    if (l == null || !mounted) return;
    _mark();
    sigs = l;
    _changed();
  }

  void _addColumn() {
    _mark();
    sigs = addColumn(sigs, first.kind);
    _changed();
  }

  // ---------- the page ----------
  @override
  Widget build(BuildContext context) {
    final n = gapCount([for (final l in lines) l.now]), email = first.kind == DocKind.email;
    Widget chip(String t, {Color? color, VoidCallback? f}) => Tap(min: f == null ? 0 : 44, onTap: f, child: Center(widthFactor: 1, heightFactor: 1, child: Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), decoration: BoxDecoration(color: color ?? context.c.card, borderRadius: BorderRadius.circular(18)), child: T(t, size: 16, w: 500, color: color == null ? null : Pal.onViolet))));
    return PushedPage(
      title: first.title, controller: scroll, action: RoundButton('out2', label: 'Export', text: 'Export', solid: true, onTap: export), dock: _dock(),
      children: [
        Wrap(spacing: 7, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [chip(unsaved ? 'Not saved' : isFinal ? 'Final' : 'Draft'), if (n > 0) chip('$n to fill in', color: Tint.yellow.color, f: _nextGap), if (widget.ownWords) chip('Your own words')]),
        const SizedBox(height: 12),
        Container(
          clipBehavior: Clip.antiAlias, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), boxShadow: const [BoxShadow(color: Color(0x21281E50), blurRadius: 26, offset: Offset(0, 5))]),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _paper(Alignment.topCenter, 1406 / 290),
            Padding(padding: const EdgeInsets.fromLTRB(18, 4, 18, 10), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final l in lines) KeyedSubtree(key: l.key, child: switch (l.block.t) {
                'sig' => email ? _bye() : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [if (sigs.isNotEmpty) SigTable(sigs, _sig), if (sigs.length < maxSigs) AddColumn(_addColumn)]),
                'page' => Padding(padding: const EdgeInsets.symmetric(vertical: 18), child: Container(height: 2, color: const Color(0xFFCFCBD8))),
                'tbl' => _table(l), _ => _text(l),
              }),
            ])),
            _paper(Alignment.bottomCenter, 1406 / 230),
          ])),
        if (email && sigs.isEmpty) Drop('sign', 'Add a signature', onTap: () {
          _addColumn();
          _sig(0);
        }),
      ]);
  }

  Widget _paper(Alignment a, double ratio) => AspectRatio(aspectRatio: ratio, child: page == null ? null : ClipRect(child: Image.memory(page!, fit: BoxFit.fitWidth, alignment: a, cacheWidth: 1100, gaplessPlayback: true, excludeFromSemantics: true)));

  Widget _bye() => sigs.isEmpty ? const SizedBox() : Tap(label: 'Warm regards, ${sigs.first.name}. Change', onTap: () => _sig(0), child: Padding(padding: const EdgeInsets.fromLTRB(3, 6, 3, 10), child: Text.rich(TextSpan(children: [
    const TextSpan(text: 'Warm regards,\n'), TextSpan(text: sigs.first.name, style: const TextStyle(fontWeight: FontWeight.w700)), for (final x in [sigs.first.title, sigs.first.org]) if (x.isNotEmpty) TextSpan(text: '\n$x')]), style: _style())));

  static TextStyle _style({double size = 15, bool bold = false, bool under = false, double height = 1.42}) => TextStyle(fontFamily: 'Tinos', fontSize: size, height: height, color: const Color(0xFF111111), decorationColor: const Color(0xFF111111), fontWeight: bold ? FontWeight.w700 : FontWeight.w400, decoration: under ? TextDecoration.underline : null);

  Widget _field(RichText0 c, TextStyle s, {FocusNode? focus, TextAlign align = TextAlign.left}) => TextField(
    controller: c, focusNode: focus, maxLines: null, textAlign: align, style: s, keyboardType: TextInputType.multiline, textInputAction: TextInputAction.newline, textCapitalization: TextCapitalization.sentences, scrollPadding: const EdgeInsets.only(top: 90, bottom: 190), cursorColor: Pal.accent,
    decoration: const InputDecoration(isCollapsed: true, border: InputBorder.none, contentPadding: EdgeInsets.symmetric(horizontal: 3, vertical: 2)));

  Widget _text(_Line l) {
    final t = l.block.t;
    final (style, before, after, indent, mark, align) = switch (t) {
      'ttl' => (_style(size: 20, bold: true, under: true, height: 1.25), 4.0, 8.0, 0.0, '', TextAlign.center),
      'dr' => (_style(size: 13.5), 0.0, 6.0, 0.0, '', TextAlign.right),
      'sub' => (_style(bold: true), 0.0, 6.0, 0.0, '', TextAlign.left),
      'h' => (_style(size: 16.5, bold: true, under: true, height: 1.25), 14.0, 6.0, 20.0, 'h', TextAlign.left),
      's' => (_style(bold: true, under: true, height: 1.25), 8.0, 4.0, 20.0, 's', TextAlign.left),
      'b' => (_style(), 0.0, 2.0, 26.0, 'b', TextAlign.left),
      'c' => (_style(size: 13.5, height: 1.35), 0.0, 2.0, 26.0, 'b', TextAlign.left),
      'n' => (_style(size: 13.5, height: 1.35), 0.0, 5.0, 0.0, '', TextAlign.left),
      _ => (_style(), 0.0, 6.0, 0.0, '', TextAlign.left),
    };
    final field = _field(l.text!, style, focus: l.focus, align: align);
    return AnimatedContainer(
      duration: Duration(milliseconds: l.green ? 0 : 700), margin: EdgeInsets.only(top: before, bottom: after), decoration: BoxDecoration(color: l.green ? Tint.mint.color : Tint.mint.color.withValues(alpha: 0), borderRadius: BorderRadius.circular(5)),
      child: mark.isEmpty ? field : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(width: indent, height: MediaQuery.textScalerOf(context).scale(style.fontSize!) * style.height! + 4, child: CustomPaint(painter: _MarkPaint(mark))), Expanded(child: field)]));
  }

  Widget _table(_Line l) => Padding(padding: const EdgeInsets.only(bottom: 12), child: Table(
    border: TableBorder.all(color: const Color(0xFF111111)),
    columnWidths: {if (l.cells.first.length > 1 && RegExp(r'^(sr|no|#)', caseSensitive: false).hasMatch(l.cells.first.first.words)) 0: const FixedColumnWidth(58)},
    children: [for (final (i, r) in l.cells.indexed) TableRow(children: [for (var k = 0; k < l.cells.first.length; k++) k < r.length ? Padding(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3), child: _field(r[k], _style(bold: i == 0))) : const SizedBox()])]));

  Widget _dock() {
    Widget tool(String label, Widget w, VoidCallback? f) => Expanded(child: Tap(label: label, onTap: f, child: Opacity(opacity: f == null ? 0.3 : 1, child: SizedBox(height: 46, child: Center(child: w)))));
    Widget icon(String n) => Ic(n, color: Colors.white);
    final listening = mic.state != Mic.idle;
    // Tapping the tools keeps the keyboard open and the line chosen.
    return TextFieldTapRegion(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
        padding: const EdgeInsets.all(5), decoration: BoxDecoration(color: context.c.card, borderRadius: BorderRadius.circular(28), boxShadow: const [BoxShadow(color: Color(0x2E281E50), blurRadius: 24, offset: Offset(0, 6))]),
        child: Row(children: [
          Expanded(child: Padding(padding: const EdgeInsets.only(left: 14), child: Semantics(label: 'Say or type a change', child: TextField(controller: ask, focusNode: askFocus, minLines: 1, maxLines: 4, textCapitalization: TextCapitalization.sentences, style: TextStyle(fontSize: 17, height: 1.25, color: context.c.ink), decoration: InputDecoration.collapsed(hintText: mic.hearing.isNotEmpty ? mic.hearing : listening ? 'Listening…' : 'Add or change anything', hintStyle: TextStyle(color: context.c.mut)))))),
          const SizedBox(width: 6),
          RoundButton(listening ? 'x' : 'mic', label: listening ? 'Stop' : 'Speak a change', fill: listening ? Pal.record : null, color: listening ? Colors.white : null, onTap: () => mic.toggle(ui.language)), const SizedBox(width: 4),
          RoundButton('send', label: busy ? 'Changing it' : 'Make this change', fill: busy ? context.c.soft : Pal.violet, color: Pal.onViolet, onTap: change),
        ])),
      const SizedBox(height: 8),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: context.c.bar, borderRadius: BorderRadius.circular(27)),
        child: MediaQuery.withNoTextScaling(child: Row(children: [
          tool('Undo', icon('undo'), undo.isEmpty ? null : () => _step(undo, redo)), tool('Redo', icon('redo'), redo.isEmpty ? null : () => _step(redo, undo)),
          tool('Bold', const T('B', size: 19, w: 600, color: Colors.white), () => _picked() ? at!.text!.bold() : null), tool('Heading', const T('H', size: 19, w: 600, color: Colors.white), () => _kind('h')), tool('Bullet', icon('list'), () => _kind('b')),
          tool('New line', icon('plus'), _newLine), tool('Delete this line', icon('bin'), () => _picked() ? _remove(at!) : null),
        ]))),
    ]));
  }
}

class _MarkPaint extends CustomPainter {
  _MarkPaint(this.mark);
  final String mark;
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = const Color(0xFF111111), y = s.height / 2;
    if (mark == 'b') return canvas.drawCircle(Offset(18, y), 2.6, p);
    if (mark == 's') return canvas.drawPath(Path()..addPolygon([Offset(3, y - 5), Offset(13, y), Offset(3, y + 5)], true), p);
    for (final o in const [Offset(0, 4), Offset(0, -4), Offset(-4, 0), Offset(4, 0)]) {
      final c = Offset(9, y) + o;
      canvas.drawPath(Path()..addPolygon([c + const Offset(-2.9, 0), c + const Offset(0, 2.9), c + const Offset(2.9, 0), c + const Offset(0, -2.9)], true), p);
    }
  }

  @override
  bool shouldRepaint(_MarkPaint old) => old.mark != mark;
}
