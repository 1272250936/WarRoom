import 'package:flutter/services.dart';
import 'data/store.dart';
import 'format.dart';

/// The letterhead page: the newest one uploaded, or the one that came with the app.
class Letterhead {
  static Uint8List? _own, _bundled;
  static bool _asked = false;

  static Future<Uint8List> bundled() async => _bundled ??= (await rootBundle.load('assets/letterhead.jpg')).buffer.asUint8List();
  static Future<Uint8List> get(Store s) async {
    if (!_asked) {
      try {
        final f = await s.api.newestFile('brand');
        _own = f == null ? null : await s.api.download('brand', f);
        _asked = true;
      } catch (_) {/* no internet: use what is on the phone and ask again next time */}
    }
    return _own ?? await bundled();
  }

  static Future<void> replace(Store s, Picked p) async {
    await s.api.upload('brand', 'letterhead-${now().millisecondsSinceEpoch}.${p.ext}', p.bytes, p.mime);
    _own = p.bytes;
    _asked = true;
  }

  static void forget() {
    _own = null;
    _asked = false;
  }
}
