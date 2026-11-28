import 'package:flutter/material.dart';

/// Tema terang pastel: biru muda + putih dengan aksen lembut.
class AppTheme {
  const AppTheme._();

  // Dasar
  static const Color background = Color(0xFFF3F8FE);
  static const Color surface = Colors.white;
  static const Color ink = Color(0xFF1D2B3A);
  static const Color inkMuted = Color(0xFF6B7C8F);
  static const Color outline = Color(0xFFE3ECF6);

  // Biru muda (warna utama)
  static const Color sky = Color(0xFF4DA8F5);
  static const Color skyDeep = Color(0xFF2B8CE0);
  static const Color skySoft = Color(0xFFDCEEFE);
  static const Color skyPale = Color(0xFFEAF4FE);

  // Aksen pastel (latar) dan pasangan tegasnya (ikon/teks)
  static const Color mint = Color(0xFFD9F4E8);
  static const Color mintDeep = Color(0xFF2FAE7C);
  static const Color peach = Color(0xFFFFE8D9);
  static const Color peachDeep = Color(0xFFF2874B);
  static const Color rose = Color(0xFFFFE1E8);
  static const Color roseDeep = Color(0xFFE5577A);
  static const Color lavender = Color(0xFFE9E5FF);
  static const Color lavenderDeep = Color(0xFF7B66E0);
  static const Color sun = Color(0xFFFFF3CC);
  static const Color sunDeep = Color(0xFFD99A00);

  static const double radius = 24;

  static List<BoxShadow> get softShadow => <BoxShadow>[
        BoxShadow(
          color: const Color(0xFF4DA8F5).withValues(alpha: 0.10),
          blurRadius: 24,
          offset: const Offset(0, 8),
        ),
      ];

  static ThemeData get lightTheme {
    final ColorScheme scheme = ColorScheme.fromSeed(
      seedColor: sky,
      brightness: Brightness.light,
    ).copyWith(
      primary: skyDeep,
      onPrimary: Colors.white,
      primaryContainer: skySoft,
      onPrimaryContainer: ink,
      secondary: mintDeep,
      tertiary: roseDeep,
      surface: surface,
      onSurface: ink,
      outline: outline,
      error: roseDeep,
    );

    final OutlineInputBorder inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: outline),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      fontFamily: 'Roboto',
      textTheme: ThemeData.light().textTheme.apply(
            bodyColor: ink,
            displayColor: ink,
          ),
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: skyDeep,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: skyDeep,
          minimumSize: const Size(0, 52),
          side: const BorderSide(color: skySoft, width: 1.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: skyDeep,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: sky, width: 1.8),
        ),
        errorBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: roseDeep),
        ),
        focusedErrorBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: roseDeep, width: 1.8),
        ),
        labelStyle: const TextStyle(color: inkMuted),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        elevation: 0,
        height: 68,
        indicatorColor: skySoft,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (Set<WidgetState> states) => TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: states.contains(WidgetState.selected) ? skyDeep : inkMuted,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (Set<WidgetState> states) => IconThemeData(
            color: states.contains(WidgetState.selected) ? skyDeep : inkMuted,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: ink,
        contentTextStyle: const TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      dividerTheme: const DividerThemeData(color: outline, thickness: 1),
    );
  }
}
