import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../utils/constants.dart';
import '../services/local_db.dart';
import '../services/storage_service.dart';
import 'outfit_pages.dart';
import 'wardrobe_pages.dart';

// ============================================================
// Shared helpers (used by the navbar too)
// ============================================================

/// Bump this to make the profile tab reload its data
/// (e.g. after an item / outfit / plan was added from the navbar).
final ValueNotifier<int> wardrobeRefresh = ValueNotifier<int>(0);

/// Opens the "Add New Item" sheet (camera / gallery) and then AddItemPage.
Future<void> showAddItemOptions(BuildContext context) {
  final outerContext = context;
  return showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (sheetContext) => Container(
      decoration: BoxDecoration(
        color: linen,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: softSage.withValues(alpha: 0.2)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: softSage.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Add New Item',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: forestInk,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            _SheetActionTile(
              icon: Icons.camera_alt_rounded,
              title: 'Take Photo',
              subtitle: 'Capture a new item with camera',
              color: const Color(0xFF2D6A4F),
              onTap: () {
                Navigator.pop(sheetContext);
                _pickImage(outerContext, ImageSource.camera);
              },
            ),
            _SheetActionTile(
              icon: Icons.photo_library_rounded,
              title: 'Choose from Gallery',
              subtitle: 'Select existing photos',
              color: const Color(0xFF40916C),
              onTap: () {
                Navigator.pop(sheetContext);
                _pickImage(outerContext, ImageSource.gallery);
              },
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    ),
  );
}

Future<void> _pickImage(BuildContext context, ImageSource source) async {
  final ImagePicker picker = ImagePicker();
  try {
    final XFile? image = await picker.pickImage(
      source: source,
      maxWidth: 1920,
      maxHeight: 1080,
      imageQuality: 85,
    );
    if (image == null) return;

    final Uint8List? bytes = kIsWeb ? await image.readAsBytes() : null;
    if (!context.mounted) return;

    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AddItemPage(
          isWeb: kIsWeb,
          imageFile: kIsWeb ? null : File(image.path),
          imageBytes: bytes,
        ),
      ),
    );
    if (result == true) wardrobeRefresh.value++;
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Failed to pick image: $e'),
        backgroundColor: Colors.red.shade600,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}

// ============================================================
// Profile Tab
// ============================================================

class ProfileTab extends StatefulWidget {
  const ProfileTab({super.key});

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  final DBHelper _dbHelper = DBHelper.instance;
  List<Map<String, dynamic>> _items = [];
  List<Map<String, dynamic>> _outfits = [];
  Map<String, List<Map<String, dynamic>>> _categorizedItems = {};
  String? _selectedCategory; // null = show all uploads
  bool _isLoading = true;
  String? _userName;
  String? _userEmail;

  static const List<String> _categories = [
    'Accessories',
    'Tops',
    'Bottoms',
    'Footwear',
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
    ).animate(CurvedAnimation(parent: _animationController, curve: Curves.easeOutCubic));

    _animationController.forward();
    wardrobeRefresh.addListener(_loadData);
    _loadData();
  }

  @override
  void dispose() {
    wardrobeRefresh.removeListener(_loadData);
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    if (!mounted) return;

    // Load user info (account name only - wardrobe data stays on the device)
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
        if (doc.exists) {
          final data = doc.data()!;
          if (mounted) {
            setState(() {
              _userName = data['fullName'] ?? data['username'] ?? 'Wardrobe Owner';
              _userEmail = data['email'];
            });
          }
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            _userName = user.displayName ?? 'Wardrobe Owner';
            _userEmail = user.email;
          });
        }
      }
    }

    // Load items and outfits (all local). Only your own uploads are shown.
    final items = (await _dbHelper.getItems()).where(StorageService.hasPhoto).toList();
    final outfits = await _dbHelper.getAllOutfits();

    final categorized = <String, List<Map<String, dynamic>>>{};
    for (final cat in _categories) {
      categorized[cat] = [];
    }
    for (final item in items) {
      final mc = item['mainCategory'] as String?;
      if (mc != null && categorized.containsKey(mc)) {
        categorized[mc]!.add(item);
      }
    }

    if (!mounted) return;
    setState(() {
      _items = items;
      _outfits = outfits;
      _categorizedItems = categorized;
      _isLoading = false;
    });
  }

  /// Simple profile completion: 25% each for name, email, items, outfits.
  double get _completion {
    var done = 0;
    if (_userName != null && _userName!.isNotEmpty) done++;
    if (_userEmail != null && _userEmail!.isNotEmpty) done++;
    if (_items.isNotEmpty) done++;
    if (_outfits.isNotEmpty) done++;
    return done / 4;
  }

  String get _firstName {
    final n = (_userName ?? '').trim();
    if (n.isEmpty) return 'there';
    return n.split(' ').first;
  }

  // ---------------- Your wardrobe -----------------------------------

  List<Map<String, dynamic>> get _visibleItems => _selectedCategory == null
      ? _items
      : _categorizedItems[_selectedCategory] ?? [];

  Future<void> _openItem(Map<String, dynamic> item) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ItemDetailPage(item: item)),
    );
    wardrobeRefresh.value++;
  }

  List<Widget> _wardrobeSlivers() {
    final visible = _visibleItems;

    return [
      SliverToBoxAdapter(
        child: _SectionHeader(
          title: 'Your Wardrobe',
          subtitle: _selectedCategory == null
              ? '${_items.length} items'
              : '${visible.length} in $_selectedCategory',
          actionLabel: 'Add item',
          onAction: () => showAddItemOptions(context),
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              for (final category in _categories)
                Expanded(
                  child: _CategoryChip(
                    category: category,
                    itemCount: _categorizedItems[category]?.length ?? 0,
                    icon: _getCategoryIcon(category),
                    color: _getCategoryColor(category),
                    selected: _selectedCategory == category,
                    // Tap again to go back to all items
                    onTap: () => setState(() => _selectedCategory =
                        _selectedCategory == category ? null : category),
                  ),
                ),
            ],
          ),
        ),
      ),
      const SliverToBoxAdapter(child: SizedBox(height: 14)),
      if (visible.isEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Text(
              'No photos here yet. Tap "Add item" to upload one.',
              textAlign: TextAlign.center,
              style: TextStyle(color: forestInk.withValues(alpha: 0.5)),
            ),
          ),
        )
      else
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 0.75,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) => _ItemGridCard(
                item: visible[index],
                onTap: () => _openItem(visible[index]),
              ),
              childCount: visible.length,
            ),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: linen,
        body: Center(
          child: CircularProgressIndicator(color: forestInk),
        ),
      );
    }

    return Scaffold(
      backgroundColor: linen,
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: SlideTransition(
          position: _slideAnimation,
          child: CustomScrollView(
            slivers: [
              // ---------- Greeting header ----------
              SliverToBoxAdapter(
                child: _GreetingHeader(
                  firstName: _firstName,
                  completion: _completion,
                ),
              ),

              // ---------- Your wardrobe ----------
              ..._wardrobeSlivers(),

              // Extra room so the center navbar button never covers content
              const SliverToBoxAdapter(child: SizedBox(height: 110)),
            ],
          ),
        ),
      ),
    );
  }

  IconData _getCategoryIcon(String category) {
    switch (category) {
      case 'Tops': return Icons.checkroom_rounded;
      case 'Bottoms': return Icons.straighten_rounded;
      case 'Footwear': return Icons.directions_walk_rounded;
      default: return Icons.watch_rounded;
    }
  }

  Color _getCategoryColor(String category) {
    switch (category) {
      case 'Tops': return const Color(0xFF2D6A4F);
      case 'Bottoms': return const Color(0xFF40916C);
      case 'Footwear': return const Color(0xFF52796F);
      default: return const Color(0xFF74C69D);
    }
  }
}

// ============ Section header ============

class _SectionHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onAction;

  const _SectionHeader({
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 28, 12, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: forestInk,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 13,
                    color: forestInk.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          ),
          TextButton.icon(
            onPressed: onAction,
            icon: Icon(Icons.add_rounded, size: 18, color: forestInk),
            label: Text(
              actionLabel,
              style: TextStyle(color: forestInk, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

// ============ Greeting Header ============

class _GreetingHeader extends StatelessWidget {
  final String firstName;
  final double completion;

  const _GreetingHeader({required this.firstName, required this.completion});

  @override
  Widget build(BuildContext context) {
    final percent = (completion * 100).round();

    return Container(
      width: double.infinity,
      color: forestInk.withValues(alpha: 0.05),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 16, 22),
          child: Row(
            children: [
              // Avatar with progress ring + percent pill
              SizedBox(
                width: 68,
                height: 76,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.topCenter,
                  children: [
                    SizedBox(
                      width: 68,
                      height: 68,
                      child: CircularProgressIndicator(
                        value: completion,
                        strokeWidth: 3,
                        color: const Color(0xFF29B6F6),
                        backgroundColor: Colors.transparent,
                      ),
                    ),
                    Positioned(
                      top: 5,
                      child: Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          color: linen,
                          shape: BoxShape.circle,
                          border: Border.all(color: softSage.withValues(alpha: 0.3)),
                        ),
                        child: Icon(
                          Icons.person_rounded,
                          size: 32,
                          color: forestInk.withValues(alpha: 0.6),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: linen,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.08),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Text(
                          '$percent%',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: forestInk,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  'Hey, $firstName!',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'serif',
                    fontSize: 26,
                    fontWeight: FontWeight.w500,
                    color: forestInk,
                  ),
                ),
              ),
              IconButton(
                onPressed: () {},
                icon: Icon(Icons.local_fire_department_outlined, color: forestInk, size: 26),
              ),
              IconButton(
                onPressed: () {},
                icon: Icon(Icons.notifications_none_rounded, color: forestInk, size: 26),
              ),
              IconButton(
                onPressed: () {},
                icon: Icon(Icons.search_rounded, color: forestInk, size: 26),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============ Category Chip ============

class _CategoryChip extends StatelessWidget {
  final String category;
  final int itemCount;
  final IconData icon;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryChip({
    required this.category,
    required this.itemCount,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: selected ? 0.18 : 0.06),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: color.withValues(alpha: selected ? 1 : 0.2),
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              Icon(icon, color: color, size: 26),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  category,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: forestInk,
                  ),
                ),
              ),
              Text(
                '$itemCount',
                style: TextStyle(fontSize: 11, color: forestInk.withValues(alpha: 0.5)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============ Item Card ============

class _ItemGridCard extends StatelessWidget {
  final Map<String, dynamic> item;
  final VoidCallback onTap;

  const _ItemGridCard({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final hasImage = item['imagePath'] != null && item['imagePath'].toString().isNotEmpty;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          decoration: BoxDecoration(
            color: linen,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: softSage.withValues(alpha: 0.2)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: forestInk.withValues(alpha: 0.04),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                  ),
                  child: hasImage && !kIsWeb
                      ? ClipRRect(
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                          child: Image.file(
                            File(item['imagePath']),
                            fit: BoxFit.contain,
                            width: double.infinity,
                            errorBuilder: (_, __, ___) => Icon(
                              Icons.image_rounded,
                              size: 40,
                              color: softSage,
                            ),
                          ),
                        )
                      : Center(
                          child: Icon(Icons.image_rounded, size: 40, color: softSage),
                        ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item['category']?.toString() ?? 'Unknown',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: forestInk,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (item['brand'] != null && item['brand'].toString().isNotEmpty)
                      Text(
                        item['brand'].toString(),
                        style: TextStyle(
                          fontSize: 11,
                          color: forestInk.withValues(alpha: 0.5),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============ Sheet Action Tile ============

class _SheetActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _SheetActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: color.withValues(alpha: 0.2)),
              color: color.withValues(alpha: 0.06),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: Colors.white, size: 26),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: forestInk,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 14,
                          color: forestInk.withValues(alpha: 0.5),
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: forestInk.withValues(alpha: 0.3), size: 22),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Outfit details
class OutfitDetailPage extends StatelessWidget {
  final Map<String, dynamic> outfit;
  final bool isWeb;

  const OutfitDetailPage({
    super.key,
    required this.outfit,
    required this.isWeb,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4EAE0),
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 200,
            pinned: true,
            backgroundColor: const Color(0xFF4F2D20),
            foregroundColor: Colors.white,
            elevation: 0,
            flexibleSpace: FlexibleSpaceBar(
              title: Text(
                outfit['name'] ?? 'Outfit',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              centerTitle: true,
            ),
          ),
          SliverToBoxAdapter(
            child: Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(24),
                  topRight: Radius.circular(24),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildInfoSection(context),
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: !isWeb
          ? FloatingActionButton(
              backgroundColor: const Color(0xFF6E5A3F),
              foregroundColor: Colors.white,
              onPressed: () => _navigateToEdit(context),
              child: const Icon(Icons.edit),
            )
          : null,
    );
  }

  Widget _buildInfoSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        _buildImageRow('Accessories', outfit['accessoriesPath']),
        const SizedBox(height: 16),
        _buildImageRow('Top', outfit['topPath']),
        const SizedBox(height: 16),
        _buildImageRow('Bottom', outfit['bottomPath']),
        const SizedBox(height: 16),
        _buildImageRow('Shoes', outfit['shoesPath']),
        const SizedBox(height: 16),
        _buildImageRow('Bag', outfit['bagPath']),
      ],
    );
  }

  Widget _buildImageRow(String label, String? imagePath) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Colors.grey[800],
          ),
        ),
        const SizedBox(height: 8),
        imagePath != null && imagePath.isNotEmpty
            ? SizedBox(
                height: 100,
                child: Image.file(
                  File(imagePath),
                  fit: BoxFit.cover,
                ),
              )
            : Container(
                height: 100,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Colors.grey[200],
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Center(
                  child: Icon(
                    Icons.image_not_supported,
                    size: 40,
                    color: Colors.grey,
                  ),
                ),
              ),
      ],
    );
  }

  void _navigateToEdit(BuildContext context) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CreateOutfitPage(),
      ),
    );
    if (result == true) {
      if (context.mounted) {
        Navigator.pop(context, true);
      }
    }
  }
}