import 'package:flutter/material.dart';

/// Tema aplikasi (dark & light).
///
/// Dark: latar navy gelap dengan kartu sedikit lebih terang + border tipis.
/// Light: latar abu kebiruan terang dengan kartu putih berborder lembut.
/// Semua sudut membulat konsisten (14-24) ala Material 3 modern.
class AppTheme {
  static const seed = Color(0xFF4F7CFF);

  static ThemeData _build({
    required Brightness brightness,
    required Color scaffold,
    required Color surface,
    required Color card,
    required Color border,
    required Color inputFill,
    required Color seedColor,
    double cardElevation = 0,
  }) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: seedColor,
          brightness: brightness,
        ).copyWith(
          primary: seedColor,
          onPrimary: Colors.white,
          primaryContainer: seedColor.withValues(alpha: 0.22),
          onPrimaryContainer: brightness == Brightness.dark
              ? Colors.white
              : seedColor,
          tertiary: seedColor,
          surface: surface,
          // surfaceContainer* dipakai kartu/bubble; samakan dengan warna kartu.
          surfaceContainer: card,
          surfaceContainerHighest: card,
          outlineVariant: border,
        );

    final radius14 = BorderRadius.circular(14);
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );
    final buttonMin = WidgetStatePropertyAll<Size>(const Size(64, 46));

    return ThemeData(
      brightness: brightness,
      useMaterial3: true,
      fontFamily: 'PlusJakartaSans',
      textTheme:
          (brightness == Brightness.dark
                  ? Typography.material2021().white
                  : Typography.material2021().black)
              .apply(fontFamily: 'PlusJakartaSans')
              .copyWith(
                displaySmall: const TextStyle(
                  fontFamily: 'SpaceGrotesk',
                  fontWeight: FontWeight.w700,
                ),
                headlineSmall: const TextStyle(
                  fontFamily: 'SpaceGrotesk',
                  fontWeight: FontWeight.w700,
                ),
                titleLarge: const TextStyle(
                  fontFamily: 'SpaceGrotesk',
                  fontWeight: FontWeight.w700,
                ),
                titleMedium: const TextStyle(
                  fontFamily: 'SpaceGrotesk',
                  fontWeight: FontWeight.w600,
                ),
              ),
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffold,
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        shape: Border(bottom: BorderSide(color: border, width: 0.8)),
        titleTextStyle: TextStyle(
          fontFamily: 'SpaceGrotesk',
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
        ),
        iconTheme: IconThemeData(color: scheme.onSurfaceVariant),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: scheme.primaryContainer,
        indicatorShape: const StadiumBorder(),
        elevation: 0,
        height: 68,
        iconTheme: WidgetStatePropertyAll(
          IconThemeData(color: scheme.onSurfaceVariant, size: 24),
        ),
        labelTextStyle: WidgetStatePropertyAll(
          TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w500,
            color: scheme.onSurfaceVariant,
          ),
        ),
      ),
      cardTheme: CardThemeData(
        color: card,
        surfaceTintColor: Colors.transparent,
        elevation: cardElevation,
        shadowColor: brightness == Brightness.light
            ? scheme.primary.withValues(alpha: 0.14)
            : null,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: border),
        ),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 0.8, space: 1),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.onSurfaceVariant,
        minTileHeight: 56,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: inputFill,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: radius14,
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius14,
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius14,
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
        hintStyle: TextStyle(color: scheme.outline),
        labelStyle: TextStyle(color: scheme.onSurfaceVariant),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          minimumSize: buttonMin,
          shape: WidgetStatePropertyAll(buttonShape),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          minimumSize: buttonMin,
          shape: WidgetStatePropertyAll(buttonShape),
          side: WidgetStatePropertyAll(BorderSide(color: border)),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(buttonShape),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide(color: border),
        backgroundColor: card,
        selectedColor: scheme.primaryContainer,
        labelStyle: TextStyle(fontSize: 12.5, color: scheme.onSurface),
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        elevation: 0,
        titleTextStyle: TextStyle(
          fontFamily: 'SpaceGrotesk',
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        elevation: 0,
        backgroundColor: surface,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      ),
      popupMenuTheme: PopupMenuThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        elevation: 4,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary),
      sliderTheme: SliderThemeData(
        thumbColor: scheme.primary,
        activeTrackColor: scheme.primary,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStatePropertyAll(scheme.onPrimary),
      ),
    );
  }

  static ThemeData dark({Color seedColor = seed, bool amoled = false}) =>
      _build(
        brightness: Brightness.dark,
        scaffold: amoled ? const Color(0xFF000000) : const Color(0xFF0A0E13),
        surface: amoled ? const Color(0xFF000000) : const Color(0xFF0E141C),
        card: amoled ? const Color(0xFF0B0B0B) : const Color(0xFF151D28),
        border: amoled ? const Color(0xFF262626) : const Color(0xFF232F3E),
        inputFill: amoled ? const Color(0xFF0B0B0B) : const Color(0xFF151D28),
        seedColor: seedColor,
      );

  static ThemeData light({Color seedColor = seed}) => _build(
    brightness: Brightness.light,
    scaffold: const Color(0xFFEBEFF7),
    surface: Colors.white,
    card: Colors.white,
    border: const Color(0xFFDDE5F0),
    inputFill: const Color(0xFFF4F7FC),
    seedColor: seedColor,
    cardElevation: 1.5,
  );
}
