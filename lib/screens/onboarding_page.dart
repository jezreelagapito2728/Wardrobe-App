import 'package:flutter/material.dart';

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

  static const int _slideCount = 4;

  Future<void> _complete() async {
    setState(() {
      _isCompleting = true;
    });
    try {
      await widget.onComplete();
    } catch (error, stackTrace) {
      debugPrint('Could not save onboarding completion: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) {
        setState(() {
          _isCompleting = false;
        });
      }
    }
  }

  void _next() {
    if (_page < _slideCount - 1) {
      _controller.nextPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOutCubic,
      );
    } else {
      _complete();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _slideCount,
                onPageChanged: (index) => setState(() => _page = index),
                itemBuilder: (_, index) => _buildSlide(index),
              ),
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                _slideCount,
                (index) => AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: _page == index ? 24 : 10,
                  height: 8,
                  decoration: BoxDecoration(
                    color: _page == index
                        ? colors.primary
                        : colors.onSurfaceVariant.withValues(alpha: 0.25),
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
                      onPressed: _isCompleting ? null : () => _controller.previousPage(
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeInOut,
                          ),
                      child: const Text('Back'),
                    ),
                  const Spacer(),
                  if (_page < _slideCount - 1) ...[
                    TextButton(
                      onPressed: _isCompleting ? null : () => _controller.jumpToPage(_slideCount - 1),
                      child: const Text('Skip'),
                    ),
                    const SizedBox(width: 12),
                    FilledButton(
                      onPressed: _isCompleting ? null : _next,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                      ),
                      child: const Text('Next'),
                    ),
                  ] else ...[
                    FilledButton(
                      onPressed: _isCompleting ? null : _complete,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 16),
                      ),
                      child: _isCompleting
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Get Started'),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildSlide(int index) {
    final colors = Theme.of(context).colorScheme;
    final slide = _slides[index];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Image.asset(
            slide.image,
            height: 170,
            fit: BoxFit.contain,
            semanticLabel: slide.semanticLabel,
            errorBuilder: (_, __, ___) => Icon(
              slide.icon,
              size: 80,
              color: colors.primary,
            ),
          ),
          const SizedBox(height: 32),
          Text(
            slide.title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: colors.onSurface,
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            slide.description,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: colors.onSurfaceVariant,
              fontSize: 16,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _OnboardingSlide {
  final String image;
  final IconData icon;
  final String title;
  final String description;
  final String semanticLabel;
  const _OnboardingSlide({
    required this.image,
    required this.icon,
    required this.title,
    required this.description,
    required this.semanticLabel,
  });
}

const List<_OnboardingSlide> _slides = const [
  _OnboardingSlide(
    image: 'assets/porma_brand.png',
    icon: Icons.checkroom_rounded,
    title: 'Welcome to Porma',
    description:
        'Your AI stylist, right in your closet. Organize your clothes and plan what to wear.',
    semanticLabel: 'Porma: Your AI stylist, right in your closet.',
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
