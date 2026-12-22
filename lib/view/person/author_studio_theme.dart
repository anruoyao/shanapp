import 'package:flutter/material.dart';

/// Visual language used only by the author studio.
///
/// It is intentionally isolated from the reader/store palette. The studio is
/// an editorial workspace: soft paper, quiet warm details and a slate cover
/// surface, with the platform's blue retained only for navigation affordances.
class AuthorStudioTheme extends StatelessWidget {
  const AuthorStudioTheme({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final palette = StudioPalette(dark: dark);
    final scheme = dark
        ? ColorScheme.dark(
            primary: palette.accent,
            onPrimary: palette.accentInk,
            secondary: palette.slateLight,
            surface: palette.surface,
            onSurface: palette.ink,
            error: palette.danger,
          )
        : ColorScheme.light(
            primary: palette.accent,
            onPrimary: palette.accentInk,
            secondary: palette.slateDark,
            surface: palette.surface,
            onSurface: palette.ink,
            error: palette.danger,
          );

    return Theme(
      data: ThemeData(
        useMaterial3: true,
        brightness: dark ? Brightness.dark : Brightness.light,
        colorScheme: scheme,
        scaffoldBackgroundColor: palette.background,
        canvasColor: palette.surface,
        dividerColor: palette.line,
        fontFamily: 'HarmonyOSSansSC',
        visualDensity: VisualDensity.standard,
        splashFactory: InkSparkle.splashFactory,
        appBarTheme: AppBarTheme(
          backgroundColor: palette.surface,
          foregroundColor: palette.ink,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: true,
          titleTextStyle: TextStyle(
            color: palette.ink,
            fontSize: 17,
            fontWeight: FontWeight.w600,
            fontFamily: 'HarmonyOSSansSC',
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(foregroundColor: palette.accent),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: palette.accent,
            foregroundColor: palette.accentInk,
            elevation: 0,
            minimumSize: const Size(44, 44),
            shape: const StadiumBorder(),
            textStyle: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: palette.accent,
            minimumSize: const Size(44, 44),
            side: BorderSide(color: palette.line),
            shape: const StadiumBorder(),
          ),
        ),
      ),
      child: child,
    );
  }
}

/// Small, named token set shared by every screen in the author app.
@immutable
class StudioPalette {
  const StudioPalette({required this.dark});

  final bool dark;

  factory StudioPalette.of(BuildContext context) =>
      StudioPalette(dark: Theme.of(context).brightness == Brightness.dark);

  bool get isDark => dark;

  Color get background =>
      dark ? const Color(0xFF17191D) : const Color(0xFFF8F8F8);
  Color get surface => dark ? const Color(0xFF22252B) : Colors.white;
  Color get inset => dark ? const Color(0xFF2B2F36) : const Color(0xFFF1F2F4);
  Color get ink => dark ? const Color(0xFFF2F2F2) : const Color(0xFF222326);
  Color get secondary =>
      dark ? const Color(0xFFB6BAC2) : const Color(0xFF686B70);
  Color get muted => dark ? const Color(0xFF888D96) : const Color(0xFF9B9EA4);
  Color get line => dark ? const Color(0xFF343840) : const Color(0xFFE8E9EB);

  /// The reference's restrained coral is used for meaningful writing actions,
  /// chart series and active status—not as a page-wide brand wash.
  Color get accent => const Color(0xFFF26734);
  Color get accentInk => Colors.white;
  Color get softAccent =>
      dark ? const Color(0xFF323849) : const Color(0xFFEEF1FA);
  Color get danger => dark ? const Color(0xFFFF827F) : const Color(0xFFE34F4C);
  Color get scrim => Colors.black.withValues(alpha: dark ? .56 : .38);

  Color get slateLight => const Color(0xFF8297B4);
  Color get slateDark => const Color(0xFF687FAB);

  Color get calendarAccent =>
      dark ? const Color(0xFFFF9A76) : const Color(0xFFE86B43);
}
