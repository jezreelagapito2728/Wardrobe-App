import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:closet_mate/utils/wardrobe_categories.dart';
import '../../utils/constants.dart';
import '../services/item_image_analyzer.dart';
import '../services/bg_remover.dart';
import '../services/local_db.dart';
import '../services/storage_service.dart';
import '../services/wardrobe_ai_service.dart';
import '../widgets/modern_app_bar.dart';
import '../widgets/app_loading_screen.dart';
import '../widgets/app_drawer.dart';
import 'profile_tab.dart';
import 'utility_pages.dart';

class AddItemPage extends StatefulWidget {
  final File? imageFile;
  final Uint8List? imageBytes;
  final bool isWeb;
  final Map<String, dynamic>? existingItem;

  const AddItemPage({
    super.key,
    this.imageFile,
    this.imageBytes,
    required this.isWeb,
    this.existingItem,
  });

  @override
  State<AddItemPage> createState() => _AddItemPageState();
}

class _AddItemPageState extends State<AddItemPage> {
  // Renamed from _brandController — now represents "Name"
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _colorController = TextEditingController();
  final TextEditingController _tagController = TextEditingController();

  final Map<String, List<String>> _categoryMap = wardrobeCategoryOptions;

  String? _selectedMainCategory;
  String? _selectedSubCategory;
  String? _selectedSeason;
  final List<String> _colors = [];
  final List<String> _tags = [];
  static const _seasons = ['All year', 'Spring', 'Summer', 'Autumn', 'Winter'];

  // Image related variables
  File? _currentImageFile;
  Uint8List? _currentImageBytes;
  String? _existingImagePath;
  bool _imageChanged = false;
  bool _isProcessingImage = false;
  bool _isSaving = false;
  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    appDarkMode.addListener(_onThemeModeChanged);
    _initializeImage();
    if (widget.existingItem != null) {
      _initializeExistingItem();
    }
  }

  @override
  void dispose() {
    appDarkMode.removeListener(_onThemeModeChanged);
    _nameController.dispose();
    _colorController.dispose();
    _tagController.dispose();
    super.dispose();
  }

  void _onThemeModeChanged() {
    if (mounted) setState(() {});
  }

  void _initializeImage() {
    if (widget.existingItem != null &&
        widget.existingItem!['imagePath'] != null) {
      _existingImagePath = widget.existingItem!['imagePath'];
      if (widget.isWeb) {
        _currentImageBytes = StorageService.decodeLocalImage(
          _existingImagePath!,
        );
      }
    }

    if (widget.imageFile != null || widget.imageBytes != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _processInitialImage();
      });
    }
  }

  Future<void> _processInitialImage() async {
    try {
      final bytes = widget.imageBytes ?? await widget.imageFile!.readAsBytes();
      if (!mounted) return;
      setState(() {
        _currentImageBytes = widget.isWeb ? bytes : null;
        _currentImageFile = widget.isWeb ? null : widget.imageFile;
        _imageChanged = widget.existingItem == null;
        _isProcessingImage = true;
      });
      await _autoFillMetadata(
        bytes,
        filePath: widget.isWeb ? null : widget.imageFile?.path,
      );
    } catch (error, stackTrace) {
      debugPrint('Could not load the selected item image: $error\n$stackTrace');
      if (!mounted) return;
      setState(() => _isProcessingImage = false);
      _showErrorSnackbar('Could not read the selected image.');
    }
  }

  Future<void> _autoFillMetadata(Uint8List bytes, {String? filePath}) async {
    Uint8List? cutoutBytes;
    try {
      cutoutBytes = await BgRemover.processBytes(bytes);
    } catch (error, stackTrace) {
      debugPrint(
        'Could not remove the item image background: $error\n$stackTrace',
      );
    }

    WardrobeItemAnalysis? aiAnalysis;
    Object? aiAnalysisError;
    try {
      aiAnalysis = await WardrobeAiService.analyzeItemImage(
        cutoutBytes ?? bytes,
      );
    } catch (error, stackTrace) {
      aiAnalysisError = error;
      debugPrint('Could not detect item details with AI: $error\n$stackTrace');
    }

    ItemCategorySuggestion? localCategory;
    String? localColor;
    if (aiAnalysis == null) {
      try {
        localCategory = await ItemImageAnalyzer.detectCategory(filePath);
      } catch (error, stackTrace) {
        debugPrint('Could not detect the item category: $error\n$stackTrace');
      }
    }
    if (aiAnalysis == null || aiAnalysis.colors.isEmpty) {
      try {
        localColor = await ItemImageAnalyzer.detectColor(cutoutBytes ?? bytes);
      } catch (error, stackTrace) {
        debugPrint('Could not detect the item color: $error\n$stackTrace');
      }
    }

    String? cutoutPath;
    if (cutoutBytes != null && !widget.isWeb) {
      try {
        final directory = await getApplicationDocumentsDirectory();
        cutoutPath = p.join(
          directory.path,
          'item_cutout_${DateTime.now().millisecondsSinceEpoch}.png',
        );
        await File(cutoutPath).writeAsBytes(cutoutBytes);
      } catch (error, stackTrace) {
        debugPrint(
          'Could not save the background-removed image: $error\n$stackTrace',
        );
        cutoutPath = null;
      }
    }

    if (!mounted) return;
    setState(() {
      if (_nameController.text.trim().isEmpty &&
          aiAnalysis?.itemName.isNotEmpty == true) {
        _nameController.text = aiAnalysis!.itemName;
      }
      if (_colors.isEmpty) {
        _colors.addAll(aiAnalysis?.colors ?? []);
        if (_colors.isEmpty && localColor != null) _colors.add(localColor);
      }
      if (_selectedMainCategory == null) {
        _selectedMainCategory =
            aiAnalysis?.mainCategory ?? localCategory?.mainCategory;
        _selectedSubCategory =
            aiAnalysis?.subCategory ?? localCategory?.category;
      }
      if (cutoutBytes != null && widget.isWeb) {
        _currentImageBytes = cutoutBytes;
        _currentImageFile = null;
      } else if (cutoutPath != null) {
        _currentImageFile = File(cutoutPath);
        _currentImageBytes = null;
      }
      _isProcessingImage = false;
    });

    final notices = <String>[];
    if (aiAnalysisError != null) {
      notices.add(
        'AI could not label this photo. Review or enter the details manually.',
      );
    }
    if (cutoutBytes == null || (!widget.isWeb && cutoutPath == null)) {
      notices.add('Background removal failed; the original photo was kept.');
    }
    if (notices.isNotEmpty) {
      _showInfoSnackbar(notices.join(' '));
    } else if (aiAnalysis != null) {
      final colors =
          aiAnalysis.colors.isNotEmpty
              ? aiAnalysis.colors.join(', ')
              : localColor ?? 'not sure';
      _showSuccessSnackbar(
        'Detected ${aiAnalysis.subCategory} and $colors. Review the suggestions.',
      );
    } else {
      _showInfoSnackbar(
        'AI labeling is unavailable. Review or enter the details manually.',
      );
    }
  }

  void _initializeExistingItem() {
    final item = widget.existingItem!;
    // 'brand' column in DB is reused for Name
    _nameController.text = item['brand'] ?? '';
    _colors.addAll(
      (item['colors'] ?? '').toString().split(',').where((c) => c.isNotEmpty),
    );
    _tags.addAll(
      (item['tags'] ?? '').toString().split(',').where((tag) => tag.isNotEmpty),
    );
    _selectedMainCategory = item['mainCategory'];
    _selectedSubCategory = item['category'];
    _selectedSeason = item['season'];
  }

  // ── Returns the image file that is currently displayed in the preview ──────
  // This is what gets passed to the manual bg remover instead of picking a new one.
  File? _getCurrentDisplayFile() {
    if (_currentImageFile != null) return _currentImageFile;
    if (_existingImagePath != null && _existingImagePath!.isNotEmpty) {
      return File(_existingImagePath!);
    }
    return null;
  }

  Future<void> _showImageSourceDialog() async {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          decoration: BoxDecoration(
            color: linen,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Select Image Source',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt, color: Color(0xFF6E5A3F)),
                title: const Text('Camera'),
                subtitle: const Text('Keep the original photo'),
                onTap: () {
                  Navigator.pop(context);
                  _pickImage(ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.photo_library,
                  color: Color(0xFF6E5A3F),
                ),
                title: const Text('Gallery'),
                subtitle: const Text('Keep the original photo'),
                onTap: () {
                  Navigator.pop(context);
                  _pickImage(ImageSource.gallery);
                },
              ),
              // ── Manual background remover ─────────────────────────────────
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Color(0xFF6E5A3F).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.colorize, color: Color(0xFF6E5A3F)),
                ),
                title: const Text(
                  'Manual Background Remover',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  _hasCurrentImage()
                      ? 'Edit the current image manually'
                      : 'Pick an image first, then edit manually',
                ),
                onTap: () {
                  Navigator.pop(context);
                  _openManualBgRemover();
                },
              ),
              if (_hasCurrentImage()) ...[
                const Divider(height: 1, indent: 16, endIndent: 16),
                ListTile(
                  leading: const Icon(Icons.delete, color: Colors.red),
                  title: const Text('Remove Image'),
                  onTap: () {
                    Navigator.pop(context);
                    _removeImage();
                  },
                ),
              ],
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }

  /// Opens the manual remover using whatever image is currently displayed.
  /// If no image exists yet, prompts the user to pick one from gallery first.
  Future<void> _openManualBgRemover() async {
    File? fileToEdit = _getCurrentDisplayFile();

    // No image yet — if we have bytes (web), save to a temp file first
    if (fileToEdit == null && _currentImageBytes != null) {
      final dir = await getApplicationDocumentsDirectory();
      final tmpPath =
          '${dir.path}/tmp_manual_${DateTime.now().millisecondsSinceEpoch}.png';
      await File(tmpPath).writeAsBytes(_currentImageBytes!);
      fileToEdit = File(tmpPath);
    }

    // Still no image — ask user to pick one from gallery first
    if (fileToEdit == null) {
      _showErrorSnackbar(
        'Please add an image first before using the manual remover.',
      );
      return;
    }

    if (!mounted) return;

    final result = await Navigator.push<File>(
      context,
      MaterialPageRoute(
        builder: (_) => ManualBgRemoverPage(imageFile: fileToEdit!),
      ),
    );

    if (result != null && mounted) {
      setState(() {
        _currentImageFile = result;
        _currentImageBytes = null;
        _existingImagePath = null;
        _imageChanged = true;
      });
      _showSuccessSnackbar('Manual background removed successfully!');
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final XFile? image = await _picker.pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      if (image == null) return;

      final bytes = await image.readAsBytes();
      if (!mounted) return;
      setState(() {
        _imageChanged = true;
        _isProcessingImage = true;
        _existingImagePath = null;
        _currentImageBytes = widget.isWeb ? bytes : null;
        _currentImageFile = widget.isWeb ? null : File(image.path);
      });
      await _autoFillMetadata(
        bytes,
        filePath: widget.isWeb ? null : image.path,
      );
    } catch (error, stackTrace) {
      debugPrint(
        'Could not process the selected item image: $error\n$stackTrace',
      );
      if (mounted) {
        setState(() => _isProcessingImage = false);
        _showErrorSnackbar('Could not read or analyze the selected image.');
      }
    }
  }

  void _removeImage() {
    setState(() {
      _currentImageFile = null;
      _currentImageBytes = null;
      _existingImagePath = null;
      _imageChanged = true;
    });
    _showSuccessSnackbar('Image removed successfully!');
  }

  bool _hasCurrentImage() {
    return _currentImageFile != null ||
        _currentImageBytes != null ||
        (_existingImagePath != null && _existingImagePath!.isNotEmpty);
  }

  void _addColor(String color) {
    if (color.trim().isNotEmpty && !_colors.contains(color.trim())) {
      setState(() => _colors.add(color.trim()));
      _colorController.clear();
    }
  }

  void _addTag(String tag) {
    final trimmedTag = tag.trim();
    if (trimmedTag.isNotEmpty &&
        !_tags.any(
          (existing) => existing.toLowerCase() == trimmedTag.toLowerCase(),
        )) {
      setState(() => _tags.add(trimmedTag));
      _tagController.clear();
    }
  }

  Future<void> _saveItem() async {
    if (_colorController.text.trim().isNotEmpty) {
      _addColor(_colorController.text);
    }
    if (_tagController.text.trim().isNotEmpty) {
      _addTag(_tagController.text);
    }

    if (!_hasCurrentImage() && widget.existingItem == null) {
      _showErrorSnackbar('Please select an image first');
      return;
    }

    if (_nameController.text.trim().isEmpty) {
      _showErrorSnackbar('Name is required');
      return;
    }

    if (_selectedMainCategory == null) {
      _showErrorSnackbar('Please select a main category');
      return;
    }

    if (!mounted) return;
    setState(() => _isSaving = true);

    final itemData = <String, dynamic>{
      'mainCategory': _selectedMainCategory ?? '',
      'category': _selectedSubCategory ?? '',
      'brand': _nameController.text.trim(), // stored in 'brand' column
      'size': '',
      'price': '',
      'tags': _tags.join(','),
      'colors': _colors.join(','),
      'season': _selectedSeason ?? '',
      'datePurchased': '',
    };

    // Keep web uploads in the browser's local database as image bytes.
    if (_imageChanged) {
      if (widget.isWeb && _currentImageBytes != null) {
        itemData['imagePath'] = StorageService.encodeLocalImage(
          _currentImageBytes!,
        );
      } else if (_currentImageFile != null) {
        itemData['imagePath'] = _currentImageFile!.path;
      } else if (_currentImageBytes != null) {
        itemData['imagePath'] = StorageService.encodeLocalImage(
          _currentImageBytes!,
        );
      } else {
        itemData['imagePath'] = '';
      }
    } else if (widget.existingItem != null &&
        widget.existingItem!['imagePath'] != null) {
      itemData['imagePath'] = widget.existingItem!['imagePath'];
    } else if (_currentImageFile != null) {
      itemData['imagePath'] = _currentImageFile!.path;
    } else {
      itemData['imagePath'] = '';
    }

    try {
      // Move a new photo out of the temporary cache so it does not disappear.
      final path = itemData['imagePath']?.toString() ?? '';
      final isNewPhoto = _imageChanged || widget.existingItem == null;
      if (!widget.isWeb && isNewPhoto && path.isNotEmpty) {
        final saved = await StorageService.saveImage(File(path));
        itemData['imagePath'] = saved.path;
      }

      final db = DBHelper.instance;

      if (widget.existingItem != null && widget.existingItem!['id'] != null) {
        itemData['id'] = widget.existingItem!['id'];
        await db.updateItem(itemData);
        wardrobeRefresh.value++;

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Item updated successfully!'),
              backgroundColor: successGreen,
            ),
          );
        }

        if (!mounted) return;
        Navigator.pop(context, true);
      } else {
        final newId = await db.addItem(itemData);

        if (newId == -1) {
          _showErrorSnackbar('Failed to save item. Please try again.');
          return;
        }

        wardrobeRefresh.value++;
        _showSuccessSnackbar('Item saved successfully!');

        if (!mounted) return;
        // Go back and tell the caller an item was saved (so the profile reloads)
        Navigator.pop(context, true);
      }
    } catch (e) {
      debugPrint('Error saving item: $e');
      _showErrorSnackbar('Error saving item: ${e.toString()}');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showErrorSnackbar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.error_outline, color: Colors.white),
            const SizedBox(width: 8),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: errorRed,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  void _showSuccessSnackbar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle_outline, color: Colors.white),
            const SizedBox(width: 8),
            Text(message),
          ],
        ),
        backgroundColor: successGreen,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  void _showInfoSnackbar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFF2D6A4F),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Replace the frozen/blank screen with a branded loading animation while
    // the selected image is being analyzed (background removal + AI metadata)
    // and while the item is being saved.
    if (_isProcessingImage || _isSaving) {
      return AppLoadingScreen(
        message: _isSaving ? 'Saving your item…' : 'Analyzing your item…',
      );
    }

    return Scaffold(
      backgroundColor: linen,
      appBar: ModernAppBar(
        title: widget.existingItem != null ? 'Edit Item' : 'Add New Item',
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            // ── Image Section ──────────────────────────────────────────────
            Container(
              width: double.infinity,
              color: linen,
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  GestureDetector(
                    onTap: _showImageSourceDialog,
                    child: Container(
                      width: 200,
                      height: 200,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.grey[300]!),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Stack(
                          children: [
                            CustomPaint(
                              size: const Size(200, 200),
                              painter: _CheckerboardPainter(),
                            ),
                            _buildImagePreview(),
                            Positioned(
                              bottom: 8,
                              right: 8,
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: Color(0xFF6E5A3F),
                                  borderRadius: BorderRadius.circular(20),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: 0.2,
                                      ),
                                      blurRadius: 4,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  Icons.edit,
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Tap to change photo',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey[600],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Groq AI uses this photo to suggest a name, category, and colors.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: forestInk.withValues(alpha: 0.6),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 8),

            // ── Form Section ───────────────────────────────────────────────
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: linen,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Name Field (was Brand)
                  _buildSectionTitle('Item Information', Icons.label_outline),
                  const SizedBox(height: 16),
                  _buildTextField(
                    controller: _nameController,
                    label: 'Name',
                    hint: 'Enter item name',
                    icon: Icons.local_offer,
                    required: true,
                  ),

                  const SizedBox(height: 32),

                  // Category Section
                  _buildSectionTitle('Category', Icons.category),
                  const SizedBox(height: 16),
                  _buildDropdown(
                    value: _selectedMainCategory,
                    label: 'Main Category',
                    hint: 'Select main category',
                    icon: Icons.folder,
                    items:
                        _categoryMap.keys.map((mainCat) {
                          return DropdownMenuItem(
                            value: mainCat,
                            child: Text(mainCat),
                          );
                        }).toList(),
                    onChanged: (value) {
                      setState(() {
                        _selectedMainCategory = value;
                        _selectedSubCategory = null;
                      });
                    },
                    required: true,
                  ),

                  if (_selectedMainCategory != null) ...[
                    const SizedBox(height: 16),
                    _buildDropdown(
                      value: _selectedSubCategory,
                      label: 'Sub Category',
                      hint: 'Select sub category',
                      icon: Icons.folder_open,
                      items:
                          _categoryMap[_selectedMainCategory]!.map((sub) {
                            return DropdownMenuItem(
                              value: sub,
                              child: Text(sub),
                            );
                          }).toList(),
                      onChanged:
                          (value) =>
                              setState(() => _selectedSubCategory = value),
                    ),
                  ],

                  const SizedBox(height: 32),

                  // Colors Section
                  _buildSectionTitle('Colors', Icons.palette),
                  const SizedBox(height: 16),
                  if (_colors.isNotEmpty)
                    _buildChipDisplay('Colors', _colors, _colors.remove),
                  _buildAddField(
                    controller: _colorController,
                    label: 'Add Color',
                    hint: 'Enter color name',
                    icon: Icons.colorize,
                    onSubmitted: _addColor,
                  ),

                  const SizedBox(height: 32),

                  _buildSectionTitle('Tags', Icons.local_offer_outlined),
                  const SizedBox(height: 16),
                  if (_tags.isNotEmpty)
                    _buildChipDisplay('Tags', _tags, _tags.remove),
                  _buildAddField(
                    controller: _tagController,
                    label: 'Add Tag',
                    hint: 'Enter a tag, such as casual or work',
                    icon: Icons.tag,
                    onSubmitted: _addTag,
                  ),

                  const SizedBox(height: 32),

                  _buildSectionTitle('Season', Icons.wb_sunny_outlined),
                  const SizedBox(height: 16),
                  _buildDropdown(
                    value: _selectedSeason,
                    label: 'Season',
                    hint: 'Select a season',
                    icon: Icons.calendar_month_outlined,
                    items:
                        _seasons.map((season) {
                          return DropdownMenuItem(
                            value: season,
                            child: Text(season),
                          );
                        }).toList(),
                    onChanged:
                        (value) => setState(() => _selectedSeason = value),
                  ),

                  const SizedBox(height: 40),

                  // Action Buttons
                  _buildActionButtons(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImagePreview() {
    if (_isProcessingImage) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: forestInk),
            const SizedBox(height: 10),
            Text(
              'Analyzing item and removing background…',
              style: TextStyle(color: forestInk, fontSize: 12),
            ),
          ],
        ),
      );
    }
    if (_currentImageFile != null) {
      return SizedBox.expand(
        child: Image.file(_currentImageFile!, fit: BoxFit.contain),
      );
    }
    if (_currentImageBytes != null) {
      return SizedBox.expand(
        child: Image.memory(_currentImageBytes!, fit: BoxFit.contain),
      );
    }
    if (_existingImagePath != null && _existingImagePath!.isNotEmpty) {
      final provider = StorageService.imageProviderForPath(_existingImagePath!);
      if (provider != null) {
        return SizedBox.expand(
          child: Image(image: provider, fit: BoxFit.contain),
        );
      }
    }
    return Center(child: Icon(Icons.add_a_photo, size: 64, color: forestInk));
  }

  Widget _buildSectionTitle(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, color: forestInk, size: 24),
        const SizedBox(width: 12),
        Text(
          title,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: forestInk,
          ),
        ),
      ],
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    IconData? suffixIcon,
    TextInputType? keyboardType,
    String? prefix,
    bool required = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel(label, required: required),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: Icon(icon, color: forestInk),
            suffixIcon: suffixIcon != null ? Icon(suffixIcon) : null,
            prefixText: prefix,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: softSage.withValues(alpha: 0.35)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: softSage.withValues(alpha: 0.35)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: forestInk, width: 2),
            ),
            filled: true,
            fillColor: linen,
            contentPadding: const EdgeInsets.all(16),
          ),
        ),
      ],
    );
  }

  Widget _buildDropdown({
    required String? value,
    required String label,
    required String hint,
    required IconData icon,
    required List<DropdownMenuItem<String>> items,
    required void Function(String?) onChanged,
    bool required = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel(label, required: required),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: value,
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: Icon(icon, color: forestInk),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: softSage.withValues(alpha: 0.35)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: softSage.withValues(alpha: 0.35)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: forestInk, width: 2),
            ),
            filled: true,
            fillColor: linen,
            contentPadding: const EdgeInsets.all(16),
          ),
          items: items,
          onChanged: onChanged,
        ),
      ],
    );
  }

  Widget _buildAddField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    required Function(String) onSubmitted,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel(label),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: Icon(icon, color: forestInk),
            suffixIcon: IconButton(
              icon: Icon(Icons.add, color: forestInk),
              onPressed: () => onSubmitted(controller.text),
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: softSage.withValues(alpha: 0.35)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: softSage.withValues(alpha: 0.35)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: forestInk, width: 2),
            ),
            filled: true,
            fillColor: linen,
            contentPadding: const EdgeInsets.all(16),
          ),
          onFieldSubmitted: onSubmitted,
        ),
      ],
    );
  }

  Widget _buildChipDisplay(
    String title,
    List<String> items,
    Function(String) onRemove,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children:
              items
                  .map(
                    (item) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Color(0xFF6E5A3F).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Color(0xFF6E5A3F).withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            item,
                            style: TextStyle(
                              color: Color(0xFF6E5A3F),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(width: 4),
                          GestureDetector(
                            onTap: () => setState(() => onRemove(item)),
                            child: Icon(
                              Icons.close,
                              size: 16,
                              color: Color(0xFF6E5A3F),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                  .toList(),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildLabel(String text, {bool required = false}) {
    return RichText(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 16,
          color: forestInk,
        ),
        children:
            required
                ? [
                  const TextSpan(
                    text: ' *',
                    style: TextStyle(color: errorRed),
                  ),
                ]
                : null,
      ),
    );
  }

  Widget _buildActionButtons() {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: () => Navigator.pop(context),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              side: BorderSide(color: softSage),
            ),
            child: Text(
              'Cancel',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: forestInk,
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          flex: 2,
          child: Container(
            height: 56,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [forestInk, forestInk],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: forestInk.withValues(alpha: 0.3),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ElevatedButton(
              onPressed: _isProcessingImage || _isSaving ? null : _saveItem,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_isSaving)
                    SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: linen,
                      ),
                    )
                  else
                    Icon(Icons.save, color: linen),
                  const SizedBox(width: 8),
                  Text(
                    _isSaving
                        ? 'Saving…'
                        : (widget.existingItem != null
                            ? 'Update Item'
                            : 'Save Item'),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: linen,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Paints a grey/white checkerboard pattern to indicate image transparency.
class _CheckerboardPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const tileSize = 10.0;
    final paintLight = Paint()..color = const Color(0xFFE0E0E0);
    final paintDark = Paint()..color = const Color(0xFFBDBDBD);

    for (double y = 0; y < size.height; y += tileSize) {
      for (double x = 0; x < size.width; x += tileSize) {
        final isEven =
            ((x / tileSize).floor() + (y / tileSize).floor()) % 2 == 0;
        canvas.drawRect(
          Rect.fromLTWH(x, y, tileSize, tileSize),
          isEven ? paintLight : paintDark,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// Item details
class ItemDetailPage extends StatelessWidget {
  final Map<String, dynamic> item;
  final File? imageFile;
  final Uint8List? imageBytes;
  final bool isWeb;

  const ItemDetailPage({
    super.key,
    required this.item,
    this.imageFile,
    this.imageBytes,
    this.isWeb = false,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: linen,
      drawer: const AppDrawer(),
      body: CustomScrollView(
        slivers: [
          // Custom App Bar with Image
          SliverAppBar(
            expandedHeight: 600,
            pinned: true,
            backgroundColor: forestInk,
            foregroundColor: linen,
            elevation: 0,
            flexibleSpace: FlexibleSpaceBar(
              background: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.black12, Colors.transparent],
                  ),
                ),
                child: _buildImageSection(),
              ),
            ),
            actions: [
              Container(
                margin: const EdgeInsets.only(right: 16),
                child: CircleAvatar(
                  backgroundColor: linen.withValues(alpha: 0.9),
                  child: IconButton(
                    icon: Icon(Icons.edit, color: forestInk),
                    onPressed: () => _navigateToEdit(context),
                  ),
                ),
              ),
            ],
          ),

          // Content Section
          SliverToBoxAdapter(
            child: Container(
              decoration: BoxDecoration(
                color: linen,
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
                    // Header Section
                    _buildHeader(),
                    const SizedBox(height: 24),

                    // Colors Section
                    if ((item['colors'] ?? '').toString().isNotEmpty)
                      _buildColorsSection(),

                    // Tags Section
                    if ((item['tags'] ?? '').toString().isNotEmpty)
                      _buildTagsSection(),

                    if ((item['season'] ?? '').toString().isNotEmpty)
                      _buildSeasonSection(),

                    const SizedBox(height: 32),

                    // Edit Button
                    _buildEditButton(context),
                    _buildDeleteButton(context),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImageSection() {
    final imagePath = item['imagePath']?.toString() ?? '';
    final storedImage = StorageService.imageProviderForPath(imagePath);

    return Container(
      width: double.infinity,
      height: 300,
      decoration: BoxDecoration(
        color: Colors.grey[100],
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(24),
          bottomRight: Radius.circular(24),
        ),
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(24),
          bottomRight: Radius.circular(24),
        ),
        child:
            imageBytes != null
                ? Image.memory(
                  imageBytes!,
                  fit: BoxFit.contain,
                  width: double.infinity,
                )
                : imageFile != null
                ? Image.file(
                  imageFile!,
                  fit: BoxFit.contain,
                  width: double.infinity,
                )
                : storedImage != null
                ? Image(
                  image: storedImage,
                  fit: BoxFit.contain,
                  width: double.infinity,
                )
                : _buildPlaceholderImage(),
      ),
    );
  }

  Widget _buildPlaceholderImage() {
    return Container(
      color: linen,
      child: Center(
        child: Icon(Icons.image_outlined, size: 80, color: forestInk),
      ),
    );
  }

  Widget _buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                item['brand'] ?? 'Unknown Brand',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: forestInk,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '${item['mainCategory'] ?? ''} • ${item['category'] ?? ''}',
          style: TextStyle(
            fontSize: 16,
            color: forestInk,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'RM ${item['price'] ?? '0'}',
          style: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.bold,
            color: forestInk,
          ),
        ),
      ],
    );
  }

  Widget _buildColorsSection() {
    final colors =
        (item['colors'] ?? '')
            .toString()
            .split(',')
            .map((e) => e.trim())
            .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.palette, size: 20, color: forestInk),
            const SizedBox(width: 8),
            Text(
              'Colors',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: forestInk,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children:
              colors
                  .map(
                    (color) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: linen,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: softSage),
                      ),
                      child: Text(
                        color,
                        style: TextStyle(
                          color: forestInk,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  )
                  .toList(),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildTagsSection() {
    final tags =
        (item['tags'] ?? '')
            .toString()
            .split(',')
            .map((e) => e.trim())
            .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.local_offer, size: 20, color: forestInk),
            const SizedBox(width: 8),
            Text(
              'Tags',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: forestInk,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children:
              tags
                  .map(
                    (tag) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: linen,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: softSage),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.tag, size: 14, color: forestInk),
                          const SizedBox(width: 4),
                          Text(
                            tag,
                            style: TextStyle(
                              color: forestInk,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                  .toList(),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildSeasonSection() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Row(
        children: [
          Icon(Icons.calendar_month_outlined, size: 20, color: forestInk),
          const SizedBox(width: 8),
          Text(
            'Season',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: forestInk,
            ),
          ),
          const SizedBox(width: 12),
          Chip(
            avatar: const Icon(Icons.wb_sunny_outlined, size: 16),
            label: Text(item['season'].toString()),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }

  Widget _buildEditButton(BuildContext context) {
    return Container(
      width: double.infinity,
      height: 56,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xff1c1c1c), Colors.orange],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Color(0xff1c1c1c).withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ElevatedButton.icon(
        onPressed: () => _navigateToEdit(context),
        icon: const Icon(Icons.edit, color: Colors.white),
        label: const Text(
          'Edit Item',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }

  Widget _buildDeleteButton(BuildContext context) {
    return Container(
      width: double.infinity,
      height: 56,
      margin: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [errorRed, errorRed.withValues(alpha: 0.85)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: errorRed.withValues(alpha: 0.15),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ElevatedButton.icon(
        onPressed: () => _confirmDelete(context),
        icon: const Icon(Icons.delete, color: Colors.white),
        label: const Text(
          'Delete Item',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }

  // Add this method to handle delete confirmation and deletion
  void _confirmDelete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Delete Item'),
            content: const Text('Are you sure you want to delete this item?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: errorRed,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Delete'),
              ),
            ],
          ),
    );

    if (confirmed == true) {
      // You need to import your DBHelper and call deleteItem
      // Example:
      // import '../services/local_db.dart';
      try {
        final dbHelper = DBHelper.instance;
        await dbHelper.deleteItem(item['id']);
        if (context.mounted) {
          Navigator.pop(context, true); // Go back and signal deletion
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Item deleted successfully'),
              backgroundColor: errorRed,
            ),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to delete item: $e'),
              backgroundColor: errorRed,
            ),
          );
        }
      }
    }
  }

  void _navigateToEdit(BuildContext context) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => AddItemPage(
              isWeb: isWeb,
              imageFile: isWeb ? null : imageFile,
              imageBytes: imageBytes,
              existingItem: item,
            ),
      ),
    );
    if (result == true) Navigator.pop(context, true);
  }
}

class GalleryPage extends StatefulWidget {
  const GalleryPage({super.key});

  @override
  State<GalleryPage> createState() => _GalleryPageState();
}

/// Shows every photo uploaded to the wardrobe, grouped into folders.
class _GalleryPageState extends State<GalleryPage> {
  static const String _allFolder = 'All Uploads';

  List<Map<String, dynamic>> _items = [];
  String _folder = _allFolder;
  bool _loading = true;
  bool _savingAll = false;
  bool _isImporting = false;
  int _importProgress = 0;
  int _importTotal = 0;
  int _saveProgress = 0;
  int _saveTotal = 0;
  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    appDarkMode.addListener(_onThemeModeChanged);
    wardrobeRefresh.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    appDarkMode.removeListener(_onThemeModeChanged);
    wardrobeRefresh.removeListener(_load);
    super.dispose();
  }

  void _onThemeModeChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    final items = await DBHelper.instance.getItems();
    if (!mounted) return;
    setState(() {
      _items = items.where(StorageService.hasPhoto).toList();
      if (_folder != _allFolder && _inFolder(_folder).isEmpty) {
        _folder = _allFolder;
      }
      _loading = false;
    });
  }

  List<Map<String, dynamic>> _inFolder(String folder) {
    if (folder == _allFolder) return _items;
    return _items.where((i) => i['mainCategory'] == folder).toList();
  }

  /// One folder per category that has photos.
  List<String> get _folders {
    final categories =
        _items
            .map((i) => i['mainCategory']?.toString() ?? '')
            .where((c) => c.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    return [_allFolder, ...categories];
  }

  Future<void> _openItem(Map<String, dynamic> item) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ItemDetailPage(item: item, isWeb: kIsWeb),
      ),
    );
    wardrobeRefresh.value++;
  }

  Future<void> _showImportOptions() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder:
          (sheetContext) => SafeArea(
            child: Container(
              margin: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: weatherSurface,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: const Icon(Icons.image_outlined),
                    title: const Text('Select one image'),
                    onTap: () => Navigator.pop(sheetContext, 'single'),
                  ),
                  ListTile(
                    leading: const Icon(Icons.photo_library_outlined),
                    title: const Text('Select multiple images'),
                    onTap: () => Navigator.pop(sheetContext, 'multiple'),
                  ),
                  if (!kIsWeb)
                    ListTile(
                      leading: const Icon(Icons.folder_open_rounded),
                      title: const Text('Select a folder'),
                      subtitle: const Text(
                        'Label each photo as a wardrobe item',
                      ),
                      onTap: () => Navigator.pop(sheetContext, 'folder'),
                    ),
                ],
              ),
            ),
          ),
    );

    if (!mounted) return;
    if (action == 'single') {
      await _pickSingleImage();
    } else if (action == 'multiple') {
      await _pickMultipleImages();
    } else if (action == 'folder') {
      await _pickFolder();
    }
  }

  Future<void> _pickSingleImage() async {
    try {
      final image = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      if (image != null) await _labelImages([image]);
    } catch (error, stackTrace) {
      _showImportError(error, stackTrace);
    }
  }

  Future<void> _pickMultipleImages() async {
    try {
      final images = await _picker.pickMultiImage(
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      await _labelImages(images);
    } catch (error, stackTrace) {
      _showImportError(error, stackTrace);
    }
  }

  Future<void> _pickFolder() async {
    try {
      final path = await FilePicker.getDirectoryPath(
        dialogTitle: 'Choose a folder of clothing photos',
      );
      if (path == null) return;
      final directory = Directory(path);
      if (!await directory.exists()) {
        throw StateError('The selected folder could not be opened.');
      }

      final images = <XFile>[];
      await for (final entity in directory.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is File && _isSupportedPhoto(entity.path)) {
          images.add(XFile(entity.path));
        }
      }
      images.sort((a, b) => a.path.compareTo(b.path));
      if (images.isEmpty) {
        _showGalleryMessage('No supported images were found in that folder.');
        return;
      }
      await _labelImages(images);
    } catch (error, stackTrace) {
      _showImportError(error, stackTrace);
    }
  }

  bool _isSupportedPhoto(String path) {
    return const {
      '.jpg',
      '.jpeg',
      '.png',
      '.webp',
      '.gif',
      '.bmp',
    }.contains(p.extension(path).toLowerCase());
  }

  Future<void> _labelImages(List<XFile> images) async {
    if (images.isEmpty || _isImporting) return;
    _importTotal = images.length;
    _importProgress = 0;
    setState(() => _isImporting = true);
    var savedCount = 0;
    Object? importError;

    try {
      for (var i = 0; i < images.length; i++) {
        if (!mounted) break;
        final image = images[i];
        _importProgress = i + 1;
        if (mounted) setState(() {});
        final bytes = kIsWeb ? await image.readAsBytes() : null;
        final saved = await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder:
                (_) => AddItemPage(
                  imageFile: kIsWeb ? null : File(image.path),
                  imageBytes: bytes,
                  isWeb: kIsWeb,
                ),
          ),
        );
        if (saved != true) break;
        savedCount++;
      }
    } catch (error, stackTrace) {
      importError = error;
      debugPrint('Could not import selected wardrobe photos: $error');
      debugPrintStack(stackTrace: stackTrace);
    }

    if (!mounted) return;
    setState(() {
      _isImporting = false;
      _importProgress = 0;
      _importTotal = 0;
    });
    if (savedCount > 0) {
      await _load();
      if (!mounted) return;
      _showGalleryMessage(
        '$savedCount ${savedCount == 1 ? 'item' : 'items'} added to your wardrobe.',
      );
    }
    if (importError != null && mounted) {
      _showGalleryMessage(
        'Some photos could not be imported. Review the error and try again.',
        isError: true,
      );
    }
  }

  void _showImportError(Object error, StackTrace stackTrace) {
    debugPrint('Could not select wardrobe photos: $error');
    debugPrintStack(stackTrace: stackTrace);
    _showGalleryMessage(
      'Could not open the selected images or folder.',
      isError: true,
    );
  }

  Future<void> _saveAllToPhoneGallery() async {
    final itemsToSave = _inFolder(_folder);
    if (_savingAll || itemsToSave.isEmpty) return;
    setState(() {
      _savingAll = true;
      _saveProgress = 0;
      _saveTotal = itemsToSave.length;
    });

    if (!kIsWeb) {
      final permissionGranted = await StorageService.requestGalleryPermission();
      if (!mounted) return;
      if (!permissionGranted) {
        setState(() => _savingAll = false);
        _showGalleryMessage(
          'Allow photo access to save images to your phone gallery.',
          isError: true,
        );
        return;
      }
    }

    var savedCount = 0;
    var failedCount = 0;
    String? firstError;
    for (var index = 0; index < itemsToSave.length; index++) {
      final item = itemsToSave[index];
      final result = await _saveGalleryItem(item);
      if (result.saved) {
        savedCount++;
      } else {
        failedCount++;
        firstError ??= result.error;
      }

      if (!mounted) return;
      setState(() => _saveProgress = index + 1);
    }

    if (!mounted) return;
    setState(() => _savingAll = false);
    if (failedCount == 0) {
      final destination = kIsWeb ? 'your downloads' : StorageService.albumName;
      _showGalleryMessage(
        '$savedCount ${savedCount == 1 ? 'image' : 'images'} saved to $destination.',
      );
    } else {
      final errorDetails = firstError == null ? '' : ' $firstError';
      _showGalleryMessage(
        '$savedCount saved; $failedCount could not be saved.$errorDetails',
        isError: true,
      );
    }
  }

  Future<GallerySaveResult> _saveGalleryItem(Map<String, dynamic> item) async {
    final path = item['imagePath']?.toString() ?? '';
    if (!kIsWeb) {
      return StorageService.saveToPhoneGallery(
        File(path),
        permissionAlreadyGranted: true,
      );
    }

    final bytes = StorageService.decodeLocalImage(path);
    if (bytes == null) {
      return const GallerySaveResult(
        saved: false,
        error: 'The locally stored image could not be read.',
      );
    }
    final mimeType = path.substring(5, path.indexOf(';'));
    final extension = switch (mimeType) {
      'image/png' => 'png',
      'image/webp' => 'webp',
      'image/gif' => 'gif',
      _ => 'jpg',
    };
    final id = item['id']?.toString() ?? DateTime.now().millisecondsSinceEpoch;
    final result = await FilePicker.saveFile(
      fileName: 'wardrobe_item_$id.$extension',
      bytes: bytes,
      mimeType: mimeType,
    );
    return GallerySaveResult(
      saved: result != null,
      error: result == null ? 'The browser did not save the image.' : null,
    );
  }

  void _showGalleryMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red.shade700 : forestInk,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shown = _inFolder(_folder);

    return Scaffold(
      backgroundColor: linen,
      appBar: ModernAppBar(
        title: 'Gallery',
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            tooltip: 'Import wardrobe photos',
            onPressed: _isImporting ? null : _showImportOptions,
            icon: const Icon(Icons.add_photo_alternate_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body:
          _loading
              ? Center(child: CircularProgressIndicator(color: forestInk))
              : Column(
                children: [
                  _buildFolders(),
                  _buildSaveAllButton(),
                  if (_isImporting) _buildImportProgressBanner(),
                  Expanded(
                    child: RefreshIndicator(
                      color: forestInk,
                      onRefresh: _load,
                      child: shown.isEmpty ? _buildEmpty() : _buildGrid(shown),
                    ),
                  ),
                ],
              ),
    );
  }

  Widget _buildSaveAllButton() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed:
              _inFolder(_folder).isEmpty || _savingAll
                  ? null
                  : _saveAllToPhoneGallery,
          icon:
              _savingAll
                  ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                  : const Icon(Icons.download_for_offline_outlined),
          label: Text(
            _savingAll
                ? 'Saving $_saveProgress of $_saveTotal…'
                : _folder == _allFolder
                ? kIsWeb
                    ? 'Download all images'
                    : 'Save all images to phone gallery'
                : kIsWeb
                ? 'Download $_folder images'
                : 'Save $_folder to phone gallery',
          ),
          style: FilledButton.styleFrom(
            backgroundColor: forestInk,
            foregroundColor: linen,
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      ),
    );
  }

  Widget _buildImportProgressBanner() {
    final pct = _importTotal == 0 ? 0.0 : _importProgress / _importTotal;
    return Container(
      width: double.infinity,
      color: forestInk.withValues(alpha: 0.08),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.import_export, color: forestInk, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Importing item $_importProgress of $_importTotal',
                  style: TextStyle(
                    color: forestInk,
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: pct,
            backgroundColor: forestInk.withValues(alpha: 0.2),
            color: forestInk,
            minHeight: 6,
          ),
        ],
      ),
    );
  }

  Widget _buildFolders() {
    return SizedBox(
      height: 104,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        children: [
          for (final folder in _folders)
            GestureDetector(
              onTap: _savingAll ? null : () => setState(() => _folder = folder),
              child: Container(
                width: 108,
                margin: const EdgeInsets.only(right: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color:
                      _folder == folder
                          ? forestInk
                          : forestInk.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      _folder == folder
                          ? Icons.folder_open_rounded
                          : Icons.folder_rounded,
                      size: 30,
                      color: _folder == folder ? linen : forestInk,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      folder,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _folder == folder ? linen : forestInk,
                      ),
                    ),
                    Text(
                      '${_inFolder(folder).length}',
                      style: TextStyle(
                        fontSize: 11,
                        color: (_folder == folder ? linen : forestInk)
                            .withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildGrid(List<Map<String, dynamic>> items) {
    return GridView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: items.length,
      itemBuilder: (_, index) {
        final item = items[index];
        final imageProvider = StorageService.imageProviderForPath(
          item['imagePath']?.toString() ?? '',
        );
        return GestureDetector(
          onTap: () => _openItem(item),
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: forestInk.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: softSage.withValues(alpha: 0.2)),
            ),
            child:
                imageProvider == null
                    ? Icon(Icons.broken_image_outlined, color: forestInk)
                    : Image(image: imageProvider, fit: BoxFit.contain),
          ),
        );
      },
    );
  }

  Widget _buildEmpty() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(40),
      children: [
        Icon(Icons.folder_off_rounded, size: 56, color: softSage),
        const SizedBox(height: 16),
        Text(
          'No uploads yet',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: forestInk,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Upload a wardrobe item and it will appear here.',
          textAlign: TextAlign.center,
          style: TextStyle(color: forestInk.withValues(alpha: 0.5)),
        ),
      ],
    );
  }
}
