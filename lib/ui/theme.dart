import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The colours of the build file, section 7.
class Pal extends ThemeExtension<Pal> {
  const Pal({required this.bg, required this.card, required this.fill, required this.ink, required this.mut, required this.btn, required this.btnText, required this.bar, required this.lateBg, required this.lateText, required this.danger, required this.line, required this.soft, required this.dash});
  final Color bg, card, fill, ink, mut, btn, btnText, bar, lateBg, lateText, danger, line, soft, dash;

  static const violet = Color(0xFFD3C8FF), onViolet = Color(0xFF12121C), accent = Color(0xFF6A4DF4), record = Color(0xFFFF5F45);
  static const light = Pal(bg: Color(0xFFF7F6F3), card: Color(0xFFFFFFFF), fill: Color(0xFFECEAE4), ink: Color(0xFF12121C), mut: Color(0xFF6A6873), btn: Color(0xFF12121C), btnText: Color(0xFFFFFFFF), bar: Color(0xFF12121C), lateBg: Color(0xFFFFE3DC), lateText: Color(0xFFA8321A), danger: Color(0xFFC22A1C), line: Color(0xFFDDDAD2), soft: Color(0xFFECE7FF), dash: Color(0xFFC9C5BA));
  static const dark = Pal(bg: Color(0xFF0E0E15), card: Color(0xFF22222E), fill: Color(0xFF1D1D28), ink: Color(0xFFF6F5FA), mut: Color(0xFFA9A7B6), btn: Color(0xFFFFFFFF), btnText: Color(0xFF12121C), bar: Color(0xFF2B2B3A), lateBg: Color(0xFF4A2620), lateText: Color(0xFFFFAB9A), danger: Color(0xFFFF8A7A), line: Color(0xFF3A3A4A), soft: Color(0xFF38325A), dash: Color(0xFF4C4C5E));

  /// A small tile: the tint mixed about 45% into the card.
  Color tile(Tint t) => t == Tint.grey ? fill : Color.lerp(card, t.color, 0.45)!;
  Color dot(Tint t) => t == Tint.grey ? mut : HSLColor.fromColor(t.color).withSaturation(1).withLightness((HSLColor.fromColor(t.color).lightness * 0.84).clamp(0.0, 1.0)).toColor();
  @override
  Pal copyWith() => this;
  @override
  Pal lerp(Pal? other, double t) => t < 0.5 || other == null ? this : other;
}

enum Tint {
  violet(Color(0xFFB9A5FF)), orange(Color(0xFFFFB75E)), sky(Color(0xFFA8CFFF)), pink(Color(0xFFFFAAE9)), yellow(Color(0xFFFFE06E)), mint(Color(0xFFA3EBC1)), coral(Color(0xFFFFA08C)), grey(Color(0xFFE4E1DA));
  const Tint(this.color);
  final Color color;
}

extension Colours on BuildContext {
  Pal get c => Theme.of(this).extension<Pal>()!;
}

ThemeData theme(bool dark) {
  final p = dark ? Pal.dark : Pal.light, b = dark ? Brightness.dark : Brightness.light;
  final base = ThemeData(brightness: b, fontFamily: 'Outfit', colorScheme: ColorScheme.fromSeed(seedColor: Pal.accent, brightness: b).copyWith(primary: p.btn, onPrimary: p.btnText, surface: p.bg, onSurface: p.ink, error: p.danger));
  return base.copyWith(
    textTheme: base.textTheme.copyWith(bodyLarge: (base.textTheme.bodyLarge ?? const TextStyle()).copyWith(letterSpacing: 0)), scaffoldBackgroundColor: p.bg, canvasColor: p.bg, extensions: [p], splashFactory: NoSplash.splashFactory, highlightColor: Colors.transparent,
    textSelectionTheme: TextSelectionThemeData(cursorColor: Pal.accent, selectionColor: Pal.accent.withValues(alpha: 0.28), selectionHandleColor: Pal.accent),
    datePickerTheme: DatePickerThemeData(backgroundColor: p.card, surfaceTintColor: Colors.transparent),
  );
}

SystemUiOverlayStyle bars(bool dark) => (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: Colors.transparent, systemNavigationBarContrastEnforced: false);

/// Light, Dark or Auto, remembered on this phone.
final look = ValueNotifier(ThemeMode.light);
Future<void> loadLook() async {
  try {
    look.value = ThemeMode.values.asNameMap()[(await SharedPreferences.getInstance()).getString('look')] ?? ThemeMode.light;
  } catch (_) {/* light is the default */}
}

Future<void> setLook(ThemeMode m) async {
  look.value = m;
  await (await SharedPreferences.getInstance()).setString('look', m.name);
}
