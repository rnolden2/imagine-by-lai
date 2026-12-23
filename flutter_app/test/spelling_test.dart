import 'dart:math';
import 'support/memory_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imagine_by_lai/data/mobile_api.dart';
import 'package:imagine_by_lai/data/speech.dart';
import 'package:imagine_by_lai/features/spelling/spelling_session.dart';
import 'package:imagine_by_lai/features/spelling/spelling_screen.dart';

class SilentSpeech implements Speech {
  String? spoken;
  @override
  Future<void> say(String text, {bool slow = false}) async {
    spoken = text;
  }

  @override
  Future<void> stop() async {}
}

class SpellingFixture extends MobileApi {
  SpellingFixture() : super(Uri.parse('https://app.example'));
  final receipts = <Map<String, dynamic>>[];
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    if (method == 'GET') {
      return {
        'grade': '2',
        'words': ['cat'],
      };
    }
    receipts.add(Map.of(body!));
    if (receipts.length == 1) {
      throw const ApiException('Try saving again.', 503);
    }
    return {'success': true};
  }
}

void main() {
  test(
    'three attempts create one immutable receipt and require saving before advancing',
    () {
      final session = SpellingSession(
        childId: 2,
        grade: '2',
        words: ['cat'],
        random: Random(1),
      );
      expect(session.submit('dog'), false);
      expect(session.receipt, isNull);
      session.submit('bird');
      session.submit('fish');
      final receipt = session.receipt!;
      expect(receipt['attemptsUsed'], 3);
      expect(receipt['givenAnswer'], 'fish');
      session.submit('cat');
      expect(identical(session.receipt, receipt), true);
      session.next();
      expect(session.index, 0);
      session.saved = true;
      session.next();
      expect(session.finished, true);
      expect(session.correct, 0);
    },
  );
  test(
    'normalizes Unicode and case, deduplicates words, caps a session at ten',
    () {
      final session = SpellingSession(
        childId: 2,
        grade: '2',
        words: ['café', 'CAFE\u0301'],
      );
      expect(session.words.length, 1);
      expect(session.submit(' CAFE\u0301 '), true);
      expect(session.correct, 1);
      expect(session.receipt!['attemptsUsed'], 1);
      expect(
        SpellingSession(
          childId: 2,
          grade: '2',
          words: List.generate(20, (i) => 'word$i'),
        ).words.length,
        10,
      );
    },
  );
  testWidgets(
    'speaks a prompt and retries the same result before progressing',
    (tester) async {
      final api = SpellingFixture(), voice = SilentSpeech();
      addTearDown(api.close);
      await tester.pumpWidget(
        MaterialApp(
          home: SpellingScreen(
            practiceStore: MemoryStore(),
            api: api,
            childId: 2,
            childName: 'Lai',
            speech: voice,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hear the word'));
      await tester.pumpAndSettle();
      expect(voice.spoken, 'cat');
      await tester.enterText(find.byType(TextField), 'cat');
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Check spelling'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Check spelling'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Retry saving'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.drag(find.byType(ListView), const Offset(0, -160));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Retry saving'));
      await tester.pumpAndSettle();
      expect(api.receipts.length, 2);
      expect(api.receipts.first, api.receipts.last);
      await tester.scrollUntilVisible(
        find.text('See my progress'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('See my progress'));
      await tester.pumpAndSettle();
      expect(find.textContaining('spelled 1 correctly'), findsOneWidget);
    },
  );
  testWidgets('reopening spelling recovers a result before starting new work', (
    tester,
  ) async {
    final api = SpellingFixture(),
        voice = SilentSpeech(),
        store = MemoryStore();
    addTearDown(api.close);
    Widget screen() => MaterialApp(
      home: SpellingScreen(
        api: api,
        childId: 2,
        childName: 'Lai',
        speech: voice,
        practiceStore: store,
      ),
    );
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'cat');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Check spelling'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Check spelling'));
    await tester.pumpAndSettle();
    expect(store.values.length, 1);
    final original = api.receipts.single;
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    expect(api.receipts.last, original);
    expect(store.values, isEmpty);
    expect(
      find.text('A previous practice result was recovered and saved.'),
      findsOneWidget,
    );
  });
}
