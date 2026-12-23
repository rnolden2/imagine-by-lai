import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imagine_by_lai/data/mobile_api.dart';
import 'package:imagine_by_lai/features/stories/story.dart';
import 'package:imagine_by_lai/features/stories/library_screen.dart';

class StoryFixture extends MobileApi {
  StoryFixture() : super(Uri.parse('https://app.example'));
  final paths = <String>[];
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    paths.add(path);
    if (path.startsWith('/api/mobile/stories?')) {
      return {
        'stories': [
          {'id': 7, 'title': 'The kind dragon', 'imageUrl': null},
        ],
        'page': 1,
        'hasMore': false,
      };
    }
    if (path.startsWith('/api/define?')) {
      return {'definition': 'Friendly and caring.', 'phonetic': 'kynd'};
    }
    return {
      'id': 7,
      'title': 'The kind dragon',
      'imageUrl': null,
      'html':
          '<h1>The kind dragon</h1><p>A dragon shared a book.</p><p>They read together.</p>',
    };
  }
}

void main() {
  test(
    'reader decodes entities and excludes active content and embedded media',
    () {
      final blocks = storyParagraphs(
        '<h1>A &amp; B</h1><p>Hello <strong>friend</strong><br>Again.</p><script>bad()</script><img src="https://evil.example"><p><a href="https://evil.example">Just words</a></p>',
      );
      expect(blocks.map((b) => b.text).toList(), [
        'A & B',
        'Hello friend\nAgain.',
        'Just words',
      ]);
      expect(blocks.first.heading, isTrue);
      expect(trustedStoryImage('https://evil.example/picture'), isNull);
      expect(
        trustedStoryImage('http://storage.googleapis.com/picture'),
        isNull,
      );
      expect(
        trustedStoryImage(
          'https://storage.googleapis.com/bucket/image?signature=x',
        ),
        isNotNull,
      );
      final origin = Uri.parse('https://api.example');
      expect(
        trustedStoryImage(
          'https://api.example/storage/v1/object/sign/story-images/7.png?token=x',
          origin: origin,
        ),
        isNotNull,
      );
      expect(
        trustedStoryImage(
          'https://api.example.evil.example/x.png',
          origin: origin,
        ),
        isNull,
      );
      expect(
        trustedStoryImage('http://api.example/x.png', origin: origin),
        isNull,
      );
      expect(
        trustedStoryImage(
          'http://127.0.0.1:54321/storage/v1/object/sign/x.png',
          origin: Uri.parse('http://127.0.0.1:54321'),
        ),
        isNotNull,
      );
    },
  );
  testWidgets('opens a child library, reads a story and looks up a word', (
    tester,
  ) async {
    final api = StoryFixture();
    addTearDown(api.close);
    await tester.pumpWidget(
      MaterialApp(
        home: StoryLibraryScreen(api: api, childId: 2, childName: 'Lai'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Lai’s storybooks'), findsOneWidget);
    await tester.tap(find.text('The kind dragon'));
    await tester.pumpAndSettle();
    expect(find.text('Story time'), findsOneWidget);
    await tester.tap(find.text('Reading guide'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Next paragraph'), findsOneWidget);
    await tester.tap(find.byTooltip('Next paragraph'));
    await tester.pumpAndSettle();
    expect(find.text('A dragon shared a book.'), findsOneWidget);
    await tester.tap(find.byTooltip('Word help'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'kind');
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Friendly and caring.'), findsOneWidget);
    expect(api.paths, contains('/api/mobile/stories?childId=2&page=1'));
    expect(api.paths, contains('/api/mobile/stories/7'));
  });
}
