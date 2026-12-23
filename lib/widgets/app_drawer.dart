import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import '../utils/constants.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../screens/profile_tab.dart';
import '../screens/wardrobe_pages.dart';
import '../screens/outfit_pages.dart';
import '../screens/utility_pages.dart';
import '../screens/account_pages.dart';

/// App drawer shown from every screen's app bar — alternative card-based design.
///
/// Top: user profile card with saved picture + name + weather.
/// Bottom: navigation to Profile, Browse, Plan, AI Stylist, Gallery, Settings.
class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  Future<Map<String, dynamic>> _loadProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString('profile_full_name') ?? 'Closet User';
    final email = prefs.getString('profile_email') ?? '';
    final imageBase64 = prefs.getString('profile_image_base64');
    final imagePath = prefs.getString('profile_image_path');
    return {
      'name': name,
      'email': email,
      'imageBase64': imageBase64,
      'imagePath': imagePath,
    };
  }

  void _navigateTo(BuildContext context, int index) {
    Navigator.pop(context); // close the drawer first

    switch (index) {
      case 0:
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const ProfileTab()),
        );
        break;
      case 1:
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const BrowsePage()),
        );
        break;
      case 2:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const PlanPage()),
        );
        break;
      case 3:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ChatScreen()),
        );
        break;
      case 4:
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const GalleryPage()),
        );
        break;
      case 5:
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const SettingsPage()),
        );
        break;
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Drawer(
      width: MediaQuery.of(context).size.width * 0.82,
      child: Column(
        children: [
          // ── Top: profile card + weather ─────────────────────────
          FutureBuilder<Map<String, dynamic>>(
            future: _loadProfile(),
            builder: (context, snap) {
              final profile = snap.data ??
                  {'name': 'Closet User', 'email': '', 'imageBase64': null, 'imagePath': null};
              final name = profile['name'] as String;
              final email = profile['email'] as String;
              final imageBase64 = profile['imageBase64'] as String?;
              final imagePath = profile['imagePath'] as String?;

              return Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                decoration: BoxDecoration(
                  color: forestInk,
                  borderRadius: const BorderRadius.only(
                    bottomLeft: Radius.circular(24),
                    bottomRight: Radius.circular(24),
                  ),
                ),
                child: Column(
                  children: [
                    // Profile picture
                    GestureDetector(
                      onTap: () {
                        // placeholder for future edit photo
                      },
                      child: CircleAvatar(
                        radius: 40,
                        backgroundColor: weatherSurface,
                        backgroundImage: _imageProvider(imageBase64, imagePath),
                        child:
                            _imageProvider(imageBase64, imagePath) == null
                                ? Icon(
                                    Icons.person_rounded,
                                    color: forestInk,
                                    size: 44,
                                  )
                                : null,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      email,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.white.withValues(alpha: 0.8),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Weather row
                    _WeatherRow(),
                  ],
                ),
              );
            },
          ),

          // ── Middle: spacer so nav sticks to bottom ─────────────
          const Expanded(child: SizedBox.shrink()),

          // ── Bottom: nav section ─────────────────────────────────
          Container(
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              border: Border(
                top: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.3)),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 12),
                _DrawerNavItem(
                  icon: Icons.person_outline_rounded,
                  label: 'Profile',
                  onTap: () => _navigateTo(context, 0),
                  active: false,
                ),
                const SizedBox(height: 6),
                _DrawerNavItem(
                  icon: Icons.explore_outlined,
                  label: 'Browse',
                  onTap: () => _navigateTo(context, 1),
                  active: false,
                ),
                const SizedBox(height: 6),
                _DrawerNavItem(
                  icon: Icons.calendar_today_rounded,
                  label: 'Plan',
                  onTap: () => _navigateTo(context, 2),
                  active: false,
                ),
                const SizedBox(height: 6),
                _DrawerNavItem(
                  icon: Icons.auto_awesome_rounded,
                  label: 'AI Stylist',
                  onTap: () => _navigateTo(context, 3),
                  active: false,
                ),
                const SizedBox(height: 6),
                _DrawerNavItem(
                  icon: Icons.photo_library_outlined,
                  label: 'Gallery',
                  onTap: () => _navigateTo(context, 4),
                  active: false,
                ),
                const SizedBox(height: 6),
                _DrawerNavItem(
                  icon: Icons.settings_outlined,
                  label: 'Settings',
                  onTap: () => _navigateTo(context, 5),
                  active: false,
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ],
      ),
    );
  }

  ImageProvider? _imageProvider(String? base64, String? path) {
    if (path != null && path.isNotEmpty) {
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

/// Single nav item inside the drawer's bottom section.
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
    final isActive = active;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: isActive ? weatherAccent.withValues(alpha: 0.15) : colors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isActive ? weatherAccent : colors.outlineVariant,
            width: isActive ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 22, color: isActive ? weatherAccent : forestInk),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: isActive ? weatherAccent : colors.onSurface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Weather row shown in the drawer header — same style as plan screen.
class _WeatherRow extends StatelessWidget {
  const _WeatherRow();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<WeatherAppearance>(
      valueListenable: appWeatherAppearance,
      builder: (context, weather, _) {
        final label = _weatherLabel(weather.code);
        final icon = _weatherIcon(weather.code, weather.isDay);
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: forestInk.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: forestInk.withValues(alpha: 0.3),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: weatherAccent),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

IconData _weatherIcon(int code, bool isDay) {
  if (code == 0 || code == 1) return isDay ? Icons.wb_sunny_rounded : Icons.nights_stay_rounded;
  if (code == 2) return isDay ? Icons.wb_sunny_rounded : Icons.nights_stay_rounded;
  if (code == 3) return Icons.wb_cloudy_rounded;
  if (code == 45 || code == 48) return Icons.wb_twilight_rounded;
  if (code >= 51 && code <= 67) return Icons.grain_rounded;
  if (code >= 80 && code <= 82) return Icons.grain_rounded;
  if (code >= 71 && code <= 77) return Icons.ac_unit_rounded;
  if (code == 85 || code == 86) return Icons.ac_unit_rounded;
  if (code >= 95) return Icons.thunderstorm_rounded;
  return Icons.wb_sunny_rounded;
}

String _weatherLabel(int code) {
  if (code == 0 || code == 1) return 'Clear';
  if (code == 2) return 'Partly cloudy';
  if (code == 3) return 'Overcast';
  if (code == 45 || code == 48) return 'Foggy';
  if (code >= 51 && code <= 57) return 'Drizzle';
  if (code >= 61 && code <= 67) return 'Rain';
  if (code >= 71 && code <= 77) return 'Snow';
  if (code >= 80 && code <= 82) return 'Showers';
  if (code >= 95) return 'Thunderstorm';
  return 'Cloudy';
}
