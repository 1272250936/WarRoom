import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:xml/xml.dart';
import 'pdf.dart';

// Reads names and phone numbers out of an Excel, PDF or CSV file. All of it happens on the phone:
// these are other people's numbers, so they are never sent to an AI or anyone else.

/// Something a person can put right, in words for them.
class SheetOops implements Exception {
  SheetOops(this.message);
  final String message;
  @override
  String toString() => message;
}

typedef Contact = ({String name, String phone});

class Sheet {
  Sheet(this.name, this.rows);
  final String name;
  final List<List<String>> rows;
}

/// One way for every number: "098765-43210" is +919876543210. Null when it is not a phone number.
String? phoneOf(String raw) {
  // Devanagari figures count too.
  raw = raw.replaceAllMapped(RegExp('[०-९]'), (m) => '${m[0]!.codeUnitAt(0) - 0x966}').trim();
  // A letter that could not be read may have been a digit.
  if (raw.isEmpty || raw.contains(unknown)) return null;
  // Two numbers in one box: the first good one is taken.
  final parts = raw.split(RegExp(r'[,;/|\n\r]| or | and ', caseSensitive: false));
  if (parts.length > 1) {
    for (final p in parts) {
      if (phoneOf(p) case final x?) return x;
    }
    return null;
  }
  final d = raw.replaceAll(RegExp(r'\D'), ''), plus = RegExp(r'^\D*(?:\+|00)').hasMatch(raw);
  bool mobile(String x) => RegExp(r'^[6-9]\d{9}$').hasMatch(x);
  if (mobile(d)) return '+91$d';
  for (final before in ['0', '91', '091', '0091', '910']) {
    if (d.startsWith(before) && mobile(d.substring(before.length))) return '+91${d.substring(before.length)}';
  }
  // A landline with its area code.
  if (RegExp(r'^0[1-8]\d{9}$').hasMatch(d)) return '+91${d.substring(1)}';
  final far = d.startsWith('00') ? d.substring(2) : d;
  if (plus && RegExp(r'^[1-9]\d{7,14}$').hasMatch(far) && (!far.startsWith('91') || RegExp(r'^91[1-8]\d{9}$').hasMatch(far))) return '+$far';
  // Words or a second number around it.
  final m = RegExp(r'(?<!\d)(?:(?:\+?91|0)[\s-]*)?([6-9](?:[\s-]?\d){9})(?!\d)').firstMatch(raw);
  return m == null ? null : '+91${m[1]!.replaceAll(RegExp(r'\D'), '')}';
}

/// "+91 98765 43210", for reading.
String phoneText(String p) => p.startsWith('+91') && p.length == 13 ? '+91 ${p.substring(3, 8)} ${p.substring(8)}' : p;

// ---------- files ----------
List<Sheet> readSheets(Uint8List b) {
  if (b.isEmpty) throw SheetOops('That file is empty');
  if (b.length > 4 && b[0] == 0xD0 && b[1] == 0xCF && b[2] == 0x11 && b[3] == 0xE0) throw SheetOops('This Excel file is an old kind or has a password. Save it as .xlsx without a password');
  if (b.length > 4 && b[0] == 0x25 && b[1] == 0x50 && b[2] == 0x44 && b[3] == 0x46) return readPdf(b);
  if (b.length > 4 && b[0] == 0x50 && b[1] == 0x4B) return _xlsx(b);
  return [Sheet('Sheet', _csv(b))];
}

Iterable<XmlElement> _all(XmlNode n, String name) => n.descendants.whereType<XmlElement>().where((e) => e.name.local == name);
String? _at(XmlElement e, String name) => e.attributes.where((a) => a.name.local == name).firstOrNull?.value;

List<Sheet> _xlsx(Uint8List b) {
  try {
    final zip = ZipDecoder().decodeBytes(b), files = {for (final f in zip.files) if (f.isFile) f.name.replaceAll('\\', '/').replaceFirst(RegExp('^/'), '').toLowerCase(): f};
    XmlDocument? read(String path) {
      final f = files[path.toLowerCase()];
      if (f == null) return null;
      if (f.size > 120 * 1024 * 1024) throw SheetOops('That file is too big');
      return XmlDocument.parse(utf8.decode(f.content as List<int>, allowMalformed: true).replaceFirst('\uFEFF', ''));
    }
    final book = read('xl/workbook.xml');
    if (book == null) throw SheetOops('That is not an Excel file');
    final links = {for (final r in _all(read('xl/_rels/workbook.xml.rels') ?? XmlDocument(), 'Relationship')) _at(r, 'Id'): _at(r, 'Target') ?? ''};
    // Phonetic hints for Japanese text are not part of the words.
    String words(XmlElement e) => _all(e, 't').where((t) => !t.ancestors.whereType<XmlElement>().any((a) => a.name.local == 'rPh')).map((t) => t.innerText).join();
    final shared = [for (final si in _all(read('xl/sharedStrings.xml') ?? XmlDocument(), 'si')) words(si)];
    final out = <Sheet>[];
    for (final s in _all(book, 'sheet')) {
      final rid = s.attributes.where((a) => a.name.local == 'id' && a.name.prefix != null).firstOrNull?.value, to = links[rid] ?? '';
      if (to.isEmpty) continue;
      final doc = read(to.startsWith('/') ? to.substring(1) : 'xl/$to');
      if (doc == null) continue;
      final rows = <List<String>>[];
      for (final r in _all(doc, 'row')) {
        final row = <String>[];
        for (final c in r.childElements.where((e) => e.name.local == 'c')) {
          final ref = RegExp('^[A-Za-z]+').firstMatch(_at(c, 'r') ?? '')?[0], at = ref == null ? row.length : ref.toUpperCase().codeUnits.fold(0, (n, x) => n * 26 + x - 64) - 1;
          if (at > 400) continue;
          while (row.length <= at) {
            row.add('');
          }
          final type = _at(c, 't'), v = c.childElements.where((e) => e.name.local == 'v').firstOrNull?.innerText ?? '';
          row[at] = switch (type) {
            's' => shared.elementAtOrNull(int.tryParse(v.trim()) ?? -1) ?? '',
            'inlineStr' => words(c),
            'str' => v,
            'b' || 'e' => '',
            _ => _plain(v),
          }.trim();
        }
        rows.add(row);
      }
      out.add(Sheet(_at(s, 'name') ?? 'Sheet', rows));
    }
    return out;
  } on SheetOops {
    rethrow;
  } catch (_) {
    throw SheetOops('That file could not be read. Open it in Excel, save it again and try once more');
  }
}

/// Excel keeps a phone number as 9.87654321E9.
String _plain(String v) {
  final n = num.tryParse(v.trim());
  if (n == null) return v;
  return n == n.truncateToDouble() && n.abs() < 1e15 ? n.toStringAsFixed(0) : v.trim();
}

List<List<String>> _csv(Uint8List b) {
  String x;
  if (b.length > 1 && (b[0] == 0xFF && b[1] == 0xFE || b[0] == 0xFE && b[1] == 0xFF)) {
    final little = b[0] == 0xFF;
    x = String.fromCharCodes([for (var i = 2; i + 1 < b.length; i += 2) little ? b[i] | b[i + 1] << 8 : b[i] << 8 | b[i + 1]]);
  } else {
    x = utf8.decode(b, allowMalformed: true).replaceFirst('\uFEFF', '');
  }
  if (x.contains('\u0000')) throw SheetOops('Choose an Excel (.xlsx), PDF or CSV file');
  final head = x.split('\n').take(5).join('\n'), mark = [',', ';', '\t'].reduce((a, c) => c.allMatches(head).length > a.allMatches(head).length ? c : a);
  final rows = <List<String>>[], cell = StringBuffer();
  var row = <String>[], quoted = false;
  void end() {
    row.add(_plain(cell.toString().trim()));
    cell.clear();
  }
  for (var i = 0; i < x.length; i++) {
    final c = x[i];
    if (quoted) {
      if (c == '"' && i + 1 < x.length && x[i + 1] == '"') {
        cell.write('"');
        i++;
      } else if (c == '"') {
        quoted = false;
      } else {
        cell.write(c);
      }
    } else if (c == '"' && cell.toString().trim().isEmpty) {
      cell.clear();
      quoted = true;
    } else if (c == mark) {
      end();
    } else if (c == '\n' || c == '\r') {
      if (c == '\r' && i + 1 < x.length && x[i + 1] == '\n') i++;
      end();
      rows.add(row);
      row = [];
    } else {
      cell.write(c);
    }
  }
  if (cell.isNotEmpty || row.isNotEmpty) {
    end();
    rows.add(row);
  }
  return rows;
}

// ---------- finding the columns ----------
/// Which columns hold the name and the number. The person can change them.
class Columns {
  const Columns(this.phone, this.names, this.first, this.titles);
  final int phone;
  /// Two when first and last names are apart. Empty when there are no names.
  final List<int> names;
  /// The first row with a contact in it.
  final int first;
  final List<String> titles;

  /// Another column chosen by hand. A [name] of -1 means there are no names.
  Columns change(Sheet s, {int? phone, int? name}) {
    final p = phone ?? this.phone, at = phone == null ? first : s.rows.indexWhere((r) => phoneOf(r.elementAtOrNull(phone) ?? '') != null);
    return Columns(p, name == null ? [for (final n in names) if (n != p) n] : [if (name >= 0) name], at < 0 ? first : at, titles);
  }
}

RegExp _rx(String x) => RegExp(x, caseSensitive: false);
final _phoneTitle = _rx(r'mobile|phone|contact|whats ?app|cell|\bno\b|number|\bmob\b|\bph\b|मोबाईल|मोबाइल|फोन'), _nameTitle = _rx(r'name|participant|runner|student|नाव|नाम');
/// Someone else's name or number.
final _other = _rx(r'emergency|parent|guardian|father|mother|alternat|secondary|relative|college|company|school|event|team|user|organi|department|branch|city|coordinator|reference|referred|\broll\b|aadha');

final _letter = RegExp(r'[\p{L}\p{M}]', unicode: true), _mark = RegExp(r'[@/]');

Columns? columnsOf(Sheet s) {
  final wide = s.rows.fold(0, (n, r) => r.length > n ? r.length : n);
  String at(int r, int c) => s.rows[r].elementAtOrNull(c) ?? '';
  final good = [for (var c = 0; c < wide; c++) [for (var r = 0; r < s.rows.length; r++) if (phoneOf(at(r, c)) != null) r]];
  if (good.every((g) => g.isEmpty)) return null;
  final first = good.where((g) => g.isNotEmpty).map((g) => g.first).reduce((a, b) => a < b ? a : b);
  // The titles are the nearest row above that has words in at least two boxes, or in one when there is one column.
  var titles = List.filled(wide, '');
  for (var r = first - 1; r >= 0; r--) {
    if (s.rows[r].where((x) => x.isNotEmpty).length >= (wide > 1 ? 2 : 1)) {
      titles = [for (var c = 0; c < wide; c++) at(r, c)];
      break;
    }
  }
  final most = good.fold(0, (n, g) => g.length > n ? g.length : n);
  // Two columns that are about as full are equal. Then the title decides, or else the first one.
  double score(int c) => (good[c].length * 10 >= most * 9 ? 1 : good[c].length / most) + (_phoneTitle.hasMatch(titles[c]) ? 0.6 : 0) - (_other.hasMatch(titles[c]) ? 0.8 : 0);
  final phone = [for (var c = 0; c < wide; c++) if (good[c].length * 4 >= most) c].reduce((a, b) => score(b) > score(a) ? b : a);

  int? find(String x) => [for (var c = 0; c < wide; c++) if (c != phone && _rx(x).hasMatch(titles[c]) && !_other.hasMatch(titles[c])) c].firstOrNull;
  final given = find(r'^\s*first ?name|^\s*given'), last = find(r'^\s*last ?name|surname');
  if (given != null && last != null) return Columns(phone, [given, last], first, titles);
  final body = [for (var r = first; r < s.rows.length; r++) r];
  double wordy(int c) {
    final x = [for (final r in body) at(r, c)].where((x) => x.isNotEmpty).toList();
    if (x.isEmpty) return 0;
    final words = x.where((v) => v.length > 1 && !_mark.hasMatch(v) && _letter.allMatches(v).length * 2 > v.length).length / body.length;
    // Names differ from row to row. "Male" and "Pune" repeat.
    return words * (0.3 + 0.7 * x.toSet().length / x.length);
  }
  var name = -1;
  var best = 0.25;
  for (var c = 0; c < wide; c++) {
    if (c == phone) continue;
    final w = wordy(c), v = w + (_nameTitle.hasMatch(titles[c]) && !_other.hasMatch(titles[c]) ? 1 : 0) - (_other.hasMatch(titles[c]) ? 0.7 : 0);
    if (w > 0 && v > best) (name, best) = (c, v);
  }
  return Columns(phone, name < 0 ? const [] : [name], first, titles);
}

class Found {
  final contacts = <Contact>[];
  /// Rows with something in them but no good number, and numbers that came twice.
  int bad = 0, twice = 0;
}

/// The contacts of [sheets], in order, each number once.
Found contactsIn(List<(Sheet, Columns)> sheets) {
  final out = Found(), seen = <String>{};
  for (final (s, c) in sheets) {
    for (final r in s.rows.skip(c.first)) {
      final raw = r.elementAtOrNull(c.phone) ?? '', phone = phoneOf(raw);
      final name = [for (final i in c.names) r.elementAtOrNull(i) ?? ''].join(' ').replaceAll(RegExp(r'\s+'), ' ').replaceFirst(RegExp(r'\s*\+\s?91$'), '').trim();
      if (phone == null) {
        // The titles come again on every page.
        if (raw.isNotEmpty && raw == c.titles.elementAtOrNull(c.phone)) continue;
        if (raw.isNotEmpty || name.isNotEmpty) out.bad++;
      } else if (seen.add(phone)) {
        out.contacts.add((name: name.isEmpty ? 'No name' : name.length > 120 ? name.substring(0, 120) : name, phone: phone));
      } else {
        out.twice++;
      }
    }
  }
  return out;
}

/// Everything at once, to run beside the app so that it never freezes.
List<(Sheet, Columns)> analyse(Uint8List b) {
  final all = [for (final s in readSheets(b)) if (columnsOf(s) case final c?) (s, c)];
  if (all.isEmpty) throw SheetOops('No phone numbers were found in that file');
  return all;
}
