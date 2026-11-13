import 'package:flutter/material.dart';
import 'models/core_vocab.dart';

/// The ONLY place colors are defined. Muted, low-stimulation palette.
class BoloTheme {
  static const background = Color(0xFFF6F4EF);
  static const card = Color(0xFFFFFFFF);
  static const cardBorder = Color(0xFFD8D3C8);
  static const cardPressed = Color(0xFFE8E4DA);
  static const text = Color(0xFF4A4A44);
  static const tabActive = Color(0xFFA8BCA1);
  static const tabInactive = Color(0xFFE3E0D8);

  static const wordType = <WordType, Color>{
    WordType.people: Color(0xFFF3E3A6),
    WordType.action: Color(0xFFCFE3C2),
    WordType.describe: Color(0xFFC9DBEC),
    WordType.thing: Color(0xFFF2D2B3),
    WordType.social: Color(0xFFF0CFDA),
    WordType.question: Color(0xFFDCD0EA),
    WordType.little: Color(0xFFE3E0D8),
  };
}

ThemeData boloThemeData() => ThemeData(
      scaffoldBackgroundColor: BoloTheme.background,
      colorScheme: ColorScheme.fromSeed(
          seedColor: BoloTheme.tabActive, surface: BoloTheme.background),
      splashFactory: NoSplash.splashFactory, // no ripple animations
      useMaterial3: true,
    );
