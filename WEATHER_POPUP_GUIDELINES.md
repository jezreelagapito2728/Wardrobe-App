# Weather Popup Screen Guidelines

## Overview
When the user clicks on the weather display in the app bar/drawer, a popup screen appears showing:
- Current location (city/area)
- Current weather condition with temperature
- Background color matches the active weather theme

The popup background color must match the `WeatherPalette.background` color for the current weather code.

## Weather Code → Background Color Mapping

### Light Mode Backgrounds
| Weather Code | Condition | Background Color | HEX |
|---|---|---|---|
| **0** | Clear sky (day) | `0xFFFFF5DA` | `#FFFFF5DA` |
| **1** | Mainly clear (day) | `0xFFFFF5DA` | `#FFFFF5DA` |
| **2** | Partly cloudy | `0xFFF0F6FF` | `#FFF0F6FF` |
| **3** | Overcast | `0xFFF0F3F5` | `#FFF0F3F5` |
| **45, 48** | Foggy | `0xFFF0F3F5` | `#FFF0F3F5` |
| **51-67** | Drizzle | `0xFFEEF2F9` | `#FFEEF2F9` |
| **80-82** | Rain showers | `0xFFEEF2F9` | `#FFEEF2F9` |
| **71-77** | Snow | `0xFFEAF2F9` | `#FFEAF2F9` |
| **85-86** | Snow showers | `0xFFEAF2F9` | `#FFEAF2F9` |
| **95+** | Thunderstorm | `0xFFE7EAF1` | `#FFE7EAF1` |

### Dark Mode Backgrounds
| Weather Code | Condition | Background Color | HEX |
|---|---|---|---|
| **0** | Clear sky (day) | `0xFF231F18` | `#FF231F18` |
| **1** | Mainly clear (day) | `0xFF231F18` | `#FF231F18` |
| **2** | Partly cloudy | `0xFF182337` | `#FF182337` |
| **3** | Overcast | `0xFF1D252B` | `#FF1D252B` |
| **45, 48** | Foggy | `0xFF1C2928` | `#FF1C2928` |
| **51-67** | Drizzle | `0xFF142332` | `#FF142332` |
| **80-82** | Rain showers | `0xFF142332` | `#FF142332` |
| **71-77** | Snow | `0xFF1B2A38` | `#FF1B2A38` |
| **85-86** | Snow showers | `0xFF1B2A38` | `#FF1B2A38` |
| **95+** | Thunderstorm | `0xFF171E2B` | `#FF171E2B` |

## Palette Index Logic (from `constants.dart`)

The `WeatherAppearance.palette({required bool dark})` method maps codes to palette indices:

```dart
final condition =    code == 0 || code == 1      ? (isDay ? 0 : 7)   // Light index 0 / Dark index 7
    : code == 2                                    ? 1
    : code == 3                                    ? 2
    : code == 45 || code == 48                     ? 3
    : (code >= 51 && code <= 67) || (code >= 80 && code <= 82) ? 4
    : (code >= 71 && code <= 77) || code == 85 || code == 86 ? 5
    : code >= 95                                   ? 6
    : 2;                                            // fallback
```

The palette is then selected: `(dark ? darkPalettes : lightPalettes)[condition]`

## Popup Implementation Guidelines

### 1. Background Color
- Use `WeatherPalette.background` from the current `WeatherAppearance`
- For light mode: one of the 6 light background colors above
- For dark mode: one of the 6 dark background colors above
- Apply as `Color()` constant or from the `WeatherPalette` instance

### 2. Text Colors
- **Foreground**: Use `WeatherPalette.foreground` (already `forestInk` — dark text on light, light text on dark)
- **Temperature**: High contrast against the background
- **Condition label**: Same foreground color, possibly with reduced opacity

### 3. Location Display
- Show city/area from geolocation
- Use `WeatherPalette.foreground` for the location text
- Can use a slightly smaller font size or `fontWeight: FontWeight.w500`

### 4. Weather Icon
- Use `_iconFor(code, isDay)` from `weather_service.dart`
- Icon color: `WeatherPalette.foreground` for consistency
- Size: 48-64 dp depending on design

### 5. Temperature
- Display temperature in °C (from `WeatherData.temperatureC`)
- Color: `WeatherPalette.foreground`
- Can append "feels like" value if desired

### 6. Action Bar (optional)
- If the popup has buttons (e.g., "Set as default", "Dismiss"), use:
  - `WeatherPalette.appBar` as background
  - `WeatherPalette.foreground` for button text

## Example Widget Structure

```dart
ValueListenableBuilder<WeatherAppearance>(
  valueListenable: appWeatherAppearance,
  builder: (context, appearance, _) {
    final palette = appearance.palette(dark: appDarkMode.value);
    return Container(
      color: palette.background,  // ← Critical: matches weather
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${location.city}, ${location.country}',
            style: TextStyle(color: palette.foreground, fontSize: 16),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(weatherIcon, color: palette.foreground),
              const SizedBox(width: 8),
              Text(
                '${temperature.round()}°C',
                style: TextStyle(color: palette.foreground, fontSize: 48),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            conditionDescription,
            style: TextStyle(color: palette.foreground.withValues(alpha: 0.7)),
          ),
        ],
      ),
    );
  },
)
```

## Notes
- The popup must use the **same** `WeatherAppearance` / `WeatherPalette` as the rest of the app so the background visually integrates with the main screen
- If the user has manually overridden the weather theme (via `.env` or last fetched code), respect that override
- On first load, show a placeholder until `WeatherService.refreshThemeAppearance()` completes
- The popup should dismiss when the user taps outside or presses back