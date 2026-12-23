import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:gal/gal.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class GallerySaveResult {
  final bool saved;
  final String? error;

  const GallerySaveResult({required this.saved, this.error});
}

class StorageService {
  static const _localImagePrefix = 'data:image/';

  /// Name of the folder (album) created in the phone's Gallery / Photos app.
  static const String albumName = 'Porma';

  static String encodeLocalImage(Uint8List bytes) {
    final mimeType = _imageMimeType(bytes);
    return 'data:$mimeType;base64,${base64Encode(bytes)}';
  }

  static Uint8List? decodeLocalImage(String value) {
    if (!value.startsWith(_localImagePrefix)) return null;
    final payloadStart = value.indexOf(';base64,');
    if (payloadStart < 0) return null;
    try {
      return base64Decode(value.substring(payloadStart + 8));
    } on FormatException {
      return null;
    }
  }

  static ImageProvider<Object>? imageProviderForPath(String path) {
    final bytes = decodeLocalImage(path);
    if (bytes != null) return MemoryImage(bytes);
    if (kIsWeb || path.isEmpty) return null;
    return FileImage(File(path));
  }

  static String _imageMimeType(Uint8List bytes) {
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4e &&
        bytes[3] == 0x47) {
      return 'image/png';
    }
    if (bytes.length >= 3 &&
        bytes[0] == 0xff &&
        bytes[1] == 0xd8 &&
        bytes[2] == 0xff) {
      return 'image/jpeg';
    }
    if (bytes.length >= 6 &&
        bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46) {
      return 'image/gif';
    }
    if (bytes.length >= 12 &&
        String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
        String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
      return 'image/webp';
    }
    return 'image/jpeg';
  }

  /// Permanent private folder for wardrobe photos.
  static Future<Directory> wardrobeFolder() async {
    final docs = await getApplicationDocumentsDirectory();
    return Directory('${docs.path}/wardrobe').create(recursive: true);
  }

  /// Copies a photo out of the temporary cache into the private wardrobe folder.
  static Future<File> saveImage(File imageFile) async {
    final folder = await wardrobeFolder();

    // Keep the real extension so transparent PNGs remain transparent.
    final name = p.basename(imageFile.path);
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : 'jpg';
    final saved =
        imageFile.parent.path == folder.path
            ? imageFile
            : await imageFile.copy(
              p.join(
                folder.path,
                '${DateTime.now().millisecondsSinceEpoch}.$ext',
              ),
            );

    return saved;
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

  static Future<GallerySaveResult> saveToPhoneGallery(
    File imageFile, {
    bool permissionAlreadyGranted = false,
  }) async {
    if (!await imageFile.exists()) {
      return const GallerySaveResult(
        saved: false,
        error: 'The image file could not be found on this device.',
      );
    }

    try {
      if (!permissionAlreadyGranted && !await requestGalleryPermission()) {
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
    if (path.startsWith(_localImagePrefix)) {
      return path.contains(';base64,') &&
          path.length > path.indexOf(';base64,') + 8;
    }
    return !kIsWeb && path.isNotEmpty && File(path).existsSync();
  }
}
