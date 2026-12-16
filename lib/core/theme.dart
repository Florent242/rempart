import 'package:flutter/material.dart';

/// Palette « papier & encre » : ivoire, encre végétale, terre cuite, laiton.
class AppColors {
  static const Color bg = Color(0xFFF3EEE3);
  static const Color bgDeep = Color(0xFFE6DECD);
  static const Color surface = Color(0xFFFBF8F1);
  static const Color surfaceLight = Color(0xFFEFE8D8);
  static const Color border = Color(0xFFD8CEBB);
  static const Color borderStrong = Color(0xFFBEB19A);
  static const Color text = Color(0xFF20261F);
  static const Color textMuted = Color(0xFF6E6A5D);
  static const Color ink = Color(0xFF1B2924);
  static const Color inkSoft = Color(0xFF2C3E36);

  // Accents et couleurs des joueurs : tons sourds, lisibles sur papier comme
  // sur les cases ivoire du plateau.
  static const Color mint = Color(0xFF2C6E57);
  static const Color red = Color(0xFFB8452F);
  static const Color blue = Color(0xFF3C6188);
  static const Color gold = Color(0xFFB58324);
  static const Color purple = Color(0xFF6E4E86);
  static const Color orange = Color(0xFFC0642D);

  static const Color tile = Color(0xFFF2E9D4);
  static const Color tileEdge = Color(0xFFCDBF9F);
  static const Color wood = Color(0xFF8A5A34);
  static const Color woodLight = Color(0xFFB07A47);
  static const Color fragile = Color(0xFFC25A32);

  static const List<Color> players = [mint, red, blue, gold, purple, orange];

  static Color playerColor(int index) => players[index % players.length];
}

/// Styles typographiques maison : Gelasio (serif) pour les titres,
/// Inter pour le texte d'interface.
class AppText {
  static const String serif = 'Gelasio';
  static const String sans = 'Inter';

  static TextStyle display({
    double size = 30,
    FontWeight weight = FontWeight.w700,
    Color color = AppColors.text,
    double height = 1.12,
    bool italic = false,
  }) {
    return TextStyle(
      fontFamily: serif,
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      fontStyle: italic ? FontStyle.italic : FontStyle.normal,
    );
  }

  static TextStyle body({
    double size = 13,
    FontWeight weight = FontWeight.w400,
    Color color = AppColors.textMuted,
    double height = 1.4,
  }) {
    return TextStyle(
      fontFamily: sans,
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
    );
  }

  static const TextStyle sectionLabel = TextStyle(
    fontFamily: sans,
    fontSize: 10.5,
    fontWeight: FontWeight.w600,
    letterSpacing: 1.0,
    color: AppColors.textMuted,
  );

  static const TextStyle titleSerif = TextStyle(
    fontFamily: serif,
    fontSize: 20,
    fontWeight: FontWeight.w700,
    color: AppColors.text,
    height: 1.1,
  );
}

ThemeData buildAppTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: AppColors.mint,
        brightness: Brightness.light,
      ).copyWith(
        primary: AppColors.mint,
        onPrimary: const Color(0xFFFFFDF8),
        secondary: AppColors.gold,
        onSecondary: const Color(0xFFFFFDF8),
        surface: AppColors.surface,
        onSurface: AppColors.text,
        error: AppColors.red,
        outline: AppColors.borderStrong,
      );

  final baseText = ThemeData.light().textTheme.apply(
    fontFamily: AppText.sans,
    bodyColor: AppColors.text,
    displayColor: AppColors.text,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.bg,
    fontFamily: AppText.sans,
    textTheme: baseText.copyWith(
      displayLarge: AppText.display(size: 40, height: 1.05),
      displayMedium: AppText.display(size: 34, height: 1.08),
      headlineMedium: AppText.display(size: 26),
      headlineSmall: AppText.display(size: 22),
      titleLarge: AppText.display(size: 19),
      titleMedium: const TextStyle(
        fontFamily: AppText.sans,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: AppColors.text,
      ),
      titleSmall: const TextStyle(
        fontFamily: AppText.sans,
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        color: AppColors.text,
      ),
      bodyLarge: const TextStyle(
        fontFamily: AppText.sans,
        fontSize: 15,
        color: AppColors.text,
        height: 1.4,
      ),
      bodyMedium: const TextStyle(
        fontFamily: AppText.sans,
        fontSize: 14,
        color: AppColors.text,
        height: 1.38,
      ),
      bodySmall: const TextStyle(
        fontFamily: AppText.sans,
        fontSize: 12,
        color: AppColors.textMuted,
        height: 1.38,
      ),
      labelLarge: const TextStyle(
        fontFamily: AppText.sans,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
      ),
      labelMedium: const TextStyle(
        fontFamily: AppText.sans,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
      ),
      labelSmall: const TextStyle(
        fontFamily: AppText.sans,
        fontSize: 10.5,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.8,
        color: AppColors.textMuted,
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      foregroundColor: AppColors.text,
      titleTextStyle: AppText.display(size: 20),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.ink,
        foregroundColor: const Color(0xFFFBF8F1),
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(
          fontFamily: AppText.sans,
          fontWeight: FontWeight.w600,
          fontSize: 14.5,
          letterSpacing: 0.1,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.ink,
        side: const BorderSide(color: AppColors.borderStrong, width: 1.2),
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(
          fontFamily: AppText.sans,
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.mint,
        textStyle: const TextStyle(
          fontFamily: AppText.sans,
          fontWeight: FontWeight.w600,
          fontSize: 13.5,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.mint, width: 1.5),
      ),
      labelStyle: const TextStyle(color: AppColors.textMuted, fontSize: 13.5),
      hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 13.5),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.ink,
      contentTextStyle: const TextStyle(
        fontFamily: AppText.sans,
        color: Color(0xFFFBF8F1),
        fontSize: 13,
      ),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      titleTextStyle: AppText.display(size: 20),
      contentTextStyle: const TextStyle(
        fontFamily: AppText.sans,
        fontSize: 13.5,
        color: AppColors.text,
        height: 1.45,
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: AppColors.border,
      thickness: 1,
      space: 1,
    ),
  );
}
