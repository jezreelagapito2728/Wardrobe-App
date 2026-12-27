import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/constants.dart';
import '../widgets/app_drawer.dart';
import 'account_pages.dart';
import 'weather_scaffold.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  bool _notificationsOn = true;
  bool _darkMode = false;
  String _selectedLanguage = 'English';

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOut),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.2),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOutCubic),
    );

    _animationController.forward();
    _loadSettings();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final darkMode = prefs.getBool('dark_mode') ?? false;
    if (!mounted) return;
    setState(() {
      _notificationsOn = prefs.getBool('notifications_on') ?? true;
      _darkMode = darkMode;
      _selectedLanguage = prefs.getString('language') ?? 'English';
    });
    appDarkMode.value = darkMode;
  }

  Future<void> _saveSetting(String key, dynamic value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value is bool) {
      await prefs.setBool(key, value);
    } else if (value is String) {
      await prefs.setString(key, value);
    }
  }

  Future<void> _setDarkMode(bool value) async {
    setState(() => _darkMode = value);
    appDarkMode.value = value;
    try {
      await _saveSetting('dark_mode', value);
    } catch (error, stackTrace) {
      debugPrint('Could not save dark mode preference: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) return;
      setState(() => _darkMode = !value);
      appDarkMode.value = !value;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save your theme preference.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return WeatherScaffold(
      title: 'Settings',
      drawer: const AppDrawer(),
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: SlideTransition(
            position: _slideAnimation,
            child: CustomScrollView(
              slivers: [
                // Content
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 16,
                    ),
                    child: Column(
                      children: [
                        // Profile Section
                        _SettingsCard(
                          children: [
                            _SettingsTile(
                              icon: Icons.person_outline_rounded,
                              title: 'Edit Profile',
                              subtitle: 'Update your personal information',
                              onTap:
                                  () => Navigator.pushNamed(
                                    context,
                                    '/edit-profile',
                                  ),
                            ),
                            _SettingsDivider(),
                            _SettingsTile(
                              icon: Icons.download_outlined,
                              title: 'Download App',
                              subtitle: 'Get the APK for easy sharing',
                              onTap:
                                  () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => const DownloadPage(),
                                    ),
                                  ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 20),

                        // Preferences Section
                        _SettingsCard(
                          title: 'Preferences',
                          children: [
                            _SettingsSwitchTile(
                              icon: Icons.notifications_outlined,
                              title: 'Notifications',
                              subtitle:
                                  'Receive outfit suggestions & reminders',
                              value: _notificationsOn,
                              onChanged: (v) {
                                setState(() => _notificationsOn = v);
                                _saveSetting('notifications_on', v);
                              },
                            ),
                            _SettingsDivider(),
                            _SettingsSwitchTile(
                              icon: Icons.dark_mode_outlined,
                              title: 'Dark Mode',
                              subtitle: 'Use a vibrant dark color palette',
                              value: _darkMode,
                              onChanged: _setDarkMode,
                            ),
                            _SettingsDivider(),
                            _SettingsDropdownTile(
                              icon: Icons.language_outlined,
                              title: 'Language',
                              subtitle: 'App display language',
                              value: _selectedLanguage,
                              items: [
                                'English',
                                'Spanish',
                                'French',
                                'German',
                                'Japanese',
                              ],
                              onChanged: (v) {
                                setState(() => _selectedLanguage = v!);
                                _saveSetting('language', v);
                              },
                            ),
                          ],
                        ),

                        const SizedBox(height: 20),

                        // Local storage Section
                        _SettingsCard(
                          title: 'Local storage',
                          children: [
                            _SettingsTile(
                              icon: Icons.phone_android_rounded,
                              title: 'Saved on this device',
                              subtitle:
                                  'Wardrobe items, photos, outfits, and settings stay on this device.',
                              onTap: null,
                            ),
                          ],
                        ),

                        const SizedBox(height: 20),

                        // About Section
                        _SettingsCard(
                          title: 'About',
                          children: [
                            _SettingsTile(
                              icon: Icons.info_outline_rounded,
                              title: 'Version',
                              subtitle: '1.0.0',
                              onTap: null,
                            ),
                            _SettingsDivider(),
                            _SettingsTile(
                              icon: Icons.privacy_tip_outlined,
                              title: 'Privacy Policy',
                              subtitle: 'Read our privacy policy',
                              onTap: () {},
                            ),
                            _SettingsDivider(),
                            _SettingsTile(
                              icon: Icons.description_outlined,
                              title: 'Terms of Service',
                              subtitle: 'Read our terms of service',
                              onTap: () {},
                            ),
                          ],
                        ),

                        const SizedBox(height: 40),

                        // App branding
                        Container(
                          width: 150,
                          height: 52,
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Image.asset(
                            'assets/porma_wordmark.png',
                            fit: BoxFit.contain,
                            semanticLabel: 'Porma',
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'v1.0.0 • Made with ❤️',
                          style: TextStyle(
                            fontSize: 13,
                            color: forestInk.withValues(alpha: 0.3),
                          ),
                        ),
                        const SizedBox(height: 40),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============ Settings UI Components ============

class _SettingsCard extends StatelessWidget {
  final String? title;
  final List<Widget> children;

  const _SettingsCard({this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: colors.shadow.withValues(alpha: 0.08),
            blurRadius: 15,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
              child: Text(
                title!,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: colors.onSurfaceVariant,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          Column(children: children),
        ],
      ),
    );
  }
}

class _SettingsDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Divider(
        color: Theme.of(context).colorScheme.outlineVariant,
        height: 1,
        thickness: 1,
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool isDestructive;

  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.isDestructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = isDestructive ? Colors.red.shade600 : colors.onSurface;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: (isDestructive ? Colors.red : colors.primary).withValues(
                  alpha: 0.12,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 22, color: color),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 13,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (onTap != null)
              Icon(
                Icons.chevron_right_rounded,
                color: colors.onSurfaceVariant.withValues(alpha: 0.6),
                size: 22,
              ),
          ],
        ),
      ),
    );
  }
}

class _SettingsSwitchTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SettingsSwitchTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 22, color: colors.primary),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 13,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeColor: colors.onPrimary,
            activeTrackColor: colors.primary,
            inactiveThumbColor: colors.onSurfaceVariant,
            inactiveTrackColor: colors.surfaceContainerHighest,
          ),
        ],
      ),
    );
  }
}

class _SettingsDropdownTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String value;
  final List<String> items;
  final ValueChanged<String?> onChanged;

  const _SettingsDropdownTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 22, color: colors.primary),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 13,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          DropdownButton<String>(
            value: value,
            onChanged: onChanged,
            underline: const SizedBox(),
            dropdownColor: colors.surface,
            style: TextStyle(
              color: colors.onSurface,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
            icon: Icon(
              Icons.keyboard_arrow_down_rounded,
              color: colors.primary,
              size: 22,
            ),
            borderRadius: BorderRadius.circular(12),
            items:
                items
                    .map(
                      (item) =>
                          DropdownMenuItem(value: item, child: Text(item)),
                    )
                    .toList(),
          ),
        ],
      ),
    );
  }
}
