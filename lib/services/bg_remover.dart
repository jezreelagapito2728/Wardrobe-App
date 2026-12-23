import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

class BgRemover {
  /// Removes the background from an image at [inputPath] and saves as a PNG
  /// with a transparent background using local processing only.
  static Future<String?> process(String inputPath) async {
    try {
      final bytes = await File(inputPath).readAsBytes();
      final resultBytes = await processBytes(bytes);
      if (resultBytes == null) return null;

      final dir = await getApplicationDocumentsDirectory();
      final fileName = 'item_${DateTime.now().millisecondsSinceEpoch}.png';
      final outPath = p.join(dir.path, fileName);
      await File(outPath).writeAsBytes(resultBytes);
      return outPath;
    } catch (e) {
      debugPrint('BgRemover.process error: $e');
      return null;
    }
  }

  /// Removes the background from image bytes locally.
  static Future<Uint8List?> processBytes(Uint8List bytes) async {
    return compute(_localProcessBytes, bytes);
  }

  /// Flood-fill background removal works entirely on the device.
  static Future<Uint8List?> _localProcessBytes(Uint8List bytes) async {
    try {
      img.Image? image = img.decodeImage(bytes);
      if (image == null) return null;

      // Ensure the image has an alpha channel
      if (image.numChannels < 4) {
        image = image.convert(numChannels: 4);
      }

      final w = image.width;
      final h = image.height;

      // Sample connected background regions from points around the image edge.
      final edgeSamples = <List<int>>[
        [0, 0],
        [w - 1, 0],
        [0, h - 1],
        [w - 1, h - 1],
        [w ~/ 2, 0],
        [w ~/ 2, h - 1],
        [0, h ~/ 2],
        [w - 1, h ~/ 2],
        [w ~/ 4, 0],
        [w * 3 ~/ 4, 0],
        [w ~/ 4, h - 1],
        [w * 3 ~/ 4, h - 1],
        [0, h ~/ 4],
        [0, h * 3 ~/ 4],
        [w - 1, h ~/ 4],
        [w - 1, h * 3 ~/ 4],
      ];

      final visited = Uint8List(w * h);
      const tolerance = 60;
      final visitedSeeds = <int>{};
      for (final point in edgeSamples) {
        final seed = point[1] * w + point[0];
        if (visitedSeeds.add(seed)) {
          _floodFill(image, visited, point[0], point[1], tolerance);
        }
      }

      return Uint8List.fromList(img.encodePng(image));
    } catch (e) {
      debugPrint('Local BgRemover error: $e');
      return null;
    }
  }

  static void _floodFill(
    img.Image image,
    Uint8List visited,
    int startX,
    int startY,
    int tolerance,
  ) {
    final w = image.width;
    final h = image.height;
    final seedPixel = image.getPixel(startX, startY);
    if (seedPixel.a < 255) return;

    final bgR = seedPixel.r.toInt();
    final bgG = seedPixel.g.toInt();
    final bgB = seedPixel.b.toInt();
    final stack = <int>[];

    void addIfBackground(int index) {
      if (visited[index] == 1) return;
      final x = index % w;
      final y = index ~/ w;
      final pixel = image.getPixel(x, y);
      if ((pixel.r.toInt() - bgR).abs() <= tolerance &&
          (pixel.g.toInt() - bgG).abs() <= tolerance &&
          (pixel.b.toInt() - bgB).abs() <= tolerance) {
        visited[index] = 1;
        stack.add(index);
      }
    }

    addIfBackground(startY * w + startX);
    while (stack.isNotEmpty) {
      final idx = stack.removeLast();
      final x = idx % w;
      final y = idx ~/ w;

      image.setPixelRgba(x, y, 0, 0, 0, 0);
      if (x > 0) addIfBackground(idx - 1);
      if (x < w - 1) addIfBackground(idx + 1);
      if (y > 0) addIfBackground(idx - w);
      if (y < h - 1) addIfBackground(idx + w);
    }
  }
}