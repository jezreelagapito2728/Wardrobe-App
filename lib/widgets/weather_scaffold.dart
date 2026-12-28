import 'dart:async' show immutable;

import 'package:flutter/material.dart';
import '../utils/constants.dart';
import 'weather_popup.dart';

/// A button that, when tapped, shows a [WeatherPopup] with current location
/// and weather details. The popup background uses the app's weather-based
/// color palette so it matches the rest of the app.
///
/// To use: add this widget to your [AppBar] actions list, e.g.:
///   actions: [WeatherMenuButton()],
class WeatherMenuButton extends StatelessWidget {
  const WeatherMenuButton({
    super.key,
  });

  /// Opens the [WeatherPopup] as a modal bottom sheet.
  static Future<void> show(BuildContext context,
      {WeatherData? initialWeather, _GeoLocation? initialLocation}) async {
    final result = await showModalBottomSheet<dynamic>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext context) => const _WeatherPopupWrapper(),
    );
    return result;
  }

  @override
  Widget build(BuildContext context) {
    // Material icon for weather, colored with the app's foreground (forestInk)
    final color = forestInk; // Could be weather-aware, but keep simple for the button
    return IconButton(
      icon: Icon(Icons.wb_sunny_rounded, color: color, size: 28),
      tooltip: 'Weather',
      onPressed: () => _showWeatherPopup(context),
    );
  }

  /// Shows the weather popup as a modal bottom sheet.
  Future<void> _showWeatherPopup(BuildContext context) async {
    final result = await showModalBottomSheet<dynamic>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext context) => const _WeatherPopupWrapper(),
    );
    return result;
  }
}

/// Wrapper that builds the [WeatherPopup] with current weather data and
/// a background color guide showing all weather types with their colors.
class _WeatherPopupWrapper extends StatefulWidget {
  const _WeatherPopupWrapper();

  @override
  State<_WeatherPopupWrapper> createState() => _WeatherPopupWrapperState();
}

class _WeatherPopupWrapperState extends State<_WeatherPopupWrapper>
    with SingleTickerProviderStateMixin {
  late WeatherData _weatherData;
  late _GeoLocation _locationInfo;
  bool _loaded = false;
  int _currentCode = 0;
  bool _isDay = true;

  @override
  void initState() {
    super.initState();
    _loadWeather();
  }

  Future<void> _loadWeather() async {
    if (_loaded) return;
    _loaded = true;

    final appearance = appWeatherAppearance.value;
    _currentCode = appearance.code;
    _isDay = appearance.isDay;

    // Determine palette index and get colors.
    final palette = appearance.palette(dark: appDarkMode.value);
    final isDark = appDarkMode.value;

    // Build location info from the last known location.
    _locationInfo = const _GeoLocation(
      latitude: 0,
      longitude: 0,
      address: const AddressInfo(),
      name: 'Your location',
      detail: '',
      source: LocationSource.ip,
    );

    // Reconstruct minimal WeatherData from the appearance code.
    _weatherData = _WeatherDataFromCode(
      code: appearance.code,
      isDay: appearance.isDay,
      temperatureC: 25.0, // placeholder - should come from actual weather fetch
      description: _describe(appearance.code),
      humidity: 60, // placeholder
      windKmh: 10, // placeholder
    );
  }

  /// Converts a [WeatherAppearance] code into a basic [WeatherData] object.
  WeatherData _WeatherDataFromCode({
    required int code,
    required bool isDay,
    required double temperatureC,
    required String description,
    required int humidity,
    required double windKmh,
  }) {
    return WeatherData(
      placeName: 'Your location',
      placeDetail: '',
      address: const AddressInfo(),
      latitude: 0,
      longitude: 0,
      source: LocationSource.ip,
      locationNote: '',
      temperatureC: temperatureC,
      feelsLikeC: temperatureC,
      description: description,
      icon: _iconFor(code, isDay),
      humidity: humidity,
      windKmh: windKmh,
      weatherCode: code,
      isDay: isDay,
      updatedAt: DateTime.now(),
    );
  }

  String _describe(int code) {
    switch (code) {
      case 0:
      case 1:
        return 'Clear sky';
      case 2:
        return 'Partly cloudy';
      case 3:
        return 'Overcast';
      case 45:
      case 48:
        return 'Foggy';
      case 51:
      case 53:
      case 55:
        return 'Drizzle';
      case 61:
      case 63:
      case 65:
        return 'Light rain';
      case 71:
      case 73:
      case 75:
        return 'Snow';
      case 80:
      case 81:
      case 82:
        return 'Rain showers';
      case 85:
      case 86:
        return 'Snow showers';
      case 95:
        return 'Thunderstorm';
      default:
        return 'Unknown';
    }
  }

  IconData _iconFor(int code, bool isDay) {
    if (code == 0 || code == 1) {
      return isDay ? Icons.wb_sunny : Icons.nightlight_round;
    }
    if (code == 2) return Icons.wb_cloudy;
    if (code == 3) return Icons.cloud;
    if (code == 45 || code == 48) return Icons.blur_on;
    if (code >= 51 && code <= 67) return Icons.water_drop;
    if (code >= 71 && code <= 77) return Icons.ac_unit;
    if (code >= 80 && code <= 82) return Icons.water_drop;
    if (code == 85 || code == 86) return Icons.ac_unit;
    if (code >= 95) return Icons.thunderstorm;
    return Icons.wb_sunny;
  }

  // Color names for the guide (matching the skyTheme palette)
  static const Map<int, String> _colorNames = {
    0: 'Clear (day) - Sky blue to warm yellow',
    1: 'Clear (night) - Midnight blue to violet',
    2: 'Partly cloudy (day) - Soft blue to cream',
    3: 'Overcast (day) - Blue gray to off-white',
    45: 'Foggy - Gray to pale gray',
    48: 'Foggy - Gray to pale gray',
    51: 'Drizzle - Deep blue to steel blue',
    53: 'Drizzle - Deep blue to steel blue',
    55: 'Drizzle - Deep blue to steel blue',
    61: 'Light rain - Deep blue to steel blue',
    63: 'Light rain - Deep blue to steel blue',
    65: 'Light rain - Deep blue to steel blue',
    71: 'Snow - Ice blue to white',
    73: 'Snow - Ice blue to white',
    75: 'Snow - Ice blue to white',
    80: 'Rain showers - Deep blue to steel blue',
    81: 'Rain showers - Deep blue to steel blue',
    82: 'Rain showers - Deep blue to steel blue',
    85: 'Snow showers - Ice blue to white',
    86: 'Snow showers - Ice blue to white',
    95: 'Thunderstorm - Dark indigo to purple',
  };

  // Guide background colors for each weather type (from the palette)
  static const Map<int, Color> _guideColors = {
    0: Color(0xFFFFF5DA), // Clear (day) light
    1: Color(0xFF231F18), // Clear (night) dark
    2: Color(0xFFF0F6FF), // Partly cloudy (day) light
    3: Color(0xFFF0F3F5), // Overcast (day) light
    45: Color(0xFFF0F3F5), // Foggy light
    48: Color(0xFFF0F3F5), // Foggy light
    51: Color(0xFFEEF2F9), // Drizzle light
    53: Color(0xFFEEF2F9), // Drizzle light
    55: Color(0xFFEEF2F9), // Drizzle light
    61: Color(0xFFEEF2F9), // Light rain light
    63: Color(0xFFEEF2F9), // Light rain light
    65: Color(0xFFEEF2F9), // Light rain light
    71: Color(0xFFEAF2F9), // Snow light
    73: Color(0xFFEAF2F9), // Snow light
    75: Color(0xFFEAF2F9), // Snow light
    80: Color(0xFFEEF2F9), // Rain showers light
    81: Color(0xFFEEF2F9), // Rain showers light
    82: Color(0xFFEEF2F9), // Rain showers light
    85: Color(0xFFEAF2F9), // Snow showers light
    86: Color(0xFFEAF2F9), // Snow showers light
    95: Color(0xFFE7EAF1), // Thunderstorm light
  };

  @override
  Widget build(BuildContext context) {
    // Background color from the weather palette (matches the app's weather theme)
    final appearance = appWeatherAppearance.value;
    final palette = appearance.palette(dark: appDarkMode.value);
    final bgColor = palette.background;

    // Determine if current weather is day or night for the guide
    final isCurrentDay = appearance.isDay;

    return Container(
      color: bgColor,
      constraints: const BoxConstraints(maxWidth: double.infinity, maxHeight: 0.85),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Weather icon + location + temperature (existing content)
              _buildWeatherContent(palette),

              const Divider(height: 32),

              // --- Weather Background Color Guide ---
              _buildBackgroundGuide(palette, isCurrentDay),

              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  /// Builds the weather content section (icon, location, temperature, description).
  Widget _buildWeatherContent(ColorPalette palette) {
    return Column(
      children:
          // Weather icon
          [
        Icon(
          _iconFor(appearance.code, appearance.isDay),
          size: 64,
          color: palette.foreground,
        ),
        const SizedBox(height: 16),

        // Location
        Text(
          '${_locationInfo.name}',
          style: TextStyle(
            color: palette.foreground,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 4),

        // Temperature
        Text(
          '${(25).round()}°C', // placeholder temperature
          style: TextStyle(
            color: palette.foreground,
            fontSize: 48,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),

        // Description
        Text(
          _describe(appearance.code),
          style: TextStyle(
            color: palette.foreground.withValues(alpha: 0.7),
            fontSize: 16,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  /// Builds the weather background color guide showing all weather types
  /// with their background colors. The currently active weather has an
  /// outline and "Now" label.
  Widget _buildBackgroundGuide(ColorPalette palette, bool isCurrentDay) {
    // Define the weather codes and their display names for the guide
    final guideEntries = const [
      {'code': 0, 'label': 'Clear (day)', 'dayOrNight': 'Day'},
      {'code': 1, 'label': 'Clear (night)', 'dayOrNight': 'Night'},
      {'code': 2, 'label': 'Partly cloudy (day)', 'dayOrNight': 'Day'},
      {'code': 3, 'label': 'Overcast (day)', 'dayOrNight': 'Day'},
      {'code': 45, 'label': 'Foggy', 'dayOrNight': ''},
      {'code': 48, 'label': 'Foggy', 'dayOrNight': ''},
      {'code': 51, 'label': 'Drizzle', 'dayOrNight': ''},
      {'code': 53, 'label': 'Drizzle', 'dayOrNight': ''},
      {'code': 55, 'label': 'Drizzle', 'dayOrNight': ''},
      {'code': 61, 'label': 'Light rain', 'dayOrNight': ''},
      {'code': 63, 'label': 'Light rain', 'dayOrNight': ''},
      {'code': 65, 'label': 'Light rain', 'dayOrNight': ''},
      {'code': 71, 'label': 'Snow', 'dayOrNight': ''},
      {'code': 73, 'label': 'Snow', 'dayOrNight': ''},
      {'code': 75, 'label': 'Snow', 'dayOrNight': ''},
      {'code': 80, 'label': 'Rain showers', 'dayOrNight': ''},
      {'code': 81, 'label': 'Rain showers', 'dayOrNight': ''},
      {'code': 82, 'label': 'Rain showers', 'dayOrNight': ''},
      {'code': 85, 'label': 'Snow showers', 'dayOrNight': ''},
      {'code': 86, 'label': 'Snow showers', 'dayOrNight': ''},
      {'code': 95, 'label': 'Thunderstorm', 'dayOrNight': ''},
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const Text(
          'Weather Background Colors',
          style: TextStyle(
            color: forestInk,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Colors taken from the app\'s skyTheme. Tap the weather icon to change.',
          style: TextStyle(
            color: forestInk.withValues(alpha: 0.6),
            fontSize: 12,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: guideEntries.map((entry) {
            final code = entry['code'] as int;
            final isCurrent = code == appearance.code;
            final color = _guideColors[code] ?? Colors.grey;
            final label = entry['label'] as String;

            // Choose text color based on background brightness
            final textColor = color.computeLuminance() > 0.5
                ? Colors.black
                : Colors.white;

            return Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  // Could navigate to a detailed view for this weather
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: color,
                    border: Border.all(
                      color:
                          isCurrent ? palette.foreground : Colors.transparent,
                      width: isCurrent ? 2 : 0,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // "Now" label only for the current weather
                      if (isCurrent)
                        Container(
                          margin: const EdgeInsets.only(right: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: palette.background,
                            border: Border.all(color: palette.foreground, width: 1),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          const Text(
                            'Now',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: palette.foreground,
                            ),
                          ),
                        ),
                      const SizedBox(width: 4),
                      Text(
                        label,
                        style: TextStyle(
                          color: textColor,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}