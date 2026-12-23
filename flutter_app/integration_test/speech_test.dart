import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:imagine_by_lai/data/speech.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('native speech engine completes a short prompt and stops', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: Text('Speech verification'))),
      ),
    );
    final speech = NativeSpeech();
    try {
      await speech
          .say('Imagine a kind dragon.', slow: true)
          .timeout(const Duration(seconds: 30));
      await speech.stop().timeout(const Duration(seconds: 5));
      expect(true, isTrue);
    } finally {
      await speech.stop();
    }
  });
}
