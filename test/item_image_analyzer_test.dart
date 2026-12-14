import 'dart:typed_data';

import 'package:closet_mate/services/item_image_analyzer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  test('detects the dominant clothing color', () async {
    final image = img.Image(width: 32, height: 32, numChannels: 4);
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        image.setPixelRgba(x, y, 220, 20, 20, 255);
      }
    }

    final bytes = Uint8List.fromList(img.encodePng(image));

    expect(await ItemImageAnalyzer.detectColor(bytes), 'red');
  });

  test('ignores transparent background pixels when detecting color', () async {
    final image = img.Image(width: 32, height: 32, numChannels: 4);
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        image.setPixelRgba(x, y, 255, 0, 0, 0);
      }
    }
    for (var y = 8; y < 24; y++) {
      for (var x = 8; x < 24; x++) {
        image.setPixelRgba(x, y, 20, 20, 220, 255);
      }
    }

    final bytes = Uint8List.fromList(img.encodePng(image));

    expect(await ItemImageAnalyzer.detectColor(bytes), 'blue');
  });
}
