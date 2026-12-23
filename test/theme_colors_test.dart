import 'package:closet_mate/utils/constants.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() {
    appDarkMode.value = false;
    appWeatherAppearance.value = const WeatherAppearance();
  });

  test('uses readable light colors in light mode', () {
    appDarkMode.value = false;

    expect(forestInk.computeLuminance(), lessThan(0.2));
    expect(linen.computeLuminance(), greaterThan(0.8));
  });

  test('uses readable dark colors in dark mode', () {
    appDarkMode.value = true;

    expect(forestInk.computeLuminance(), greaterThan(0.8));
    expect(linen.computeLuminance(), lessThan(0.2));
  });

  test('changes the palette for different weather conditions', () {
    appDarkMode.value = false;
    appWeatherAppearance.value = const WeatherAppearance(code: 0, isDay: true);
    final sunny = linen;

    appWeatherAppearance.value = const WeatherAppearance(code: 61, isDay: true);
    final rainy = linen;

    expect(sunny, isNot(rainy));
    expect(weatherAppBar, isNot(sunny));
  });

  test('keeps the weather palette dark when dark mode is enabled', () {
    appDarkMode.value = true;
    appWeatherAppearance.value = const WeatherAppearance(
      code: 95,
      isDay: false,
    );

    expect(linen.computeLuminance(), lessThan(0.2));
    expect(forestInk.computeLuminance(), greaterThan(0.8));
    expect(weatherSurface, isNot(linen));
  });
}
