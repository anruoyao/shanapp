import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

/// Design tokens tuned to the shbook WAP pages.
///
/// The storefront is a flat, editorial layout: near-white page canvas,
/// white content blocks separated by hairlines, a blue link/channel accent
/// and a dark-slate primary button.
class AppColors {
  AppColors._();

  // Interactive accent (WAP links / active channel).
  static const Color brand = Color(0xFF2563EB);
  static const Color brandPressed = Color(0xFF1D4ED8);
  static const Color brandSoft = Color(0xFFEAF2FF);

  /// Dark-slate primary action (WAP 「立即阅读」 button).
  static const Color cta = Color(0xFF41495E);
  static const Color ctaPressed = Color(0xFF333A4A);

  /// Warm gold used by active category tabs in the WAP pages.
  static const Color gold = Color(0xFFD59530);

  /// Vermilion used by WAP section title bars / rank numbers.
  static const Color sectionAccent = Color(0xFFED424B);

  /// Active theme accent (skin / WAP blue).
  static Color accentOf(BuildContext context) =>
      Theme.of(context).colorScheme.primary;

  /// Soft fill of the active accent (~8% alpha by default).
  static Color accentSoftOf(BuildContext context, {double alpha = 0.08}) =>
      Theme.of(context).colorScheme.primary.withValues(alpha: alpha);

  // Surfaces
  static const Color scaffold = Color(0xFFF6F7F9);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color divider = Color(0xFFECEEF0);
  static const Color cardBorder = Color(0xFFE1E5EA);
  static const Color fill = Color(0xFFF2F3F5);
  static const Color fillStrong = Color(0xFFE9EBEE);

  // Text
  static const Color textPrimary = Color(0xFF33373D);
  static const Color textSecondary = Color(0xFF626A75);
  static const Color textTertiary = Color(0xFF969BA3);
  static const Color textOnBrand = Color(0xFFFFFFFF);
  static const Color textOnDark = Color(0xFFE8EAED);

  // Semantic
  static const Color danger = Color(0xFFED424B);
  static const Color updateBadge = Color(0xFFED424B);

  // Reader paper (product defaults)
  static const Color paperWhite = Color(0xFFFFFFFF);
  static const Color paperCream = Color(0xFFF5F1E8);
  static const Color paperGreen = Color(0xFFCCE8CF);
  static const Color paperNight = Color(0xFF111111);

  static const Color inkOnLight = Color(0xFF33373D);
  static const Color inkOnGreen = Color(0xFF1F3A24);
  static const Color inkOnNight = Color(0xB3FFFFFF); // ~70% white

  // Dark chrome
  static const Color scaffoldDark = Color(0xFF0F1115);
  static const Color surfaceDark = Color(0xFF191B20);
  static const Color dividerDark = Color(0xFF2A2D34);
}

/// Editorial palette shared by storefront, category and detail pages.
class AppPalette {
  const AppPalette({required this.dark});

  factory AppPalette.of(BuildContext context) =>
      AppPalette(dark: Theme.of(context).brightness == Brightness.dark);

  final bool dark;

  /// Page background. WAP uses a cool near-white canvas.
  Color get canvas =>
      dark ? const Color(0xFF0F1115) : const Color(0xFFF6F7F9);

  /// Raised surface (sheets, cards, nav bars).
  Color get sheet =>
      dark ? const Color(0xFF191B20) : const Color(0xFFFFFFFF);

  /// Quiet fill for search fields, chips and icon wells.
  Color get fill => dark ? const Color(0xFF24262C) : const Color(0xFFF2F3F5);

  /// Slightly stronger fill (pressed states, separators inside fills).
  Color get fillStrong =>
      dark ? const Color(0xFF2E3138) : const Color(0xFFE9EBEE);

  Color get ink => dark ? const Color(0xFFE9EAED) : const Color(0xFF33373D);
  Color get inkSecondary =>
      dark ? const Color(0xFFA6ABB6) : const Color(0xFF626A75);

  /// Hints and low-emphasis metadata.
  Color get inkTertiary =>
      dark ? const Color(0xFF747A87) : const Color(0xFF969BA3);

  Color get hairline =>
      dark ? const Color(0xFF2A2D34) : const Color(0xFFECEEF0);

  /// Hairline used on the outer edge of white content blocks.
  Color get cardBorder =>
      dark ? const Color(0xFF2E3138) : const Color(0xFFE1E5EA);

  /// WAP blue: links, active channels, selected tabs.
  Color get accent =>
      dark ? const Color(0xFF6E94FF) : const Color(0xFF2563EB);
  Color get accentDeep =>
      dark ? const Color(0xFF4C7BFF) : const Color(0xFF1D4ED8);
  Color get onAccent => const Color(0xFFFFFFFF);
  Color get accentSoft => accent.withValues(alpha: dark ? 0.16 : 0.08);

  /// Dark-slate primary action, as used by the WAP reader CTA.
  Color get cta => dark ? const Color(0xFF515A70) : const Color(0xFF41495E);
  Color get ctaPressed =>
      dark ? const Color(0xFF41495E) : const Color(0xFF333A4A);
  Color get onCta => const Color(0xFFFFFFFF);

  /// Section title bar / rank numbers.
  Color get sectionAccent =>
      dark ? const Color(0xFFFF6B73) : const Color(0xFFED424B);

  /// Rating / trophy gold.
  Color get gold => dark ? const Color(0xFFE8B45F) : const Color(0xFFD59530);

  /// Cover elevation — WAP covers are nearly flat.
  List<BoxShadow> get coverShadow => [
    BoxShadow(
      color: Colors.black.withValues(alpha: dark ? 0.45 : 0.08),
      blurRadius: 6,
      offset: const Offset(0, 2),
    ),
  ];

  List<BoxShadow> get cardShadow => [
    BoxShadow(
      color: Colors.black.withValues(alpha: dark ? 0.30 : 0.03),
      blurRadius: 12,
      offset: const Offset(0, 4),
    ),
  ];
}

class AppDimens {
  AppDimens._();

  /// WAP pages keep a compact 12pt gutter.
  static const double pagePadding = 12;
  static const double coverRadius = 3;
  static const double cardRadius = 12;
  static const double searchBarHeight = 34;
  static const double ctaHeight = 44;

  /// WAP covers: 60×80 shelf, 56×78 rows.
  static const double coverAspect = 0.75;
  static const int shelfColumns = 3;
  static const double shelfSpacing = 12;
  static const double shelfRunSpacing = 16;
}

class AppShadows {
  AppShadows._();

  static List<BoxShadow> cover = [
    BoxShadow(
      color: const Color(0x14000000),
      blurRadius: 4,
      offset: const Offset(0, 2),
    ),
  ];

  static List<BoxShadow> softBar = [
    BoxShadow(
      color: const Color(0x0A000000),
      blurRadius: 6,
      offset: const Offset(0, -1),
    ),
  ];
}

/// 全局页面切换动画：横向滑入（iOS 风格视差），替代 Android 默认的缩放渐变。
const PageTransitionsTheme appPageTransitionsTheme = PageTransitionsTheme(
  builders: <TargetPlatform, PageTransitionsBuilder>{
    TargetPlatform.android: CupertinoPageTransitionsBuilder(),
    TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
  },
);

/// Builds a flat WAP-like theme: white surfaces, blue links and slate CTA.
ThemeData buildWeReadTheme({
  required bool dark,
  String? fontFamily,
  Color? accent,
}) {
  final link = accent ?? AppColors.brand;
  final base = dark
      ? ColorScheme.dark(
          primary: link,
          secondary: link,
          surface: AppColors.surfaceDark,
          onSurface: AppColors.textOnDark,
          error: AppColors.danger,
        )
      : ColorScheme.light(
          primary: link,
          secondary: link,
          surface: AppColors.surface,
          onSurface: AppColors.textPrimary,
          error: AppColors.danger,
        );

  final scaffold = dark ? AppColors.scaffoldDark : AppColors.scaffold;
  final onSurface = dark ? AppColors.textOnDark : AppColors.textPrimary;

  return ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    colorScheme: base,
    primaryColor: AppColors.cta,
    scaffoldBackgroundColor: scaffold,
    fontFamily: fontFamily,
    pageTransitionsTheme: appPageTransitionsTheme,
    appBarTheme: AppBarTheme(
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      backgroundColor: dark ? AppColors.surfaceDark : AppColors.surface,
      foregroundColor: onSurface,
      surfaceTintColor: Colors.transparent,
      iconTheme: IconThemeData(color: onSurface),
      titleTextStyle: TextStyle(
        color: onSurface,
        fontSize: 16,
        fontWeight: FontWeight.w600,
        fontFamily: fontFamily,
      ),
    ),
    bottomNavigationBarTheme: BottomNavigationBarThemeData(
      backgroundColor: dark ? AppColors.surfaceDark : AppColors.surface,
      selectedItemColor: dark ? const Color(0xFFAEB6C8) : const Color(0xFF555D78),
      unselectedItemColor: AppColors.textTertiary,
      type: BottomNavigationBarType.fixed,
      elevation: 0,
      selectedLabelStyle: const TextStyle(fontSize: 10),
      unselectedLabelStyle: const TextStyle(fontSize: 10),
    ),
    dividerColor: dark ? AppColors.dividerDark : AppColors.divider,
    cardTheme: CardThemeData(
      elevation: 0,
      color: dark ? AppColors.surfaceDark : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppDimens.cardRadius),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: AppColors.cta,
      foregroundColor: AppColors.textOnBrand,
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: link),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.cta,
        foregroundColor: AppColors.textOnBrand,
        elevation: 0,
        minimumSize: const Size(0, AppDimens.ctaHeight),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
        ),
      ),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: link,
      thumbColor: link,
      inactiveTrackColor: link.withValues(alpha: 0.2),
      overlayColor: link.withValues(alpha: 0.12),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.selected)) return link;
        return null;
      }),
      trackColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.selected)) {
          return link.withValues(alpha: 0.45);
        }
        return null;
      }),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: dark ? AppColors.surfaceDark : AppColors.fill,
      selectedColor: link.withValues(alpha: 0.08),
      checkmarkColor: link,
      labelStyle: TextStyle(
        color: onSurface,
        fontSize: 12,
        fontFamily: fontFamily,
      ),
      secondaryLabelStyle: TextStyle(
        color: link,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        fontFamily: fontFamily,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: dark ? AppColors.dividerDark : AppColors.divider,
        ),
      ),
    ),
  );
}
