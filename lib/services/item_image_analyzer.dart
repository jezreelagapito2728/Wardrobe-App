import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_image_labeling/google_mlkit_image_labeling.dart';
import 'package:image/image.dart' as img;

class ItemCategorySuggestion {
  final String mainCategory;
  final String category;

  const ItemCategorySuggestion({
    required this.mainCategory,
    required this.category,
  });
}

class ItemImageAnalyzer {
  static Future<String?> detectColor(Uint8List bytes) {
    return compute(_detectDominantColor, bytes);
  }

  static Future<ItemCategorySuggestion?> detectCategory(String? filePath) async {
    if (kIsWeb ||
        filePath == null ||
        filePath.isEmpty ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return null;
    }

    final labeler = ImageLabeler(
      options: ImageLabelerOptions(confidenceThreshold: 0.45),
    );
    try {
      final labels = await labeler.processImage(
        InputImage.fromFilePath(filePath),
      );
      labels.sort((a, b) => b.confidence.compareTo(a.confidence));
      for (final label in labels) {
        final suggestion = _suggestCategory(label.label);
        if (suggestion != null) return suggestion;
      }
      return null;
    } finally {
      await labeler.close();
    }
  }

  static ItemCategorySuggestion? _suggestCategory(String label) {
    final value = label.toLowerCase().replaceAll('_', ' ');

    if (value.contains('dress') || value.contains('gown')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Dresses',
        category: 'Dress',
      );
    }
    if (value.contains('bikini')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Swimwear',
        category: 'Bikini',
      );
    }
    if (value.contains('swim') || value.contains('bathing suit')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Swimwear',
        category: 'Swimsuit',
      );
    }
    if (value.contains('cap')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Accessories',
        category: 'Caps',
      );
    }
    if (value.contains('hat')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Accessories',
        category: 'Hats',
      );
    }
    if (value.contains('necklace')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Accessories',
        category: 'Necklaces',
      );
    }
    if (value.contains('boot')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Footwear',
        category: 'Boots',
      );
    }
    if (value.contains('sandal')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Footwear',
        category: 'Sandals',
      );
    }
    if (value.contains('heel')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Footwear',
        category: 'Heels',
      );
    }
    if (value.contains('loafer')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Footwear',
        category: 'Loafers',
      );
    }
    if (value.contains('shoe') ||
        value.contains('sneaker') ||
        value.contains('sandal') ||
        value.contains('footwear') ||
        value.contains('heel')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Footwear',
        category: 'Sport Shoes',
      );
    }
    if (value.contains('backpack')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Bag',
        category: 'Backpack',
      );
    }
    if (value.contains('handbag') || value.contains('purse')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Bag',
        category: 'Handbag',
      );
    }
    if (value.contains('bag')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Bag',
        category: 'Other',
      );
    }
    if (value.contains('jean') || value.contains('denim')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Bottoms',
        category: 'Jeans',
      );
    }
    if (value.contains('short')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Bottoms',
        category: 'Shorts',
      );
    }
    if (value.contains('skirt')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Bottoms',
        category: 'Skirts',
      );
    }
    if (value.contains('trouser') ||
        value.contains('pants') ||
        value.contains('legging')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Bottoms',
        category: 'Trouser',
      );
    }
    if (value.contains('raincoat') || value.contains('rain jacket')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Outerwear',
        category: 'Rainwear',
      );
    }
    if (value.contains('coat')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Outerwear',
        category: 'Coats',
      );
    }
    if (value.contains('blazer')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Outerwear',
        category: 'Blazers',
      );
    }
    if (value.contains('vest')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Outerwear',
        category: 'Vests',
      );
    }
    if (value.contains('jacket') || value.contains('outerwear')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Outerwear',
        category: 'Jackets',
      );
    }
    if (value.contains('uniform')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Uniforms',
        category: 'Work Uniform',
      );
    }
    if (value.contains('sari')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Traditional Wear',
        category: 'Sari',
      );
    }
    if (value.contains('kimono')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Traditional Wear',
        category: 'Kimono',
      );
    }
    if (value.contains('hoodie') ||
        value.contains('sweater') ||
        value.contains('sweatshirt') ||
        value.contains('cardigan')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Tops',
        category: 'Hoodie',
      );
    }
    if (value.contains('activewear') ||
        value.contains('sportswear') ||
        value.contains('jersey')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Activewear',
        category: 'Sports Top',
      );
    }
    if (value.contains('blouse')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Tops',
        category: 'Blouse',
      );
    }
    if (value == 'shirt' || value.contains('dress shirt')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Tops',
        category: 'Shirt',
      );
    }
    if (value.contains('t-shirt') || value.contains('tee shirt')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Tops',
        category: 'T-shirt',
      );
    }
    if (value.contains('scarf')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Accessories',
        category: 'Scarves',
      );
    }
    if (value.contains('tie')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Accessories',
        category: 'Ties',
      );
    }
    if (value.contains('glove')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Accessories',
        category: 'Gloves',
      );
    }
    if (value.contains('sock')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Accessories',
        category: 'Socks',
      );
    }
    if (value.contains('underwear') || value.contains('lingerie')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Underwear & Nightwear',
        category: 'Underwear',
      );
    }
    if (value.contains('pajama') || value.contains('nightwear')) {
      return const ItemCategorySuggestion(
        mainCategory: 'Underwear & Nightwear',
        category: 'Nightwear',
      );
    }

    return null;
  }
}

String? _detectDominantColor(Uint8List bytes) {
  final image = img.decodeImage(bytes);
  if (image == null) return null;

  final left = image.width ~/ 10;
  final right = image.width - left;
  final top = image.height ~/ 10;
  final bottom = image.height - top;
  final stride = math.max(1, math.max(image.width, image.height) ~/ 180).toInt();
  final counts = <String, int>{};

  for (var y = top; y < bottom; y += stride) {
    for (var x = left; x < right; x += stride) {
      final pixel = image.getPixel(x, y);
      if (pixel.a < 128) continue;

      final name = _colorName(
        pixel.r.toInt(),
        pixel.g.toInt(),
        pixel.b.toInt(),
      );
      counts.update(name, (count) => count + 1, ifAbsent: () => 1);
    }
  }

  if (counts.isEmpty) return null;
  return counts.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
}

String _colorName(int red, int green, int blue) {
  final maxChannel = math.max(red, math.max(green, blue));
  final minChannel = math.min(red, math.min(green, blue));
  final delta = maxChannel - minChannel;
  final brightness = (maxChannel + minChannel) / 2;
  final saturation = maxChannel == 0 ? 0.0 : delta / maxChannel;

  if (brightness < 35) return 'black';
  if (saturation < 0.12) {
    if (brightness > 220) return 'white';
    if (brightness < 105) return 'black';
    return 'gray';
  }
  if (saturation < 0.32 && brightness > 150 && red >= green && green >= blue) {
    return 'beige';
  }

  double hue;
  if (delta == 0) {
    hue = 0;
  } else if (maxChannel == red) {
    hue = 60 * (((green - blue) / delta) % 6);
  } else if (maxChannel == green) {
    hue = 60 * ((blue - red) / delta + 2);
  } else {
    hue = 60 * ((red - green) / delta + 4);
  }
  if (hue < 0) hue += 360;

  if (hue < 15 || hue >= 345) return 'red';
  if (hue < 40) return brightness < 120 ? 'brown' : 'orange';
  if (hue < 68) return 'yellow';
  if (hue < 165) return 'green';
  if (hue < 255) return 'blue';
  if (hue < 300) return 'purple';
  return 'pink';
}
