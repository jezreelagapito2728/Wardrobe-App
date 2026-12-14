import 'package:flutter/material.dart';
import '../../utils/constants.dart';
import 'account_pages.dart';
import 'outfit_pages.dart';
import 'profile_tab.dart';
import 'wardrobe_pages.dart';

// ============ Navigation Item ============

class _NavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;

  const _NavItem({required this.icon, required this.activeIcon, required this.label});
}

// ============ Modern Bottom Navigation Bar ============

class _ModernBottomNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final Animation<double> animation;
  final VoidCallback? onAddItem; // Browse-tab add button (original behaviour)
  final VoidCallback? onUpload; // center menu: Upload
  final VoidCallback? onPlan; // center menu: Plan
  final VoidCallback? onCreate; // center menu: Create

  const _ModernBottomNavBar({
    required this.currentIndex,
    required this.onTap,
    required this.animation,
    this.onAddItem,
    this.onUpload,
    this.onPlan,
    this.onCreate,
  });

  static const List<_NavItem> _items = [
    _NavItem(icon: Icons.person_outline_rounded, activeIcon: Icons.person_rounded, label: 'Profile'),
    _NavItem(icon: Icons.explore_outlined, activeIcon: Icons.explore_rounded, label: 'Browse'),
    _NavItem(icon: Icons.photo_library_outlined, activeIcon: Icons.photo_library_rounded, label: 'Gallery'),
    _NavItem(icon: Icons.settings_outlined, activeIcon: Icons.settings_rounded, label: 'Settings'),
  ];

  Widget _navButton(int index) {
    final item = _items[index];
    final selected = index == currentIndex;
    final color = selected ? forestInk : forestInk.withValues(alpha: 0.4);

    return Expanded(
      child: InkWell(
        onTap: () => onTap(index),
        borderRadius: BorderRadius.circular(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(selected ? item.activeIcon : item.icon, size: 24, color: color),
            const SizedBox(height: 4),
            Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Show add button only on Browse tab (index 1)
    final showAddButton = currentIndex == 1 && onAddItem != null;

    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(0, 100 * (1 - animation.value)),
          child: Opacity(
            opacity: animation.value,
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              decoration: BoxDecoration(
                color: linen,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: softSage.withValues(alpha: 0.2)),
                boxShadow: [
                  BoxShadow(
                    color: forestInk.withValues(alpha: 0.08),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  SizedBox(
                    height: 64,
                    child: Row(
                      children: [
                        // Left side: Profile, Browse
                        Expanded(
                          child: Row(children: [_navButton(0), _navButton(1)]),
                        ),
                        // Gap for the center button
                        const SizedBox(width: 72),
                        // Right side: Gallery, Settings
                        Expanded(
                          child: Row(children: [_navButton(2), _navButton(3)]),
                        ),
                      ],
                    ),
                  ),

                  // Center button (Upload / Plan / Create)
                  Positioned(
                    top: -28,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: CreateMenuButton(
                        onUpload: onUpload,
                        onPlan: onPlan,
                        onCreate: onCreate,
                      ),
                    ),
                  ),

                  // Add Item button positioned at top right of navbar (Browse tab only)
                  if (showAddButton)
                    Positioned(
                      top: -24,
                      right: 8,
                      child: MediaQuery(
                        data: MediaQuery.of(context).copyWith(
                          padding: EdgeInsets.zero,
                          viewInsets: EdgeInsets.zero,
                        ),
                        child: _AddItemButton(onPressed: onAddItem!),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AddItemButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _AddItemButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: forestInk,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: forestInk.withValues(alpha: 0.3),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: const Icon(Icons.add_rounded, color: linen, size: 24),
        ),
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  final String? initialImagePath;
  final bool navigateToAddItem;

  const HomePage({
    super.key,
    this.initialImagePath,
    this.navigateToAddItem = false,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with TickerProviderStateMixin {
  int _currentIndex = 0;
  late AnimationController _navAnimationController;
  late Animation<double> _navAnimation;

  final List<Widget> _pages = [
    const ProfileTab(),
    const BrowsePage(),
    const GalleryPage(),
    const SettingsPage(),
  ];

  @override
  void initState() {
    super.initState();
    _navAnimationController = AnimationController(
      duration: const Duration(milliseconds: 400),
      vsync: this,
    );
    _navAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _navAnimationController, curve: Curves.easeOutCubic),
    );
    _navAnimationController.forward();
  }

  @override
  void dispose() {
    _navAnimationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_pages.isEmpty) {
      return const Scaffold(
        backgroundColor: linen,
        body: Center(child: CircularProgressIndicator(color: forestInk)),
      );
    }

    // Show add item button on Browse tab
    final showAddButton = _currentIndex == 1;

    return Scaffold(
      backgroundColor: linen,
      // IndexedStack keeps each tab alive (no reload when switching tabs)
      body: IndexedStack(index: _currentIndex, children: _pages),
      floatingActionButton: null,
      bottomNavigationBar: _ModernBottomNavBar(
        currentIndex: _currentIndex,
        onTap: (index) {
          setState(() => _currentIndex = index);
        },
        animation: _navAnimation,
        onAddItem: showAddButton ? _navigateToAddItem : null,
        onUpload: () => showAddItemOptions(context),
        onPlan: _openPlan,
        onCreate: _openCreate,
      ),
    );
  }

  void _navigateToAddItem() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AddItemPage(
          isWeb: false,
        ),
      ),
    );
  }

  Future<void> _openCreate() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => CreateOutfitPage()),
    );
    if (result == true) wardrobeRefresh.value++;
  }

  Future<void> _openPlan() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const PlanPage()),
    );
    wardrobeRefresh.value++;
  }
}

// ============ Center Create Menu Button ============

/// Round center button for your bottom navbar.
/// Tap it -> dim overlay + a dark menu with Upload / Plan / Create,
/// and the button turns into an X (just like the reference screenshot).
class CreateMenuButton extends StatefulWidget {
  final VoidCallback? onUpload;
  final VoidCallback? onPlan;
  final VoidCallback? onCreate;
  final double size;

  const CreateMenuButton({
    super.key,
    this.onUpload,
    this.onPlan,
    this.onCreate,
    this.size = 64,
  });

  @override
  State<CreateMenuButton> createState() => _CreateMenuButtonState();
}

class _CreateMenuButtonState extends State<CreateMenuButton> {
  final GlobalKey _buttonKey = GlobalKey();
  OverlayEntry? _entry;

  bool get _isOpen => _entry != null;

  @override
  void dispose() {
    _entry?.remove();
    _entry = null;
    super.dispose();
  }

  void _toggle() => _isOpen ? _close() : _open();

  void _close() {
    _entry?.remove();
    _entry = null;
    if (mounted) setState(() {});
  }

  void _select(VoidCallback? action) {
    _close();
    action?.call();
  }

  void _open() {
    final box = _buttonKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final pos = box.localToGlobal(Offset.zero);
    final size = box.size;

    _entry = OverlayEntry(
      builder: (ctx) {
        final screen = MediaQuery.of(ctx).size;
        const menuWidth = 280.0;

        return Stack(
          children: [
            // Dim background (stops at the middle of the button so the navbar stays visible)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: pos.dy + size.height / 2,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _close,
                child: const ColoredBox(color: Colors.black54),
              ),
            ),

            // Menu
            Positioned(
              left: (screen.width - menuWidth) / 2,
              width: menuWidth,
              bottom: screen.height - pos.dy + 14,
              child: Material(
                color: const Color(0xFF242424),
                borderRadius: BorderRadius.circular(22),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _MenuItem(label: 'Upload', onTap: () => _select(widget.onUpload)),
                    const _MenuDivider(),
                    _MenuItem(label: 'Plan', onTap: () => _select(widget.onPlan)),
                    const _MenuDivider(),
                    _MenuItem(label: 'Create', onTap: () => _select(widget.onCreate)),
                  ],
                ),
              ),
            ),

            // X button drawn on top of the real button
            Positioned(
              left: pos.dx,
              top: pos.dy,
              width: size.width,
              height: size.height,
              child: _RoundButton(
                size: widget.size,
                icon: Icons.close_rounded,
                onTap: _close,
              ),
            ),
          ],
        );
      },
    );

    Overlay.of(context, rootOverlay: true).insert(_entry!);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return KeyedSubtree(
      key: _buttonKey,
      child: _RoundButton(
        size: widget.size,
        icon: Icons.add_rounded,
        onTap: _toggle,
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  final double size;
  final IconData icon;
  final VoidCallback onTap;

  const _RoundButton({required this.size, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Material(
        color: forestInk,
        shape: const CircleBorder(),
        elevation: 4,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Icon(icon, color: Colors.white, size: size * 0.5),
        ),
      ),
    );
  }
}

class _MenuItem extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _MenuItem({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 60,
        width: double.infinity,
        child: Center(
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuDivider extends StatelessWidget {
  const _MenuDivider();

  @override
  Widget build(BuildContext context) =>
      Container(height: 1, color: Colors.white.withValues(alpha: 0.08));
}