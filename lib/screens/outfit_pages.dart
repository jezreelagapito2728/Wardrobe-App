
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/local_db.dart';
import '../services/storage_service.dart';
import '../utils/constants.dart';
import '../widgets/app_drawer.dart';
import '../widgets/modern_app_bar.dart';
import 'profile_tab.dart';

export 'browse_page.dart' show BrowsePage;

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

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: weatherSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: softSage.withValues(alpha: 0.2)),
      ),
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

/// Turns yyyy-MM-dd into e.g. "Mon, Dec 28, 2026" (used by the Plan page).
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
