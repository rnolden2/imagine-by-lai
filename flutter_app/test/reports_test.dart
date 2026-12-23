import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imagine_by_lai/data/mobile_api.dart';
import 'package:imagine_by_lai/features/parent/reports_screen.dart';

class ReportApi extends MobileApi {
  ReportApi() : super(Uri.parse('https://app.example'));
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async => {
    'practice': {
      'mathStats': [
        {
          'child_name': 'Sam',
          'started_at': '2026-01-01T12:00:00Z',
          'total': 1300,
          'correct': 1200,
        },
      ],
      'spellingStats': [],
      'mathAttemptCount': 1300,
      'spellingAttemptCount': 0,
    },
    'kitchen': {
      'evidenceTruncated': true,
      'profiles': [
        {
          'name': 'Sam',
          'grade': 'K',
          'points': 30,
          'progress': [],
          'words': [],
          'sessions': [],
        },
      ],
    },
  };
}

void main() {
  testWidgets('reports show full counts, empty states and history bounds', (
    tester,
  ) async {
    final api = ReportApi();
    addTearDown(api.close);
    await tester.pumpWidget(MaterialApp(home: ReportsScreen(api: api)));
    await tester.pumpAndSettle();
    expect(
      find.text('1300 recorded attempts across all history'),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.textContaining('1200 correct out of 1300'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('1200 correct out of 1300'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('No recorded practice yet.'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('No recorded practice yet.'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('5,000 attempts'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('5,000 attempts'), findsOneWidget);
  });
}
