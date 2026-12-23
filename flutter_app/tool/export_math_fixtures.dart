import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:imagine_by_lai/features/math/curriculum.dart';

void main() {
  final fixtures = <Map<String, dynamic>>[];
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
      fixtures.add({
        'childId': 2,
        'sessionId': 'e1c12a2d-5ebf-4d85-84c8-c135b6998e63',
        'operation': p.operation,
        'problemState': p.state,
        'givenAnswer': p.answer,
      });
    }
  }
  File('test/fixtures/math-contracts.json').writeAsStringSync(
    '${const JsonEncoder.withIndent('  ').convert(fixtures)}\n',
  );
}
