import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'doc.dart';

const _mm = PdfPageFormat.mm;
enum _Al { left, right, center, justify }

/// size, space before, space after, indent, mark, bold, underlined
const _st = <String, (double, double, double, double, String, bool, bool)>{
  'date': (12, 0, 10, 0, '', false, false), 'dr': (11, 0, 8, 0, '', false, false), 'sub': (12, 0, 10, 0, '', true, false), 'p': (12, 0, 9, 0, '', false, false),
  'ttl': (20, 4, 14, 0, '', true, true), 'h': (15, 14, 6, 18, 'h', true, true), 's': (13, 8, 4, 18, 's', true, true),
  'b': (12, 0, 3, 34, 'b', false, false), 'c': (10.5, 0, 4, 34, 'b', false, false), 'n': (10.5, 3, 3, 0, '', false, false),
};

/// A word made of plain and bold pieces, with its width.
class _Word {
  final parts = <(String, PdfFont, double)>[];
  double w = 0;
}

Future<Uint8List> toPdf(Doc d, {required Uint8List letterhead, required ByteData regular, required ByteData bold}) async {
  final pdf = pw.Document(title: d.title, author: 'Team Aarohan');
  final f = PdfTtfFont(pdf.document, regular), fb = PdfTtfFont(pdf.document, bold), page = pw.MemoryImage(letterhead);
  const full = 170 * _mm;

  // Lines are set here, not by the library, so bold words never get a stray gap before a comma.
  List<pw.Widget> lines(String x, double size, double width, {bool b = false, bool u = false, _Al a = _Al.left, String mark = '', double indent = 0}) {
    double wide(String t, PdfFont g) => g.stringMetrics(t).advanceWidth * size;
    final words = <_Word>[_Word()];
    void piece(String t, PdfFont g) {
      if (t.isEmpty) return;
      final q = wide(t, g);
      words.last
        ..parts.add((t, g, q))
        ..w += q;
    }
    final room = width - indent, space = wide(' ', b ? fb : f);
    for (final (t, isB) in runs(_safe(x))) {
      final g = b || isB ? fb : f, bits = t.split(RegExp(r'\s+'));
      for (final (i, bit) in bits.indexed) {
        if (i > 0 && words.last.parts.isNotEmpty) words.add(_Word());
        // A word longer than the line, such as a web link, is cut to fit.
        var rest = bit;
        while (rest.length > 1 && wide(rest, g) > room) {
          var n = rest.length - 1;
          while (n > 1 && wide(rest.substring(0, n), g) > room) {
            n--;
          }
          if (words.last.parts.isNotEmpty) words.add(_Word());
          piece(rest.substring(0, n), g);
          words.add(_Word());
          rest = rest.substring(n);
        }
        piece(rest, g);
      }
    }
    words.removeWhere((w) => w.parts.isEmpty);
    final out = <List<_Word>>[[]];
    var cw = 0.0;
    for (final w in words) {
      if (out.last.isNotEmpty && cw + space + w.w > room) {
        out.add([]);
        cw = 0;
      }
      cw += (out.last.isEmpty ? 0 : space) + w.w;
      out.last.add(w);
    }
    return [
      for (final (i, l) in out.indexed)
        pw.CustomPaint(size: PdfPoint(width, size * 1.22), painter: (c, s) {
          final y = s.y - size * 0.95, tw = l.fold<double>(0, (p, w) => p + w.w) + space * (l.length - 1);
          final gap = a == _Al.justify && i < out.length - 1 && l.length > 1 ? space + (room - tw) / (l.length - 1) : space;
          var at = indent + (a == _Al.right ? room - tw : a == _Al.center ? (room - tw) / 2 : 0);
          final from = at;
          c.setFillColor(PdfColors.black);
          if (mark.isNotEmpty && i == 0) _mark(c, mark, y);
          for (final (n, w) in l.indexed) {
            if (n > 0) {
              c.drawString(w.parts.first.$2, size, ' ', at, y);
              at += gap;
            }
            for (final (t, g, q) in w.parts) {
              c.drawString(g, size, t, at, y);
              at += q;
            }
          }
          if (u && l.isNotEmpty) c..setStrokeColor(PdfColors.black)..setLineWidth(0.8)..drawLine(from, y - 2, at, y - 2)..strokePath();
        }),
    ];
  }

  List<pw.Widget> text(Block b) {
    final (size, before, after, indent, m, bo, u) = _st[b.t]!;
    final a = b.t == 'dr' ? _Al.right : b.t == 'ttl' ? _Al.center : const ['p', 'b', 'c'].contains(b.t) ? _Al.justify : _Al.left;
    final l = lines(b.x, size, full, b: bo, u: u, a: a, mark: m, indent: indent);
    // The first two and last two lines of a paragraph stay together across pages.
    final kept = l.length < 4 ? [_keep(l)] : [_keep(l.sublist(0, 2)), ...l.sublist(2, l.length - 2), _keep(l.sublist(l.length - 2))];
    return [if (before > 0) pw.SizedBox(height: before), ...kept, pw.SizedBox(height: after)];
  }
  pw.Widget cell(List<pw.Widget> c) => pw.Padding(padding: const pw.EdgeInsets.fromLTRB(7, 4, 7, 6), child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: c));
  pw.Widget sigs(List<Sig> line) {
    if (line.isEmpty) return pw.SizedBox();
    if (d.kind == DocKind.email) {
      final s = d.sigs.first;
      return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [pw.SizedBox(height: 4), ...lines('Warm regards,', 12, full), ...lines(s.name, 12, full, b: true), for (final x in [s.title, s.org]) if (x.isNotEmpty) ...lines(x, 12, full)]);
    }
    final labels = d.sigs.any((s) => s.label.isNotEmpty), a = labels ? _Al.left : _Al.center, col = full / (d.sigs.length < sigsAcross ? d.sigs.length : sigsAcross), w = col - 14;
    // Space is left above each name for signing by hand. No picture of a signature is ever added.
    return pw.Container(alignment: pw.Alignment.topLeft, padding: const pw.EdgeInsets.only(top: 8), child: pw.Table(tableWidth: pw.TableWidth.min,
      border: pw.TableBorder.all(width: 0.8), defaultColumnWidth: pw.FixedColumnWidth(col),
      children: [
        if (labels) pw.TableRow(children: [for (final s in line) cell(lines(s.label, 11, w, b: true))]),
        pw.TableRow(children: [for (final s in line) cell([
          pw.SizedBox(height: 50), ...lines(s.name, 12, w, b: true, a: a),
          if (labels) ...[for (final x in [s.title, s.org]) if (x.isNotEmpty) ...lines(x, 11, w)]
          else if (s.title.isNotEmpty || s.org.isNotEmpty) ...lines('(${[s.title, s.org].where((x) => x.isNotEmpty).join(', ')})', 11, w, a: a),
        ])]),
      ]));
  }
  pw.Widget table(Block b) {
    final n = [b.cols, ...b.rows].fold(1, (a, r) => r.length > a ? r.length : a);
    final narrow = n > 1 && b.cols.isNotEmpty && RegExp(r'^(sr|no|#)', caseSensitive: false).hasMatch(b.cols.first);
    final w = [for (var i = 0; i < n; i++) narrow ? (i == 0 ? 52.0 : (full - 52) / (n - 1)) : full / n];
    pw.TableRow row(List<String> r, bool head) => pw.TableRow(repeat: head, children: [for (var i = 0; i < n; i++) cell(lines(i < r.length ? r[i] : '', 12, w[i] - 14, b: head))]);
    return pw.Table(border: pw.TableBorder.all(width: 0.7), columnWidths: {for (var i = 0; i < n; i++) i: pw.FixedColumnWidth(w[i])},
      children: [if (b.cols.any((c) => c.isNotEmpty)) row(b.cols, true), for (final r in b.rows) row(r, false)]);
  }

  final out = <pw.Widget>[];
  for (var i = 0; i < d.blocks.length; i++) {
    final b = d.blocks[i], next = i + 1 < d.blocks.length ? d.blocks[i + 1] : null;
    switch (b.t) {
      case 'page': out.add(pw.NewPage());
      case 'sig': out.addAll([for (final l in d.kind == DocKind.email ? [d.sigs] : sigLines(d.sigs)) pw.Inseparable(child: sigs(l))]);
      case 'tbl': out.add(table(b));
      case 'h' || 's' when next != null && next.isText:
        // A heading never sits alone at the bottom of a page.
        final l = text(next), n = l.length > 2 ? 2 : l.length;
        out.add(_keep([...text(b), ...l.take(n)]));
        out.addAll(l.skip(n));
        i++;
      default: out.addAll(text(b));
    }
  }
  pdf.addPage(pw.MultiPage(
    maxPages: 60,
    pageTheme: pw.PageTheme(
      pageFormat: PdfPageFormat.a4, margin: const pw.EdgeInsets.fromLTRB(20 * _mm, 44 * _mm, 20 * _mm, 34 * _mm),
      buildBackground: (_) => pw.FullPage(ignoreMargins: true, child: pw.Image(page, fit: pw.BoxFit.fill)),
    ),
    build: (_) => out,
  ));
  return pdf.save();
}

pw.Widget _keep(List<pw.Widget> c) => c.length == 1 ? c.first : pw.Inseparable(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: c));

/// The marks are drawn, so they never depend on a font having them. [y] is the line the text sits on.
void _mark(PdfGraphics c, String m, double y) {
  if (m == 'b') {
    c..drawEllipse(26, y + 3.6, 1.9, 1.9)..fillPath();
  } else if (m == 's') {
    c..moveTo(2, y + 8.5)..lineTo(11, y + 4.3)..lineTo(2, y)..closePath()..fillPath();
  } else {
    for (final (dx, dy) in const [(0.0, 3.6), (0.0, -3.6), (-3.6, 0.0), (3.6, 0.0)]) {
      final x = 6 + dx, v = y + 5 + dy;
      c..moveTo(x - 2.6, v)..lineTo(x, v + 2.6)..lineTo(x + 2.6, v)..lineTo(x, v - 2.6)..closePath()..fillPath();
    }
  }
}

String _safe(String x) => x.replaceAll('\t', ' ').replaceAll('−', '-');
