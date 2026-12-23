import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imagine_by_lai/main.dart';

void main() {
  testWidgets('opens space math and shows a hint', (tester) async {
    await tester.pumpWidget(const ImagineApp());
    await tester.tap(find.text('Space Math'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Next stop:'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('A little hint'), 150);
    await tester.tap(find.text('A little hint'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Start at'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('My learning'), findsOneWidget);
  });
  for (final op in MathOperation.values) {
    test('${op.label} has correct answers and unique choices', () {
      final random = Random(42);
      for (var i = 0; i < 500; i++) {
        final p = MathProblem.generate(random, op);
        final expected = switch (op) {
          MathOperation.addition => p.first + p.second,
          MathOperation.subtraction => p.first - p.second,
          MathOperation.multiplication => p.first * p.second,
          MathOperation.division => p.first ~/ p.second,
        };
        expect(p.answer, expected);
        expect(p.choices, contains(p.answer));
        expect(p.choices.toSet().length, 3);
        expect(p.choices.every((n) => n >= 0), isTrue);
        if (op == MathOperation.division) expect(p.first % p.second, 0);
      }
    });
  }
}
