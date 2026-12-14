import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../../utils/constants.dart';
import '../services/item_image_analyzer.dart';
import '../services/local_db.dart';
import '../services/storage_service.dart';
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

  final Map<String, List<String>> _categoryMap = {
    'Tops': ['T-shirt', 'Hoodie', 'Activewear', 'Other'],
    'Bottoms': ['Skirts', 'Trouser', 'Shorts', 'Jeans', 'Activewear', 'Other'],
    'Dresses': ['Dress', 'Gown', 'Other'],
    'Outerwear': ['Coats', 'Jackets', 'Capes', 'Other'],
    'Underwear & Nightwear': ['Underwear', 'Nightwear'],
    'Accessories': ['Ties', 'Scarves', 'Gloves', 'Socks', 'Other'],
    'Footwear': ['Flats', 'Sandals', 'Boots', 'Sport Shoes', 'Other'],
    'Bag': ['Handbag', 'Backpack', 'Shoulder Bag', 'Crossbody', 'Clutch', 'Tote', 'Other'],
  };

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
  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _initializeImage();
    if (widget.existingItem != null) {
      _initializeExistingItem();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _colorController.dispose();
    _tagController.dispose();
    super.dispose();
  }

  void _initializeImage() {
    if (widget.existingItem != null &&
        widget.existingItem!['imagePath'] != null) {
      _existingImagePath = widget.existingItem!['imagePath'];
    }

    if (widget.imageFile != null || widget.imageBytes != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _processInitialImage();
      });
    }
  }

  Future<void> _processInitialImage() async {
    try {
      final bytes =
          widget.imageBytes ??
          await widget.imageFile!.readAsBytes();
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

  Future<void> _autoFillMetadata(
    Uint8List bytes, {
    String? filePath,
  }) async {
    String? detectedColor;
    ItemCategorySuggestion? detectedCategory;

    try {
      detectedColor = await ItemImageAnalyzer.detectColor(bytes);
    } catch (error, stackTrace) {
      debugPrint('Could not detect the item color: $error\n$stackTrace');
    }

    try {
      detectedCategory = await ItemImageAnalyzer.detectCategory(filePath);
    } catch (error, stackTrace) {
      debugPrint('Could not detect the item category: $error\n$stackTrace');
    }

    if (!mounted) return;
    setState(() {
      if (detectedColor != null && _colors.isEmpty) {
        _colors.add(detectedColor);
      }
      if (detectedCategory != null && _selectedMainCategory == null) {
        _selectedMainCategory = detectedCategory.mainCategory;
        _selectedSubCategory = detectedCategory.category;
      }
      _isProcessingImage = false;
    });

    if (detectedCategory == null) {
      _showInfoSnackbar(
        detectedColor == null
            ? 'Could not detect item details automatically. Enter them manually.'
            : 'Color detected. Please select the item category.',
      );
    } else {
      final colorText = detectedColor == null ? '' : '$detectedColor, ';
      _showSuccessSnackbar(
        'Detected $colorText${detectedCategory.category}. Review the suggestions.',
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
          decoration: const BoxDecoration(
            color: Colors.white,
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
                leading: const Icon(Icons.photo_library, color: Color(0xFF6E5A3F)),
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
      final tmpPath = '${dir.path}/tmp_manual_${DateTime.now().millisecondsSinceEpoch}.png';
      await File(tmpPath).writeAsBytes(_currentImageBytes!);
      fileToEdit = File(tmpPath);
    }

    // Still no image — ask user to pick one from gallery first
    if (fileToEdit == null) {
      _showErrorSnackbar('Please add an image first before using the manual remover.');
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
      debugPrint('Could not process the selected item image: $error\n$stackTrace');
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
        !_tags.any((existing) => existing.toLowerCase() == trimmedTag.toLowerCase())) {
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

    // Handle image path
    if (_imageChanged) {
      if (_currentImageFile != null) {
        itemData['imagePath'] = _currentImageFile!.path;
      } else if (_currentImageBytes != null) {
        itemData['imagePath'] = '';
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

    String? gallerySaveError;
    try {
      // Move a new photo out of the temporary cache so it does not disappear.
      final path = itemData['imagePath']?.toString() ?? '';
      final isNewPhoto = _imageChanged || widget.existingItem == null;
      if (!widget.isWeb && isNewPhoto && path.isNotEmpty) {
        final saved = await StorageService.saveImage(File(path));
        itemData['imagePath'] = saved.file.path;
        gallerySaveError = saved.galleryResult.error;
      }

      final db = DBHelper.instance;

      if (widget.existingItem != null && widget.existingItem!['id'] != null) {
        itemData['id'] = widget.existingItem!['id'];
        await db.updateItem(itemData);
        wardrobeRefresh.value++;

        if (mounted && gallerySaveError != null) {
          _showInfoSnackbar(
            'Item updated, but its photo was not saved to your phone gallery: $gallerySaveError',
          );
        } else if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Item updated successfully!'),
              backgroundColor: Colors.green,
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
        if (gallerySaveError == null) {
          _showSuccessSnackbar('Item saved successfully!');
        } else {
          _showInfoSnackbar(
            'Item saved, but its photo was not saved to your phone gallery: $gallerySaveError',
          );
        }
        await Future.delayed(const Duration(milliseconds: 800));

        if (!mounted) return;
        // Go back and tell the caller an item was saved (so the profile reloads)
        Navigator.pop(context, true);
      }
    } catch (e) {
      debugPrint('Error saving item: $e');
      _showErrorSnackbar('Error saving item: ${e.toString()}');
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
        backgroundColor: Colors.red,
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
        backgroundColor: Colors.green,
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
    return Scaffold(
      backgroundColor: Color(0xFFF4EAE0),
      appBar: AppBar(
        title: Text(
          widget.existingItem != null ? 'Edit Item' : 'Add New Item',
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        centerTitle: true,
        backgroundColor: Color(0xFF4F2D20),
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            // ── Image Section ──────────────────────────────────────────────
            Container(
              width: double.infinity,
              color: Colors.white,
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
                                      color: Colors.black.withValues(alpha: 0.2),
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
                ],
              ),
            ),

            const SizedBox(height: 8),

            // ── Form Section ───────────────────────────────────────────────
            Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                color: Colors.white,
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
                    items: _categoryMap.keys.map((mainCat) {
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
                      items: _categoryMap[_selectedMainCategory]!.map((sub) {
                        return DropdownMenuItem(
                          value: sub,
                          child: Text(sub),
                        );
                      }).toList(),
                      onChanged: (value) =>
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
                    items: _seasons.map((season) {
                      return DropdownMenuItem(
                        value: season,
                        child: Text(season),
                      );
                    }).toList(),
                    onChanged: (value) =>
                        setState(() => _selectedSeason = value),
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
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: Color(0xFF6E5A3F)),
            SizedBox(height: 10),
            Text(
              'Analyzing item…',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ],
        ),
      );
    }
    if (_currentImageFile != null) {
      return SizedBox.expand(
        child: Image.file(_currentImageFile!, fit: BoxFit.contain),
      );
    } else if (_currentImageBytes != null) {
      return SizedBox.expand(
        child: Image.memory(_currentImageBytes!, fit: BoxFit.contain),
      );
    } else if (_existingImagePath != null && _existingImagePath!.isNotEmpty) {
      return SizedBox.expand(
        child: Image.file(File(_existingImagePath!), fit: BoxFit.contain),
      );
    } else {
      return const Center(
        child: Icon(Icons.add_a_photo, size: 64, color: Colors.grey),
      );
    }
  }

  Widget _buildSectionTitle(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, color: Color(0xFF6E5A3F), size: 24),
        const SizedBox(width: 12),
        Text(
          title,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.black87,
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
            prefixIcon: Icon(icon, color: Color(0xFF6E5A3F)),
            suffixIcon: suffixIcon != null ? Icon(suffixIcon) : null,
            prefixText: prefix,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: Colors.grey[300]!),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: Colors.grey[300]!),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: const BorderSide(color: Color(0xFF6E5A3F), width: 2),
            ),
            filled: true,
            fillColor: Colors.grey[50],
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
            prefixIcon: Icon(icon, color: Color(0xFF6E5A3F)),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: Colors.grey[300]!),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: Colors.grey[300]!),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: const BorderSide(color: Color(0xFF6E5A3F), width: 2),
            ),
            filled: true,
            fillColor: Colors.grey[50],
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
            prefixIcon: Icon(icon, color: Color(0xFF6E5A3F)),
            suffixIcon: IconButton(
              icon: const Icon(Icons.add, color: Color(0xFF6E5A3F)),
              onPressed: () => onSubmitted(controller.text),
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: Colors.grey[300]!),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: Colors.grey[300]!),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: const BorderSide(color: Color(0xFF6E5A3F), width: 2),
            ),
            filled: true,
            fillColor: Colors.grey[50],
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
          children: items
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
        style: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 16,
          color: Colors.black87,
        ),
        children: required
            ? [
                const TextSpan(
                  text: ' *',
                  style: TextStyle(color: Colors.red),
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
              side: const BorderSide(color: Colors.grey),
            ),
            child: const Text(
              'Cancel',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Colors.grey,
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
              gradient: const LinearGradient(
                colors: [Color(0xFF6E5A3F), Colors.orange],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Color(0xFF6E5A3F).withValues(alpha: 0.3),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ElevatedButton(
              onPressed: _isProcessingImage ? null : _saveItem,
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
                  const Icon(Icons.save, color: Colors.white),
                  const SizedBox(width: 8),
                  Text(
                    widget.existingItem != null ? 'Update Item' : 'Save Item',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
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
      backgroundColor: Color(0xFFF4EAE0),
      body: CustomScrollView(
        slivers: [
          // Custom App Bar with Image
          SliverAppBar(
            expandedHeight: 600,
            pinned: true,
            backgroundColor: Color(0xFF4F2D20),
            foregroundColor: Colors.white,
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
                  backgroundColor: Colors.white.withValues(alpha: 0.9),
                  child: IconButton(
                    icon: const Icon(Icons.edit, color: Color(0xff1c1c1c)),
                    onPressed: () => _navigateToEdit(context),
                  ),
                ),
              ),
            ],
          ),

          // Content Section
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
            isWeb
                ? imageBytes != null
                    ? Image.memory(
                      imageBytes!,
                      fit: BoxFit.contain,
                      width: double.infinity,
                    )
                    : _buildPlaceholderImage()
                : imageFile != null
                ? Image.file(
                  imageFile!,
                  fit: BoxFit.contain,
                  width: double.infinity,
                )
                : _buildPlaceholderImage(),
      ),
    );
  }

  Widget _buildPlaceholderImage() {
    return Container(
      color: Colors.grey[200],
      child: const Center(
        child: Icon(Icons.image_outlined, size: 80, color: Colors.grey),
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
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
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
            color: Colors.grey[600],
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'RM ${item['price'] ?? '0'}',
          style: const TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.bold,
            color: Color(0xff1c1c1c),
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
            Icon(Icons.palette, size: 20, color: Colors.grey[600]),
            const SizedBox(width: 8),
            Text(
              'Colors',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.grey[800],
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
                        color: Colors.indigo[50],
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.indigo[200]!),
                      ),
                      child: Text(
                        color,
                        style: TextStyle(
                          color: Colors.indigo[700],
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
            Icon(Icons.local_offer, size: 20, color: Colors.grey[600]),
            const SizedBox(width: 8),
            Text(
              'Tags',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.grey[800],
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
                        color: Colors.teal[50],
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.teal[200]!),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.tag, size: 14, color: Colors.teal[600]),
                          const SizedBox(width: 4),
                          Text(
                            tag,
                            style: TextStyle(
                              color: Colors.teal[700],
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
          Icon(Icons.calendar_month_outlined, size: 20, color: Colors.grey[600]),
          const SizedBox(width: 8),
          Text(
            'Season',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.grey[800],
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
        gradient: const LinearGradient(
          colors: [Colors.red, Colors.redAccent],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.red.withValues(alpha: 0.15),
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
                  backgroundColor: Colors.red,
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
              backgroundColor: Colors.red,
            ),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to delete item: $e'),
              backgroundColor: Colors.red,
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
  int _saveProgress = 0;

  @override
  void initState() {
    super.initState();
    wardrobeRefresh.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    wardrobeRefresh.removeListener(_load);
    super.dispose();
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
    final categories = _items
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
      MaterialPageRoute(builder: (_) => ItemDetailPage(item: item)),
    );
    wardrobeRefresh.value++;
  }

  Future<void> _saveAllToPhoneGallery() async {
    if (_savingAll || _items.isEmpty) return;
    setState(() {
      _savingAll = true;
      _saveProgress = 0;
    });

    final permissionGranted =
        await StorageService.requestGalleryPermission();
    if (!mounted) return;
    if (!permissionGranted) {
      setState(() => _savingAll = false);
      _showGalleryMessage(
        'Allow photo access to save images to your phone gallery.',
        isError: true,
      );
      return;
    }

    var savedCount = 0;
    var failedCount = 0;
    String? firstError;
    for (var index = 0; index < _items.length; index++) {
      final path = _items[index]['imagePath']?.toString() ?? '';
      final result = await StorageService.saveToPhoneGallery(File(path));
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
      _showGalleryMessage(
        '$savedCount ${savedCount == 1 ? 'image' : 'images'} saved to ${StorageService.albumName}.',
      );
    } else {
      final errorDetails = firstError == null ? '' : ' $firstError';
      _showGalleryMessage(
        '$savedCount saved; $failedCount could not be saved.$errorDetails',
        isError: true,
      );
    }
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
      appBar: AppBar(
        backgroundColor: linen,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: Text(
          'Gallery',
          style: TextStyle(color: forestInk, fontWeight: FontWeight.w700, fontSize: 28),
        ),
        actions: [
          IconButton(
            tooltip: 'Upload item',
            onPressed: () => showAddItemOptions(context),
            icon: Icon(Icons.add_photo_alternate_rounded, color: forestInk),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: forestInk))
          : Column(
              children: [
                _buildFolders(),
                _buildSaveAllButton(),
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
          onPressed: _items.isEmpty || _savingAll
              ? null
              : _saveAllToPhoneGallery,
          icon: _savingAll
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.download_for_offline_outlined),
          label: Text(
            _savingAll
                ? 'Saving $_saveProgress of ${_items.length}…'
                : 'Save all images to phone gallery',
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

  Widget _buildFolders() {
    return SizedBox(
      height: 104,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        children: [
          for (final folder in _folders)
            GestureDetector(
              onTap: () => setState(() => _folder = folder),
              child: Container(
                width: 108,
                margin: const EdgeInsets.only(right: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _folder == folder ? forestInk : forestInk.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      _folder == folder ? Icons.folder_open_rounded : Icons.folder_rounded,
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
                        color: (_folder == folder ? linen : forestInk).withValues(alpha: 0.7),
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
        return GestureDetector(
          onTap: () => _openItem(item),
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: forestInk.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: softSage.withValues(alpha: 0.2)),
            ),
            child: Image.file(
              File(item['imagePath'].toString()),
              fit: BoxFit.contain,
              cacheWidth: 400,
            ),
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
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: forestInk),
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