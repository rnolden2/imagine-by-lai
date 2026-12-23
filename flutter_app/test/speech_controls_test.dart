import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imagine_by_lai/data/speech.dart';
import 'package:imagine_by_lai/data/mobile_api.dart';
import 'package:imagine_by_lai/widgets/speech_controls.dart';
import 'package:imagine_by_lai/features/stories/reader_screen.dart';

class ControlledSpeech implements Speech {
  final spoken = <String>[];
  final speeds = <bool>[];
  final pending = <Completer<void>>[];
  int stops = 0;
  @override
  Future<void> say(String text, {bool slow = false}) {
    spoken.add(text);
    speeds.add(slow);
    final completer = Completer<void>();
    pending.add(completer);
    return completer.future;
  }

  @override
  Future<void> stop() async {
    stops++;
    for (final p in pending) {
      if (!p.isCompleted) p.complete();
    }
  }
}

class ReaderApi extends MobileApi {
  ReaderApi() : super(Uri.parse('https://app.example'));
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    if (path.startsWith('/api/define')) {
      return {'phonetic': 'kynd', 'definition': 'Friendly and caring.'};
    }
    return {
      'id': 1,
      'title': 'A story',
      'imageUrl': null,
      'html': '<p>The dragon was kind.</p><p>The friends shared a book.</p>',
    };
  }
}

void main() {
  test(
    'long passages split at word boundaries and retain Unicode characters',
    () {
      expect(speechChunks('one two three four', maxRunes: 9), [
        'one two',
        'three',
        'four',
      ]);
      expect(speechChunks('😀😀😀', maxRunes: 2), ['😀😀', '😀']);
      expect(speechChunks('   '), isEmpty);
      final chunks = speechChunks(List.filled(1000, 'dragon').join(' '));
      expect(chunks.every((part) => part.runes.length <= 900), isTrue);
      expect(chunks.join(' '), List.filled(1000, 'dragon').join(' '));
    },
  );
  testWidgets(
    'slow playback stops on changed text and leaving the foreground',
    (tester) async {
      final voice = ControlledSpeech();
      Widget controls(String text) => MaterialApp(
        home: Scaffold(
          body: SpeechControls(text: text, speech: voice),
        ),
      );
      await tester.pumpWidget(controls('First paragraph'));
      await tester.tap(find.text('Listen slowly'));
      await tester.pump();
      expect(voice.spoken, ['First paragraph']);
      expect(voice.speeds, [true]);
      expect(find.text('Stop reading'), findsOneWidget);
      await tester.pumpWidget(controls('Second paragraph'));
      await tester.pump();
      expect(voice.stops, 1);
      await tester.tap(find.text('Listen'));
      await tester.pump();
      expect(voice.spoken.last, 'Second paragraph');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(voice.stops, 2);
      expect(find.text('Stop reading'), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(const SizedBox());
      expect(voice.stops, 3);
    },
  );
  testWidgets(
    'reader speaks current passage and stops before speaking a definition',
    (tester) async {
      final api = ReaderApi(), voice = ControlledSpeech();
      addTearDown(api.close);
      await tester.pumpWidget(
        MaterialApp(
          home: StoryReaderScreen(api: api, storyId: 1, speech: voice),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Listen to this paragraph'));
      await tester.pumpAndSettle();
      expect(voice.spoken.single, 'The dragon was kind.');
      expect(find.byTooltip('Next paragraph'), findsOneWidget);
      await tester.tap(find.byTooltip('Next paragraph'));
      await tester.pumpAndSettle();
      expect(voice.stops, 1);
      await tester.tap(find.text('Listen to this paragraph'));
      await tester.pumpAndSettle();
      expect(voice.spoken.last, 'The friends shared a book.');
      await tester.tap(find.byTooltip('Word help'));
      await tester.pumpAndSettle();
      expect(voice.stops, 2);
      await tester.enterText(find.byType(TextField), 'kind');
      await tester.tap(find.text('Look up'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hear word and meaning'));
      await tester.pump();
      expect(voice.spoken.last, 'kind. Friendly and caring.');
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(voice.stops, 3);
    },
  );
}
