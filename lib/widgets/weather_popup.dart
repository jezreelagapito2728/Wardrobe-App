import 'dart:async' show immutable;

import 'package:flutter/material.dart';
import 'package:wardrobe_app/utils/constants.dart';

/// Popup screen shown when user taps the weather display in the app bar.
/// Shows current location and weather details with a background color
/// that matches the current weather condition (light or dark mode).
///
/// Uses [WeatherAppearance] / [WeatherPalette] from the app's theme so the
/// background color is consistent with the rest of the app (sky/condition-based).
class WeatherPopup extends StatelessWidget {
  /// Creates a [WeatherPopup] with the given [weatherData] and [locationInfo].
  const WeatherPopup({
    super.key,
    required this.weatherData,
    required this.locationInfo,
  });

  /// Current weather data from the weather service.
  final WeatherData weatherData;

  /// Location info (city, country, detail) from geolocation.
  final _GeoLocation locationInfo;

  /// Build the popup content for the current weather condition.
  Color _buildBackgroundColor() {
    final appearance = appWeatherAppearance.value;
    final palette = appearance.palette(dark: appDarkMode.value);
    return palette.background;
  }

  TextStyle _buildTextStyle(Color color) {
    final appearance = appWeatherAppearance.value;
    final palette = appearance.palette(dark: appDarkMode.value);
    return TextStyle(
      color: palette.foreground,
      fontSize: 16,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bgColor = _buildBackgroundColor();
    final textStyle = _buildTextStyle(bgColor);

    return Center(
      child: Container(
        // Background matches the weather-driven palette
        color: bgColor,
        constraints: const BoxConstraints(maxWidth: 400),
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Weather icon
            Icon(
              _iconFor(weatherData.weatherCode, weatherData.isDay),
              size: 64,
              color: textStyle.color,
            ),
            const SizedBox(height: 12),

            // Location
            Text(
              '${locationInfo.name}${locationInfo.detail.isNotEmpty ? ', $locationInfo.detail' : ''}',
              style: textStyle.copyWith(fontSize: 18, fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),

            // Temperature
            Text(
              '${weatherData.temperatureC.round()}°C',
              style: textStyle.copyWith(fontSize: 48, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),

            // Weather description
            Text(
              weatherData.description,
              style: textStyle.copyWith(
                fontSize: 16,
                color: textStyle.color.withValues(alpha: 0.7),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),

            // Additional details row
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Humidity
                _DetailIcon(
                  icon: Icons.water,
                  label: '${weatherData.humidity}%',
                ),
                const SizedBox(width: 24),
                // Wind
                _DetailIcon(
                  icon: Icons.air,
                  label: '${(weatherData.windKmh).round()} km/h',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Returns the appropriate [IconData] for the given weather code and day/night mode.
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
}

/// A small detail item shown in a pill/chip style within the popup.
class _DetailIcon extends StatelessWidget {
  const _DetailIcon({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final appearance = appWeatherAppearance.value;
    final palette = appearance.palette(dark: appDarkMode.value);
    return Row(
      children: [
        Icon(icon, size: 16, color: palette.foreground),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            color: palette.foreground,
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}