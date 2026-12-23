import 'package:closet_mate/screens/onboarding_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('explains local storage and completes onboarding', (
    tester,
  ) async {
    var completed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: OnboardingPage(
          onComplete: () async {
            completed = true;
          },
        ),
      ),
    );

    expect(
      find.image(const AssetImage('assets/porma_brand.png')),
      findsOneWidget,
    );
    expect(find.text('Local storage and privacy'), findsOneWidget);
    expect(find.textContaining('not in Wardrobe cloud'), findsOneWidget);
    expect(
      find.textContaining('photo is sent to Groq AI'),
      findsOneWidget,
    );

    final continueButton = find.text('Continue to my profile');
    await tester.ensureVisible(continueButton);
    await tester.pumpAndSettle();
    await tester.tap(continueButton);
    await tester.pumpAndSettle();

    expect(completed, isTrue);
  });
}
