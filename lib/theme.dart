import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Light, dark or follow-the-phone, remembered between launches.
final themeMode = ValueNotifier<ThemeMode>(ThemeMode.system);

Future<void> loadThemeMode() async {
  final prefs = await SharedPreferences.getInstance();
  final i = prefs.getInt('theme') ?? 0;
  if (i >= 0 && i < ThemeMode.values.length) {
    themeMode.value = ThemeMode.values[i];
  }
}

Future<void> nextThemeMode() async {
  themeMode.value =
      ThemeMode.values[(themeMode.value.index + 1) % ThemeMode.values.length];
  final prefs = await SharedPreferences.getInstance();
  await prefs.setInt('theme', themeMode.value.index);
}

/// The one side margin every screen lines up on.
const gutter = 20.0;

/// The design's easing for everything that moves.
const ease = Cubic(.32, .72, 0, 1);

/// Zero when the phone asks for reduced motion.
Duration motion(BuildContext context, int milliseconds) => Duration(
    milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : milliseconds);

Color accent(BuildContext context) => Theme.of(context).colorScheme.primary;

ThemeData appTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  Color pick(int light, int night) => Color(dark ? night : light);
  final blue = pick(0xFF006AD1, 0xFF5AAEFF);
  final colors = ColorScheme.fromSeed(seedColor: blue, brightness: brightness)
      .copyWith(
    primary: blue,
    onPrimary: pick(0xFFFFFFFF, 0xFF00213F),
    secondaryContainer: pick(0xFFE6F1FC, 0xFF15324C),
    onSecondaryContainer: blue,
    surface: pick(0xFFFFFFFF, 0xFF131C18),
    onSurface: pick(0xFF10201A, 0xFFE8F0EC),
    onSurfaceVariant: pick(0xFF55655E, 0xFFA2B2AB),
    surfaceContainerHighest: pick(0xFFEEF1F3, 0xFF222E29),
    outlineVariant: pick(0xFFE6EAEC, 0xFF2A3631),
    outline: pick(0xFFC9D3CE, 0xFF45544D),
  );
  final base = ThemeData(
      colorScheme: colors, brightness: brightness, fontFamily: 'GoogleSans');
  return base.copyWith(
    scaffoldBackgroundColor: colors.surface,
    splashFactory: NoSplash.splashFactory,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
    }),
    appBarTheme: AppBarTheme(
      backgroundColor: colors.surface,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: gutter,
      titleTextStyle: heading(20, colors.onSurface),
    ),
    listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(horizontal: gutter)),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide.none,
      showCheckmark: false,
      backgroundColor: colors.surfaceContainerHighest,
      selectedColor: colors.secondaryContainer,
    ),
  );
}

TextStyle heading(double size, Color color) => TextStyle(
    fontFamily: 'GoogleSans',
    fontSize: size,
    fontWeight: FontWeight.w700,
    color: color);
