import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imagine_by_lai/data/mobile_api.dart';
import 'package:imagine_by_lai/features/parent/profiles_screen.dart';

class ParentApi extends MobileApi {
  ParentApi() : super(Uri.parse('https://app.example'));
  bool loseResponse = false;
  final writes = <Map<String, dynamic>>[];
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    writes.add({'method': method, ...?body});
    if (loseResponse) throw const ApiException('Connection lost');
    return {
      'profile': {'id': 2},
    };
  }
}

void main() {
  testWidgets(
    'uncertain creation requires checking profiles before another submission',
    (tester) async {
      final api = ParentApi()..loseResponse = true;
      addTearDown(api.close);
      await tester.pumpWidget(MaterialApp(home: ProfileEditor(api: api)));
      await tester.enterText(find.byType(TextFormField).first, 'Sam');
      final save = find.text('Save profile');
      await tester.scrollUntilVisible(
        save,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(api.writes.single['profile'], containsPair('name', 'Sam'));
      expect(find.text('Save profile'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Check profile list'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Check profile list'), findsOneWidget);
    },
  );
  testWidgets(
    'deletion requires explicit confirmation and cancel preserves profile',
    (tester) async {
      final api = ParentApi();
      addTearDown(api.close);
      await tester.pumpWidget(
        MaterialApp(
          home: ProfileEditor(
            api: api,
            profile: {
              'id': 2,
              'name': 'Sam',
              'grade': 'K',
              'gender': 'boy',
              'story_themes': ['space'],
              'story_length_minutes': 5,
            },
          ),
        ),
      );
      await tester.scrollUntilVisible(
        find.text('Delete child profile'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Delete child profile'));
      await tester.pumpAndSettle();
      expect(api.writes, isEmpty);
      await tester.tap(find.text('Keep profile'));
      await tester.pumpAndSettle();
      expect(api.writes, isEmpty);
    },
  );
}
