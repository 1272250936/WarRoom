import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../data/backend.dart';
import '../data/store.dart';
import '../format.dart';
import 'kit.dart';
import 'theme.dart';

/// Sheets rise from the bottom and can be dragged down.
Future<R?> showSheet<R>(BuildContext context, String title, Widget Function(BuildContext) body) => showModalBottomSheet<R>(
  context: context, isScrollControlled: true, useSafeArea: true, backgroundColor: context.c.bg, barrierColor: const Color(0x73121220), elevation: 0,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(36))),
  sheetAnimationStyle: MediaQuery.disableAnimationsOf(context) ? AnimationStyle.noAnimation : const AnimationStyle(duration: Duration(milliseconds: 380), reverseDuration: Duration(milliseconds: 260)),
  builder: (context) {
    final m = MediaQuery.of(context);
    return Padding(padding: EdgeInsets.only(bottom: m.viewInsets.bottom), child: ConstrainedBox(constraints: BoxConstraints(maxHeight: m.size.height * 0.88), child: Column(mainAxisSize: MainAxisSize.min, children: [
      const SizedBox(height: 8),
      Container(width: 40, height: 5, decoration: BoxDecoration(color: context.c.dash, borderRadius: BorderRadius.circular(3))),
      Padding(padding: const EdgeInsets.fromLTRB(20, 9, 16, 8), child: Row(children: [
        Expanded(child: Semantics(header: true, child: T(title, size: 27, w: 600, height: 1.1, spacing: -0.5))), const SizedBox(width: 8), RoundButton('x', label: 'Close', onTap: () => Navigator.pop(context)),
      ])),
      Flexible(child: SingleChildScrollView(padding: EdgeInsets.fromLTRB(16, 4, 16, m.padding.bottom + 18), child: SizedBox(width: double.infinity, child: body(context)))),
    ])));
  });

enum Kind { text, number, date, select, many, area, email, user, phone, link, password, photo }

class Fld {
  const Fld(this.key, this.label, this.kind, {this.value, this.need = false, this.options = const {}, this.none = 'Nothing to choose yet', this.file = false});
  final String key, label, none;
  final Kind kind;
  final Object? value;
  final bool need, file;
  final Map<String, String> options;
}

/// Shown under one field of the form.
class FieldOops implements Exception {
  FieldOops(this.key, this.message);
  final String key, message;
}

/// Asks before something that cannot be undone.
Future<bool> confirm(BuildContext context, String title, String text, String yes) async => await showSheet<bool>(context, title, (sheet) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
  T(text, color: sheet.c.mut), const SizedBox(height: 20),
  BigButton(yes, danger: true, onTap: () => Navigator.pop(sheet, true)), const SizedBox(height: 8), BigButton('Cancel', quiet: true, onTap: () => Navigator.pop(sheet)),
])) == true;

/// A form in a sheet. [save] gets the checked values and returns the words to show when it worked.
Future<void> showForm(BuildContext context, {required String title, required List<Fld> fields, required Future<String> Function(Map<String, dynamic>) save, String button = 'Save', List<Widget> Function(BuildContext)? extra}) =>
    showSheet(context, title, (context) => _Form(fields: fields, save: save, button: button, extra: extra));

class _Form extends StatefulWidget {
  const _Form({required this.fields, required this.save, required this.button, this.extra});
  final List<Fld> fields;
  final Future<String> Function(Map<String, dynamic>) save;
  final String button;
  final List<Widget> Function(BuildContext)? extra;
  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  final text = <String, TextEditingController>{}, focus = <String, FocusNode>{}, other = <String, dynamic>{}, bad = <String, String>{}, keys = <String, GlobalKey>{};
  bool busy = false, show = false;
  String problem = '';

  static bool typed(Kind k) => !const [Kind.date, Kind.select, Kind.many, Kind.photo].contains(k);
  @override
  void initState() {
    super.initState();
    for (final f in widget.fields) {
      keys[f.key] = GlobalKey();
      if (typed(f.kind)) {
        final v = f.value;
        text[f.key] = TextEditingController(text: v is num ? (v == v.roundToDouble() ? '${v.round()}' : '$v') : v as String? ?? '');
        focus[f.key] = FocusNode();
      } else {
        other[f.key] = f.kind == Kind.many ? [for (final k in f.options.keys) if ((f.value as List? ?? const []).contains(k)) k] : f.kind == Kind.select ? (f.options.containsKey(f.value) ? f.value : f.options.keys.firstOrNull) : f.value;
      }
    }
  }

  @override
  void dispose() {
    for (final t in text.values) {
      t.dispose();
    }
    for (final t in focus.values) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    final out = <String, dynamic>{...other};
    bad.clear();
    for (final f in widget.fields) {
      if (!typed(f.kind)) {
        final v = other[f.key];
        if (f.need && (v == null || v is List && v.isEmpty)) bad[f.key] = 'This is needed';
        continue;
      }
      final raw = text[f.key]!.text, v = f.kind == Kind.password ? raw : raw.trim();
      if (f.kind == Kind.number) {
        final n = num.tryParse(v.replaceAll(RegExp(r'[₹,\s]'), ''));
        if (v.isNotEmpty && (n == null || n < 0 || f.need && n == 0)) bad[f.key] = 'Enter a number above zero';
        if (n != null && n > 9999999999) bad[f.key] = 'That number is too big';
        out[f.key] = n ?? 0;
      } else {
        out[f.key] = v;
      }
      if (f.need && v.isEmpty) bad[f.key] = 'This is needed';
      if (f.kind == Kind.link && v.isNotEmpty && !RegExp(r'^https?://\S+\.\S+$', caseSensitive: false).hasMatch(v)) bad[f.key] = 'Start the link with https://';
      if (f.kind == Kind.email && v.isNotEmpty && !RegExp(r'^\S+@\S+\.\S+$').hasMatch(v)) bad[f.key] = 'Enter a full email address';
      if (f.kind == Kind.user) {
        final u = out[f.key] = v.toLowerCase();
        if (u.isNotEmpty && !RegExp(r'^[a-z0-9][a-z0-9._-]{2,29}$').hasMatch(u)) bad[f.key] = 'Use 3 or more letters or numbers, no spaces';
      }
      if (f.kind == Kind.password && v.isNotEmpty && v.length < 8) bad[f.key] = 'Use at least 8 characters';
    }
    problem = '';
    if (bad.isNotEmpty) return showBad();
    setState(() => busy = true);
    try {
      final said = await widget.save(out);
      if (mounted) Navigator.pop(context);
      toast(said);
    } on FieldOops catch (e) {
      bad[e.key] = e.message;
      busy = false;
      if (mounted) showBad();
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          problem = oops(e).message;
        });
      }
    }
  }

  void showBad() {
    setState(() {});
    final k = widget.fields.firstWhere((f) => bad.containsKey(f.key)).key;
    focus[k]?.requestFocus();
    final c = keys[k]!.currentContext;
    if (c != null) Scrollable.ensureVisible(c, alignment: 0.2, duration: const Duration(milliseconds: 200));
  }

  @override
  Widget build(BuildContext context) => AutofillGroup(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    for (final f in widget.fields) Padding(key: keys[f.key], padding: const EdgeInsets.only(top: 13), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.fromLTRB(6, 0, 6, 6), child: T(f.label, size: 15.5, w: 500)),
      switch (f.kind) {
        Kind.select => PickBox(f.options[other[f.key]] ?? f.none, onTap: f.options.isEmpty ? null : () async {
          FocusScope.of(context).unfocus();
          final v = await showSheet<String>(context, f.label, (context) => Group([for (final e in f.options.entries) RowItem(title: e.value, big: false, onTap: () => Navigator.pop(context, e.key), right: e.key == other[f.key] ? const Ic('ok') : null)]));
          if (v != null && mounted) setState(() => other[f.key] = v);
        }),
        Kind.many => PickBox((other[f.key] as List).isEmpty ? f.none : [for (final k in other[f.key] as List) f.options[k]].join(', '), onTap: f.options.isEmpty ? null : () async {
          FocusScope.of(context).unfocus();
          // Each tap counts at once, so closing the sheet any way keeps the choice.
          await showSheet<void>(context, f.label, (context) => StatefulBuilder(builder: (context, redraw) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Group([for (final e in f.options.entries) Semantics(selected: (other[f.key] as List).contains(e.key), child: RowItem(title: e.value, big: false, right: (other[f.key] as List).contains(e.key) ? const Ic('ok') : null, onTap: () {
              final had = other[f.key] as List;
              other[f.key] = [for (final k in f.options.keys) if (k == e.key ? !had.contains(k) : had.contains(k)) k];
              redraw(() {});
              if (mounted) setState(() {});
            }))]),
            const SizedBox(height: 16), BigButton('Done', onTap: () => Navigator.pop(context)),
          ])));
        }),
        Kind.date => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PickBox(other[f.key] == null ? f.none : fullDate(other[f.key]), onTap: () async {
            FocusScope.of(context).unfocus();
            final now = other[f.key] as DateTime? ?? today, d = await showDatePicker(context: context, initialDate: now, firstDate: DateTime(2020), lastDate: DateTime(2040), locale: const Locale('en', 'GB'));
            if (d != null && mounted) setState(() => other[f.key] = dateOnly(d));
          }),
          if (f.none == 'No date' && other[f.key] != null) TextLink('No date', danger: false, onTap: () => setState(() => other[f.key] = null)),
        ]),
        Kind.photo => Drop('cam', other[f.key] == null ? 'Add a photo' : 'Added. Tap to change', top: 0, onTap: () async {
          FocusScope.of(context).unfocus();
          final p = await pickPhoto(context, f.label, file: f.file);
          if (p != null && mounted) setState(() => other[f.key] = p);
        }),
        _ => Input(text[f.key]!, focus: focus[f.key], label: f.label, kind: f.kind, hide: f.kind == Kind.password && !show,
          suffix: f.kind == Kind.password ? Tap(label: show ? 'Hide the password' : 'Show the password', onTap: () => setState(() => show = !show), child: Padding(padding: const EdgeInsets.fromLTRB(10, 12, 18, 10), child: T(show ? 'Hide' : 'Show', size: 15.5, w: 500, color: context.c.mut))) : null,
          onDone: f.key == widget.fields.lastWhere((x) => typed(x.kind)).key ? submit : null),
      },
      if (bad[f.key] != null) Padding(padding: const EdgeInsets.fromLTRB(6, 6, 6, 0), child: Semantics(liveRegion: true, child: T(bad[f.key]!, size: 15, color: context.c.danger))),
    ])),
    if (problem.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(6, 16, 6, 0), child: Semantics(liveRegion: true, child: T(problem, size: 15.5, color: context.c.danger))),
    const SizedBox(height: 20),
    BigButton(widget.button, onTap: submit, busy: busy),
    ...?widget.extra?.call(context),
  ]));
}

class Input extends StatelessWidget {
  const Input(this.controller, {super.key, this.focus, required this.label, this.kind = Kind.text, this.hide = false, this.suffix, this.onDone, this.newPassword = true});
  final TextEditingController controller;
  final FocusNode? focus;
  final String label;
  final Kind kind;
  final bool hide, newPassword;
  final Widget? suffix;
  final VoidCallback? onDone;
  @override
  Widget build(BuildContext context) {
    final area = kind == Kind.area, secret = kind == Kind.password, plain = secret || kind == Kind.user || kind == Kind.email || kind == Kind.link;
    OutlineInputBorder line(Color c) => OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide(color: c, width: 2.5));
    return Semantics(label: label, child: TextField(
      controller: controller, focusNode: focus, obscureText: hide, minLines: area ? 3 : 1, maxLines: area ? 6 : 1, autocorrect: !plain, enableSuggestions: !plain,
      keyboardType: switch (kind) { Kind.number => const TextInputType.numberWithOptions(decimal: true), Kind.email || Kind.user => TextInputType.emailAddress, Kind.phone => TextInputType.phone, Kind.link => TextInputType.url, Kind.area => TextInputType.multiline, Kind.password when !hide => TextInputType.visiblePassword, _ => TextInputType.text },
      textCapitalization: const [Kind.text, Kind.area].contains(kind) ? TextCapitalization.sentences : TextCapitalization.none,
      textInputAction: area ? TextInputAction.newline : onDone != null ? TextInputAction.done : TextInputAction.next, onSubmitted: area || onDone == null ? null : (_) => onDone!(),
      autofillHints: secret ? [newPassword ? AutofillHints.newPassword : AutofillHints.password] : kind == Kind.user && !newPassword ? const [AutofillHints.username] : null,
      inputFormatters: kind == Kind.number ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,₹ ]'))] : null,
      style: TextStyle(fontSize: 18, height: 1.3, color: context.c.ink),
      decoration: InputDecoration(filled: true, fillColor: context.c.card, contentPadding: const EdgeInsets.symmetric(horizontal: 17, vertical: 16), enabledBorder: line(Colors.transparent), focusedBorder: line(context.c.ink), suffixIcon: suffix, suffixIconConstraints: const BoxConstraints()),
    ));
  }
}

class PickBox extends StatelessWidget {
  const PickBox(this.text, {super.key, required this.onTap});
  final String text;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Tap(onTap: onTap, scale: 0.99, child: Container(
    constraints: const BoxConstraints(minHeight: 56), padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 12), decoration: BoxDecoration(color: context.c.card, borderRadius: BorderRadius.circular(20)),
    child: Row(children: [Expanded(child: T(text, size: 18, color: onTap == null ? context.c.mut : null)), RotatedBox(quarterTurns: 1, child: Ic('ch', size: 18, color: context.c.mut))])));
}

/// Take a photo, choose one, or choose a PDF where the record allows it. Photos are made smaller first.
Future<Picked?> pickPhoto(BuildContext context, String title, {bool file = false}) async {
  final how = await showSheet<String>(context, title, (context) => Group([
    RowItem(lead: const Tile(Tint.violet, icon: 'cam'), title: 'Take a photo', onTap: () => Navigator.pop(context, 'camera')),
    RowItem(lead: const Tile(Tint.sky, icon: 'post'), title: 'Choose a photo', onTap: () => Navigator.pop(context, 'gallery')),
    if (file) RowItem(lead: const Tile(Tint.yellow, icon: 'docs'), title: 'Choose a PDF', onTap: () => Navigator.pop(context, 'pdf')),
  ]));
  if (how == null) return null;
  try {
    Uint8List? b;
    if (how == 'pdf') {
      final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf']);
      b = await f?.readAsBytes();
    } else {
      final f = await ImagePicker().pickImage(source: how == 'camera' ? ImageSource.camera : ImageSource.gallery, maxWidth: 1800, maxHeight: 1800, imageQuality: 78);
      b = await f?.readAsBytes();
    }
    if (b == null) return null;
    final ext = fileKind(b);
    if (ext == null) {
      toast('That file could not be opened');
      return null;
    }
    if (b.length > 5 * 1024 * 1024) {
      toast('That file is over 5 MB. Choose a smaller one');
      return null;
    }
    return Picked(b, ext);
  } on PlatformException catch (e) {
    toast(e.code.contains('denied') ? 'The camera or photos are not allowed. Change this in the phone settings' : 'That could not be opened');
    return null;
  }
}

/// What a file really is, read from its first bytes and not its name.
String? fileKind(Uint8List b) {
  bool at(int i, List<int> m) => b.length > i + m.length && [for (var k = 0; k < m.length; k++) b[i + k] == m[k]].every((x) => x);
  if (at(0, [0xFF, 0xD8, 0xFF])) return 'jpg';
  if (at(0, [0x89, 0x50, 0x4E, 0x47])) return 'png';
  if (at(0, [0x52, 0x49, 0x46, 0x46]) && at(8, [0x57, 0x45, 0x42, 0x50])) return 'webp';
  if (at(0, [0x25, 0x50, 0x44, 0x46])) return 'pdf';
  return null;
}
