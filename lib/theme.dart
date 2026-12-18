import 'package:material_ui/material_ui.dart';

/// Colours from the mockups.
class C {
  static const bg = Color(0xFF12141C);
  static const card = Color(0xFF1B1E2A);
  static const cardHi = Color(0xFF23263A);
  static const line = Color(0xFF2A2E3E);
  static const line2 = Color(0xFF3A3E52);
  static const text = Color(0xFFECEAF2);
  static const soft = Color(0xFFC9CBD8);
  static const muted = Color(0xFFA3A6B8);
  static const faint = Color(0xFF6B6F86);
  static const accent = Color(0xFFF2B66D);
  static const onAccent = Color(0xFF1A1407);
  static const warmCard = Color(0xFF1E1C17);
  static const warmLine = Color(0xFF3A3424);
  static const danger = Color(0xFFF2A0A0);
  static const ok = Color(0xFF9BE0C1);
}

ThemeData buildTheme() {
  final base = ThemeData.dark(useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: C.bg,
    colorScheme: base.colorScheme.copyWith(
      primary: C.accent,
      onPrimary: C.onAccent,
      surface: C.card,
      onSurface: C.text,
      error: C.danger,
    ),
    textTheme: base.textTheme.apply(bodyColor: C.text, displayColor: C.text),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: C.cardHi,
      contentTextStyle: TextStyle(color: C.text),
      behavior: SnackBarBehavior.floating,
    ),
  );
}

TextStyle heading(double size, {FontWeight weight = FontWeight.w700, Color color = C.text}) =>
    TextStyle(fontSize: size, fontWeight: weight, color: color, letterSpacing: -0.3, height: 1.2);

const TextStyle body = TextStyle(fontSize: 15, color: C.soft, height: 1.5);
const TextStyle small = TextStyle(fontSize: 13, color: C.muted, height: 1.4);
const TextStyle label = TextStyle(
    fontSize: 13, color: C.muted, letterSpacing: 1, fontWeight: FontWeight.w600);
