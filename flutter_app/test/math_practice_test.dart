import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imagine_by_lai/data/mobile_api.dart';
import 'package:imagine_by_lai/features/math/math_practice_screen.dart';
import 'support/memory_store.dart';

class MathFixture extends MobileApi {
  MathFixture() : super(Uri.parse('https://app.example'));
  final receipts = <Map<String, dynamic>>[];
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    if (method == 'GET') {
      return {
        'settings': {
          'operations': ['fractions'],
          'maxNumber': 10,
          'denominators': [2],
          'minuteStep': 15,
          'recognitionMax': 10,
        },
      };
    }
    receipts.add(Map.of(body!));
    return {'success': true};
  }
}

void main() {
  testWidgets('shows fractions and saves the exact native problem state', (
    tester,
  ) async {
    final api = MathFixture();
    addTearDown(api.close);
    await tester.pumpWidget(
      MaterialApp(
        home: MathPracticeScreen(
          api: api,
          childId: 2,
          childName: 'Lai',
          practiceStore: MemoryStore(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('What fraction is shaded?'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('1/2'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('1/2'));
    await tester.pumpAndSettle();
    expect(api.receipts.single['problemState'], {
      'numerator': 1,
      'denominator': 2,
    });
    expect(api.receipts.single['givenAnswer'], '1/2');
    expect(api.receipts.single['childId'], 2);
    await tester.scrollUntilVisible(
      find.text('Next problem'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Next problem'));
    await tester.pumpAndSettle();
    expect(find.text('Problem 2 of 10'), findsOneWidget);
  });
}
