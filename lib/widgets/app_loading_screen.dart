import 'package:flutter/material.dart';

/// Branded full-screen loading screen used in place of a frozen/blank screen.
///
/// Shows the app icon logo with a gentle pulse animation, a
/// circular progress indicator, and an optional message. The image falls back
/// to a drawn logo if the asset cannot be loaded (e.g. Flutter Web dev server
/// asset path quirks).
class AppLoadingScreen extends StatefulWidget {
  final String message;
  const AppLoadingScreen({super.key, this.message = 'Loading…'});

  @override
  State<AppLoadingScreen> createState() => _AppLoadingScreenState();
}

class _AppLoadingScreenState extends State<AppLoadingScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _buildLogo(BuildContext context) {
    final size = 96.0;
    return ScaleTransition(
      scale: Tween(begin: 0.92, end: 1.0).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      ),
      child: Image.asset(
        'assets/porma_icon.png',
        width: size,
        height: size,
        fit: BoxFit.contain,
        semanticLabel: 'Porma',
        errorBuilder: (_, __, ___) => _FallbackLogo(size: size),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colors.surface,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _buildLogo(context),
            const SizedBox(height: 28),
            CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(colors.primary),
              strokeWidth: 3,
            ),
            const SizedBox(height: 18),
            Text(
              widget.message,
              style: TextStyle(
                color: colors.onSurfaceVariant,
                fontSize: 16,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Fallback drawn logo used when the asset can't be fetched.
class _FallbackLogo extends StatelessWidget {
  final double size;
  const _FallbackLogo({this.size = 96});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: colors.primary,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(color: colors.primary.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 6)),
        ],
      ),
      child: const Icon(Icons.checkroom_rounded, color: Colors.white),
    );
  }
}
