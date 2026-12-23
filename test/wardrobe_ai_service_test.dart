import 'dart:typed_data';

import 'package:closet_mate/services/wardrobe_ai_service.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('uses the .env Groq key for automatic item image analysis', () async {
    dotenv.clean();

    await expectLater(
      WardrobeAiService.analyzeItemImage(Uint8List.fromList([0, 1, 2])),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('.env'),
        ),
      ),
    );
  });

  test('removes Markdown formatting and decorative separators', () {
    final cleaned = WardrobeAiService.cleanResponse(
      '## Outfit\n**Wear** the *blue* shirt.\n\n------\n| - Pair it with jeans. |',
    );

    expect(cleaned, 'Outfit\nWear the blue shirt.\nPair it with jeans.');
    expect(cleaned, isNot(contains(RegExp(r'[*|]'))));
    expect(cleaned, isNot(contains('------')));
  });

  test(
    'explains that the Groq key belongs in .env when it is missing',
    () async {
      dotenv.clean();

      await expectLater(
        WardrobeAiService.reply(
          conversation: const [],
          wardrobeSummary: 'No saved items.',
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            allOf(contains('.env'), isNot(contains('env.json'))),
          ),
        ),
      );
    },
  );
}
