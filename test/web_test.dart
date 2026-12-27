import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Tab;
import 'package:flutter_test/flutter_test.dart';
import 'package:warroom/contacts/pdf.dart';
import 'package:warroom/contacts/sheet.dart';
import 'package:warroom/main.dart';
import 'package:warroom/ui/theme.dart';
import 'package:warroom/update.dart';

/// What only the website does. The website itself is opened in a real browser by tools/web-check.mjs.
void main() {
  test('a PDF list gives the same contacts without the phone\'s zlib', () {
    for (final f in Directory('test/files').listSync().whereType<File>().where((f) => f.path.endsWith('.pdf'))) {
      List<String> read() => [for (final c in contactsIn(analyse(f.readAsBytesSync())).contacts) '${c.name} ${c.phone}'];
      plainInflate = false;
      final want = read();
      plainInflate = true;
      final got = read();
      plainInflate = false;
      expect(want, isNotEmpty, reason: f.path);
      expect(got, want, reason: f.path);
    }
  });
  test('a new version is noticed, and a bad answer is not one', () {
    expect([isNewer('{"build_number":"5"}', '4'), isNewer('{"build_number":"4"}', '4'), isNewer('<html>', '4'), isNewer('{}', '4'), isNewer('{"build_number":"5"}', '')], [true, false, false, false, false]);
  });
  testWidgets('phone width on a computer, room at the bottom on an iPhone', (t) async {
    Size? size;
    double? low;
    Future<void> at(double w) => t.pumpWidget(MediaQuery(data: MediaQueryData(size: Size(w, 800)), child: Directionality(textDirection: TextDirection.ltr, child: MaterialApp(theme: theme(false), builder: (c, _) => MediaQuery(data: MediaQueryData(size: Size(w, 800)), child: Framed(web: true, child: Builder(builder: (c) {
      size = MediaQuery.sizeOf(c);
      low = MediaQuery.paddingOf(c).bottom;
      return const SizedBox.expand();
    }))), home: const SizedBox()))));
    await at(1400);
    expect([size!.width, low], [560, 0]);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await at(390);
    debugDefaultTargetPlatformOverride = null;
    expect([size!.width, low], [390, 16]);
  });
}
