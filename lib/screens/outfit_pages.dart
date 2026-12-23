import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../utils/constants.dart';
import '../../widgets/modern_app_bar.dart';
import '../../widgets/app_drawer.dart';
import '../services/local_db.dart';
import '../services/storage_service.dart';
import '../services/weather_service.dart';
import 'profile_tab.dart';
import 'wardrobe_pages.dart';
import 'utility_pages.dart';

class BrowsePage extends StatefulWidget {
  const BrowsePage({super.key});

  @override
  State<BrowsePage> createState() => _BrowsePageState();
}

class _BrowsePageState extends State<BrowsePage>
    with SingleTickerProviderStateMixin {
  // All possible categories from AddItemPage - will be filtered to only those with items
  // Using static (not const) because some icons may not be const
  static final Map<String, IconData> _allCategoryIcons = {
    'Tops': Icons.checkroom_rounded,
    'Bottoms': Icons.straighten_rounded,
    'Dresses': Icons.dry_cleaning_rounded,
    'Outerwear': Icons.diamond_rounded,
    'Underwear & Nightwear': Icons.bedtime_rounded,
    'Accessories': Icons.watch_rounded,
    'Footwear': Icons.directions_walk_rounded,
    'Bag': Icons.shopping_bag_rounded,
    'Swimwear': Icons.pool_rounded,
    'Activewear': Icons.fitness_center_rounded,
    'Traditional Wear': Icons.style_rounded,
    'Uniforms': Icons.badge_outlined,
    'Other': Icons.category_rounded,
  };

  static const List<_OutfitStyle> _outfitStyles = [
    _OutfitStyle('Random Outfit', Icons.shuffle_rounded, _ShuffleMode.random),
    _OutfitStyle(
      'Normal Outfit',
      Icons.checkroom_outlined,
      _ShuffleMode.normal,
    ),
    _OutfitStyle(
      'Standard Outfit',
      Icons.checkroom_rounded,
      _ShuffleMode.standard,
    ),
    _OutfitStyle('Formal Outfit', Icons.business_rounded, _ShuffleMode.formal),
    _OutfitStyle(
      'Semi-Formal Outfit',
      Icons.style_rounded,
      _ShuffleMode.semiFormal,
    ),
    _OutfitStyle(
      'Dark / Bad Boy Outfit',
      Icons.nights_stay_rounded,
      _ShuffleMode.dark,
    ),
    _OutfitStyle(
      'Light / Cute Outfit',
      Icons.wb_sunny_rounded,
      _ShuffleMode.light,
    ),
    _OutfitStyle(
      'Light-Light-Dark',
      Icons.contrast_rounded,
      _ShuffleMode.lightLightDark,
    ),
    _OutfitStyle(
      'Dark-Dark-Light',
      Icons.brightness_3_rounded,
      _ShuffleMode.darkDarkLight,
    ),
  ];

  Map<String, List<Map<String, dynamic>>> allItemsByCategory = {};
  Map<String, List<Map<String, dynamic>>> _displayedByCategory = {};
  final Map<String, PageController> _pageControllers = {};
  final Map<String, int> _currentPages = {};
  bool _loading = true;
  bool _isLoadingItems = false;
  bool _hasLoadedItems = false;
  String? _loadError;
  _ShuffleMode _shuffleMode = _ShuffleMode.random;
  int _shuffleVersion = 0;

  // Dynamic list of categories that have items (updated on load)
  List<String> _activeCategories = [];

  // View mode: carousel (default) or grid
  bool _isGridView = false;

  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    appDarkMode.addListener(_onThemeModeChanged);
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
    _initControllers();
    wardrobeRefresh.addListener(_loadItems);
    _loadItems();
  }

  @override
  void dispose() {
    appDarkMode.removeListener(_onThemeModeChanged);
    wardrobeRefresh.removeListener(_loadItems);
    _animationController.dispose();
    for (final c in _pageControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _onThemeModeChanged() {
    if (mounted) setState(() {});
  }

  void _initControllers() {
    for (final cat in _activeCategories) {
      _pageControllers[cat] = PageController(viewportFraction: 0.85);
      _currentPages[cat] = 0;
    }
  }

  Future<void> _loadItems() async {
    if (!mounted || _isLoadingItems) return;
    _isLoadingItems = true;
    if (!_hasLoadedItems) setState(() => _loading = true);

    try {
      final items = await DBHelper.instance.getItems();
      final Map<String, List<Map<String, dynamic>>> categorized = {};
      final wardrobeItems = List<Map<String, dynamic>>.of(items)
        ..sort((a, b) => (b['id'] as int).compareTo(a['id'] as int));

      for (final item in wardrobeItems) {
        final category = _browseSectionForItem(item);
        categorized.putIfAbsent(category, () => []).add(item);
      }

      final categoryOrder = _allCategoryIcons.keys.toList();
      final activeCategories = categorized.keys.toList()
        ..sort((a, b) {
          int orderOf(String category) {
            final item = categorized[category]!.first;
            final mainCategory =
                item['mainCategory']?.toString().trim() ?? category;
            final index = categoryOrder.indexOf(mainCategory);
            return index < 0 ? categoryOrder.length : index;
          }

          final order = orderOf(a).compareTo(orderOf(b));
          return order != 0 ? order : a.toLowerCase().compareTo(b.toLowerCase());
        });

      if (!mounted) return;
      setState(() {
        allItemsByCategory = categorized;
        _displayedByCategory = {
          for (final e in categorized.entries) e.key: List.of(e.value),
        };
        _activeCategories = activeCategories;
        _hasLoadedItems = true;
        _loadError = null;
        _loading = false;
      });

      for (final cat in activeCategories) {
        if (!_pageControllers.containsKey(cat)) {
          _pageControllers[cat] = PageController(viewportFraction: 0.85);
          _currentPages[cat] = 0;
        }
      }
    } catch (error, stackTrace) {
      debugPrint('Could not load Browse wardrobe items: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) {
        setState(() => _loadError = 'Your items could not be loaded.');
      }
    } finally {
      _isLoadingItems = false;
      if (mounted && _loading) setState(() => _loading = false);
    }
  }

  String _browseSectionForItem(Map<String, dynamic> item) {
    final subcategory = item['category']?.toString().trim() ?? '';
    if (subcategory.isNotEmpty && subcategory.toLowerCase() != 'other') {
      return subcategory;
    }

    final mainCategory = item['mainCategory']?.toString().trim() ?? '';
    return mainCategory.isEmpty ? 'Other' : mainCategory;
  }

  void _shuffle() {
    final rng = Random();
    final Map<String, List<Map<String, dynamic>>> shuffled = {};

    for (final cat in _activeCategories) {
      final src = List<Map<String, dynamic>>.from(
        allItemsByCategory[cat] ?? [],
      );
      if (src.isEmpty) {
        shuffled[cat] = src;
        continue;
      }

      switch (_shuffleMode) {
        case _ShuffleMode.normal:
        case _ShuffleMode.standard:
        case _ShuffleMode.random:
          src.shuffle(rng);

        case _ShuffleMode.formal:
          src.sort((a, b) {
            final aF = _isFormalColor(a['color'] as String?);
            final bF = _isFormalColor(b['color'] as String?);
            return (bF ? 1 : 0) - (aF ? 1 : 0);
          });
          if (src.length > 1) src.sublist(1).shuffle(rng);

        case _ShuffleMode.semiFormal:
          src.shuffle(rng);

        case _ShuffleMode.dark:
          src.sort((a, b) {
            final aD = _isDark(a['color'] as String?);
            final bD = _isDark(b['color'] as String?);
            return (bD ? 1 : 0) - (aD ? 1 : 0);
          });
          if (src.length > 1) src.sublist(1).shuffle(rng);

        case _ShuffleMode.light:
          src.sort((a, b) {
            final aL = _isLight(a['color'] as String?);
            final bL = _isLight(b['color'] as String?);
            return (bL ? 1 : 0) - (aL ? 1 : 0);
          });
          if (src.length > 1) src.sublist(1).shuffle(rng);

        case _ShuffleMode.lightLightDark:
          final lights =
              src.where((i) => _isLight(i['color'] as String?)).toList()
                ..shuffle(rng);
          final darks =
              src.where((i) => _isDark(i['color'] as String?)).toList()
                ..shuffle(rng);
          final others =
              src
                  .where(
                    (i) =>
                        !_isLight(i['color'] as String?) &&
                        !_isDark(i['color'] as String?),
                  )
                  .toList()
                ..shuffle(rng);
          src
            ..clear()
            ..addAll([...lights, ...darks, ...others]);

        case _ShuffleMode.darkDarkLight:
          final darks =
              src.where((i) => _isDark(i['color'] as String?)).toList()
                ..shuffle(rng);
          final lights =
              src.where((i) => _isLight(i['color'] as String?)).toList()
                ..shuffle(rng);
          final others =
              src
                  .where(
                    (i) =>
                        !_isDark(i['color'] as String?) &&
                        !_isLight(i['color'] as String?),
                  )
                  .toList()
                ..shuffle(rng);
          src
            ..clear()
            ..addAll([...darks, ...lights, ...others]);
      }

      shuffled[cat] = src;
    }

    // Recreate controllers so the PageView truly resets to page 0
    for (final cat in _activeCategories) {
      _pageControllers[cat]?.dispose();
      _pageControllers[cat] = PageController(viewportFraction: 0.85);
    }

    setState(() {
      _displayedByCategory = shuffled;
      _shuffleVersion++;
      for (final cat in _activeCategories) {
        _currentPages[cat] = 0;
      }
    });
  }

  bool _isDark(String? color) {
    if (color == null) return false;
    final c = color.toLowerCase();
    return [
      'black',
      'charcoal',
      'navy',
      'dark',
      'maroon',
      'midnight',
      'brown',
      'burgundy',
    ].any(c.contains);
  }

  bool _isLight(String? color) {
    if (color == null) return false;
    final c = color.toLowerCase();
    return [
      'white',
      'cream',
      'beige',
      'ivory',
      'light',
      'blush',
      'pale',
      'pastel',
      'powder',
    ].any(c.contains);
  }

  bool _isFormalColor(String? color) {
    if (color == null) return false;
    final c = color.toLowerCase();
    return [
      'black',
      'white',
      'navy',
      'grey',
      'gray',
      'charcoal',
      'dark blue',
      'burgundy',
    ].any(c.contains);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: linen,
      drawer: const AppDrawer(),
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: SlideTransition(
            position: _slideAnimation,
            child: RefreshIndicator(
              onRefresh: _loadItems,
              color: forestInk,
              backgroundColor: weatherSurface,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  // App Bar
                  ModernSliverAppBar(
                    title: 'Browse',
                    centerTitle: false,
                    actions: [
                      AnimatedActionButton(
                        icon: Icons.chat_bubble_outline_rounded,
                        onPressed:
                            () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const ChatScreen(),
                              ),
                            ),
                        tooltip: 'Local wardrobe helper',
                      ),
                      const SizedBox(width: 8),
                    ],
                  ),

                  // Style Selector + View Toggle
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                      child: Row(
                        children: [
                          Expanded(
                            child: _StyleSelector(
                              currentStyle: _outfitStyles.firstWhere(
                                (s) => s.mode == _shuffleMode,
                              ),
                              onChanged: (mode) {
                                setState(() => _shuffleMode = mode);
                                _shuffle();
                              },
                              styles: _outfitStyles,
                            ),
                          ),
                          const SizedBox(width: 12),
                          IconButton(
                            onPressed:
                                () =>
                                    setState(() => _isGridView = !_isGridView),
                            icon: Icon(
                              _isGridView
                                  ? Icons.view_carousel_rounded
                                  : Icons.grid_view_rounded,
                              color: forestInk,
                              size: 24,
                            ),
                            tooltip:
                                _isGridView ? 'Carousel View' : 'Grid View',
                            style: IconButton.styleFrom(
                              backgroundColor: weatherSurface,
                              foregroundColor: forestInk,
                              padding: const EdgeInsets.all(12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide(
                                  color: softSage.withValues(alpha: 0.2),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Content
                  _loading
                      ? SliverFillRemaining(
                        child: Center(
                          child: CircularProgressIndicator(color: forestInk),
                        ),
                      )
                      : _loadError != null && _activeCategories.isEmpty
                      ? SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _loadError!,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: forestInk),
                                ),
                                const SizedBox(height: 12),
                                FilledButton.icon(
                                  onPressed: _loadItems,
                                  icon: const Icon(Icons.refresh_rounded),
                                  label: const Text('Try again'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                      : _activeCategories.isEmpty
                      ? SliverFillRemaining(
                        hasScrollBody: false,
                        child: _buildEmptyWardrobe(),
                      )
                      : SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 100),
                          child:
                              _isGridView
                                  ? _buildGridView()
                                  : Column(
                                    children:
                                        _activeCategories
                                            .map(
                                              (cat) => _buildCarouselSection(
                                                cat,
                                                _displayedByCategory[cat] ?? [],
                                              ),
                                            )
                                            .toList(),
                                  ),
                        ),
                      ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyWardrobe() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.checkroom_outlined, size: 64, color: softSage),
            const SizedBox(height: 16),
            Text(
              'Your wardrobe is empty',
              style: TextStyle(
                color: forestInk,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Upload an item with a photo to see it here.',
              textAlign: TextAlign.center,
              style: TextStyle(color: forestInk.withValues(alpha: 0.6)),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed:
                  () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => AddItemPage(isWeb: kIsWeb),
                    ),
                  ),
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: const Text('Add wardrobe item'),
              style: FilledButton.styleFrom(
                backgroundColor: forestInk,
                foregroundColor: linen,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCarouselSection(
    String category,
    List<Map<String, dynamic>> items,
  ) {
    final currentPage = _currentPages[category] ?? 0;
    final mainCategory = items.isEmpty
        ? category
        : items.first['mainCategory']?.toString() ?? category;
    final categoryColor = _getCategoryColor(mainCategory);
    final categoryIcon = _getSectionIcon(category, mainCategory);

    return Padding(
      padding: const EdgeInsets.only(bottom: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: categoryColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(categoryIcon, size: 20, color: categoryColor),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      category,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: forestInk,
                      ),
                    ),
                  ],
                ),
                if (items.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: categoryColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${currentPage + 1} / ${items.length}',
                      style: TextStyle(
                        fontSize: 12,
                        color: categoryColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (items.isEmpty)
            _EmptyCategoryCard(
              category: category,
              icon: categoryIcon,
              color: categoryColor,
            )
          else
            SizedBox(
              height: 180,
              child: PageView.builder(
                key: ValueKey('${category}_$_shuffleVersion'),
                controller: _pageControllers[category],
                itemCount: items.length,
                onPageChanged:
                    (index) => setState(() => _currentPages[category] = index),
                itemBuilder:
                    (_, index) =>
                        _buildCarouselCard(items[index], categoryColor),
              ),
            ),
          if (items.length > 1) ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(items.length, (i) {
                final active = currentPage == i;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: active ? 20 : 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color:
                        active
                            ? categoryColor
                            : softSage.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(4),
                  ),
                );
              }),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCarouselCard(Map<String, dynamic> item, Color categoryColor) {
    final imagePath = item['imagePath']?.toString() ?? '';
    final imageProvider =
        StorageService.hasPhoto(item)
            ? StorageService.imageProviderForPath(imagePath)
            : null;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: weatherSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: categoryColor.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
            color: categoryColor.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Full image, no crop - transparent background
            if (imageProvider != null)
              Image(
                image: imageProvider,
                fit: BoxFit.contain,
                errorBuilder:
                    (_, __, ___) => Center(
                      child: Icon(
                        Icons.broken_image,
                        size: 40,
                        color: softSage,
                      ),
                    ),
              )
            else
              Center(
                child: Icon(Icons.image_rounded, size: 40, color: softSage),
              ),
            // Gradient overlay + brand name
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.60),
                      Colors.transparent,
                    ],
                  ),
                ),
                child: Text(
                  item['brand'] as String? ?? 'No brand',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGridView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children:
          _activeCategories.map((category) {
            final items = _displayedByCategory[category] ?? [];
            final mainCategory = items.isEmpty
                ? category
                : items.first['mainCategory']?.toString() ?? category;
            final categoryColor = _getCategoryColor(mainCategory);
            final categoryIcon = _getSectionIcon(category, mainCategory);

            if (items.isEmpty) return const SizedBox.shrink();

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: categoryColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          categoryIcon,
                          size: 20,
                          color: categoryColor,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        category,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: forestInk,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${items.length} item${items.length > 1 ? 's' : ''}',
                        style: TextStyle(
                          fontSize: 14,
                          color: forestInk.withValues(alpha: 0.5),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: 0.8,
                        ),
                    itemCount: items.length,
                    itemBuilder:
                        (_, index) =>
                            _buildGridCard(items[index], categoryColor),
                  ),
                ),
                const SizedBox(height: 8),
              ],
            );
          }).toList(),
    );
  }

  Widget _buildGridCard(Map<String, dynamic> item, Color categoryColor) {
    final imagePath = item['imagePath']?.toString() ?? '';
    final imageProvider =
        StorageService.hasPhoto(item)
            ? StorageService.imageProviderForPath(imagePath)
            : null;

    return GestureDetector(
      onTap: () async {
        final changed = await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder: (_) => ItemDetailPage(item: item, isWeb: kIsWeb),
          ),
        );
        if (changed == true) wardrobeRefresh.value++;
      },
      child: Container(
        decoration: BoxDecoration(
          color: weatherSurface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: categoryColor.withValues(alpha: 0.2)),
          boxShadow: [
            BoxShadow(
              color: categoryColor.withValues(alpha: 0.08),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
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
                    top: Radius.circular(16),
                  ),
                ),
                child:
                    imageProvider != null
                        ? ClipRRect(
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(16),
                          ),
                          child: Image(
                            image: imageProvider,
                            fit: BoxFit.contain,
                            width: double.infinity,
                            errorBuilder:
                                (_, __, ___) => Center(
                                  child: Icon(
                                    Icons.image_rounded,
                                    size: 32,
                                    color: softSage,
                                  ),
                                ),
                          ),
                        )
                        : Center(
                          child: Icon(
                            Icons.image_rounded,
                            size: 32,
                            color: softSage,
                          ),
                        ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item['category']?.toString() ?? 'Unknown',
                    style: TextStyle(
                      fontSize: 12,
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
                        fontSize: 10,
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
    );
  }

  Color _getCategoryColor(String category) {
    switch (category) {
      case 'Tops':
        return const Color(0xFF2D6A4F);
      case 'Bottoms':
        return const Color(0xFF40916C);
      case 'Dresses':
        return const Color(0xFF8E44AD);
      case 'Outerwear':
        return const Color(0xFF5D4037);
      case 'Underwear & Nightwear':
        return const Color(0xFFEC407A);
      case 'Accessories':
        return const Color(0xFF74C69D);
      case 'Footwear':
        return const Color(0xFF52796F);
      case 'Bag':
        return const Color(0xFF6D4C41);
      default:
        return const Color(0xFF74C69D);
    }
  }

  IconData _getSectionIcon(String category, String mainCategory) {
    switch (category.toLowerCase()) {
      case 'cap':
      case 'caps':
      case 'hat':
      case 'hats':
        return Icons.sports_baseball_rounded;
      case 'necklace':
      case 'necklaces':
        return Icons.diamond_rounded;
      case 'shoe':
      case 'shoes':
      case 'sport shoes':
        return Icons.directions_walk_rounded;
      default:
        return _allCategoryIcons[mainCategory] ?? Icons.checkroom_rounded;
    }
  }
}

// ============ Style Selector ============

class _StyleSelector extends StatelessWidget {
  final _OutfitStyle currentStyle;
  final ValueChanged<_ShuffleMode> onChanged;
  final List<_OutfitStyle> styles;

  const _StyleSelector({
    required this.currentStyle,
    required this.onChanged,
    required this.styles,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _showStyleMenu(context),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: weatherSurface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: softSage.withValues(alpha: 0.2)),
            boxShadow: [
              BoxShadow(
                color: forestInk.withValues(alpha: 0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: forestInk.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(currentStyle.icon, size: 16, color: forestInk),
              ),
              const SizedBox(width: 10),
              Text(
                currentStyle.label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: forestInk,
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 18,
                color: forestInk.withValues(alpha: 0.4),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showStyleMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder:
          (context) => Container(
            decoration: BoxDecoration(
              color: weatherSurface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              border: Border.all(color: softSage.withValues(alpha: 0.2)),
            ),
            child: DraggableScrollableSheet(
              initialChildSize: 0.6,
              minChildSize: 0.4,
              maxChildSize: 0.9,
              expand: false,
              builder:
                  (context, scrollController) => SingleChildScrollView(
                    controller: scrollController,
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
                          child: Text(
                            'Outfit Style',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: forestInk,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        ...styles.map((style) {
                          final selected = style.mode == currentStyle.mode;
                          final color = _getStyleColor(style.mode);
                          return _SheetActionTile(
                            icon: style.icon,
                            title: style.label,
                            subtitle: _getStyleDescription(style.mode),
                            color: color,
                            onTap: () {
                              Navigator.pop(context);
                              onChanged(style.mode);
                            },
                            isSelected: selected,
                          );
                        }),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
            ),
          ),
    );
  }

  Color _getStyleColor(_ShuffleMode mode) {
    switch (mode) {
      case _ShuffleMode.random:
        return const Color(0xFF2D6A4F);
      case _ShuffleMode.normal:
        return const Color(0xFF40916C);
      case _ShuffleMode.standard:
        return const Color(0xFF52796F);
      case _ShuffleMode.formal:
        return const Color(0xFF1F2A24);
      case _ShuffleMode.semiFormal:
        return const Color(0xFF74C69D);
      case _ShuffleMode.dark:
        return const Color(0xFF0D1B16);
      case _ShuffleMode.light:
        return const Color(0xFF96D4B3);
      case _ShuffleMode.lightLightDark:
        return const Color(0xFF52796F);
      case _ShuffleMode.darkDarkLight:
        return const Color(0xFF2D6A4F);
    }
  }

  String _getStyleDescription(_ShuffleMode mode) {
    switch (mode) {
      case _ShuffleMode.random:
        return 'Completely random combination';
      case _ShuffleMode.normal:
        return 'Balanced everyday look';
      case _ShuffleMode.standard:
        return 'Classic coordinated outfit';
      case _ShuffleMode.formal:
        return 'Elegant formal attire';
      case _ShuffleMode.semiFormal:
        return 'Smart casual style';
      case _ShuffleMode.dark:
        return 'Dark, edgy aesthetic';
      case _ShuffleMode.light:
        return 'Bright, fresh colors';
      case _ShuffleMode.lightLightDark:
        return 'Two lights, one dark';
      case _ShuffleMode.darkDarkLight:
        return 'Two darks, one light';
    }
  }
}

// ============ Empty Category Card ============

class _EmptyCategoryCard extends StatelessWidget {
  final String category;
  final IconData icon;
  final Color color;

  const _EmptyCategoryCard({
    required this.category,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 160,
      margin: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: weatherSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 36, color: color),
            ),
            const SizedBox(height: 12),
            Text(
              'No $category yet',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: forestInk,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Add items from your wardrobe',
              style: TextStyle(
                fontSize: 13,
                color: forestInk.withValues(alpha: 0.5),
              ),
            ),
          ],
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
  final bool isSelected;

  const _SheetActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
    this.isSelected = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: color.withValues(alpha: isSelected ? 0.5 : 0.2),
              ),
              color: color.withValues(alpha: isSelected ? 0.1 : 0.06),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isSelected ? color : color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    icon,
                    color: isSelected ? Colors.white : color,
                    size: 24,
                  ),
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
                          color: forestInk,
                        ),
                      ),
                      const SizedBox(height: 3),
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
                if (isSelected)
                  Icon(Icons.check_circle_rounded, color: color, size: 22),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============ Data types ============

enum _ShuffleMode {
  normal,
  standard,
  formal,
  semiFormal,
  dark,
  light,
  lightLightDark,
  darkDarkLight,
  random,
}

class _OutfitStyle {
  final String label;
  final IconData icon;
  final _ShuffleMode mode;
  const _OutfitStyle(this.label, this.icon, this.mode);
}

class CreateOutfitPage extends StatefulWidget {
  final Map<String, dynamic>? outfit;

  const CreateOutfitPage({super.key, this.outfit});

  @override
  State<CreateOutfitPage> createState() => _CreateOutfitPageState();
}

class _CreateOutfitPageState extends State<CreateOutfitPage>
    with SingleTickerProviderStateMixin {
  final TextEditingController _nameController = TextEditingController();
  Map<String, String?> selectedImages = {};
  Map<String, List<Map<String, dynamic>>> allItemsByCategory = {};

  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  bool get isEditing => widget.outfit != null;

  // Ordered categories from top to bottom (how people dress)
  final List<String> predefinedCategories = [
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
    ).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOutCubic),
    );
    _animationController.forward();

    if (isEditing) {
      _nameController.text = widget.outfit!['name'] ?? "";
      selectedImages = {
        'Tops': widget.outfit!['topPath'],
        'Bottoms': widget.outfit!['bottomPath'],
        'Footwear': widget.outfit!['shoesPath'],
        'Accessories': widget.outfit!['accessoriesPath'],
      };
    } else {
      selectedImages = {for (var cat in predefinedCategories) cat: null};
    }

    _loadItems();
  }

  @override
  void dispose() {
    _animationController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _loadItems() async {
    final items = await DBHelper.instance.getItems();
    final Map<String, List<Map<String, dynamic>>> categorizedItems = {
      for (var cat in predefinedCategories) cat: [],
    };

    for (var item in items) {
      final String? mainCategory = item['mainCategory'];
      if (mainCategory != null && categorizedItems.containsKey(mainCategory)) {
        categorizedItems[mainCategory]!.add(item);
      }
    }
    setState(() {
      allItemsByCategory = categorizedItems;
      if (!isEditing) {
        selectedImages = {for (var cat in predefinedCategories) cat: null};
      }
    });
  }

  void _selectItem(String category, String imagePath) {
    setState(() {
      selectedImages[category] = imagePath;
    });
    Navigator.pop(context);
  }

  void _openSelectionSheet(String category) {
    final items = allItemsByCategory[category] ?? [];

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder:
          (_) => DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.75,
            minChildSize: 0.5,
            maxChildSize: 0.95,
            builder:
                (_, controller) => Container(
                  decoration: BoxDecoration(
                    color: linen,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(28),
                    ),
                    border: Border.all(color: softSage.withValues(alpha: 0.2)),
                  ),
                  child: Column(
                    children: [
                      // Handle bar + header (non-scrollable)
                      Container(
                        margin: const EdgeInsets.only(top: 12),
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: softSage.withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: forestInk.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                _getCategoryIcon(category),
                                color: forestInk,
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              "Select $category",
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                color: forestInk,
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Scrollable grid
                      Expanded(
                        child:
                            items.isEmpty
                                ? Center(
                                  child: Padding(
                                    padding: const EdgeInsets.all(40),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(24),
                                          decoration: BoxDecoration(
                                            color: forestInk.withValues(
                                              alpha: 0.06,
                                            ),
                                            shape: BoxShape.circle,
                                          ),
                                          child: Icon(
                                            Icons.shopping_bag_outlined,
                                            size: 48,
                                            color: forestInk.withValues(
                                              alpha: 0.4,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 16),
                                        Text(
                                          "No items found",
                                          style: TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w600,
                                            color: forestInk,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          "Please add items in this category first",
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: forestInk.withValues(
                                              alpha: 0.5,
                                            ),
                                            fontSize: 14,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                                : GridView.builder(
                                  controller: controller,
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    0,
                                    16,
                                    20,
                                  ),
                                  gridDelegate:
                                      const SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: 2,
                                        crossAxisSpacing: 12,
                                        mainAxisSpacing: 12,
                                        childAspectRatio: 0.55,
                                      ),
                                  itemCount: items.length,
                                  itemBuilder: (context, index) {
                                    final item = items[index];
                                    return _ItemSelectionCard(
                                      item: item,
                                      onTap:
                                          () => _selectItem(
                                            category,
                                            item['imagePath'],
                                          ),
                                    );
                                  },
                                ),
                      ),
                    ],
                  ),
                ),
          ),
    );
  }

  Widget _buildOutfitPreview() {
    return FadeTransition(
      opacity: _fadeAnimation,
      child: SlideTransition(
        position: _slideAnimation,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: linen,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: softSage.withValues(alpha: 0.2)),
            boxShadow: [
              BoxShadow(
                color: forestInk.withValues(alpha: 0.06),
                spreadRadius: 1,
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                          Icons.preview_rounded,
                          color: forestInk,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        "Outfit Preview",
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: forestInk,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: forestInk.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      "${_getSelectedItemsCount()}/4",
                      style: TextStyle(
                        color: forestInk,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Outfit visualization in vertical layout
              Column(
                children: [
                  // Accessories
                  _buildPreviewItem('Accessories', 80),
                  const SizedBox(height: 12),

                  // Tops
                  _buildPreviewItem('Tops', 120),
                  const SizedBox(height: 12),

                  // Bottoms
                  _buildPreviewItem('Bottoms', 120),
                  const SizedBox(height: 12),

                  // Footwear
                  _buildPreviewItem('Footwear', 80),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPreviewItem(String category, double height) {
    final imagePath = selectedImages[category];
    final imageProvider =
        imagePath == null
            ? null
            : StorageService.imageProviderForPath(imagePath);
    final hasItems = allItemsByCategory[category]?.isNotEmpty ?? false;

    return FadeTransition(
      opacity: _fadeAnimation,
      child: SlideTransition(
        position: _slideAnimation,
        child: GestureDetector(
          onTap: () => _openSelectionSheet(category),
          child: Container(
            height: height,
            width: double.infinity,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: linen,
              border: Border.all(
                color:
                    imageProvider != null
                        ? forestInk.withValues(alpha: 0.3)
                        : softSage.withValues(alpha: 0.3),
                width: 2,
              ),
            ),
            child: Stack(
              children: [
                // Main content
                if (imageProvider != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image(
                      image: imageProvider,
                      width: double.infinity,
                      height: double.infinity,
                      fit: BoxFit.contain,
                    ),
                  )
                else
                  Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: forestInk.withValues(alpha: 0.08),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.add_rounded,
                            size: 24,
                            color: softSage,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Flexible(
                          child: Text(
                            hasItems
                                ? "Add ${category.toLowerCase()}"
                                : "No ${category.toLowerCase()}",
                            style: TextStyle(
                              color: forestInk.withValues(alpha: 0.5),
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),

                // Category label
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: forestInk.withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      category,
                      style: TextStyle(
                        color: linen,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),

                // Remove button (only if item is selected)
                if (imagePath != null)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: GestureDetector(
                      onTap: () {
                        setState(() {
                          selectedImages[category] = null;
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Colors.red.shade600,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close_rounded,
                          color: Colors.white,
                          size: 14,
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

  int _getSelectedItemsCount() {
    return selectedImages.values.where((path) => path != null).length;
  }

  IconData _getCategoryIcon(String category) {
    switch (category) {
      case 'Accessories':
        return Icons.watch_rounded;
      case 'Tops':
        return Icons.checkroom_rounded;
      case 'Bottoms':
        return Icons.dry_cleaning_rounded;
      case 'Footwear':
        return Icons.run_circle_rounded;
      default:
        return Icons.shopping_bag_outlined;
    }
  }

  void _saveOrUpdateOutfit() async {
    final name = _nameController.text.trim();

    // extract individual paths based on your DB schema
    final accessoriesPath = selectedImages['Accessories'];
    final topPath = selectedImages['Tops'];
    final bottomPath = selectedImages['Bottoms'];
    final shoesPath = selectedImages['Footwear'];

    if (name.isEmpty) {
      _showError('Please enter an outfit name.');
      return;
    }

    if ([
      accessoriesPath,
      topPath,
      bottomPath,
      shoesPath,
    ].every((e) => e == null)) {
      _showError('Please select at least one item.');
      return;
    }

    final outfit = {
      'name': name,
      'accessoriesPath': accessoriesPath,
      'topPath': topPath,
      'bottomPath': bottomPath,
      'shoesPath': shoesPath,
    };

    try {
      final outfitId;
      if (isEditing) {
        await DBHelper.instance.updateOutfit(widget.outfit!['id'], outfit);
        outfitId = widget.outfit!['id'];
      } else {
        outfitId = await DBHelper.instance.addOutfit(outfit);
      }

      final outfitWithId = {...outfit, 'id': outfitId};

      _showSuccess(isEditing ? 'Outfit updated!' : 'Outfit saved!');

      // Show the saved outfit, and tell the caller (result: true) that it was saved
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder:
                (_) =>
                    OutfitViewDetailPage(outfit: outfitWithId, isWeb: kIsWeb),
          ),
          result: true,
        );
      }
    } catch (e) {
      _showError('Failed: $e');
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
      drawer: const AppDrawer(),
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
                  title: isEditing ? 'Edit Outfit' : 'Create Outfit',
                  centerTitle: false,
                ),

                // Content
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Outfit name input
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: linen,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: softSage.withValues(alpha: 0.2),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: forestInk.withValues(alpha: 0.04),
                                spreadRadius: 1,
                                blurRadius: 10,
                                offset: const Offset(0, 3),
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
                                      Icons.edit_rounded,
                                      color: forestInk,
                                      size: 24,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    "Outfit Name",
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                      color: forestInk,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              TextField(
                                controller: _nameController,
                                style: TextStyle(
                                  fontSize: 16,
                                  color: forestInk,
                                ),
                                decoration: InputDecoration(
                                  hintText: "Enter a name for your outfit...",
                                  hintStyle: TextStyle(
                                    color: forestInk.withValues(alpha: 0.4),
                                  ),
                                  filled: true,
                                  fillColor: linen,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: BorderSide.none,
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: BorderSide(
                                      color: forestInk,
                                      width: 2,
                                    ),
                                  ),
                                  contentPadding: const EdgeInsets.all(16),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Outfit preview section
                        _buildOutfitPreview(),
                        const SizedBox(height: 24),

                        // Save button
                        ScaleTransition(
                          scale: _fadeAnimation,
                          child: SizedBox(
                            width: double.infinity,
                            height: 56,
                            child: ElevatedButton(
                              onPressed: _saveOrUpdateOutfit,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: forestInk,
                                foregroundColor: linen,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    isEditing
                                        ? Icons.save_as_rounded
                                        : Icons.checkroom_rounded,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    isEditing ? "Update Outfit" : "Save Outfit",
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ItemSelectionCard extends StatelessWidget {
  final Map<String, dynamic> item;
  final VoidCallback onTap;

  const _ItemSelectionCard({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final imageProvider = StorageService.imageProviderForPath(
      item['imagePath']?.toString() ?? '',
    );

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: linen,
          border: Border.all(color: softSage.withValues(alpha: 0.2)),
          boxShadow: [
            BoxShadow(
              color: forestInk.withValues(alpha: 0.04),
              spreadRadius: 1,
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(14),
                ),
                child: Container(
                  color: softSage.withValues(alpha: 0.1),
                  child:
                      imageProvider == null
                          ? Icon(Icons.image_rounded, color: softSage)
                          : Image(
                            image: imageProvider,
                            fit: BoxFit.contain,
                            width: double.infinity,
                          ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item['brand'] ?? 'No brand',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: forestInk,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (item['size'] != null && item['size'] != '')
                    Text(
                      "Size: ${item['size']}",
                      style: TextStyle(
                        fontSize: 11,
                        color: forestInk.withValues(alpha: 0.5),
                      ),
                    ),
                  if (item['tags'] != null &&
                      item['tags'].toString().isNotEmpty)
                    Text(
                      "Tags: ${item['tags']}",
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
    );
  }
}

class OutfitViewPage extends StatefulWidget {
  const OutfitViewPage({super.key});

  @override
  State<OutfitViewPage> createState() => _OutfitViewPageState();
}

class _OutfitViewPageState extends State<OutfitViewPage>
    with SingleTickerProviderStateMixin {
  List<Map<String, dynamic>> _outfits = [];
  bool _isLoading = true;

  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 600),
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
    _loadOutfits();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _loadOutfits() async {
    final dbHelper = DBHelper.instance;
    final outfits = await dbHelper.getAllOutfits();
    setState(() {
      _outfits = outfits;
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: linen,
      appBar: ModernAppBar(
        title: 'My Outfits',
        centerTitle: false,
        backgroundColor: linen,
        elevation: 0,
      ),
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: SlideTransition(
          position: _slideAnimation,
          child:
              _isLoading
                  ? Center(child: CircularProgressIndicator(color: forestInk))
                  : _outfits.isEmpty
                  ? _buildEmptyState()
                  : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _outfits.length,
                    itemBuilder: (context, index) {
                      final outfit = _outfits[index];
                      return _OutfitCard(
                        outfit: outfit,
                        onTap:
                            () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder:
                                    (_) => OutfitDetailPage(
                                      outfit: outfit,
                                      isWeb: kIsWeb,
                                    ),
                              ),
                            ),
                      );
                    },
                  ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: forestInk.withValues(alpha: 0.06),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.checkroom_outlined,
                size: 56,
                color: forestInk.withValues(alpha: 0.5),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'No outfits yet',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: forestInk,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Create your first outfit from the Browse tab',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                color: forestInk.withValues(alpha: 0.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OutfitCard extends StatelessWidget {
  final Map<String, dynamic> outfit;
  final VoidCallback onTap;

  const _OutfitCard({required this.outfit, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: linen,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: softSage.withValues(alpha: 0.2)),
            boxShadow: [
              BoxShadow(
                color: forestInk.withValues(alpha: 0.04),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: forestInk.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.checkroom_rounded,
                  size: 30,
                  color: forestInk.withValues(alpha: 0.6),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      outfit['name'] ?? 'Outfit',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: forestInk,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_countItems(outfit)} items',
                      style: TextStyle(
                        fontSize: 13,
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
    );
  }

  int _countItems(Map<String, dynamic> outfit) {
    int count = 0;
    final fields = [
      'accessoriesPath',
      'topPath',
      'bottomPath',
      'shoesPath',
      'bagPath',
    ];
    for (final field in fields) {
      if (outfit[field] != null && outfit[field].toString().isNotEmpty) count++;
    }
    return count;
  }
}

class OutfitViewDetailPage extends StatefulWidget {
  final Map<String, dynamic> outfit;
  final bool isWeb;

  const OutfitViewDetailPage({
    super.key,
    required this.outfit,
    required this.isWeb,
  });

  @override
  State<OutfitViewDetailPage> createState() => _OutfitViewDetailPageState();
}

class _OutfitViewDetailPageState extends State<OutfitViewDetailPage>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 600),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: linen,
      appBar: ModernAppBar(
        title: widget.outfit['name'] ?? 'Outfit',
        centerTitle: false,
        backgroundColor: linen,
        elevation: 0,
      ),
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: SlideTransition(
          position: _slideAnimation,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [_OutfitDetailCard(outfit: widget.outfit)],
            ),
          ),
        ),
      ),
    );
  }
}

class _OutfitDetailCard extends StatelessWidget {
  final Map<String, dynamic> outfit;

  const _OutfitDetailCard({required this.outfit});

  @override
  Widget build(BuildContext context) {
    final fields = [
      {
        'key': 'accessoriesPath',
        'label': 'Accessories',
        'icon': Icons.watch_rounded,
        'color': const Color(0xFF74C69D),
      },
      {
        'key': 'topPath',
        'label': 'Top',
        'icon': Icons.checkroom_rounded,
        'color': const Color(0xFF2D6A4F),
      },
      {
        'key': 'bottomPath',
        'label': 'Bottom',
        'icon': Icons.straighten_rounded,
        'color': const Color(0xFF40916C),
      },
      {
        'key': 'shoesPath',
        'label': 'Shoes',
        'icon': Icons.directions_walk_rounded,
        'color': const Color(0xFF52796F),
      },
      {
        'key': 'bagPath',
        'label': 'Bag',
        'icon': Icons.shopping_bag_rounded,
        'color': const Color(0xFF1F2A24),
      },
    ];

    return ModernCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Outfit Details',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: forestInk,
            ),
          ),
          const SizedBox(height: 20),
          ...fields.map((field) {
            final path = outfit[field['key'] as String];
            final hasItem = path != null && path.toString().isNotEmpty;
            return Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: (field['color'] as Color).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      field['icon'] as IconData,
                      size: 22,
                      color: field['color'] as Color,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          field['label'] as String,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: forestInk,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          hasItem ? 'Added' : 'Not added',
                          style: TextStyle(
                            fontSize: 13,
                            color:
                                hasItem
                                    ? (field['color'] as Color)
                                    : forestInk.withValues(alpha: 0.4),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (hasItem)
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: (field['color'] as Color).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.check_circle_rounded,
                        color: field['color'] as Color,
                        size: 20,
                      ),
                    ),
                ],
              ),
            );
          }).toList(),
        ],
      ),
    );
  }
}

// ============================================================
// Plan  (saved only on this device, in the local SQLite database)
// Calendar + weather detection live here.
// ============================================================

const List<String> _planMonths = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

String _planIso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

DateTime _planDateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

String formatPlanDate(String isoDate) {
  final d = DateTime.tryParse(isoDate);
  if (d == null) return isoDate;
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  return '${days[d.weekday - 1]}, ${months[d.month - 1]} ${d.day}, ${d.year}';
}

// ---------------- Forecast (Open-Meteo, no API key) ----------------

class _DayWeather {
  final int code;
  final double max;
  final double min;
  final double feelsMax;
  final int rain;

  const _DayWeather({
    required this.code,
    required this.max,
    required this.min,
    required this.feelsMax,
    required this.rain,
  });
}

/// 16-day forecast for a position, keyed by yyyy-MM-dd.
Future<Map<String, _DayWeather>> _fetchForecast(double lat, double lon) async {
  final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
    'latitude': '$lat',
    'longitude': '$lon',
    'daily':
        'weather_code,temperature_2m_max,temperature_2m_min,'
        'apparent_temperature_max,precipitation_probability_max',
    'timezone': 'auto',
    'forecast_days': '16',
  });
  final res = await http.get(uri).timeout(const Duration(seconds: 12));
  if (res.statusCode != 200) {
    throw Exception('Failed to load the forecast (${res.statusCode}).');
  }

  final daily =
      (jsonDecode(res.body) as Map<String, dynamic>)['daily']
          as Map<String, dynamic>;
  final times = (daily['time'] as List).cast<String>();
  num at(String key, int i) => ((daily[key] as List)[i] as num?) ?? 0;

  return {
    for (var i = 0; i < times.length; i++)
      times[i]: _DayWeather(
        code: at('weather_code', i).toInt(),
        max: at('temperature_2m_max', i).toDouble(),
        min: at('temperature_2m_min', i).toDouble(),
        feelsMax: at('apparent_temperature_max', i).toDouble(),
        rain: at('precipitation_probability_max', i).toInt(),
      ),
  };
}

/// Address in Philippine order: unit and street, barangay,
/// city and ZIP, then province (skipped for Metro Manila) and country.
List<String> _addressLines(AddressInfo a) {
  final isPh = a.country.toLowerCase().contains('philippines');
  final isMetroManila =
      isPh &&
      RegExp(
        r'metro manila|national capital',
        caseSensitive: false,
      ).hasMatch(a.province);

  var barangay = a.barangay;
  if (isPh &&
      barangay.isNotEmpty &&
      !RegExp(r'^(barangay|brgy)', caseSensitive: false).hasMatch(barangay)) {
    barangay = 'Brgy. $barangay';
  }

  return [
    [a.buildingUnit, a.street].where((e) => e.isNotEmpty).join(', '),
    barangay.isNotEmpty ? barangay : a.neighborhood,
    [a.city, a.postalCode].where((e) => e.isNotEmpty).join(' '),
    [
      isMetroManila ? 'Metro Manila' : a.province,
      isPh ? 'PHILIPPINES' : a.country,
    ].where((e) => e.isNotEmpty).join(', '),
  ].where((line) => line.isNotEmpty).toList();
}

IconData _weatherIcon(int code) {
  if (code == 0) return Icons.wb_sunny_rounded;
  if (code <= 2) return Icons.wb_cloudy_rounded;
  if (code == 3 || code == 45 || code == 48) return Icons.cloud_rounded;
  if (code >= 95) return Icons.thunderstorm_rounded;
  if (code >= 71 && code <= 77) return Icons.ac_unit_rounded;
  return Icons.water_drop_rounded; // drizzle / rain / showers
}

String _weatherLabel(int code) {
  if (code == 0) return 'Clear';
  if (code <= 2) return 'Partly cloudy';
  if (code == 3) return 'Overcast';
  if (code == 45 || code == 48) return 'Foggy';
  if (code >= 51 && code <= 57) return 'Drizzle';
  if (code >= 61 && code <= 67) return 'Rain';
  if (code >= 71 && code <= 77) return 'Snow';
  if (code >= 80 && code <= 82) return 'Showers';
  if (code >= 95) return 'Thunderstorm';
  return 'Cloudy';
}

Color _weatherColor(int code) {
  if (code == 0) return const Color(0xFFF59E0B);
  if (code <= 3) return const Color(0xFF64748B);
  if (code >= 95) return const Color(0xFF7E57C2);
  return const Color(0xFF1E88E5);
}

String _outfitTip(_DayWeather w) {
  final rainy =
      w.rain >= 50 ||
      (w.code >= 51 && w.code <= 67) ||
      (w.code >= 80 && w.code <= 82) ||
      w.code >= 95;
  if (rainy)
    return 'Rain is likely: bring an umbrella and wear water-resistant shoes.';
  if (w.feelsMax >= 32)
    return 'Very hot: pick light, breathable pieces and open footwear.';
  if (w.feelsMax >= 26)
    return 'Warm: a tee and light bottoms will keep you comfortable.';
  if (w.feelsMax >= 18) return 'Mild: a light layer is a good idea.';
  return 'Cool: add a jacket or hoodie.';
}

// ---------------- Plan page ----------------

class PlanPage extends StatefulWidget {
  const PlanPage({super.key});

  @override
  State<PlanPage> createState() => _PlanPageState();
}

class _PlanPageState extends State<PlanPage> {
  List<Map<String, dynamic>> _plans = [];
  bool _loading = true;
  String? _plansError;

  late DateTime _selected;
  late DateTime _visibleMonth;
  bool _monthView = false;

  WeatherData? _here; // detected (or chosen) location + current weather
  Map<String, _DayWeather> _forecast = {};
  bool _weatherLoading = true;
  String? _weatherError;
  String? _forecastError;
  int _weatherRequest = 0; // ignores answers from older requests

  @override
  void initState() {
    super.initState();
    _selected = _planDateOnly(DateTime.now());
    _visibleMonth = DateTime(_selected.year, _selected.month);
    _load();
    _loadWeather();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _plansError = null;
    });
    try {
      final plans = await DBHelper.instance.getPlans();
      if (!mounted) return;
      setState(() {
        _plans = plans;
        _loading = false;
      });
    } catch (error, stackTrace) {
      debugPrint('Could not load planned outfits: $error\n$stackTrace');
      if (!mounted) return;
      setState(() {
        _plansError =
            'Could not load your plans. Check local storage and retry.';
        _loading = false;
      });
    }
  }

  Future<void> _loadWeather() async {
    final request = ++_weatherRequest;
    setState(() {
      _weatherLoading = true;
      _weatherError = null;
      _forecastError = null;
      _here = null;
      _forecast = {};
    });

    try {
      // Saved manual location, else device GPS, else approximate (internet) location
      final here = await WeatherService.fetchCurrentWeather();
      if (!mounted || request != _weatherRequest) return;
      setState(() => _here = here);

      Map<String, _DayWeather> forecast = {};
      try {
        forecast = await _fetchForecast(here.latitude, here.longitude);
      } catch (error) {
        if (!mounted || request != _weatherRequest) return;
        setState(
          () =>
              _forecastError = error.toString().replaceFirst('Exception: ', ''),
        );
      }
      if (!mounted || request != _weatherRequest) return;
      setState(() {
        _forecast = forecast;
        _weatherLoading = false;
      });
    } catch (e) {
      if (!mounted || request != _weatherRequest) return;
      setState(() {
        _weatherError = e.toString().replaceFirst('Exception: ', '');
        _weatherLoading = false;
      });
    }
  }

  Future<void> _chooseLocation() async {
    final picked = await showModalBottomSheet<PlaceResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _PlanLocationSheet(),
    );
    if (picked == null || !mounted) return;

    setState(() => _weatherLoading = true);
    await WeatherService.setManualLocation(picked);
    if (mounted) await _loadWeather();
  }

  Future<void> _useDeviceLocation() async {
    await WeatherService.clearManualLocation();
    if (mounted) await _loadWeather();
  }

  Set<String> get _plannedDates =>
      _plans.map((p) => p['date']?.toString() ?? '').toSet();

  List<Map<String, dynamic>> get _plansForSelected {
    final iso = _planIso(_selected);
    return _plans.where((p) => p['date']?.toString() == iso).toList();
  }

  void _select(DateTime d) {
    setState(() {
      _selected = _planDateOnly(d);
      _visibleMonth = DateTime(d.year, d.month);
    });
  }

  void _shiftWeek(int dir) => _select(
    DateTime(_selected.year, _selected.month, _selected.day + 7 * dir),
  );

  void _shiftMonth(int dir) => setState(
    () =>
        _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month + dir),
  );

  // ---------- Plan an outfit for the selected day ----------

  Future<void> _planOutfit() async {
    final outfits = await DBHelper.instance.getAllOutfits();
    if (!mounted) return;

    final picked = await _showOutfitChooser(outfits);
    if (picked == null || !mounted) return;

    if (picked['__create'] == true) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const CreateOutfitPage()),
      );
      return; // come back and tap "Plan outfit" again to pick it
    }

    final note = await _askNote();
    if (note == null || !mounted) return;

    await DBHelper.instance.addPlan({
      'date': _planIso(_selected),
      'outfitId': picked['id'],
      'outfitName': picked['name']?.toString() ?? 'Unnamed Outfit',
      'note': note.trim(),
    });
    await _load();
  }

  Future<Map<String, dynamic>?> _showOutfitChooser(
    List<Map<String, dynamic>> outfits,
  ) {
    String query = '';
    return showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (ctx) => StatefulBuilder(
            builder: (ctx, setSheet) {
              final filtered =
                  outfits
                      .where(
                        (o) => (o['name']?.toString() ?? '')
                            .toLowerCase()
                            .contains(query.toLowerCase()),
                      )
                      .toList();
              return Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx).viewInsets.bottom,
                ),
                child: Container(
                  height: MediaQuery.of(ctx).size.height * 0.8,
                  decoration: BoxDecoration(
                    color: linen,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(28),
                    ),
                  ),
                  child: Column(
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
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Plan for ${formatPlanDate(_planIso(_selected))}',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: forestInk,
                            ),
                          ),
                        ),
                      ),
                      ListTile(
                        leading: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: forestInk,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.add_rounded,
                            color: linen,
                            size: 22,
                          ),
                        ),
                        title: Text(
                          'Create a new outfit',
                          style: TextStyle(
                            color: forestInk,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onTap: () => Navigator.pop(ctx, {'__create': true}),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                        child: TextField(
                          onChanged: (v) => setSheet(() => query = v),
                          decoration: InputDecoration(
                            hintText: 'Search',
                            prefixIcon: Icon(
                              Icons.search_rounded,
                              color: forestInk.withValues(alpha: 0.5),
                            ),
                            filled: true,
                            fillColor: forestInk.withValues(alpha: 0.05),
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child:
                            filtered.isEmpty
                                ? Center(
                                  child: Text(
                                    'No outfits',
                                    style: TextStyle(
                                      color: forestInk.withValues(alpha: 0.5),
                                    ),
                                  ),
                                )
                                : ListView.builder(
                                  padding: const EdgeInsets.only(bottom: 24),
                                  itemCount: filtered.length,
                                  itemBuilder: (_, i) {
                                    final o = filtered[i];
                                    return ListTile(
                                      leading: _PlanOutfitThumb(outfit: o),
                                      title: Text(
                                        o['name']?.toString() ??
                                            'Unnamed Outfit',
                                        style: TextStyle(
                                          color: forestInk,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      onTap: () => Navigator.pop(ctx, o),
                                    );
                                  },
                                ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
    );
  }

  Future<String?> _askNote() async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            backgroundColor: linen,
            title: Text(
              'Add a note (optional)',
              style: TextStyle(color: forestInk),
            ),
            content: TextField(
              controller: controller,
              maxLines: 2,
              decoration: const InputDecoration(
                hintText: 'e.g. Dinner with friends',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(
                  'Cancel',
                  style: TextStyle(color: forestInk.withValues(alpha: 0.6)),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, controller.text),
                child: Text(
                  'Save',
                  style: TextStyle(
                    color: forestInk,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _delete(Map<String, dynamic> plan) async {
    await DBHelper.instance.deletePlan(plan['id'] as int);
    await _load();
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    final plansToday = _plansForSelected;

    return Scaffold(
      backgroundColor: linen,
      drawer: const AppDrawer(),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _planOutfit,
        backgroundColor: forestInk,
        foregroundColor: linen,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Plan outfit'),
      ),
      body: SafeArea(
        child:
            _loading
                ? Center(child: CircularProgressIndicator(color: forestInk))
                : _plansError != null
                ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _plansError!,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: forestInk),
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: _load,
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Try again'),
                        ),
                      ],
                    ),
                  ),
                )
                : Column(
                  children: [
                    _buildTopBar(),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeOut,
                      alignment: Alignment.topCenter,
                      child: _monthView ? _buildMonthGrid() : _buildWeekStrip(),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
                        children: [
                          _buildLocationCard(),
                          const SizedBox(height: 12),
                          _buildWeatherCard(),
                          const SizedBox(height: 24),
                          Text(
                            formatPlanDate(_planIso(_selected)),
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: forestInk,
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (plansToday.isEmpty)
                            _buildEmptyDay()
                          else
                            ...plansToday.map(
                              (p) =>
                                  PlanTile(plan: p, onDelete: () => _delete(p)),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: Icon(Icons.arrow_back_rounded, color: forestInk),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: GestureDetector(
                onTap: _chooseLocation,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: linen,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.near_me_rounded, size: 18, color: forestInk),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          _here?.placeName ??
                              (_weatherLoading
                                  ? 'Detecting location…'
                                  : 'Choose location'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w500,
                            color: forestInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: _monthView ? 'Week view' : 'Month calendar',
            onPressed: () => setState(() => _monthView = !_monthView),
            icon: Icon(
              _monthView
                  ? Icons.view_week_rounded
                  : Icons.calendar_month_rounded,
              color: forestInk,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWeekStrip() {
    final start = DateTime(
      _selected.year,
      _selected.month,
      _selected.day - (_selected.weekday - 1),
    );
    final planned = _plannedDates;
    const letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

    return GestureDetector(
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v < -200) _shiftWeek(1);
        if (v > 200) _shiftWeek(-1);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Column(
          children: [
            Row(
              children: List.generate(
                7,
                (i) => Expanded(
                  child: Center(
                    child: Text(
                      letters[i],
                      style: TextStyle(
                        fontWeight:
                            i == _selected.weekday - 1
                                ? FontWeight.w800
                                : FontWeight.w400,
                        color: forestInk,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: List.generate(7, (i) {
                final day = DateTime(start.year, start.month, start.day + i);
                return Expanded(
                  child: _PlanDayCell(
                    day: day,
                    selected: _planIso(day) == _planIso(_selected),
                    isToday: _planIso(day) == _planIso(DateTime.now()),
                    planned: planned.contains(_planIso(day)),
                    onTap: () => _select(day),
                  ),
                );
              }),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMonthGrid() {
    final first = DateTime(_visibleMonth.year, _visibleMonth.month, 1);
    final daysInMonth =
        DateTime(_visibleMonth.year, _visibleMonth.month + 1, 0).day;
    final lead = first.weekday - 1;
    final planned = _plannedDates;
    const letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

    final cells = <Widget>[
      for (var i = 0; i < lead; i++) const SizedBox(),
      for (var d = 1; d <= daysInMonth; d++)
        Builder(
          builder: (_) {
            final day = DateTime(_visibleMonth.year, _visibleMonth.month, d);
            return _PlanDayCell(
              day: day,
              selected: _planIso(day) == _planIso(_selected),
              isToday: _planIso(day) == _planIso(DateTime.now()),
              planned: planned.contains(_planIso(day)),
              onTap:
                  () => setState(() {
                    _selected = day;
                    _monthView = false; // collapse back to the week strip
                  }),
            );
          },
        ),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                onPressed: () => _shiftMonth(-1),
                icon: Icon(Icons.chevron_left_rounded, color: forestInk),
              ),
              Text(
                '${_planMonths[_visibleMonth.month - 1]} ${_visibleMonth.year}',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: forestInk,
                ),
              ),
              IconButton(
                onPressed: () => _shiftMonth(1),
                icon: Icon(Icons.chevron_right_rounded, color: forestInk),
              ),
            ],
          ),
          Row(
            children: List.generate(
              7,
              (i) => Expanded(
                child: Center(
                  child: Text(letters[i], style: TextStyle(color: forestInk)),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 0.85,
            children: cells,
          ),
        ],
      ),
    );
  }

  Widget _weatherShell({required Widget child, VoidCallback? onTap}) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: forestInk.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(18),
          ),
          child: child,
        ),
      ),
    );
  }

  Widget _buildLocationCard() {
    final here = _here;
    final source = here?.source;
    final title = switch (source) {
      LocationSource.gps => 'Your current location',
      LocationSource.manual => 'Location you chose',
      LocationSource.ip => 'Approximate location only',
      null =>
        _weatherLoading
            ? 'Detecting your location…'
            : "Couldn't detect your location",
    };
    final lines = here == null ? <String>[] : _addressLines(here.address);

    return _weatherShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(fontWeight: FontWeight.w700, color: forestInk),
          ),
          if (lines.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              lines.join('\n'),
              style: TextStyle(color: forestInk, height: 1.4),
            ),
          ],
          if (source == LocationSource.ip) ...[
            const SizedBox(height: 6),
            Text(
              '${here!.locationNote ?? ''} This comes from your internet connection and may '
                      'be the wrong city. Choose your location for accurate weather.'
                  .trim(),
              style: TextStyle(
                fontSize: 13,
                color: forestInk.withValues(alpha: 0.6),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _chooseLocation,
                style: OutlinedButton.styleFrom(foregroundColor: forestInk),
                icon: const Icon(Icons.edit_location_alt_rounded, size: 18),
                label: const Text('Choose location'),
              ),
              if (!_weatherLoading)
                TextButton.icon(
                  onPressed:
                      source == LocationSource.manual
                          ? _useDeviceLocation
                          : _loadWeather,
                  style: TextButton.styleFrom(foregroundColor: forestInk),
                  icon: const Icon(Icons.my_location_rounded, size: 18),
                  label: Text(
                    source == LocationSource.manual
                        ? 'Use my location'
                        : 'Detect again',
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWeatherCard() {
    if (_weatherLoading) {
      return _weatherShell(
        child: Row(
          children: [
            SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: forestInk,
              ),
            ),
            const SizedBox(width: 14),
            Text('Detecting weather…', style: TextStyle(color: forestInk)),
          ],
        ),
      );
    }

    final here = _here;
    if (here == null || _weatherError != null) {
      return _weatherShell(
        onTap: _loadWeather,
        child: Row(
          children: [
            Icon(
              Icons.cloud_off_rounded,
              color: forestInk.withValues(alpha: 0.6),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                _weatherError ?? "Couldn't load the weather. Tap to try again.",
                style: TextStyle(color: forestInk),
              ),
            ),
            Icon(Icons.refresh_rounded, color: forestInk),
          ],
        ),
      );
    }

    final day = _forecast[_planIso(_selected)];
    final isToday = _planIso(_selected) == _planIso(DateTime.now());
    if (day == null && !isToday) {
      return _weatherShell(
        child: Row(
          children: [
            Icon(
              Icons.cloud_queue_rounded,
              color: forestInk.withValues(alpha: 0.6),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                _forecastError ??
                    'No forecast for this day yet (forecasts cover the next 16 days).',
                style: TextStyle(color: forestInk),
              ),
            ),
          ],
        ),
      );
    }

    final code = day?.code ?? here.weatherCode;
    final temp = day?.max ?? here.temperatureC;
    final feels = day?.feelsMax ?? here.feelsLikeC;
    final color = _weatherColor(code);
    final dayForTip =
        day ??
        _DayWeather(
          code: here.weatherCode,
          max: here.temperatureC,
          min: here.temperatureC,
          feelsMax: here.feelsLikeC,
          rain: 0,
        );

    return _weatherShell(
      onTap: _loadWeather,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(_weatherIcon(code), size: 34, color: color),
              const SizedBox(width: 12),
              Text(
                '${temp.round()}°C',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: forestInk,
                ),
              ),
              Container(
                width: 1,
                height: 28,
                margin: const EdgeInsets.symmetric(horizontal: 12),
                color: forestInk.withValues(alpha: 0.2),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_weatherLabel(code)} · Feels like ${feels.round()}°',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: forestInk,
                      ),
                    ),
                    Text(
                      day == null
                          ? 'Current conditions · Humidity ${here.humidity}%'
                          : 'H ${day.max.round()}° / L ${day.min.round()}° · Rain ${day.rain}%',
                      style: TextStyle(
                        fontSize: 13,
                        color: forestInk.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.lightbulb_outline_rounded,
                size: 18,
                color: forestInk.withValues(alpha: 0.7),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _outfitTip(dayForTip),
                  style: TextStyle(
                    fontSize: 13.5,
                    color: forestInk.withValues(alpha: 0.8),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyDay() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      decoration: BoxDecoration(
        color: forestInk.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Icon(Icons.event_available_rounded, size: 48, color: softSage),
          const SizedBox(height: 12),
          Text(
            'Nothing planned for this day',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: forestInk,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Tap "Plan outfit" to pick one',
            style: TextStyle(color: forestInk.withValues(alpha: 0.5)),
          ),
        ],
      ),
    );
  }
}

// ---------------- Choose location sheet ----------------

class _PlanLocationSheet extends StatefulWidget {
  const _PlanLocationSheet();

  @override
  State<_PlanLocationSheet> createState() => _PlanLocationSheetState();
}

class _PlanLocationSheetState extends State<_PlanLocationSheet> {
  final _controller = TextEditingController();
  List<PlaceResult> _results = [];
  bool _searching = false;
  String? _message;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final query = _controller.text.trim();
    if (query.length < 3) {
      setState(() => _message = 'Type at least 3 characters.');
      return;
    }
    setState(() {
      _searching = true;
      _message = null;
    });
    try {
      final results = await WeatherService.searchPlaces(query);
      if (!mounted) return;
      setState(() {
        _results = results;
        _searching = false;
        _message =
            results.isEmpty
                ? 'No places found. Try adding the city or province.'
                : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _message = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Material(
        color: linen,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.7,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
                child: TextField(
                  controller: _controller,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _search(),
                  decoration: InputDecoration(
                    labelText: 'Choose your location',
                    hintText: 'Barangay, city, province',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: IconButton(
                      onPressed: _searching ? null : _search,
                      icon: const Icon(Icons.arrow_forward_rounded),
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ),
              if (_message != null)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  child: Text(_message!, style: TextStyle(color: forestInk)),
                ),
              Expanded(
                child:
                    _searching
                        ? Center(
                          child: CircularProgressIndicator(color: forestInk),
                        )
                        : ListView.builder(
                          itemCount: _results.length,
                          itemBuilder: (context, index) {
                            final place = _results[index];
                            return ListTile(
                              leading: Icon(
                                Icons.place_outlined,
                                color: forestInk,
                              ),
                              title: Text(place.title),
                              subtitle: Text(place.displayName, maxLines: 2),
                              onTap: () => Navigator.pop(context, place),
                            );
                          },
                        ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlanDayCell extends StatelessWidget {
  final DateTime day;
  final bool selected;
  final bool isToday;
  final bool planned;
  final VoidCallback onTap;

  const _PlanDayCell({
    required this.day,
    required this.selected,
    required this.isToday,
    required this.planned,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 44,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? forestInk : linen,
              borderRadius: BorderRadius.circular(12),
              border:
                  isToday && !selected
                      ? Border.all(color: forestInk, width: 1.5)
                      : null,
            ),
            child: Text(
              '${day.day}',
              style: TextStyle(
                fontSize: 16,
                fontWeight:
                    selected || isToday ? FontWeight.w800 : FontWeight.w500,
                color: selected ? linen : forestInk,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color:
                  planned ? successGreen : softSage.withValues(alpha: 0.35),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlanOutfitThumb extends StatelessWidget {
  final Map<String, dynamic> outfit;

  const _PlanOutfitThumb({required this.outfit});

  @override
  Widget build(BuildContext context) {
    String? path;
    for (final key in [
      'topPath',
      'bottomPath',
      'shoesPath',
      'accessoriesPath',
    ]) {
      final v = outfit[key]?.toString() ?? '';
      if (v.isNotEmpty) {
        path = v;
        break;
      }
    }

    final fallback = Icon(
      Icons.checkroom_rounded,
      color: forestInk.withValues(alpha: 0.5),
    );
    final imageProvider =
        path == null ? null : StorageService.imageProviderForPath(path);
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: forestInk.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child:
          imageProvider == null
              ? fallback
              : Image(
                image: imageProvider,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => fallback,
              ),
    );
  }
}

/// One planned outfit (also used on the profile screen).
class PlanTile extends StatelessWidget {
  final Map<String, dynamic> plan;
  final VoidCallback? onDelete;

  const PlanTile({super.key, required this.plan, this.onDelete});

  @override
  Widget build(BuildContext context) {
    final note = plan['note']?.toString() ?? '';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: successGreen.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: successGreen.withValues(alpha: 0.2),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: successGreen,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.event_available_rounded,
              color: Colors.white,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  plan['outfitName']?.toString() ?? 'Outfit',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: forestInk,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  formatPlanDate(plan['date']?.toString() ?? ''),
                  style: TextStyle(
                    fontSize: 13,
                    color: forestInk.withValues(alpha: 0.6),
                  ),
                ),
                if (note.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    note,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: forestInk.withValues(alpha: 0.5),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (onDelete != null)
            IconButton(
              onPressed: onDelete,
              icon: Icon(
                Icons.delete_outline_rounded,
                color: forestInk.withValues(alpha: 0.5),
              ),
            ),
        ],
      ),
    );
  }
}
