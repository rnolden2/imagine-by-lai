import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imagine_by_lai/data/mobile_api.dart';
import 'package:imagine_by_lai/features/parent/story_admin_screen.dart';

class AdminApi extends MobileApi {
  AdminApi() : super(Uri.parse('https://app.example'));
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
    if (path.contains('/images')) {
      return {
        'images': [
          {
            'name': 'Moon illustration',
            'url': '',
            'objectName': 'story/moon.png',
          },
        ],
        'nextPageToken': null,
      };
    }
    return {
      'stories': [
        {'id': 2, 'title': 'Moon story', 'childId': null, 'imageUrl': null},
      ],
      'page': 1,
      'hasMore': false,
    };
  }
}

void main() {
  testWidgets(
    'deletion requires confirmation and cancellation makes no request',
    (tester) async {
      final api = AdminApi();
      addTearDown(api.close);
      await tester.pumpWidget(MaterialApp(home: StoryAdminScreen(api: api)));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Delete story'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Delete story'));
      await tester.pumpAndSettle();
      expect(api.writes, isEmpty);
      await tester.tap(find.text('Keep story'));
      await tester.pumpAndSettle();
      expect(api.writes, isEmpty);
      await tester.tap(find.text('Delete story'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Delete story'),
        ),
      );
      await tester.pumpAndSettle();
      expect(api.writes.single, {
        'method': 'DELETE',
        'storyId': 2,
        'confirmation': 'DELETE',
      });
    },
  );
  testWidgets('image selection is confirmed before assignment', (tester) async {
    final api = AdminApi();
    addTearDown(api.close);
    await tester.pumpWidget(MaterialApp(home: StoryAdminScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Choose illustration'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Choose illustration'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Moon illustration'));
    await tester.pumpAndSettle();
    expect(api.writes, isEmpty);
    await tester.tap(find.text('Assign illustration'));
    await tester.pumpAndSettle();
    expect(api.writes.single, {
      'method': 'PATCH',
      'storyId': 2,
      'objectName': 'story/moon.png',
    });
  });
}
