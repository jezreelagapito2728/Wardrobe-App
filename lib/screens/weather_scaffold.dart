import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/weather_service.dart';
import '../utils/constants.dart';
import '../widgets/app_drawer.dart';
import 'plan_page.dart'
    show currentWeather, weatherStatusIcon, weatherStatusLabel;

/// Gradient and matching text color for the current weather.
({List<Color> colors, Color text}) skyTheme(int? code, bool isNight) {
  const dark = Color(0xFF0E2A47);
  const light = Colors.white;

  if (code == null) {
    return (colors: [weatherSurface, linen], text: forestInk);
  }
  if (code >= 95) {
    // thunderstorm
    return (
      colors: const [Color(0xFF1E1B3A), Color(0xFF3B3566), Color(0xFF5D5488)],
      text: light,
    );
  }
  if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82)) {
    // drizzle, rain, showers
    return (
      colors: const [Color(0xFF1F3B53), Color(0xFF355F7D), Color(0xFF4F7C99)],
      text: light,
    );
  }
  if ((code >= 71 && code <= 77) || code == 85 || code == 86) {
    // snow
    return (
      colors: const [Color(0xFFBFDDF3), Color(0xFFE1F0FB), Color(0xFFFFFFFF)],
      text: dark,
    );
  }
  if (code == 45 || code == 48) {
    // fog
    return (
      colors: const [Color(0xFFB8BFC2), Color(0xFFD8DCDD), Color(0xFFF1F2F2)],
      text: dark,
    );
  }
  if (isNight) {
    return code >= 3
        ? (
          colors: const [
            Color(0xFF1A2233),
            Color(0xFF33405A),
            Color(0xFF56627A),
          ],
          text: light,
        )
        : (
          colors: const [
            Color(0xFF0B1437),
            Color(0xFF233266),
            Color(0xFF4A4E8C),
          ],
          text: light,
        );
  }
  if (code == 3) {
    // overcast
    return (
      colors: const [Color(0xFFA9B8C6), Color(0xFFCBD5DE), Color(0xFFEDF0F3)],
      text: dark,
    );
  }
  if (code == 2) {
    // partly cloudy
    return (
      colors: const [Color(0xFF9CC4E8), Color(0xFFD3E4F2), Color(0xFFF5EEDC)],
      text: dark,
    );
  }
  // clear and sunny
  return (
    colors: const [Color(0xFF8FD0FF), Color(0xFFCDEBFF), Color(0xFFFFE3A8)],
    text: dark,
  );
}

/// Full details of the latest weather, including the location.
final ValueNotifier<WeatherData?> currentWeatherData = ValueNotifier(null);
final ValueNotifier<bool> _loading = ValueNotifier(false);

/// Saves a new reading so every screen shows the same weather and location.
void shareWeather(WeatherData data) {
  currentWeatherData.value = data;
  currentWeather.value = (
    code: data.weatherCode,
    temperature: data.temperatureC,
  );
  appWeatherAppearance.value = WeatherAppearance(
    code: data.weatherCode,
    isDay: data.isDay,
  );
}

Future<void> _fetchWeather() async {
  if (_loading.value) return;
  _loading.value = true;
  try {
    shareWeather(await WeatherService.fetchCurrentWeather());
  } catch (error) {
    debugPrint('Could not detect the weather: $error');
  } finally {
    _loading.value = false;
  }
}

/// Current weather and place for the app bar. Tap for details.
class WeatherStatusPill extends StatelessWidget {
  const WeatherStatusPill({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([currentWeatherData, _loading]),
      builder: (context, _) {
        final data = currentWeatherData.value;
        final loading = _loading.value;
        final place = data?.placeName ?? '';

        return WeatherBarBox(
          child: InkWell(
            borderRadius: BorderRadius.circular(26),
            onTap: () => _showWeatherPopup(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        data == null
                            ? Icons.cloud_off_rounded
                            : weatherStatusIcon(data.weatherCode),
                        size: 20,
                        color: forestInk,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          data != null
                              ? '${data.temperatureC.round()}°C · '
                                  '${weatherStatusLabel(data.weatherCode)}'
                              : loading
                              ? 'Updating…'
                              : 'Weather unavailable',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: forestInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (place.isNotEmpty)
                    Text(
                      place,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: forestInk.withValues(alpha: 0.65),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

void _showWeatherPopup(BuildContext context) {
  if (currentWeatherData.value == null) _fetchWeather();
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: weatherSurface,
    builder:
        (sheetContext) => SafeArea(
          top: false,
          child: ListenableBuilder(
            listenable: Listenable.merge([currentWeatherData, _loading]),
            builder: (context, _) {
              final data = currentWeatherData.value;
              final loading = _loading.value;
              final style = TextStyle(color: forestInk, fontSize: 14);
              final heading = TextStyle(
                color: forestInk,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              );

              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Current weather', style: heading),
                    const SizedBox(height: 8),
                    if (data == null)
                      Text(
                        loading
                            ? 'Detecting your weather…'
                            : "Couldn't detect the weather.",
                        style: style,
                      )
                    else ...[
                      Row(
                        children: [
                          Icon(
                            weatherStatusIcon(data.weatherCode),
                            size: 44,
                            color: forestInk,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              '${data.temperatureC.round()}°C · '
                              '${weatherStatusLabel(data.weatherCode)}',
                              style: heading.copyWith(fontSize: 24),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Feels like ${data.feelsLikeC.round()}°C · '
                        'Humidity ${data.humidity}% · '
                        'Wind ${data.windKmh.round()} km/h',
                        style: style,
                      ),
                      const SizedBox(height: 20),
                      Text('Current location', style: heading),
                      const SizedBox(height: 8),
                      Text(data.placeName, style: style),
                      if (data.address.formatted.isNotEmpty)
                        Text(data.address.formatted, style: style),
                      if (data.source == LocationSource.ip)
                        Text(
                          'Approximate location, based on your internet connection.',
                          style: style.copyWith(fontStyle: FontStyle.italic),
                        ),
                    ],
                    const SizedBox(height: 20),
                    const WeatherColorGuide(),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: loading ? null : _fetchWeather,
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(loading ? 'Updating…' : 'Refresh'),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
  );
}

/// Full-screen gradient that follows the current weather.
class WeatherGradient extends StatefulWidget {
  final Widget Function(BuildContext context, Color textColor) builder;

  const WeatherGradient({super.key, required this.builder});

  @override
  State<WeatherGradient> createState() => _WeatherGradientState();
}

class _WeatherGradientState extends State<WeatherGradient> {
  @override
  void initState() {
    super.initState();
    if (currentWeatherData.value == null) _fetchWeather();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: currentWeather,
      builder: (context, weather, _) {
        final hour = DateTime.now().hour;
        final sky = skyTheme(weather?.code, hour < 6 || hour >= 18);

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value:
              sky.text.computeLuminance() > 0.5
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 600),
            width: double.infinity,
            height: double.infinity,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: sky.colors,
              ),
            ),
            child: widget.builder(context, sky.text),
          ),
        );
      },
    );
  }
}

/// Rounded floating box used by every part of the top bar.
class WeatherBarBox extends StatelessWidget {
  final Widget child;

  const WeatherBarBox({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 52, minWidth: 52),
      decoration: BoxDecoration(
        color: linen.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}

/// The drawer button on its own. Must be placed below a Scaffold.
class WeatherMenuButton extends StatelessWidget {
  const WeatherMenuButton({super.key});

  @override
  Widget build(BuildContext context) {
    return WeatherBarBox(
      child: IconButton(
        tooltip: 'Menu',
        onPressed: () => Scaffold.of(context).openDrawer(),
        icon: Icon(Icons.menu_rounded, color: forestInk),
      ),
    );
  }
}

/// Common layout: weather gradient, floating app bar and a content panel.
class WeatherScaffold extends StatelessWidget {
  final String? title;
  final List<Widget> actions;
  final bool showWeather;
  final Widget drawer;
  final Widget body;

  const WeatherScaffold({
    super.key,
    this.title,
    this.actions = const [],
    this.showWeather = false,
    required this.drawer,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      drawer: drawer,
      body: WeatherGradient(
        builder:
            (context, _) => SafeArea(
              bottom: false,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                    child: Row(
                      children: [
                        const WeatherMenuButton(),
                        const SizedBox(width: 8),
                        if (showWeather)
                          const Expanded(child: WeatherStatusPill())
                        else
                        Expanded(
                          child: WeatherBarBox(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 6,
                              ),
                              child:
                                  Center(
                                    heightFactor: 1,
                                    child: Text(
                                      title ?? '',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w800,
                                        color: forestInk,
                                      ),
                                    ),
                                  ),
                            ),
                          ),
                        ),
                        // Each button gets its own container.
                        for (final action in actions) ...[
                          const SizedBox(width: 8),
                          WeatherBarBox(child: action),
                        ],
                      ],
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Material(
                        color: colors.surface.withValues(alpha: 0.86),
                        clipBehavior: Clip.antiAlias,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(28),
                        ),
                        child:
                            showWeather && title != null
                                ? Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        20,
                                        14,
                                        20,
                                        4,
                                      ),
                                      child:
                                          Text(
                                            title ?? '',
                                            style: TextStyle(
                                              fontSize: 22,
                                              fontWeight: FontWeight.w800,
                                              color: colors.onSurface,
                                            ),
                                          ),
                                    ),
                                    Expanded(child: body),
                                  ],
                                )
                                : body,
                      ),
                    ),
                  ),
                ],
              ),
            ),
      ),
    );
  }
}
/// Guide to the background color used for each kind of weather.
/// Colors come from [skyTheme], so the guide always matches the screen.
class WeatherColorGuide extends StatelessWidget {
  const WeatherColorGuide({super.key});

  // (weather, color name, sample weather code, night)
  static const _entries = <(String, String, int, bool)>[
    ('Clear or mostly clear (day)', 'Sky blue to warm yellow', 0, false),
    ('Partly cloudy (day)', 'Soft blue to cream', 2, false),
    ('Overcast (day)', 'Blue gray to off-white', 3, false),
    ('Clear or partly cloudy (night)', 'Midnight blue to violet', 0, true),
    ('Overcast (night)', 'Dark slate to gray blue', 3, true),
    ('Foggy', 'Gray to pale gray', 45, false),
    ('Drizzle, rain or showers', 'Deep blue to steel blue', 61, false),
    ('Snow', 'Ice blue to white', 71, false),
    ('Thunderstorm', 'Dark indigo to purple', 95, false),
  ];

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: currentWeather,
      builder: (context, weather, _) {
        final hour = DateTime.now().hour;
        final current =
            weather == null
                ? null
                : skyTheme(weather.code, hour < 6 || hour >= 18).colors;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Background color guide',
              style: TextStyle(
                color: forestInk,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'The screen background changes with the current weather. '
              'Night colors apply from 6 PM to 6 AM.',
              style: TextStyle(
                color: forestInk.withValues(alpha: 0.7),
                fontSize: 13,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 10),
            for (final (title, colorName, code, night) in _entries)
              _row(title, colorName, skyTheme(code, night).colors, current),
          ],
        );
      },
    );
  }

  Widget _row(
    String title,
    String colorName,
    List<Color> colors,
    List<Color>? current,
  ) {
    final active = listEquals(colors, current);

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: active ? forestInk : Colors.transparent,
          width: 2,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 40,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: forestInk.withValues(alpha: 0.2)),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: colors,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: forestInk,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  colorName,
                  style: TextStyle(
                    color: forestInk.withValues(alpha: 0.65),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          if (active)
            Text(
              'Now',
              style: TextStyle(
                color: forestInk,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
        ],
      ),
    );
  }
}