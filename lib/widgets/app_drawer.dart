import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/constants.dart';
import '../screens/profile_tab.dart';
import '../screens/wardrobe_pages.dart';
import '../screens/outfit_pages.dart';
import '../screens/plan_page.dart';
import '../screens/utility_pages.dart';
import '../screens/account_pages.dart';

/// App drawer shown from the app bar.
///
/// Top: profile picture, name, email and weather.
/// Below: navigation to Plan, Profile, Browse, AI Stylist, Gallery, Settings.
class AppDrawer extends StatelessWidget {
  /// Index of the screen that is open, used to highlight its menu item.
  final int? current;

  const AppDrawer({super.key, this.current});

  Future<Map<String, String?>> _loadProfile() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'name': prefs.getString('profile_full_name'),
      'email': prefs.getString('profile_email'),
      'imageBase64': prefs.getString('profile_image_base64'),
      'imagePath': prefs.getString('profile_image_path'),
    };
  }

  void _navigateTo(BuildContext context, int index) {
    final navigator = Navigator.of(context);
    navigator.pop(); // close the drawer first
    if (index == current) return;

    Route<void> route(Widget page) =>
        MaterialPageRoute<void>(builder: (_) => page);

    switch (index) {
      case 0:
        navigator.pushReplacement(route(const ProfileTab()));
        break;
      case 1:
        navigator.pushReplacement(route(const BrowsePage()));
        break;
      case 2:
        navigator.push(route(const PlanPage()));
        break;
      case 3:
        navigator.push(route(const ChatScreen()));
        break;
      case 4:
        navigator.pushReplacement(route(const GalleryPage()));
        break;
      case 5:
        navigator.pushReplacement(route(const SettingsPage()));
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // (screen index, icon, label) in the order shown
    const items = <(int, IconData, String)>[
      (2, Icons.calendar_today_rounded, 'Plan'),
      (0, Icons.person_outline_rounded, 'Profile'),
      (1, Icons.explore_outlined, 'Browse'),
      (3, Icons.auto_awesome_rounded, 'AI Stylist'),
      (4, Icons.photo_library_outlined, 'Gallery'),
      (5, Icons.settings_outlined, 'Settings'),
    ];

    return Drawer(
      width: (MediaQuery.of(context).size.width * 0.82).clamp(0.0, 340.0),
      backgroundColor: colors.surface,
      child: Column(
        children: [
          _buildHeader(context),
          Expanded(
            child: SafeArea(
              top: false,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    if (i == items.length - 1) const Divider(height: 24),
                    _DrawerNavItem(
                      icon: items[i].$2,
                      label: items[i].$3,
                      active: items[i].$1 == current,
                      onTap: () => _navigateTo(context, items[i].$1),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [forestInk, Color.lerp(forestInk, Colors.black, 0.25)!],
        ),
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(28),
          bottomRight: Radius.circular(28),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FutureBuilder<Map<String, String?>>(
                future: _loadProfile(),
                builder: (context, snap) {
                  final profile = snap.data ?? const <String, String?>{};
                  final image = _imageProvider(
                    profile['imageBase64'],
                    profile['imagePath'],
                  );
                  final email = profile['email'] ?? '';

                  return Row(
                    children: [
                      CircleAvatar(
                        radius: 30,
                        backgroundColor: weatherSurface,
                        backgroundImage: image,
                        child: image == null
                            ? Icon(
                                Icons.person_rounded,
                                color: forestInk,
                                size: 34,
                              )
                            : null,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              profile['name'] ?? 'Closet User',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            if (email.isNotEmpty)
                              Text(
                                email,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.white.withValues(alpha: 0.75),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 18),
              const _WeatherRow(),
            ],
          ),
        ),
      ),
    );
  }

  ImageProvider? _imageProvider(String? base64, String? path) {
    if (!kIsWeb && path != null && path.isNotEmpty) {
      return FileImage(File(path));
    }
    if (base64 != null && base64.isNotEmpty) {
      try {
        return MemoryImage(base64Decode(base64));
      } catch (_) {
        return null;
      }
    }
    return null;
  }
}

/// Single menu item in the drawer.
class _DrawerNavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  const _DrawerNavItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: active
            ? colors.primary.withValues(alpha: 0.12)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: active
                        ? colors.primary
                        : colors.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    icon,
                    size: 21,
                    color: active ? colors.onPrimary : colors.primary,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                      color: colors.onSurface,
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: colors.onSurfaceVariant.withValues(alpha: 0.6),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Current weather in the drawer header, the same reading as the Plan screen.
class _WeatherRow extends StatelessWidget {
  const _WeatherRow();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: currentWeather,
      builder: (context, detected, _) {
        return ValueListenableBuilder<WeatherAppearance>(
          valueListenable: appWeatherAppearance,
          builder: (context, appearance, _) {
            // Until the Plan screen has detected, use the app's last weather.
            final code = detected?.code ?? appearance.code;
            final status = weatherStatusLabel(code);

            return Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  Text(
                    'Current weather',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha: 0.75),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        weatherStatusIcon(code),
                        size: 24,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          detected == null
                              ? status
                              : '${detected.temperature.round()}°C · $status',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
