import 'dart:typed_data';

import 'package:closet_mate/services/bg_remover.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  test('removes connected edge background and keeps the foreground', () async {
    final image = img.Image(width: 8, height: 8, numChannels: 4);
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        image.setPixelRgba(x, y, 255, 255, 255, 255);
      }
    }
    for (var y = 2; y < 6; y++) {
      for (var x = 2; x < 6; x++) {
        image.setPixelRgba(x, y, 220, 20, 20, 255);
      }
    }

    final bytes = Uint8List.fromList(img.encodePng(image));
    final resultBytes = await BgRemover.processBytes(bytes);

    expect(resultBytes, isNotNull);
    final result = img.decodeImage(resultBytes!);
    expect(result, isNotNull);
    expect(result!.getPixel(0, 0).a.toInt(), 0);
    expect(result.getPixel(3, 3).a.toInt(), 255);
  });
}
