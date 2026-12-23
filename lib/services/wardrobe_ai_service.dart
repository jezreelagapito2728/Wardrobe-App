import 'dart:convert';
import 'dart:typed_data';

import 'package:closet_mate/utils/wardrobe_categories.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;

import 'storage_service.dart';

class WardrobeItemAnalysis {
  final String itemName;
  final String mainCategory;
  final String subCategory;
  final List<String> colors;

  const WardrobeItemAnalysis({
    required this.itemName,
    required this.mainCategory,
    required this.subCategory,
    required this.colors,
  });
}

class WardrobeRecommendation {
  final String message;
  final List<int> itemIds;

  const WardrobeRecommendation({required this.message, required this.itemIds});
}

class WardrobeAiService {
  static final _endpoint = Uri.https(
    'api.groq.com',
    '/openai/v1/chat/completions',
  );

  static Future<String> reply({
    required List<Map<String, String>> conversation,
    required String wardrobeSummary,
  }) async {
    final response = await _complete(
      conversation: conversation
          .map((message) => Map<String, dynamic>.from(message))
          .toList(),
      systemPrompt:
          'You are a friendly, practical wardrobe stylist. Give a concise and '
          'useful answer in plain text. Use simple sentences only. Do not use '
          'Markdown, bullet points, tables, asterisks, pipes, headings, or '
          'horizontal rules. Do not claim to see photos. '
          'Wardrobe details: $wardrobeSummary',
      maxTokens: 320,
    );
    final cleaned = cleanResponse(response);
    if (cleaned.isEmpty) {
      throw const FormatException('The AI service returned an empty response.');
    }
    return cleaned;
  }

  static Future<WardrobeItemAnalysis> analyzeItemImage(
    Uint8List imageBytes,
  ) async {
    final response = await _complete(
      conversation: [
        {
          'role': 'user',
          'content': [
            {
              'type': 'text',
              'text':
                  'Identify the clothing or accessory in this photo. Return a '
                  'JSON object with exactly these fields: "itemName" (short '
                  'name), "mainCategory" (one exact key), "subCategory" (one '
                  'exact option under that key), and "colors" (an array of up '
                  'to 3 visible color names). If uncertain, choose the closest '
                  'matching "Other" option. Use only these categories: '
                  '${jsonEncode(wardrobeCategoryOptions)}',
            },
            {
              'type': 'image_url',
              'image_url': {'url': StorageService.encodeLocalImage(imageBytes)},
            },
          ],
        },
      ],
      systemPrompt:
          'You are an accurate clothing catalog assistant. Classify only what '
          'is visible in the image. Never guess a brand. Return valid JSON only.',
      modelOverride: _visionModel,
      jsonMode: true,
      maxTokens: 320,
      temperature: 0.1,
    );

    final decoded = jsonDecode(_extractJsonObject(response));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('The AI returned invalid item details.');
    }

    final mainCategory = _matchOption(
      wardrobeCategoryOptions.keys,
      decoded['mainCategory']?.toString(),
    );
    if (mainCategory == null) {
      throw const FormatException('The AI could not identify a main category.');
    }
    final subCategory = _matchOption(
      wardrobeCategoryOptions[mainCategory]!,
      decoded['subCategory']?.toString(),
    );
    if (subCategory == null) {
      throw const FormatException('The AI could not identify a subcategory.');
    }

    final rawColors = decoded['colors'];
    final colors = (rawColors is List
            ? rawColors
            : rawColors is String
            ? rawColors.split(',')
            : const [])
        .map((value) => value.toString().trim())
        .where(
          (color) =>
              color.isNotEmpty &&
              !{'unknown', 'none', 'n/a'}.contains(color.toLowerCase()),
        )
        .toSet()
        .take(3)
        .toList();

    return WardrobeItemAnalysis(
      itemName: decoded['itemName']?.toString().trim() ?? '',
      mainCategory: mainCategory,
      subCategory: subCategory,
      colors: colors,
    );
  }

  static Future<WardrobeRecommendation> recommendOutfit({
    required List<Map<String, dynamic>> items,
    required String occasion,
  }) async {
    final availableItems = <Map<String, dynamic>>[];
    final allowedIds = <int>{};
    for (final item in items) {
      final id = int.tryParse(item['id']?.toString() ?? '');
      if (id == null) continue;
      allowedIds.add(id);
      availableItems.add({
        'id': id,
        'brand': item['brand']?.toString() ?? '',
        'mainCategory': item['mainCategory']?.toString() ?? '',
        'category': item['category']?.toString() ?? '',
        'colors': item['colors']?.toString() ?? '',
      });
    }

    if (availableItems.isEmpty) {
      throw const FormatException('There are no saved items to recommend.');
    }

    final response = await _complete(
      conversation: [
        {
          'role': 'user',
          'content':
              'Suggest one outfit for this occasion: ${occasion.trim().isEmpty ? 'everyday wear' : occasion.trim()}.\n'
              'Choose only from these saved wardrobe items: '
              '${jsonEncode(availableItems)}\n'
              'Return a JSON object with exactly two fields: "message", a '
              'brief plain-text explanation, and "itemIds", an array of 2 to 5 '
              'selected item IDs. Choose only IDs from the provided items. '
              'Return no Markdown or extra fields.',
        },
      ],
      systemPrompt:
          'You are a practical wardrobe stylist. Build a wearable outfit using '
          'only the item records supplied by the user. You cannot see the '
          'photos; use the item descriptions and colors. Return valid JSON only.',
      jsonMode: true,
      maxTokens: 500,
    );

    final decoded = jsonDecode(_extractJsonObject(response));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException(
        'The AI service returned an invalid outfit recommendation.',
      );
    }

    final message = cleanResponse(decoded['message']?.toString() ?? '');
    final rawIds = decoded['itemIds'];
    final itemIds = rawIds is List
        ? rawIds
              .map((value) => int.tryParse(value.toString()))
              .whereType<int>()
              .where(allowedIds.contains)
              .toSet()
              .take(5)
              .toList()
        : <int>[];
    if (message.isEmpty || itemIds.isEmpty) {
      throw const FormatException(
        'The AI service could not select saved wardrobe items.',
      );
    }

    return WardrobeRecommendation(message: message, itemIds: itemIds);
  }

  static String cleanResponse(String response) {
    final lines = response
        .replaceAll(RegExp(r'```[^\n]*'), '')
        .replaceAll('\r\n', '\n')
        .split('\n')
        .map((line) {
          var cleaned = line.trim();
          if (RegExp(r'^[-_=|—–\s]{3,}$').hasMatch(cleaned)) return '';
          cleaned = cleaned.replaceAll(RegExp(r'[|*_`~]'), '').trim();
          cleaned = cleaned.replaceFirst(RegExp(r'^#{1,6}\s*'), '');
          cleaned = cleaned.replaceFirst(
            RegExp(r'^(?:[-*+]\s+|\d+[.)]\s+)'),
            '',
          );
          return cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();
        })
        .where((line) => line.isNotEmpty)
        .toList();
    return lines.join('\n').trim();
  }

  static String _extractJsonObject(String response) {
    final start = response.indexOf('{');
    final end = response.lastIndexOf('}');
    if (start < 0 || end <= start) {
      throw const FormatException(
        'The AI service returned an invalid outfit recommendation.',
      );
    }
    return response.substring(start, end + 1);
  }

  static String? _matchOption(Iterable<String> options, String? candidate) {
    if (candidate == null) return null;
    final normalized = candidate.trim().toLowerCase();
    for (final option in options) {
      if (option.toLowerCase() == normalized) return option;
    }
    return null;
  }

  static String get _visionModel {
    final configured =
        dotenv.isInitialized ? dotenv.env['GROQ_VISION_MODEL']?.trim() : null;
    return configured == null || configured.isEmpty
        ? 'qwen/qwen3.8-27b'
        : configured;
  }

  static Future<String> _complete({
    required List<Map<String, dynamic>> conversation,
    required String systemPrompt,
    bool jsonMode = false,
    int maxTokens = 700,
    double temperature = 0.7,
    String? modelOverride,
  }) async {
    final apiKey =
        dotenv.isInitialized ? dotenv.env['GROQ_API_KEY']?.trim() ?? '' : '';
    if (apiKey.isEmpty) {
      throw StateError(
        'AI chat is not configured. Add GROQ_API_KEY=your-key to the project '
        '.env file, then restart the app.',
      );
    }

    final model =
        dotenv.isInitialized ? dotenv.env['GROQ_MODEL']?.trim() : null;
    final request = <String, dynamic>{
      'model':
          modelOverride ??
          (model == null || model.isEmpty ? 'openai/gpt-oss-20b' : model),
      'messages': [
        {'role': 'system', 'content': systemPrompt},
        ...conversation,
      ],
      'temperature': temperature,
      'max_tokens': maxTokens,
      if (jsonMode) 'response_format': {'type': 'json_object'},
    };

    final response = await http
        .post(
          _endpoint,
          headers: {
            'Authorization': 'Bearer $apiKey',
            'Content-Type': 'application/json',
          },
          body: jsonEncode(request),
        )
        .timeout(const Duration(seconds: 45));

    final payload = jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message =
          payload is Map<String, dynamic> &&
                  payload['error'] is Map<String, dynamic>
              ? (payload['error'] as Map<String, dynamic>)['message']
                    ?.toString()
              : null;
      throw StateError(
        message == null || message.isEmpty
            ? 'The AI service returned status ${response.statusCode}.'
            : 'The AI service returned an error: $message',
      );
    }

    if (payload is! Map<String, dynamic> ||
        payload['choices'] is! List ||
        (payload['choices'] as List).isEmpty) {
      throw const FormatException('The AI service returned an empty response.');
    }

    final choice = (payload['choices'] as List).first;
    if (choice is! Map<String, dynamic> ||
        choice['message'] is! Map<String, dynamic>) {
      throw const FormatException(
        'The AI service returned an invalid response.',
      );
    }

    final content = (choice['message'] as Map<String, dynamic>)['content'];
    if (content is! String || content.trim().isEmpty) {
      throw const FormatException('The AI service returned an empty response.');
    }
    return content.trim();
  }
}
