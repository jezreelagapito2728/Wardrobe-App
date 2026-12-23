// Shared weather-aware app palette and mint accent colors.

import 'package:flutter/material.dart';

@immutable
class WeatherAppearance {
  final int code;
  final bool isDay;

  const WeatherAppearance({this.code = 0, this.isDay = true});

  WeatherPalette palette({required bool dark}) {
    final condition =
        code == 0 || code == 1
            ? (isDay ? 0 : 7)
            : code == 2
            ? 1
            : code == 3
            ? 2
            : code == 45 || code == 48
            ? 3
            : (code >= 51 && code <= 67) || (code >= 80 && code <= 82)
            ? 4
            : (code >= 71 && code <= 77) || code == 85 || code == 86
            ? 5
            : code >= 95
            ? 6
            : 2;

    const lightPalettes = [
      WeatherPalette(
        background: Color(0xFFFFF5DA),
        surface: Color(0xFFFFFCF4),
        appBar: Color(0xFFFFE7B0),
        foreground: Color(0xFF302819),
        accent: Color(0xFFB97400),
      ),
      WeatherPalette(
        background: Color(0xFFF0F6FF),
        surface: Color(0xFFFCFEFF),
        appBar: Color(0xFFDCEBFC),
        foreground: Color(0xFF1C2D43),
        accent: Color(0xFF397BB8),
      ),
      WeatherPalette(
        background: Color(0xFFF0F3F5),
        surface: Color(0xFFFFFFFF),
        appBar: Color(0xFFDDE4E8),
        foreground: Color(0xFF27353E),
        accent: Color(0xFF657D89),
      ),
      WeatherPalette(
        background: Color(0xFFEEF3F1),
        surface: Color(0xFFFFFFFF),
        appBar: Color(0xFFDDE7E3),
        foreground: Color(0xFF283832),
        accent: Color(0xFF718B83),
      ),
      WeatherPalette(
        background: Color(0xFFEAF2F9),
        surface: Color(0xFFF8FBFF),
        appBar: Color(0xFFD1E0ED),
        foreground: Color(0xFF203245),
        accent: Color(0xFF367AA5),
      ),
      WeatherPalette(
        background: Color(0xFFF1F7FC),
        surface: Color(0xFFFFFFFF),
        appBar: Color(0xFFDDEAF5),
        foreground: Color(0xFF263746),
        accent: Color(0xFF568BB2),
      ),
      WeatherPalette(
        background: Color(0xFFE7EAF1),
        surface: Color(0xFFF7F8FC),
        appBar: Color(0xFFCED4E1),
        foreground: Color(0xFF232B3A),
        accent: Color(0xFF647797),
      ),
      WeatherPalette(
        background: Color(0xFFE9EDFA),
        surface: Color(0xFFF8FAFF),
        appBar: Color(0xFFD5DDF2),
        foreground: Color(0xFF202A44),
        accent: Color(0xFF6F80B6),
      ),
    ];
    const darkPalettes = [
      WeatherPalette(
        background: Color(0xFF231F18),
        surface: Color(0xFF302A1F),
        appBar: Color(0xFF39301B),
        foreground: Color(0xFFFFF5DB),
        accent: Color(0xFFFFD166),
      ),
      WeatherPalette(
        background: Color(0xFF182337),
        surface: Color(0xFF222F45),
        appBar: Color(0xFF2B3D58),
        foreground: Color(0xFFEAF3FF),
        accent: Color(0xFF8DC8FF),
      ),
      WeatherPalette(
        background: Color(0xFF1D252B),
        surface: Color(0xFF29343A),
        appBar: Color(0xFF334047),
        foreground: Color(0xFFEDF3F5),
        accent: Color(0xFFB4C7D0),
      ),
      WeatherPalette(
        background: Color(0xFF1C2928),
        surface: Color(0xFF273735),
        appBar: Color(0xFF314542),
        foreground: Color(0xFFE9F3F0),
        accent: Color(0xFFA5C9BE),
      ),
      WeatherPalette(
        background: Color(0xFF142332),
        surface: Color(0xFF1E3042),
        appBar: Color(0xFF283D52),
        foreground: Color(0xFFE7F3FF),
        accent: Color(0xFF8AC7F2),
      ),
      WeatherPalette(
        background: Color(0xFF1B2A38),
        surface: Color(0xFF263949),
        appBar: Color(0xFF30485D),
        foreground: Color(0xFFECF7FF),
        accent: Color(0xFF9BD4F5),
      ),
      WeatherPalette(
        background: Color(0xFF171E2B),
        surface: Color(0xFF222C3B),
        appBar: Color(0xFF2D3A4E),
        foreground: Color(0xFFF1F3FF),
        accent: Color(0xFFADBCE5),
      ),
      WeatherPalette(
        background: Color(0xFF10172B),
        surface: Color(0xFF1A2440),
        appBar: Color(0xFF252F4D),
        foreground: Color(0xFFEBF0FF),
        accent: Color(0xFFB4C4FF),
      ),
    ];

    return (dark ? darkPalettes : lightPalettes)[condition];
  }
}

@immutable
class WeatherPalette {
  final Color background;
  final Color surface;
  final Color appBar;
  final Color foreground;
  final Color accent;

  const WeatherPalette({
    required this.background,
    required this.surface,
    required this.appBar,
    required this.foreground,
    required this.accent,
  });
}

final ValueNotifier<WeatherAppearance> appWeatherAppearance = ValueNotifier(
  const WeatherAppearance(),
);

class _WeatherAwareDarkMode extends ValueNotifier<bool> {
  _WeatherAwareDarkMode() : super(false) {
    appWeatherAppearance.addListener(_notifyPaletteChanged);
  }

  void _notifyPaletteChanged() => notifyListeners();

  @override
  void dispose() {
    appWeatherAppearance.removeListener(_notifyPaletteChanged);
    super.dispose();
  }
}

final ValueNotifier<bool> appDarkMode = _WeatherAwareDarkMode();

WeatherPalette get appWeatherPalette =>
    appWeatherAppearance.value.palette(dark: appDarkMode.value);

Color get forestInk => appWeatherPalette.foreground;
Color get linen => appWeatherPalette.background;
Color get weatherSurface => appWeatherPalette.surface;
Color get weatherAppBar => appWeatherPalette.appBar;
Color get weatherAccent => appWeatherPalette.accent;
const Color softSage = Color(0xFF72C6A0); // Mint

// Extended palette for variations
const Color forestInkLight = Color(0xFF26766A);
const Color forestInkLighter = Color(0xFF399C82);
const Color linenDark = Color(0xFFF3E9CE);
const Color linenDarker = Color(0xFFE8D9B3);
const Color softSageDark = Color(0xFF51A982);
const Color softSageLight = Color(0xFFA0E2BE);

// Semantic colors
const Color successGreen = Color(0xFF218C63);
const Color warningAmber = Color(0xFFF2A541);
const Color errorRed = Color(0xFFE45D5D);
const Color infoBlue = Color(0xFF3298C9);

// Gradient definitions
LinearGradient get forestGradient => LinearGradient(
  colors: [forestInk, forestInkLight],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

const LinearGradient sageGradient = LinearGradient(
  colors: [softSage, softSageDark],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

LinearGradient get linenGradient => LinearGradient(
  colors: [linen, linenDark],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

// Helper extensions
extension ColorExtensions on Color {
  Color withAlphaValue(double alpha) => withValues(alpha: alpha);

  // Forest Ink variations
  static Color get forestInk10 => forestInk.withValues(alpha: 0.1);
  static Color get forestInk20 => forestInk.withValues(alpha: 0.2);
  static Color get forestInk30 => forestInk.withValues(alpha: 0.3);
  static Color get forestInk40 => forestInk.withValues(alpha: 0.4);
  static Color get forestInk50 => forestInk.withValues(alpha: 0.5);
  static Color get forestInk60 => forestInk.withValues(alpha: 0.6);

  // Linen variations
  static Color get linen10 => linen.withValues(alpha: 0.1);
  static Color get linen20 => linen.withValues(alpha: 0.2);
  static Color get linen30 => linen.withValues(alpha: 0.3);

  // Soft Sage variations
  static Color get softSage10 => softSage.withValues(alpha: 0.1);
  static Color get softSage20 => softSage.withValues(alpha: 0.2);
  static Color get softSage30 => softSage.withValues(alpha: 0.3);
  static Color get softSage40 => softSage.withValues(alpha: 0.4);
}
