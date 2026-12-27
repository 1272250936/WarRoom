import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

/// The number of this version. tools/web.sh gives the website and the app the same one.
const _build = String.fromEnvironment('BUILD');

/// True when the website has a newer version than the one that is open.
final newVersion = ValueNotifier(false);

/// Whether [answer], the website's version.json, names another version than [mine].
bool isNewer(String answer, String mine) {
  try {
    final there = '${(jsonDecode(answer) as Map)['build_number'] ?? ''}';
    return mine.isNotEmpty && there.isNotEmpty && there != mine;
  } catch (_) {
    return false;
  }
}

Future<void> lookForUpdate() async {
  if (!kIsWeb || _build.isEmpty) return;
  try {
    final r = await http.get(Uri.base.removeFragment().resolve('version.json?t=${DateTime.now().millisecondsSinceEpoch}'));
    if (r.statusCode == 200) newVersion.value = isNewer(r.body, _build);
  } catch (_) {/* no internet: ask again next time */}
}

/// Opens the website again. The newest version is always asked for first.
Future<void> openUpdate() => launchUrl(Uri.base.removeFragment().replace(queryParameters: {'v': '${DateTime.now().millisecondsSinceEpoch}'}), webOnlyWindowName: '_self');
