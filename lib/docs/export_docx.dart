import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'doc.dart';

String _e(String s) => const HtmlEscape(HtmlEscapeMode.element).convert(s.replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), ''));
/// size (half points), before, after (twentieths of a point), bold, underlined, alignment, list
const _st = <String, (int, int, int, bool, bool, String, int)>{
  'date': (24, 0, 200, false, false, 'left', 0), 'dr': (22, 0, 160, false, false, 'right', 0), 'sub': (24, 0, 200, true, false, 'left', 0), 'p': (24, 0, 180, false, false, 'both', 0),
  'ttl': (40, 80, 280, true, true, 'center', 0), 'h': (30, 280, 120, true, true, 'left', 1), 's': (26, 160, 80, true, true, 'left', 2),
  'b': (24, 0, 60, false, false, 'both', 3), 'c': (21, 0, 80, false, false, 'both', 3), 'n': (21, 60, 60, false, false, 'left', 0),
};
const _ns = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"';
const _head = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n';

String _runs(String x, int size, {bool b = false, bool u = false}) => [
  for (final (t, isB) in runs(x)) '<w:r><w:rPr>${b || isB ? '<w:b/>' : ''}${u ? '<w:u w:val="single"/>' : ''}<w:sz w:val="$size"/><w:szCs w:val="$size"/></w:rPr><w:t xml:space="preserve">${_e(t)}</w:t></w:r>',
].join();
String _p(String inner, {int before = 0, int after = 0, String align = 'left', int list = 0, bool keep = false}) =>
    '<w:p><w:pPr>${keep ? '<w:keepNext/>' : ''}${list > 0 ? '<w:numPr><w:ilvl w:val="0"/><w:numId w:val="$list"/></w:numPr>' : ''}<w:spacing w:before="$before" w:after="$after"/><w:jc w:val="$align"/></w:pPr>$inner</w:p>';

const _width = 9638; // 170 mm
String _table(List<List<String>> rows, List<int> w, {bool split = true}) {
  final line = ['top', 'left', 'bottom', 'right', 'insideH', 'insideV'].map((s) => '<w:$s w:val="single" w:sz="6" w:space="0" w:color="000000"/>').join();
  return '<w:tbl><w:tblPr><w:tblW w:w="${w.fold(0, (a, x) => a + x)}" w:type="dxa"/><w:tblBorders>$line</w:tblBorders><w:tblLayout w:type="fixed"/><w:tblCellMar><w:left w:w="110" w:type="dxa"/><w:right w:w="80" w:type="dxa"/></w:tblCellMar></w:tblPr><w:tblGrid>${w.map((x) => '<w:gridCol w:w="$x"/>').join()}</w:tblGrid>'
      '${rows.map((r) => '<w:tr>${split ? '' : '<w:trPr><w:cantSplit/></w:trPr>'}${[for (final (i, c) in r.indexed) '<w:tc><w:tcPr><w:tcW w:w="${w[i]}" w:type="dxa"/></w:tcPr>$c</w:tc>'].join()}</w:tr>').join()}</w:tbl>';
}

String _sigs(Doc d) {
  if (d.sigs.isEmpty) return '';
  if (d.kind == DocKind.email) {
    final s = d.sigs.first;
    return _p(_runs('Warm regards,', 24), before: 120) + _p(_runs(s.name, 24, b: true)) + [s.title, s.org].where((x) => x.isNotEmpty).map((x) => _p(_runs(x, 24))).join();
  }
  final labels = d.sigs.any((s) => s.label.isNotEmpty), al = labels ? 'left' : 'center', one = _width ~/ (d.sigs.length < sigsAcross ? d.sigs.length : sigsAcross);
  return [for (final line in sigLines(d.sigs)) _p('', after: 80) + _table([
    if (labels) [for (final s in line) _p(_runs(s.label, 22, b: true), keep: true, before: 30, after: 50)],
    [for (final s in line) _p(_runs(s.name.isEmpty ? ' ' : s.name, 24, b: true), before: 1000, align: al, keep: true) + (labels
        ? [s.title, s.org].where((x) => x.isNotEmpty).map((x) => _p(_runs(x, 22), align: al)).join()
        : (s.title + s.org).isEmpty ? '' : _p(_runs('(${[s.title, s.org].where((x) => x.isNotEmpty).join(', ')})', 22), align: al, after: 50))],
  ], List.filled(line.length, one), split: false)].join() + _p('');
}

String _block(Block b, Doc d) {
  if (b.t == 'page') return '<w:p><w:r><w:br w:type="page"/></w:r></w:p>';
  if (b.t == 'sig') return _sigs(d);
  if (b.t == 'tbl') {
    final all = [if (b.cols.any((c) => c.isNotEmpty)) b.cols, ...b.rows], n = all.fold(1, (a, r) => r.length > a ? r.length : a);
    final narrow = n > 1 && b.cols.isNotEmpty && RegExp(r'^(sr|no|#)', caseSensitive: false).hasMatch(b.cols.first);
    final w = narrow ? [1000, ...List.filled(n - 1, (_width - 1000) ~/ (n - 1))] : List.filled(n, _width ~/ n);
    return _table([for (final r in all) [for (var i = 0; i < n; i++) _p(_runs(i < r.length ? r[i] : '', 24, b: identical(r, b.cols)), before: 30, after: 50)]], w) + _p('');
  }
  final (size, before, after, bo, u, al, list) = _st[b.t]!;
  return _p(_runs(b.x, size, b: bo, u: u), before: before, after: after, align: al, list: list, keep: const ['h', 's', 'sub'].contains(b.t));
}

/// A Word file with the letterhead behind the text on every page.
Uint8List toDocx(Doc d, {required Uint8List letterhead}) {
  final png = letterhead.length > 4 && letterhead[0] == 0x89, ext = png ? 'png' : 'jpg';
  const cx = 7560310, cy = 10692130;
  String lvl(int id, String ch, int left, int sz) => '<w:abstractNum w:abstractNumId="$id"><w:multiLevelType w:val="singleLevel"/><w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="bullet"/><w:lvlText w:val="$ch"/><w:lvlJc w:val="left"/><w:pPr><w:ind w:left="$left" w:hanging="340"/></w:pPr><w:rPr><w:rFonts w:ascii="Segoe UI Symbol" w:hAnsi="Segoe UI Symbol" w:cs="Segoe UI Symbol" w:hint="default"/><w:b w:val="0"/><w:u w:val="none"/><w:sz w:val="$sz"/></w:rPr></w:lvl></w:abstractNum>';
  final files = <String, List<int>>{
    '[Content_Types].xml': utf8.encode('$_head<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Default Extension="$ext" ContentType="image/${png ? 'png' : 'jpeg'}"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/><Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/><Override PartName="/word/numbering.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml"/><Override PartName="/word/header1.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml"/><Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/></Types>'),
    '_rels/.rels': utf8.encode('$_head<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/></Relationships>'),
    'docProps/core.xml': utf8.encode('$_head<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>${_e(d.title)}</dc:title><dc:creator>Team Aarohan</dc:creator></cp:coreProperties>'),
    'word/_rels/document.xml.rels': utf8.encode('$_head<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering" Target="numbering.xml"/><Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/header" Target="header1.xml"/></Relationships>'),
    'word/_rels/header1.xml.rels': utf8.encode('$_head<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/letterhead.$ext"/></Relationships>'),
    'word/media/letterhead.$ext': letterhead,
    'word/styles.xml': utf8.encode('$_head<w:styles $_ns><w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Times New Roman" w:hAnsi="Times New Roman" w:eastAsia="Times New Roman" w:cs="Times New Roman"/><w:sz w:val="24"/><w:szCs w:val="24"/><w:lang w:val="en-IN"/></w:rPr></w:rPrDefault><w:pPrDefault/></w:docDefaults><w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style></w:styles>'),
    'word/numbering.xml': utf8.encode('$_head<w:numbering $_ns>${lvl(1, '❖', 360, 24)}${lvl(2, '➤', 420, 24)}${lvl(3, '●', 760, 14)}<w:num w:numId="1"><w:abstractNumId w:val="1"/></w:num><w:num w:numId="2"><w:abstractNumId w:val="2"/></w:num><w:num w:numId="3"><w:abstractNumId w:val="3"/></w:num></w:numbering>'),
    'word/header1.xml': utf8.encode('$_head<w:hdr $_ns><w:p><w:r><w:drawing><wp:anchor distT="0" distB="0" distL="0" distR="0" simplePos="0" relativeHeight="1" behindDoc="1" locked="0" layoutInCell="1" allowOverlap="1"><wp:simplePos x="0" y="0"/><wp:positionH relativeFrom="page"><wp:posOffset>0</wp:posOffset></wp:positionH><wp:positionV relativeFrom="page"><wp:posOffset>0</wp:posOffset></wp:positionV><wp:extent cx="$cx" cy="$cy"/><wp:effectExtent l="0" t="0" r="0" b="0"/><wp:wrapNone/><wp:docPr id="1" name="Letterhead"/><wp:cNvGraphicFramePr/><a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture"><pic:pic><pic:nvPicPr><pic:cNvPr id="1" name="Letterhead"/><pic:cNvPicPr/></pic:nvPicPr><pic:blipFill><a:blip r:embed="rId1"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill><pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic></a:graphicData></a:graphic></wp:anchor></w:drawing></w:r></w:p></w:hdr>'),
    'word/document.xml': utf8.encode('$_head<w:document $_ns><w:body>${d.blocks.map((b) => _block(b, d)).join()}<w:sectPr><w:headerReference w:type="default" r:id="rId3"/><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="2495" w:right="1134" w:bottom="1928" w:left="1134" w:header="200" w:footer="200" w:gutter="0"/></w:sectPr></w:body></w:document>'),
  };
  final zip = Archive();
  files.forEach((n, b) => zip.addFile(ArchiveFile(n, b.length, b)));
  return ZipEncoder().encodeBytes(zip);
}
