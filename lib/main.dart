import 'dart:async';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter/material.dart';
import 'screens/home_page.dart';
import 'screens/account_pages.dart';
import 'screens/onboarding_page.dart';
import 'screens/plan_page.dart';
import 'services/weather_service.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'utils/constants.dart';
import 'widgets/app_loading_screen.dart';
import 'screens/account_setup_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await dotenv.load(fileName: '.env');
  } catch (error, stackTrace) {
    debugPrint('Could not load optional .env configuration: $error');
    debugPrintStack(stackTrace: stackTrace);
  }
  runApp(const DigitalClosetApp());
}

class DigitalClosetApp extends StatefulWidget {
  const DigitalClosetApp({super.key});

  @override
  State<DigitalClosetApp> createState() => _DigitalClosetAppState();
}

class _DigitalClosetAppState extends State<DigitalClosetApp> {
  bool _preferencesLoaded = false;
  bool _onboardingComplete = false;
  bool _accountSetupComplete = false;
  String _loadingMessage = 'Loading preferences…';

  @override
  void initState() {
    super.initState();
    _loadSavedPreferences();
  }

  Future<void> _loadSavedPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      appDarkMode.value = prefs.getBool('dark_mode') ?? false;
      _onboardingComplete = prefs.getBool('onboarding_complete') ?? false;
      _accountSetupComplete = prefs.getBool('account_setup_complete') ?? false;
      final weatherCode = prefs.getInt('weather_theme_code');
      if (weatherCode != null) {
        appWeatherAppearance.value = WeatherAppearance(
          code: weatherCode,
          isDay: prefs.getBool('weather_theme_is_day') ?? true,
        );
      }

      // Keep the branded loading screen up until the live weather + background
      // color are fetched, so the app never flashes the wrong theme.
      if (mounted) setState(() => _loadingMessage = 'Getting the weather…');
      await WeatherService.refreshThemeAppearance();
    } catch (error, stackTrace) {
      debugPrint('Could not load saved app preferences: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      if (mounted) {
        setState(() {
          _preferencesLoaded = true;
        });
      }
    }
  }

  Future<void> _completeOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = await prefs.setBool('onboarding_complete', true);
    if (!saved) throw StateError('Could not save the onboarding preference.');
    if (mounted) setState(() => _onboardingComplete = true);
  }

  @override
  Widget build(BuildContext context) {
    final appTextTheme = ThemeData(useMaterial3: true).textTheme;
    final textButtonTheme = TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: forestInk,
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
      ),
    );

    return ValueListenableBuilder<bool>(
      valueListenable: appDarkMode,
      builder:
          (context, isDarkMode, child) => MaterialApp(
            title: 'Porma',
            debugShowCheckedModeBanner: false,
            themeMode: isDarkMode ? ThemeMode.dark : ThemeMode.light,
            themeAnimationDuration: const Duration(milliseconds: 450),
            themeAnimationCurve: Curves.easeInOutCubic,
            theme: ThemeData(
              useMaterial3: true,
              colorScheme: ColorScheme.light(
                primary: weatherAccent,
                secondary: weatherAccent,
                surface: linen,
                onPrimary: linen,
                onSecondary: forestInk,
                onSurface: forestInk,
                surfaceContainerHighest: weatherSurface,
                onSurfaceVariant: forestInk,
              ),
              scaffoldBackgroundColor: linen,
              appBarTheme: AppBarTheme(
                backgroundColor: weatherAppBar,
                foregroundColor: forestInk,
                elevation: 0,
                scrolledUnderElevation: 0,
                surfaceTintColor: Colors.transparent,
                centerTitle: false,
                toolbarHeight: kToolbarHeight,
                titleTextStyle: TextStyle(
                  color: forestInk,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'Montserrat',
                ),
                systemOverlayStyle: SystemUiOverlayStyle(
                  statusBarColor: weatherAppBar,
                  statusBarIconBrightness:
                      appDarkMode.value ? Brightness.light : Brightness.dark,
                  statusBarBrightness:
                      appDarkMode.value ? Brightness.dark : Brightness.light,
                ),
              ),
              elevatedButtonTheme: ElevatedButtonThemeData(
                style: ElevatedButton.styleFrom(
                  backgroundColor: forestInk,
                  foregroundColor: linen,
                  elevation: 0,
                  shadowColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 16,
                  ),
                  textStyle: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              outlinedButtonTheme: OutlinedButtonThemeData(
                style: OutlinedButton.styleFrom(
                  foregroundColor: forestInk,
                  side: BorderSide(color: softSage, width: 2),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 16,
                  ),
                  textStyle: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              textButtonTheme: textButtonTheme,
              inputDecorationTheme: InputDecorationTheme(
                filled: true,
                fillColor: weatherSurface,
                hintStyle: TextStyle(color: forestInk),
                labelStyle: TextStyle(color: forestInk),
                prefixIconColor: softSage,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(
                    color: softSage.withValues(alpha: 0.3),
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: forestInk, width: 2),
                ),
                errorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: Colors.red.shade700, width: 1),
                ),
                focusedErrorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: Colors.red.shade700, width: 2),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  vertical: 16,
                  horizontal: 20,
                ),
              ),
              cardTheme: CardThemeData(
                color: weatherSurface,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(color: softSage.withValues(alpha: 0.2)),
                ),
                shadowColor: forestInk.withValues(alpha: 0.05),
              ),
              dividerTheme: DividerThemeData(
                color: softSage.withValues(alpha: 0.3),
                thickness: 1,
              ),
              fontFamily: 'Montserrat',
              textTheme: appTextTheme.apply(
                bodyColor: forestInk,
                displayColor: forestInk,
              ),
              visualDensity: VisualDensity.adaptivePlatformDensity,
            ),
            darkTheme: ThemeData(
              useMaterial3: true,
              colorScheme: ColorScheme(
                brightness: Brightness.dark,
                primary: weatherAccent,
                onPrimary: Colors.black,
                secondary: weatherAccent,
                onSecondary: Colors.black,
                error: Color(0xFFFF6B6B),
                onError: Colors.black,
                surface: linen,
                onSurface: forestInk,
                surfaceContainerHighest: weatherSurface,
                onSurfaceVariant: forestInk,
              ),
              scaffoldBackgroundColor: linen,
              appBarTheme: AppBarTheme(
                backgroundColor: weatherAppBar,
                foregroundColor: forestInk,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                scrolledUnderElevation: 0,
              ),
              textButtonTheme: textButtonTheme,
              cardTheme: CardThemeData(
                color: weatherSurface,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(color: weatherAppBar),
                ),
              ),
              fontFamily: 'Montserrat',
              textTheme: appTextTheme.apply(
                bodyColor: forestInk,
                displayColor: forestInk,
              ),
              visualDensity: VisualDensity.adaptivePlatformDensity,
            ),
            home:
                !_preferencesLoaded
                    ? AppLoadingScreen(message: _loadingMessage)
                    : !_onboardingComplete
                        ? OnboardingPage(onComplete: _completeOnboarding)
                        : !_accountSetupComplete
                            ? const AccountSetupPage()
                            : const PlanStartPage(),
            routes: {
              '/home': (context) => const PlanStartPage(),
              '/settings': (context) => const SettingsPage(),
              '/edit-profile': (context) => const EditProfilePage(),
            },
          ),
    );
  }
}

/// Shows the home screen and opens the Plan screen on top of it,
/// once each time the app is started. Back from Plan returns to home.
class PlanStartPage extends StatefulWidget {
  const PlanStartPage({super.key});

  @override
  State<PlanStartPage> createState() => _PlanStartPageState();
}

class _PlanStartPageState extends State<PlanStartPage> {
  static bool _planOpened = false;

  @override
  void initState() {
    super.initState();
    if (_planOpened) return;
    _planOpened = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context).push(
        PageRouteBuilder<void>(
          pageBuilder: (_, __, ___) => const PlanPage(),
          transitionDuration: Duration.zero, // no flash of the home screen
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) => const HomePage();
}
