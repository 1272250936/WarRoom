import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../format.dart';
import '../ui/kit.dart';
import '../ui/sheet.dart';
import '../ui/theme.dart';
import 'finance.dart';
import 'perms.dart';
import 'pr.dart';
import 'sponsors.dart';

class PermRow extends StatelessWidget {
  const PermRow(this.p, {super.key});
  final Permission p;
  @override
  Widget build(BuildContext context) {
    final (art, tint) = eventLook(context.store.eventNames(p));
    return RowItem(lead: Tile(tint, art: art), title: p.title, sub: p.status == PermStatus.approved && p.signed == null ? 'Approved · No signed copy' : p.status.label, dot: permTint(p.status), onTap: () => push(context, PermPage(p.id)),
      right: p.status.open ? Chp.due(p.due) : p.status == PermStatus.approved ? const Tick(label: 'Approved') : null);
  }
}

class PrRow extends StatelessWidget {
  const PrRow(this.r, {super.key});
  final PrItem r;
  @override
  Widget build(BuildContext context) => RowItem(
    lead: Tile(prTint(r.type), icon: prIcon(r.type)), title: r.name, sub: [context.store.brand(r.sponsorId), if (r.status == PrStatus.doing) 'Doing'].join(' · '),
    right: r.status == PrStatus.done ? const Tick(label: 'Posted') : Chp.due(r.due), onTap: () => push(context, PrPage(r.id)));
}

class SponRow extends StatelessWidget {
  const SponRow(this.s, {super.key});
  final Sponsor s;
  @override
  Widget build(BuildContext context) {
    final w = context.store.prs.where((r) => r.sponsorId == s.id), done = w.where((r) => r.status == PrStatus.done).length;
    return RowItem(lead: Tile(sponTint(s.status), text: initials(s.name)), title: s.name, sub: s.status.label, dot: sponTint(s.status), onTap: () => push(context, SponsorPage(s.id)),
      right: w.isEmpty ? null : Semantics(label: '$done of ${w.length} delivered', excludeSemantics: true, child: Chp('$done/${w.length}')));
  }
}

/// An approved permission with a picture of its signed copy.
class GotCard extends StatelessWidget {
  const GotCard(this.p, {super.key});
  final Permission p;
  @override
  Widget build(BuildContext context) => Tap(onTap: () => push(context, PermPage(p.id)), child: Container(
    padding: const EdgeInsets.fromLTRB(8, 8, 8, 13), decoration: BoxDecoration(color: context.c.card, borderRadius: BorderRadius.circular(22)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Stack(children: [
        ClipRRect(borderRadius: BorderRadius.circular(16), child: SizedBox(height: 112, width: double.infinity, child: p.signed == null
          ? ColoredBox(color: context.c.fill, child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [const Ic('cam'), const SizedBox(height: 5), T(context.store.role.isAdmin ? 'Add photo' : 'No photo', size: 15, w: 500)]))
          : StoredImage('signed-copies', p.signed!, fit: BoxFit.cover))),
        const Positioned(top: 6, right: 6, child: Tick(label: 'Approved')),
      ]),
      const SizedBox(height: 9),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: T(p.title, size: 16.5, w: 600, height: 1.15, lines: 2)),
      Padding(padding: const EdgeInsets.fromLTRB(6, 3, 6, 0), child: T.sub(context.store.eventNames(p), color: context.c.mut, lines: 1)),
    ])));
}

// ---------- private files ----------
/// Links are made when needed and stop working after 10 minutes.
class _Links {
  static final _made = <String, (DateTime, Future<String>)>{};
  static Future<String> get(Store s, String bucket, String path) {
    final k = '$bucket/$path', had = _made[k];
    if (had != null && DateTime.now().difference(had.$1).inMinutes < 9) return had.$2;
    final f = s.api.signedUrl(bucket, path);
    _made[k] = (DateTime.now(), f);
    f.catchError((_) {
      _made.remove(k);
      return '';
    });
    return f;
  }
}

void forgetLinks() => _Links._made.clear();

bool isPdf(String path) => path.toLowerCase().endsWith('.pdf');

class StoredImage extends StatelessWidget {
  const StoredImage(this.bucket, this.path, {super.key, this.fit = BoxFit.contain, this.small = true});
  final String bucket, path;
  final BoxFit fit;
  final bool small;
  @override
  Widget build(BuildContext context) {
    Widget plate(String icon, String text) => ColoredBox(color: context.c.fill, child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Ic(icon, color: context.c.mut), const SizedBox(height: 5), T(text, size: 14, color: context.c.mut)])));
    if (isPdf(path)) return plate('docs', 'PDF');
    return FutureBuilder(future: _Links.get(context.read, bucket, path), builder: (context, s) => s.hasError ? plate('cam', 'Needs internet') : !s.hasData ? plate('cam', '') : Image.network(
      s.data!, fit: fit, cacheWidth: small ? 700 : null, gaplessPlayback: true, semanticLabel: 'Photo', errorBuilder: (_, _, _) => plate('cam', 'Needs internet'),
      loadingBuilder: (_, child, p) => p == null ? child : const Center(child: Spin())));
  }
}

/// A signed copy or bill on its record: shows it, opens it full screen, and lets admins add or replace it.
class Attachment extends StatelessWidget {
  const Attachment({super.key, required this.table, required this.id, required this.path, required this.word, required this.can});
  final String table, id, word;
  final String? path;
  final bool can;
  @override
  Widget build(BuildContext context) {
    final bucket = table == 'transactions' ? 'bills' : 'signed-copies', p = path;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (p != null) Tap(label: 'Open the $word', onTap: () => openFile(context, bucket, p, word), child: ClipRRect(borderRadius: BorderRadius.circular(24), child: SizedBox(height: isPdf(p) ? 120 : 260, child: StoredImage(bucket, p, fit: BoxFit.cover))))
      else if (!can) T('Not added yet', color: context.c.mut),
      if (can) Drop('cam', p == null ? 'Add $word' : 'Replace', top: p == null ? 0 : 12, onTap: () => addPhoto(context, table, id, word)),
    ]);
  }
}

Future<void> addPhoto(BuildContext context, String table, String id, String word) async {
  final store = context.read, f = await pickPhoto(context, 'Add $word', file: true);
  if (f == null) return;
  toast('Adding…');
  await attempt(() => store.attach(table, id, f), ok: 'Added');
}

Future<void> openFile(BuildContext context, String bucket, String path, String title) async {
  if (!isPdf(path)) return push(context, FullImage(bucket, path, title));
  final store = context.read;
  await attempt(() async {
    final url = await store.api.signedUrl(bucket, path);
    if (!kIsWeb) return openLink(url);
    if (context.mounted) await ready(context, 'The $title is ready', 'Open', () => openLink(url));
  });
}

/// A website may open or share something only right after a tap, so it asks for one when the file is there.
Future<void> ready(BuildContext context, String title, String button, Future<void> Function() go) => showSheet<void>(context, title, (sheet) => BigButton(button, onTap: () {
  unawaited(go());
  Navigator.pop(sheet);
}));

Future<void> openLink(String url) async {
  try {
    if (await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)) return;
  } catch (_) {}
  toast('That could not be opened');
}

class FullImage extends StatelessWidget {
  const FullImage(this.bucket, this.path, this.title, {super.key});
  final String bucket, path, title;
  @override
  Widget build(BuildContext context) => Scaffold(backgroundColor: const Color(0xFF0E0E15), body: Stack(children: [
    Positioned.fill(child: InteractiveViewer(maxScale: 6, child: Center(child: StoredImage(bucket, path, small: false)))),
    Positioned(top: MediaQuery.paddingOf(context).top + 4, left: 16, child: RoundButton('x', label: 'Close the $title', onTap: () => Navigator.pop(context), fill: Colors.white, color: Pal.onViolet)),
  ]));
}

/// The small square shortcuts on Home.
class Shortcut extends StatelessWidget {
  const Shortcut({super.key, required this.art, required this.label, required this.value, required this.onTap});
  final String art, label, value;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Tap(onTap: onTap, child: Container(
    constraints: const BoxConstraints(minHeight: 88), padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: context.c.card, borderRadius: BorderRadius.circular(26)),
    child: Row(children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [T(label, size: 15.5, w: 500, lines: 1), const SizedBox(height: 10), FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: T(value, size: 26, w: 600, height: 1.05, spacing: -0.7))])),
      Art(art, height: 46),
    ])));
}

Map<String, String> peopleOptions(Store s, [Role? only]) => {
  '': 'Nobody yet',
  for (final p in s.people.where((p) => p.active && (only == null || p.role == only || p.role.isAdmin))) p.id: p.name,
};
String? orNull(Object? v) => v == null || v == '' ? null : v as String;
Map<String, String> eventOptions(Store s, [List<String> keep = const []]) => {for (final e in s.events.where((e) => !e.archived || keep.contains(e.id))) e.id: e.name};
void openEvent(BuildContext context, String id) => push(context, EventPage(id));
