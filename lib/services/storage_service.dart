import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:gal/gal.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class GallerySaveResult {
  final bool saved;
  final String? error;

  const GallerySaveResult({required this.saved, this.error});
}

class ImageSaveResult {
  final File file;
  final GallerySaveResult galleryResult;

  const ImageSaveResult({required this.file, required this.galleryResult});
}

class StorageService {
  /// Name of the folder (album) created in the phone's Gallery / Photos app.
  static const String albumName = 'Wardrobe AI';

  /// Permanent private folder for wardrobe photos.
  static Future<Directory> wardrobeFolder() async {
    final docs = await getApplicationDocumentsDirectory();
    return Directory('${docs.path}/wardrobe').create(recursive: true);
  }

  /// Copies a photo out of the temporary cache into the wardrobe folder,
  /// and also puts a copy in the phone's "Wardrobe AI" album.
  static Future<ImageSaveResult> saveImage(File imageFile) async {
    final folder = await wardrobeFolder();

    // Keep the real extension so transparent PNGs remain transparent.
    final name = p.basename(imageFile.path);
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : 'jpg';
    final saved = imageFile.parent.path == folder.path
        ? imageFile
        : await imageFile.copy(
            p.join(folder.path, '${DateTime.now().millisecondsSinceEpoch}.$ext'),
          );

    return ImageSaveResult(
      file: saved,
      galleryResult: await saveToPhoneGallery(saved),
    );
  }

  static Future<bool> requestGalleryPermission() async {
    try {
      if (await Gal.hasPermission(toAlbum: true)) return true;
      return await Gal.requestPermission(toAlbum: true);
    } on GalException catch (error) {
      debugPrint('Could not request phone gallery permission: $error');
      return false;
    }
  }

  static Future<GallerySaveResult> saveToPhoneGallery(File imageFile) async {
    if (!await imageFile.exists()) {
      return const GallerySaveResult(
        saved: false,
        error: 'The image file could not be found on this device.',
      );
    }

    try {
      if (!await requestGalleryPermission()) {
        return const GallerySaveResult(
          saved: false,
          error: 'Gallery permission was denied.',
        );
      }

      // Gal creates the named album when it does not already exist.
      await Gal.putImage(imageFile.path, album: albumName);
      return const GallerySaveResult(saved: true);
    } on GalException catch (error) {
      debugPrint('Could not save image to the phone gallery: $error');
      return GallerySaveResult(saved: false, error: error.type.message);
    }
  }

  /// True when a wardrobe item has a photo that still exists on this device.
  static bool hasPhoto(Map<String, dynamic> item) {
    final path = item['imagePath']?.toString() ?? '';
    return !kIsWeb && path.isNotEmpty && File(path).existsSync();
  }
}