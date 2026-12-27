import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../utils/constants.dart';
import '../widgets/modern_app_bar.dart';
import '../widgets/app_drawer.dart';
import 'profile_tab.dart' show wardrobeRefresh;

export 'settings_page.dart' show SettingsPage;

class EditProfilePage extends StatefulWidget {
  const EditProfilePage({super.key});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();

  String? _selectedGender;
  DateTime? _selectedBirthday;

  bool _isLoading = false;

  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  final List<String> _genders = [
    'Male',
    'Female',
    'Non-binary',
    'Prefer not to say',
  ];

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

    _loadUserData();
  }

  @override
  void dispose() {
    _animationController.dispose();
    _fullNameController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _loadUserData() async {
    final prefs = await SharedPreferences.getInstance();
    _fullNameController.text = prefs.getString('profile_full_name') ?? '';
    _usernameController.text = prefs.getString('profile_username') ?? '';
    _emailController.text = prefs.getString('profile_email') ?? '';
    _selectedGender = prefs.getString('profile_gender');
    final birthday = prefs.getString('profile_birthday');
    _selectedBirthday = birthday == null ? null : DateTime.tryParse(birthday);
    if (mounted) setState(() {});
  }

  Future<void> _selectBirthday(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedBirthday ?? DateTime(2000),
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(
              primary: forestInk,
              surface: linen,
              onPrimary: linen,
              onSurface: forestInk,
            ),
            textButtonTheme: TextButtonThemeData(
              style: TextButton.styleFrom(foregroundColor: forestInk),
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() => _selectedBirthday = picked);
    }
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'profile_full_name',
        _fullNameController.text.trim(),
      );
      await prefs.setString(
        'profile_username',
        _usernameController.text.trim(),
      );
      await prefs.setString('profile_email', _emailController.text.trim());
      if (_selectedGender == null) {
        await prefs.remove('profile_gender');
      } else {
        await prefs.setString('profile_gender', _selectedGender!);
      }
      if (_selectedBirthday == null) {
        await prefs.remove('profile_birthday');
      } else {
        await prefs.setString(
          'profile_birthday',
          _selectedBirthday!.toIso8601String(),
        );
      }
      wardrobeRefresh.value++;
      _showSuccess('Profile saved on this device');
    } catch (e) {
      _showError('Update failed: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.error_outline, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(message, style: const TextStyle(fontSize: 14)),
            ),
          ],
        ),
        backgroundColor: Colors.red.shade600,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  void _showSuccess(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(
              Icons.check_circle_outline,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 10),
            Text(message, style: const TextStyle(fontSize: 14)),
          ],
        ),
        backgroundColor: forestInk,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: linen,
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: SlideTransition(
            position: _slideAnimation,
            child: CustomScrollView(
              slivers: [
                // App Bar
                ModernSliverAppBar(
                  title: 'Edit Profile',
                  centerTitle: false,
                  floating: true,
                  snap: true,
                  elevation: 0,
                  backgroundColor: linen,
                  surfaceTintColor: Colors.transparent,
                  leading: IconButton(
                    icon: Icon(Icons.arrow_back_rounded, color: forestInk),
                    onPressed: () => Navigator.pop(context),
                  ),
                ),

                // Content
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        children: [
                          // Avatar
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: [forestInk, softSage],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                            ),
                            child: CircleAvatar(
                              radius: 50,
                              backgroundColor: forestInk,
                              child: Icon(
                                Icons.person_rounded,
                                size: 56,
                                color: linen,
                              ),
                            ),
                          ),
                          const SizedBox(height: 32),

                          // Profile Info Section
                          _ModernCard(
                            child: Column(
                              children: [
                                _buildTextField(
                                  _fullNameController,
                                  'Full Name',
                                ),
                                _buildTextField(
                                  _usernameController,
                                  'Username',
                                ),
                                _buildTextField(
                                  _emailController,
                                  'Email',
                                  inputType: TextInputType.emailAddress,
                                  requiredField: false,
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 20),

                          // Personal Details Section
                          _ModernCard(
                            title: 'Personal Details',
                            child: Column(
                              children: [
                                _ModernDropdownField(
                                  label: 'Gender',
                                  value: _selectedGender,
                                  items: _genders,
                                  onChanged:
                                      (val) =>
                                          setState(() => _selectedGender = val),
                                  icon: Icons.person_outline_rounded,
                                ),
                                const SizedBox(height: 16),
                                _ModernDateField(
                                  label: 'Birthday',
                                  value: _selectedBirthday,
                                  onTap: () => _selectBirthday(context),
                                  icon: Icons.cake_outlined,
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 20),

                          // Save Button
                          ScaleTransition(
                            scale: _fadeAnimation,
                            child: SizedBox(
                              width: double.infinity,
                              height: 56,
                              child: _ModernButton(
                                text: 'Save Changes',
                                onPressed: _isLoading ? null : _saveProfile,
                                isLoading: _isLoading,
                                height: 56,
                              ),
                            ),
                          ),
                        ],
                      ),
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

  Widget _buildTextField(
    TextEditingController controller,
    String label, {
    TextInputType inputType = TextInputType.text,
    bool requiredField = true,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        controller: controller,
        keyboardType: inputType,
        style: TextStyle(fontSize: 16, color: forestInk),
        validator:
            (value) =>
                requiredField && (value == null || value.isEmpty)
                    ? 'Please enter $label'
                    : null,
        decoration: InputDecoration(
          labelText: label,
          labelStyle: TextStyle(color: forestInk.withValues(alpha: 0.6)),
          filled: true,
          fillColor: linen,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: softSage.withValues(alpha: 0.3)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: softSage.withValues(alpha: 0.3)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: forestInk, width: 2),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 16,
          ),
        ),
      ),
    );
  }
}

// ============ Modern Card ============

class _ModernCard extends StatelessWidget {
  final Widget child;
  final String? title;

  const _ModernCard({required this.child, this.title});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: linen,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: softSage.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
            color: forestInk.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Text(
              title!,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: forestInk,
              ),
            ),
            const SizedBox(height: 16),
          ],
          child,
        ],
      ),
    );
  }
}

// ============ Modern Dropdown Field ============

class _ModernDropdownField extends StatelessWidget {
  final String label;
  final String? value;
  final List<String> items;
  final ValueChanged<String?> onChanged;
  final IconData icon;

  const _ModernDropdownField({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      value: value,
      onChanged: onChanged,
      style: TextStyle(fontSize: 16, color: forestInk),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: forestInk.withValues(alpha: 0.6)),
        prefixIcon: Icon(icon, color: softSage, size: 22),
        filled: true,
        fillColor: linen,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: softSage.withValues(alpha: 0.3)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: softSage.withValues(alpha: 0.3)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: forestInk, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
      ),
      items:
          items.map((String value) {
            return DropdownMenuItem<String>(
              value: value,
              child: Text(value, style: TextStyle(color: forestInk)),
            );
          }).toList(),
      dropdownColor: linen,
      borderRadius: BorderRadius.circular(16),
      icon: Icon(Icons.keyboard_arrow_down_rounded, color: softSage),
    );
  }
}

// ============ Modern Date Field ============

class _ModernDateField extends StatelessWidget {
  final String label;
  final DateTime? value;
  final VoidCallback onTap;
  final IconData icon;

  const _ModernDateField({
    required this.label,
    required this.value,
    required this.onTap,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      readOnly: true,
      onTap: onTap,
      style: TextStyle(fontSize: 16, color: forestInk),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: forestInk.withValues(alpha: 0.6)),
        prefixIcon: Icon(icon, color: softSage, size: 22),
        suffixIcon:
            value != null
                ? IconButton(
                  icon: Icon(
                    Icons.clear_rounded,
                    color: forestInk.withValues(alpha: 0.5),
                  ),
                  onPressed:
                      () => onTap(), // This would need a callback to clear
                )
                : null,
        filled: true,
        fillColor: linen,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: softSage.withValues(alpha: 0.3)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: softSage.withValues(alpha: 0.3)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: forestInk, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
      ),
      controller: TextEditingController(
        text:
            value == null ? '' : '${value!.month}/${value!.day}/${value!.year}',
      ),
    );
  }
}

// ============ Modern Button ============

class _ModernButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  final bool isLoading;
  final bool isOutlined;
  final Widget? icon;
  final double height;
  final Color? backgroundColor;

  const _ModernButton({
    required this.text,
    this.onPressed,
    this.isLoading = false,
    this.isOutlined = false,
    this.icon,
    this.height = 52,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveBackground = backgroundColor ?? forestInk;
    final effectiveForeground = isOutlined ? effectiveBackground : linen;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      height: height,
      decoration:
          isOutlined
              ? null
              : BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                boxShadow:
                    onPressed != null
                        ? [
                          BoxShadow(
                            color: effectiveBackground.withValues(alpha: 0.3),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ]
                        : [],
              ),
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor:
              isOutlined ? Colors.transparent : effectiveBackground,
          foregroundColor: effectiveForeground,
          elevation: 0,
          shadowColor: Colors.transparent,
          side:
              isOutlined
                  ? BorderSide(
                    color: effectiveBackground.withValues(alpha: 0.5),
                    width: 1.5,
                  )
                  : BorderSide.none,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20),
        ),
        child: _buildLabel(),
      ),
    );
  }

  Widget _buildLabel() {
    if (isLoading) {
      return SizedBox(
        height: 22,
        width: 22,
        child: CircularProgressIndicator(
          strokeWidth: 2.5,
          color: isOutlined ? forestInk : linen,
        ),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[icon!, const SizedBox(width: 8)],
        Text(
          text,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
            color: isOutlined ? forestInk : linen,
          ),
        ),
      ],
    );
  }
}

class DownloadPage extends StatefulWidget {
  static const String APK_DOWNLOAD_URL =
      'https://raw.githubusercontent.com/jezreelagapito2728/Wardrobe-App/main/releases/download/v1.0.0/app-debug.apk';

  const DownloadPage({super.key});

  @override
  State<DownloadPage> createState() => _DownloadPageState();
}

class _DownloadPageState extends State<DownloadPage>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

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
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _launchURL(String url) async {
    final Uri uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      if (mounted) {
        _showError('Could not open download link');
      }
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.error_outline, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(message, style: const TextStyle(fontSize: 14)),
            ),
          ],
        ),
        backgroundColor: Colors.red.shade600,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: linen,
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: SlideTransition(
            position: _slideAnimation,
            child: CustomScrollView(
              slivers: [
                // App Bar
                ModernSliverAppBar(
                  floating: true,
                  snap: true,
                  elevation: 0,
                  backgroundColor: linen,
                  surfaceTintColor: Colors.transparent,
                  leading: IconButton(
                    icon: Icon(Icons.arrow_back_rounded, color: forestInk),
                    onPressed: () => Navigator.pop(context),
                  ),
                  title: 'Download App',
                  titleStyle: TextStyle(
                    color: forestInk,
                    fontWeight: FontWeight.w700,
                    fontSize: 22,
                    letterSpacing: -0.3,
                  ),
                  centerTitle: false,
                ),

                // Content
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
                    child: Column(
                      children: [
                        // Hero section
                        _buildHeroSection(),
                        const SizedBox(height: 40),

                        // QR Code
                        _buildQRSection(),
                        const SizedBox(height: 32),

                        // Direct Download Button
                        _buildDirectDownloadButton(),
                        const SizedBox(height: 40),

                        // Instructions
                        _buildInstructionsSection(),
                        const SizedBox(height: 24),

                        // Developer Info
                        _buildDeveloperSection(),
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

  Widget _buildHeroSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [forestInk, const Color(0xFF2D4A3F)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: forestInk.withValues(alpha: 0.3),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: linen.withValues(alpha: 0.15),
              shape: BoxShape.circle,
              border: Border.all(color: linen.withValues(alpha: 0.3), width: 2),
            ),
            child: Icon(Icons.download_rounded, size: 48, color: linen),
          ),
          const SizedBox(height: 24),
          Text(
            'Download Porma',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: linen,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Install directly on any Android device — no app store required',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              color: linen.withValues(alpha: 0.8),
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQRSection() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: linen,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: softSage.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
            color: forestInk.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: forestInk.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.qr_code_rounded, color: forestInk, size: 24),
              ),
              const SizedBox(width: 12),
              Text(
                'Scan to Download',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: forestInk,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: softSage.withValues(alpha: 0.2)),
            ),
            child: QrImageView(
              data: DownloadPage.APK_DOWNLOAD_URL,
              version: QrVersions.auto,
              size: 240.0,
              gapless: false,
              backgroundColor: Colors.white,
              errorStateBuilder: (cxt, err) {
                return Container(
                  height: 240,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.error_outline,
                          size: 48,
                          color: Colors.red.shade300,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Error generating QR code',
                          style: TextStyle(color: Colors.red.shade600),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Point your camera at the QR code',
            style: TextStyle(
              fontSize: 14,
              color: forestInk.withValues(alpha: 0.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDirectDownloadButton() {
    return ScaleTransition(
      scale: _fadeAnimation,
      child: SizedBox(
        width: double.infinity,
        height: 56,
        child: ElevatedButton.icon(
          onPressed: () => _launchURL(DownloadPage.APK_DOWNLOAD_URL),
          icon: Icon(Icons.cloud_download_rounded, size: 22),
          label: Text(
            'Download APK Directly',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: forestInk,
            foregroundColor: linen,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInstructionsSection() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: linen,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: softSage.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
            color: forestInk.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: forestInk.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.info_outline_rounded,
                  color: forestInk,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                'How to Install',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: forestInk,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          _InstructionStep(
            number: '1',
            text: 'Scan the QR code or tap "Download APK Directly"',
          ),
          _InstructionStep(
            number: '2',
            text: 'Your browser will download the APK file',
          ),
          _InstructionStep(
            number: '3',
            text: 'Open Downloads and tap the Porma.apk file',
          ),
          _InstructionStep(
            number: '4',
            text: 'Allow installation from unknown sources if prompted',
          ),
          _InstructionStep(
            number: '5',
            text: 'Tap Install and wait for completion',
          ),
        ],
      ),
    );
  }

  Widget _buildDeveloperSection() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF2D6A4F).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFF2D6A4F).withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF2D6A4F).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.code_rounded,
                  color: const Color(0xFF2D6A4F),
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'For Developers',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF2D6A4F),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            '1. Build APK: flutter build apk --release\n\n'
            '2. Upload to GitHub Releases or your web server\n\n'
            '3. Replace the APK_DOWNLOAD_URL constant in this file with your URL',
            style: TextStyle(
              fontSize: 13,
              color: const Color(0xFF2D6A4F).withValues(alpha: 0.8),
              height: 1.7,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }
}

class _InstructionStep extends StatelessWidget {
  final String number;
  final String text;

  const _InstructionStep({required this.number, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: forestInk,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Center(
              child: Text(
                number,
                style: TextStyle(
                  color: linen,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 15,
                  color: forestInk.withValues(alpha: 0.7),
                  height: 1.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
