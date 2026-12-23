import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:imagine_by_lai/features/math/curriculum.dart';

void main() {
  test(
    'all seven generators produce distinct choices and valid states matching server fixtures',
    () {
      final fixtures =
          jsonDecode(
                File('test/fixtures/math-contracts.json').readAsStringSync(),
              )
              as List;
      int index = 0;
      for (final op in curriculumOperations) {
        final settings = CurriculumSettings.fromJson({
          'operations': [op],
          'maxNumber': 1000,
          'denominators': [2, 3, 4, 6, 8, 12],
          'minuteStep': 5,
          'recognitionMax': 20,
        });
        final random = Random(42);
        for (var i = 0; i < 20; i++) {
          final p = CurriculumProblem.generate(settings, random);
          expect(p.choices.toSet().length, p.choices.length);
          expect(p.choices, contains(p.answer));
          expect(p.operation, op);
          final fixture = fixtures[index++] as Map<String, dynamic>;
          expect(p.state, fixture['problemState']);
          expect(p.answer, fixture['givenAnswer']);
          expect(p.operation, fixture['operation']);
        }
      }
      expect(index, fixtures.length);
    },
  );
  test('honors restricted fractions, clock intervals, and counting range', () {
    for (final op in ['fractions', 'time', 'number-recognition']) {
      final settings = CurriculumSettings.fromJson({
        'operations': [op],
        'maxNumber': 10,
        'denominators': [2],
        'minuteStep': 30,
        'recognitionMax': 2,
      });
      for (var i = 0; i < 100; i++) {
        final p = CurriculumProblem.generate(settings, Random(i));
        if (op == 'fractions') {
          expect(p.state, {'numerator': 1, 'denominator': 2});
        }
        if (op == 'time') expect(p.state['minute']! % 30, 0);
        if (op == 'number-recognition') {
          expect([1, 2], contains(p.state['number']));
        }
      }
    }
  });
}
