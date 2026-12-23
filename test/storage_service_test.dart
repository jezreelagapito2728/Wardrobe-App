import 'dart:typed_data';

import 'package:closet_mate/services/storage_service.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('stores and reads local image data URIs', () {
    final bytes = Uint8List.fromList([
      0x89,
      0x50,
      0x4e,
      0x47,
      0x0d,
      0x0a,
      0x1a,
      0x0a,
    ]);

    final imagePath = StorageService.encodeLocalImage(bytes);

    expect(imagePath, startsWith('data:image/png;base64,'));
    expect(StorageService.decodeLocalImage(imagePath), bytes);
    expect(StorageService.hasPhoto({'imagePath': imagePath}), isTrue);
    expect(
      StorageService.imageProviderForPath(imagePath),
      isA<MemoryImage>(),
    );
  });
}
