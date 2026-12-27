import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;

import '../utils/constants.dart';
import '../services/local_db.dart';
import '../services/storage_service.dart';
import '../widgets/app_drawer.dart';
import 'profile_tab.dart';
import 'wardrobe_pages.dart';
import 'weather_scaffold.dart';

class GalleryPage extends StatefulWidget {
  const GalleryPage({super.key});

  @override
  State<GalleryPage> createState() => _GalleryPageState();
}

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

    return WeatherScaffold(
      title: 'Gallery',
      actions: [
        IconButton(
            tooltip: 'Import wardrobe photos',
            onPressed: _isImporting ? null : _showImportOptions,
            icon: const Icon(Icons.add_photo_alternate_rounded),
          ),
      ],
      showWeather: true,
      drawer: const AppDrawer(),
      body: _loading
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
