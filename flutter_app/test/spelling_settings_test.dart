import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imagine_by_lai/data/mobile_api.dart';
import 'package:imagine_by_lai/features/parent/spelling_settings_screen.dart';

class WordsApi extends MobileApi {
  WordsApi() : super(Uri.parse('https://app.example'));
  final writes = <Map<String, dynamic>>[];
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    if (method != 'GET') {
      writes.add({'method': method, ...?body});
      return {'success': true};
    }
    return {
      'words': [
        {'id': 1, 'word': 'rocket', 'grade': 'K'},
      ],
      'builtInWords': ['cat'],
      'nextOffset': null,
    };
  }
}

void main() {
  testWidgets(
    'adds words for the selected grade and requires removal confirmation',
    (tester) async {
      final api = WordsApi();
      addTearDown(api.close);
      await tester.pumpWidget(
        MaterialApp(
          home: SpellingSettingsScreen(api: api, grade: 'K'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('rocket'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'moon');
      await tester.tap(find.text('Add word'));
      await tester.pumpAndSettle();
      expect(api.writes.single, {
        'method': 'POST',
        'word': 'moon',
        'grade': 'K',
      });
      final remove = find.byTooltip('Remove rocket');
      await tester.scrollUntilVisible(
        remove,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(remove);
      await tester.pumpAndSettle();
      expect(api.writes.length, 1);
      await tester.tap(find.text('Keep word'));
      await tester.pumpAndSettle();
      expect(api.writes.length, 1);
      await tester.tap(remove);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove word'));
      await tester.pumpAndSettle();
      expect(api.writes.last, {'method': 'DELETE', 'id': 1, 'grade': 'K'});
    },
  );
}
