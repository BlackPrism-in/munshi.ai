import 'package:flutter/material.dart';

/// Munshi "Calm paper" design tokens: the same palette as the web app (public/style.css, docs/design-system.md).
/// Read them with `context.mc.<role>` so light and dark mode both work and switch live.
/// Money colours keep one meaning everywhere: [recv] (red) = you will get, [pay] (green) = you will give / money in.
@immutable
class MunshiColors extends ThemeExtension<MunshiColors> {
  const MunshiColors({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.ink,
    required this.muted,
    required this.line,
    required this.lineStrong,
    required this.brand,
    required this.brandSoft,
    required this.brandTint,
    required this.onBrand,
    required this.accent,
    required this.accentSoft,
    required this.recv,
    required this.pay,
  });

  final Color bg, surface, surface2, ink, muted, line, lineStrong;
  final Color brand, brandSoft, brandTint, onBrand;
  final Color accent, accentSoft;
  final Color recv, pay;

  /// Same in both themes.
  Color get wa => const Color(0xFF25D366);
  Color get onWa => const Color(0xFF062B16);

  /// Solid "Diye" / "Mile" buttons keep white text in both themes, like the web.
  Color get gaveBtn => const Color(0xFFC0392B);
  Color get gotBtn => const Color(0xFF146C43);

  /// Colour for a balance: red if they owe you, green if you owe them, grey if settled.
  Color tone(num t) => t > 0 ? recv : t < 0 ? pay : muted;

  static const light = MunshiColors(
    bg: Color(0xFFF6F7F4),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFEEF0EC),
    ink: Color(0xFF1B1F1D),
    muted: Color(0xFF5F6B66),
    line: Color(0xFFE2E6E1),
    lineStrong: Color(0xFFCDD3CC),
    brand: Color(0xFF0F5132),
    brandSoft: Color(0xFFEEF8F1),
    brandTint: Color(0xFFDCF3E4),
    onBrand: Color(0xFFFFFFFF),
    accent: Color(0xFFE0A100),
    accentSoft: Color(0xFFFFF8E6),
    recv: Color(0xFFB42318),
    pay: Color(0xFF146C43),
  );

  static const dark = MunshiColors(
    bg: Color(0xFF0E1311),
    surface: Color(0xFF161D19),
    surface2: Color(0xFF1D2621),
    ink: Color(0xFFE8ECE9),
    muted: Color(0xFFA2AEA8),
    line: Color(0xFF27312C),
    lineStrong: Color(0xFF36423B),
    brand: Color(0xFF4CC38A),
    brandSoft: Color(0xFF15291F),
    brandTint: Color(0xFF1B3A2A),
    onBrand: Color(0xFF062B16),
    accent: Color(0xFFF2B72A),
    accentSoft: Color(0xFF2B2412),
    recv: Color(0xFFFF8A7A),
    pay: Color(0xFF4CC38A),
  );

  @override
  MunshiColors copyWith() => this;

  @override
  MunshiColors lerp(ThemeExtension<MunshiColors>? other, double t) {
    if (other is! MunshiColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return MunshiColors(
      bg: l(bg, other.bg), surface: l(surface, other.surface), surface2: l(surface2, other.surface2),
      ink: l(ink, other.ink), muted: l(muted, other.muted), line: l(line, other.line), lineStrong: l(lineStrong, other.lineStrong),
      brand: l(brand, other.brand), brandSoft: l(brandSoft, other.brandSoft), brandTint: l(brandTint, other.brandTint), onBrand: l(onBrand, other.onBrand),
      accent: l(accent, other.accent), accentSoft: l(accentSoft, other.accentSoft), recv: l(recv, other.recv), pay: l(pay, other.pay),
    );
  }
}

extension MunshiColorsX on BuildContext {
  MunshiColors get mc => Theme.of(this).extension<MunshiColors>() ?? MunshiColors.light;
}

/// The deep brand green for full-bleed brand screens (intro, login, lock). Fixed in both themes, like the web intro.
const brandDeep = Color(0xFF0F5132);

/// Corners: 8 thumbnails, 12 buttons/fields/rows, 16 cards, 20 sheets.
const rMd = 12.0, rLg = 16.0, rXl = 20.0;

ThemeData munshiTheme(Brightness b) {
  final c = b == Brightness.dark ? MunshiColors.dark : MunshiColors.light;
  final scheme = ColorScheme.fromSeed(seedColor: brandDeep, brightness: b).copyWith(
    primary: c.brand,
    onPrimary: c.onBrand,
    primaryContainer: c.brandTint,
    onPrimaryContainer: c.ink,
    secondaryContainer: c.brandTint,
    onSecondaryContainer: c.ink,
    surface: c.surface,
    onSurface: c.ink,
    onSurfaceVariant: c.muted,
    surfaceContainerLowest: c.surface,
    surfaceContainerLow: c.surface,
    surfaceContainer: c.surface,
    surfaceContainerHigh: c.surface,
    surfaceContainerHighest: c.surface2,
    outline: c.lineStrong,
    outlineVariant: c.line,
    error: c.recv,
  );
  final field = OutlineInputBorder(borderRadius: BorderRadius.circular(rMd), borderSide: BorderSide(color: c.lineStrong));
  final buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(rMd));
  return ThemeData(
    useMaterial3: true,
    brightness: b,
    colorScheme: scheme,
    extensions: [c],
    scaffoldBackgroundColor: c.bg,
    dividerColor: c.line,
    dividerTheme: DividerThemeData(color: c.line, space: 1, thickness: 1),
    // Calm header: page colour, ink text, no bar of brand colour
    appBarTheme: AppBarTheme(
      backgroundColor: c.bg,
      foregroundColor: c.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(color: c.ink, fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -.2),
    ),
    cardTheme: CardThemeData(
      color: c.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(rLg), side: BorderSide(color: c.line)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: c.brandTint,
      elevation: 0,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontSize: 12,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
            color: s.contains(WidgetState.selected) ? c.brand : c.muted,
          )),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? c.brand : c.muted)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: c.surface,
      border: field,
      enabledBorder: field,
      focusedBorder: field.copyWith(borderSide: BorderSide(color: c.brand, width: 2)),
      hintStyle: TextStyle(color: c.muted),
      labelStyle: TextStyle(color: c.muted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(backgroundColor: c.brand, foregroundColor: c.onBrand, minimumSize: const Size(48, 48), shape: buttonShape,
          textStyle: const TextStyle(fontWeight: FontWeight.w700)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(foregroundColor: c.ink, side: BorderSide(color: c.lineStrong), minimumSize: const Size(44, 44), shape: buttonShape,
          textStyle: const TextStyle(fontWeight: FontWeight.w600)),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: c.brand, minimumSize: const Size(44, 44), shape: buttonShape)),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: c.brand, foregroundColor: c.onBrand, elevation: 2, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(rLg))),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: c.surface2,
        selectedBackgroundColor: c.surface,
        selectedForegroundColor: c.brand,
        foregroundColor: c.muted,
        side: BorderSide(color: c.line),
        shape: buttonShape,
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.surface,
      selectedColor: c.brandTint,
      side: BorderSide(color: c.lineStrong),
      labelStyle: TextStyle(color: c.ink, fontWeight: FontWeight.w600),
      shape: const StadiumBorder(),
      showCheckmark: false,
    ),
    listTileTheme: ListTileThemeData(iconColor: c.muted, textColor: c.ink),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface, surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(rXl)))),
    dialogTheme: DialogThemeData(backgroundColor: c.surface, surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(rXl))),
    snackBarTheme: SnackBarThemeData(backgroundColor: c.ink, contentTextStyle: TextStyle(color: c.bg, fontWeight: FontWeight.w500),
        behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(rMd))),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.brand, linearTrackColor: c.line),
  );
}
