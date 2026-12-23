import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imagine_by_lai/data/mobile_api.dart';
import 'package:imagine_by_lai/features/parent/recipe_editor_screen.dart';

class EditorApi extends MobileApi {
  EditorApi() : super(Uri.parse('https://app.example'));
  bool loseResponse = false;
  final writes = <Map<String, dynamic>>[];
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    writes.add(body!);
    if (loseResponse) throw const ApiException('Connection interrupted');
    return {'id': 'new-revision'};
  }
}

const revision = {'id': 'source-revision', 'checksum': 'source-checksum'};
const recipe = {
  'title': 'Muffins',
  'description': 'Mix and spell',
  'vocabulary': [
    {'id': 'mix-id', 'word': 'mix', 'definition': 'Stir together'},
  ],
};
void main() {
  testWidgets('sends edited content with source checksum, without publishing', (
    tester,
  ) async {
    final api = EditorApi();
    addTearDown(api.close);
    String? created;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                created = await Navigator.of(context).push<String>(
                  MaterialPageRoute(
                    builder: (_) => RecipeEditorScreen(
                      api: api,
                      revision: revision,
                      recipe: recipe,
                    ),
                  ),
                );
              },
              child: const Text('Edit'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Moon muffins');
    await tester.scrollUntilVisible(
      find.text('Save new revision'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Save new revision'));
    await tester.pumpAndSettle();
    expect(created, 'new-revision');
    expect(api.writes.single, {
      'action': 'revise',
      'revisionId': 'source-revision',
      'checksum': 'source-checksum',
      'title': 'Moon muffins',
      'description': 'Mix and spell',
      'definitions': [
        {'id': 'mix-id', 'definition': 'Stir together'},
      ],
    });
  });
  testWidgets(
    'uncertain saves cannot create duplicate revisions through retry',
    (tester) async {
      final api = EditorApi()..loseResponse = true;
      addTearDown(api.close);
      await tester.pumpWidget(
        MaterialApp(
          home: RecipeEditorScreen(
            api: api,
            revision: revision,
            recipe: recipe,
          ),
        ),
      );
      await tester.scrollUntilVisible(
        find.text('Save new revision'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Save new revision'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Check recipe list'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Save new revision'), findsNothing);
      expect(api.writes.length, 1);
    },
  );
}
