import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:closet_mate/utils/wardrobe_categories.dart';
import '../../utils/constants.dart';
import '../services/local_db.dart';
import '../services/storage_service.dart';
import 'onboarding_page.dart';
import 'outfit_pages.dart';
import 'wardrobe_pages.dart';
import '../widgets/app_drawer.dart';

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
    builder:
        (sheetContext) => Container(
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
        builder:
            (context) => AddItemPage(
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

class _ProfileTabState extends State<ProfileTab>
    with SingleTickerProviderStateMixin {
  static const _loadTimeout = Duration(seconds: 30);

  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  final DBHelper _dbHelper = DBHelper.instance;
  List<Map<String, dynamic>> _items = [];
  List<Map<String, dynamic>> _outfits = [];
  Map<String, List<Map<String, dynamic>>> _categorizedItems = {};
  String? _selectedCategory; // null = show all uploads
  bool _isLoading = true;
  String? _loadError;
  String? _userName;
  String? _userEmail;
  final TextEditingController _searchController = TextEditingController();
  bool _isSearching = false;

  static final List<String> _categories = wardrobeCategoryOptions.keys.toList(
    growable: false,
  );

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
    wardrobeRefresh.addListener(_loadData);
    _loadData();
  }

  @override
  void dispose() {
    wardrobeRefresh.removeListener(_loadData);
    _searchController.dispose();
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    if (!mounted) return;

    try {
      final prefs = await SharedPreferences.getInstance().timeout(_loadTimeout);
      final userName = prefs.getString('profile_full_name');
      final userEmail = prefs.getString('profile_email');

      final items = await _dbHelper.getItems().timeout(_loadTimeout);
      final outfits = await _dbHelper.getAllOutfits().timeout(_loadTimeout);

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
        _userName = userName;
        _userEmail = userEmail;
        _loadError = null;
        _isLoading = false;
      });
    } catch (error, stackTrace) {
      debugPrint('Could not load the profile and wardrobe: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) return;
      setState(() {
        _loadError = 'Your wardrobe data could not be loaded.';
        _isLoading = false;
      });
    }
  }

  // ---------------- Your wardrobe -----------------------------------

  List<Map<String, dynamic>> get _visibleItems {
    final categoryItems =
        _selectedCategory == null
            ? _items
            : _categorizedItems[_selectedCategory] ?? [];
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return categoryItems;

    return categoryItems.where((item) {
      return [
        item['category'],
        item['mainCategory'],
        item['brand'],
        item['color'],
        item['colors'],
        item['size'],
        item['tags'],
      ].any(
        (value) => value?.toString().toLowerCase().contains(query) ?? false,
      );
    }).toList();
  }

  void _toggleSearch() {
    setState(() {
      if (_isSearching) _searchController.clear();
      _isSearching = !_isSearching;
    });
  }

  void _openOnboarding() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder:
            (_) => OnboardingPage(
              onComplete: () async => Navigator.of(context).pop(),
            ),
      ),
    );
  }

  /// App bar with drawer, profile picture, name, weather indicator,
  /// help (?) and search buttons.
  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: Theme.of(context).colorScheme.surface,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      foregroundColor: forestInk,
      titleSpacing: 0,
      title: Row(
        children: [
          const SizedBox(width: 16),
          _ProfilePicture(radius: 18),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _userName ?? 'Closet User',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _userEmail ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: forestInk.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        // ── Weather indicator ─────────────────────────────────────
        ValueListenableBuilder<WeatherAppearance>(
          valueListenable: appWeatherAppearance,
          builder: (context, weather, _) {
            final condition = _weatherConditionName(weather.code);
            final icon = _weatherIcon(weather.code, weather.isDay);
            return _WeatherChip(
              icon: icon,
              condition: condition,
            );
          },
        ),
        const SizedBox(width: 10),
        IconButton(
          icon: const Icon(Icons.help_outline_rounded),
          tooltip: 'Help',
          onPressed: _openOnboarding,
        ),
        IconButton(
          icon: const Icon(Icons.search_rounded),
          tooltip: 'Search',
          onPressed: _toggleSearch,
        ),
        const SizedBox(width: 8),
      ],
    );
  }

  /// Human-friendly condition name from a WMO weather code.
  String _weatherConditionName(int code) {
    if (code == 0 || code == 1) return 'Clear';
    if (code == 2) return 'Partly cloudy';
    if (code == 3) return 'Overcast';
    if (code == 45 || code == 48) return 'Fog';
    if (code >= 51 && code <= 67) return 'Rain';
    if (code >= 80 && code <= 82) return 'Rain showers';
    if (code >= 71 && code <= 77) return 'Snow';
    if (code == 85 || code == 86) return 'Snow showers';
    if (code >= 95) return 'Thunderstorm';
    return 'Clear';
  }

  /// Icon for a weather code and day/night flag.
  IconData _weatherIcon(int code, bool isDay) {
    if (code == 0) return isDay ? Icons.wb_sunny_rounded : Icons.nights_stay_rounded;
    if (code == 1) return isDay ? Icons.wb_sunny_rounded : Icons.nights_stay_rounded;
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

  Future<void> _openItem(Map<String, dynamic> item) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ItemDetailPage(item: item, isWeb: kIsWeb),
      ),
    );
    if (changed == true) wardrobeRefresh.value++;
  }

  List<Widget> _wardrobeSlivers() {
    final visible = _visibleItems;

    return [
      SliverToBoxAdapter(
        child: _SectionHeader(
          title: 'Your Wardrobe',
          subtitle:
              _selectedCategory == null
                  ? '${_items.length} items'
                  : '${visible.length} in $_selectedCategory',
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final category in _categories)
                  SizedBox(
                    width: 92,
                    child: _CategoryChip(
                      category: category,
                      itemCount: _categorizedItems[category]?.length ?? 0,
                      icon: _getCategoryIcon(category),
                      color: _getCategoryColor(category),
                      selected: _selectedCategory == category,
                      // Tap again to go back to all items
                      onTap:
                          () => setState(
                            () =>
                                _selectedCategory =
                                    _selectedCategory == category
                                        ? null
                                        : category,
                          ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      const SliverToBoxAdapter(child: SizedBox(height: 14)),
      if (visible.isEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Text(
              _searchController.text.trim().isNotEmpty
                  ? 'No items match "${_searchController.text.trim()}".'
                  : 'No items here yet. Use the add button below to get started.',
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
        backgroundColor: Theme.of(context).colorScheme.surface,
        body: Center(
          child: CircularProgressIndicator(
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      );
    }

    if (_loadError != null) {
      final colors = Theme.of(context).colorScheme;
      return Scaffold(
        backgroundColor: colors.surface,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.cloud_off_rounded, color: colors.error, size: 40),
                const SizedBox(height: 12),
                Text(
                  _loadError!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.onSurface),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () {
                    setState(() {
                      _isLoading = true;
                      _loadError = null;
                    });
                    _loadData();
                  },
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      drawer: const AppDrawer(),
      appBar: _buildAppBar(),
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: SlideTransition(
          position: _slideAnimation,
          child: RefreshIndicator(
            onRefresh: _loadData,
            color: forestInk,
            backgroundColor: linen,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                if (_isSearching)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                      child: TextField(
                        controller: _searchController,
                        autofocus: true,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'Search your wardrobe',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: IconButton(
                            tooltip: 'Clear search',
                            onPressed: () {
                              _searchController.clear();
                              setState(() {});
                            },
                            icon: const Icon(Icons.close_rounded),
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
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
      ),
    );
  }

  IconData _getCategoryIcon(String category) {
    switch (category) {
      case 'Tops':
        return Icons.checkroom_rounded;
      case 'Bottoms':
        return Icons.straighten_rounded;
      case 'Footwear':
        return Icons.directions_walk_rounded;
      case 'Swimwear':
        return Icons.pool_rounded;
      case 'Activewear':
        return Icons.fitness_center_rounded;
      case 'Traditional Wear':
        return Icons.style_rounded;
      case 'Uniforms':
        return Icons.badge_outlined;
      case 'Other':
        return Icons.category_rounded;
      default:
        return Icons.watch_rounded;
    }
  }

  Color _getCategoryColor(String category) {
    switch (category) {
      case 'Tops':
        return const Color(0xFF2D6A4F);
      case 'Bottoms':
        return const Color(0xFF40916C);
      case 'Footwear':
        return const Color(0xFF52796F);
      case 'Swimwear':
        return const Color(0xFF2688A6);
      case 'Activewear':
        return const Color(0xFFE07A5F);
      case 'Traditional Wear':
        return const Color(0xFF8E44AD);
      case 'Uniforms':
        return const Color(0xFF52796F);
      default:
        return const Color(0xFF74C69D);
    }
  }
}

// ============ Weather chip for app bar ============

class _WeatherChip extends StatelessWidget {
  final IconData icon;
  final String condition;

  const _WeatherChip({required this.icon, required this.condition});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: weatherSurface.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: forestInk.withValues(alpha: 0.15)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: forestInk),
          const SizedBox(width: 6),
          Text(
            condition,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: forestInk,
            ),
          ),
        ],
      ),
    );
  }
}

/// Profile picture widget that loads the saved image from SharedPreferences.
class _ProfilePicture extends StatelessWidget {
  final double radius;
  const _ProfilePicture({this.radius = 24});

  Future<ImageProvider?> _loadImage() async {
    final prefs = await SharedPreferences.getInstance();
    final base64 = prefs.getString('profile_image_base64');
    final path = prefs.getString('profile_image_path');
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

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ImageProvider?>(
      future: _loadImage(),
      builder: (context, snap) {
        final image = snap.data;
        return CircleAvatar(
          radius: radius,
          backgroundColor: weatherSurface,
          backgroundImage: image,
          child: image == null
              ? Icon(Icons.person_rounded, color: forestInk, size: radius * 1.6)
              : null,
        );
      },
    );
  }
}

// ============ Section header ============

class _SectionHeader extends StatelessWidget {
  final String title;
  final String subtitle;

  const _SectionHeader({
    required this.title,
    required this.subtitle,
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
        ],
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
                style: TextStyle(
                  fontSize: 11,
                  color: forestInk.withValues(alpha: 0.5),
                ),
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
    final imagePath = item['imagePath']?.toString() ?? '';
    final imageProvider =
        StorageService.hasPhoto(item)
            ? StorageService.imageProviderForPath(imagePath)
            : null;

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
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(18),
                    ),
                  ),
                  child:
                      imageProvider != null
                          ? ClipRRect(
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(18),
                            ),
                            child: Image(
                              image: imageProvider,
                              fit: BoxFit.contain,
                              width: double.infinity,
                              errorBuilder:
                                  (_, __, ___) => Icon(
                                    Icons.image_rounded,
                                    size: 40,
                                    color: softSage,
                                  ),
                            ),
                          )
                          : Center(
                            child: Icon(
                              Icons.image_rounded,
                              size: 40,
                              color: softSage,
                            ),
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
                    if (item['brand'] != null &&
                        item['brand'].toString().isNotEmpty)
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
                Icon(
                  Icons.chevron_right_rounded,
                  color: forestInk.withValues(alpha: 0.3),
                  size: 22,
                ),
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
      backgroundColor: linen,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 200,
            pinned: true,
            backgroundColor: forestInk,
            foregroundColor: linen,
            elevation: 0,
            flexibleSpace: FlexibleSpaceBar(
              title: Text(
                outfit['name'] ?? 'Outfit',
                style: TextStyle(
                  color: linen,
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
      floatingActionButton:
          !isWeb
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
    final imageProvider =
        imagePath == null
            ? null
            : StorageService.imageProviderForPath(imagePath);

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
        imageProvider != null
            ? SizedBox(
              height: 100,
              child: Image(image: imageProvider, fit: BoxFit.cover),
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
      MaterialPageRoute(builder: (_) => CreateOutfitPage()),
    );
    if (result == true) {
      if (context.mounted) {
        Navigator.pop(context, true);
      }
    }
  }
}
