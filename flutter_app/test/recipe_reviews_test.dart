import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imagine_by_lai/data/mobile_api.dart';
import 'package:imagine_by_lai/features/parent/recipe_reviews_screen.dart';

class ReviewApi extends MobileApi {
  ReviewApi() : super(Uri.parse('https://app.example'));
  final writes = <Map<String, dynamic>>[];
  bool published = false;
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    if (method == 'POST') {
      writes.add(body!);
      published = true;
      return {};
    }
    return {
      'revision': {
        'id': 'revision',
        'recipe_id': 'recipe',
        'revision': 2,
        'checksum': 'checksum',
        'preference_revision': 7,
        'status': published ? 'published' : 'ready_for_preview',
      },
      'owner': {'child_id': 2, 'origin': 'generated', 'archived_at': null},
      'children': [
        {'id': 2, 'name': 'Sam'},
      ],
      'manifest': {},
      'recipe': {
        'title': 'Moon muffins',
        'description': 'A pretend recipe',
        'supportedDurations': [5],
        'vocabulary': [
          {'word': 'mix', 'definition': 'Stir together'},
        ],
        'steps': [
          {
            'durationPresets': [5],
            'instruction': 'Mix the batter',
            'mechanic': 'stir',
          },
        ],
      },
    };
  }
}

void main() {
  testWidgets(
    'approval requires review acknowledgement and submits exact revision checks',
    (tester) async {
      final api = ReviewApi();
      addTearDown(api.close);
      await tester.pumpWidget(
        MaterialApp(
          home: RecipeReviewScreen(api: api, revisionId: 'revision'),
        ),
      );
      await tester.pumpAndSettle();
      final approve = find.widgetWithText(
        FilledButton,
        'Approve and share with all chefs',
      );
      await tester.scrollUntilVisible(
        approve,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.widget<FilledButton>(approve).onPressed, isNull);
      expect(api.writes, isEmpty);
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      await tester.tap(approve);
      await tester.pumpAndSettle();
      expect(api.writes.single, {
        'action': 'approve',
        'childId': 2,
        'revisionId': 'revision',
        'checksum': 'checksum',
        'preferenceRevision': 7,
      });
      expect(find.text('Approve and share with all chefs'), findsNothing);
    },
  );
}
