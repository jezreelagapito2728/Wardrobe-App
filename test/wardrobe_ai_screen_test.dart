import 'package:closet_mate/screens/utility_pages.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('AI screen switches between chat and outfit recommendations', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: ChatScreen()),
    );

    expect(find.text('Chat with AI'), findsOneWidget);
    expect(find.text('AI Dress Recommendations'), findsOneWidget);

    await tester.tap(find.text('AI Dress Recommendations'));
    await tester.pumpAndSettle();

    expect(find.text('Get an outfit from your wardrobe'), findsOneWidget);
    expect(find.text('Recommend an outfit'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
