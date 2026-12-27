import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const String _brandImage = 'assets/porma_brand.png';

class OnboardingPage extends StatefulWidget {
  final Future<void> Function() onComplete;

  const OnboardingPage({super.key, required this.onComplete});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final PageController _controller = PageController();
  int _page = 0;
  bool _isCompleting = false;

  /// Background color read from the brand image.
  /// Stays null until loaded, or if it cannot be read.
  Color? _brandColor;

  @override
  void initState() {
    super.initState();
    _loadBrandColor();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Reads one pixel near the top-center edge of the brand image.
  Future<void> _loadBrandColor() async {
    try {
      final data = await rootBundle.load(_brandImage);
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final pixels = await image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );

      final x = image.width ~/ 2;
      final y = image.height > 2 ? 2 : 0;
      final offset = (y * image.width + x) * 4;

      image.dispose();
      codec.dispose();

      // A transparent pixel means the image has no background color there.
      if (pixels == null || pixels.getUint8(offset + 3) < 255) return;

      final color = Color.fromARGB(
        255,
        pixels.getUint8(offset),
        pixels.getUint8(offset + 1),
        pixels.getUint8(offset + 2),
      );
      if (mounted) setState(() => _brandColor = color);
    } catch (error) {
      debugPrint('Could not read brand background color: $error');
    }
  }

  Future<void> _complete() async {
    setState(() => _isCompleting = true);
    try {
      await widget.onComplete();
    } catch (error, stackTrace) {
      debugPrint('Could not save onboarding completion: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) {
        setState(() => _isCompleting = false);
      }
    }
  }

  void _next() {
    if (_page < _slides.length - 1) {
      _controller.nextPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOutCubic,
      );
    } else {
      _complete();
    }
  }

  void _back() {
    _controller.previousPage(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final background = _brandColor ?? colors.surface;
    final isDark =
        ThemeData.estimateBrightnessForColor(background) == Brightness.dark;

    // Pick text and button colors that stay readable on the background.
    final foreground = _brandColor == null
        ? colors.onSurface
        : (isDark ? Colors.white : Colors.black87);
    final accent = _brandColor == null ? colors.primary : foreground;
    final onAccent = _brandColor == null ? colors.onPrimary : background;

    final textButtonStyle = TextButton.styleFrom(foregroundColor: foreground);
    final filledButtonStyle = FilledButton.styleFrom(
      backgroundColor: accent,
      foregroundColor: onAccent,
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
    );

    final isLastPage = _page == _slides.length - 1;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: background,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: _slides.length,
                  onPageChanged: (index) => setState(() => _page = index),
                  itemBuilder: (_, index) =>
                      _buildSlide(_slides[index], foreground, accent),
                ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  _slides.length,
                  (index) => AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: _page == index ? 24 : 10,
                    height: 8,
                    decoration: BoxDecoration(
                      color: _page == index
                          ? accent
                          : foreground.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 40),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Row(
                  children: [
                    if (_page > 0)
                      TextButton(
                        onPressed: _isCompleting ? null : _back,
                        style: textButtonStyle,
                        child: const Text('Back'),
                      ),
                    const Spacer(),
                    if (!isLastPage) ...[
                      TextButton(
                        onPressed: _isCompleting
                            ? null
                            : () => _controller.jumpToPage(_slides.length - 1),
                        style: textButtonStyle,
                        child: const Text('Skip'),
                      ),
                      const SizedBox(width: 12),
                    ],
                    FilledButton(
                      onPressed: _isCompleting ? null : _next,
                      style: filledButtonStyle,
                      child: _isCompleting
                          ? SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: foreground,
                              ),
                            )
                          : Text(isLastPage ? 'Get Started' : 'Next'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSlide(_OnboardingSlide slide, Color foreground, Color accent) {
    const textPadding = EdgeInsets.symmetric(horizontal: 32);

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // Flexible lets the image shrink on short screens.
        Flexible(
          // Scaling also enlarges a logo that has empty space around it.
          child: Transform.scale(
            scale: slide.imageScale,
            child: Image.asset(
              slide.image,
              height: slide.imageHeight,
              fit: BoxFit.contain,
              semanticLabel: slide.semanticLabel,
              errorBuilder: (_, __, ___) => Icon(
                slide.icon,
                size: 80,
                color: accent,
              ),
            ),
          ),
        ),
        if (slide.title != null) ...[
          const SizedBox(height: 32),
          Padding(
            padding: textPadding,
            child: Text(
              slide.title!,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: foreground,
                fontSize: 24,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ],
        if (slide.description != null) ...[
          const SizedBox(height: 16),
          Padding(
            padding: textPadding,
            child: Text(
              slide.description!,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: foreground.withValues(alpha: 0.8),
                fontSize: 16,
                height: 1.5,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _OnboardingSlide {
  final String image;
  final IconData icon;
  final String? title;
  final String? description;
  final String semanticLabel;
  final double imageHeight;
  final double imageScale;

  const _OnboardingSlide({
    required this.image,
    required this.icon,
    this.title,
    this.description,
    required this.semanticLabel,
    this.imageHeight = 170,
    this.imageScale = 1,
  });
}

const List<_OnboardingSlide> _slides = [
  _OnboardingSlide(
    image: _brandImage,
    icon: Icons.checkroom_rounded,
    semanticLabel: 'Porma',
    imageHeight: 450,
    imageScale: 1.35,
  ),
  _OnboardingSlide(
    image: 'assets/porma_icon.png',
    icon: Icons.photo_library_rounded,
    title: 'Build your wardrobe',
    description:
        'Save item photos, colors, categories, and details for everything you own.',
    semanticLabel: 'Build your wardrobe',
  ),
  _OnboardingSlide(
    image: 'assets/porma_icon.png',
    icon: Icons.style_rounded,
    title: 'Find outfit ideas',
    description:
        'Create outfits, plan them on your calendar, and ask the AI stylist for suggestions.',
    semanticLabel: 'Find outfit ideas',
  ),
  _OnboardingSlide(
    image: 'assets/porma_icon.png',
    icon: Icons.wb_sunny_rounded,
    title: 'Weather-aware and private',
    description:
        'See local conditions to help choose what to wear. Your wardrobe stays on this device.',
    semanticLabel: 'Weather-aware and private',
  ),
];