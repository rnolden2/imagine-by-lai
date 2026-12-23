import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imagine_by_lai/data/mobile_api.dart';
import 'package:imagine_by_lai/features/stories/story_creation.dart';
import 'package:imagine_by_lai/features/stories/create_story_screen.dart';
import 'support/fake_music.dart';
import 'support/memory_store.dart';

class CreationApi extends MobileApi {
  CreationApi() : super(Uri.parse('https://app.example'));
  String actor = 'parent', status = 'queued';
  bool accepted = false, loseResponse = false;
  int? rejectionStatus;
  int statusReads = 0;
  final submissions = <Map<String, dynamic>>[];
  Map<String, dynamic> get job => {
    'id': 'job-id',
    'status': status,
    'stage': 'text',
    'storyId': status == 'succeeded' ? 7 : null,
    'errorCode': null,
  };
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    if (path == '/api/mobile/session') return {'actor': actor};
    if (method == 'GET' && path.startsWith('/api/mobile/story-jobs/')) {
      statusReads++;
    }
    if (method == 'POST') {
      submissions.add(Map.of(body!));
      if (rejectionStatus != null) {
        throw ApiException('Request rejected', rejectionStatus!);
      }
      accepted = true;
      if (loseResponse) throw const ApiException('Response lost', 503);
      return {'job': job};
    }
    if (method == 'DELETE') {
      status = 'cancelled';
      return {'job': job};
    }
    return {'job': accepted ? job : null};
  }
}

void main() {
  test(
    'image requests recover their saved operation rather than a newly selected source',
    () async {
      final api = CreationApi()..loseResponse = true, store = MemoryStore();
      addTearDown(api.close);
      final original = StoryCreation(
        api: api,
        childId: 0,
        store: store,
        imageOperation: {'kind': 'regenerate_image', 'storyId': 9},
      );
      await original.prepare('', null);
      await expectLater(original.submit(), throwsA(isA<ApiException>()));
      final restored = StoryCreation(
        api: api,
        childId: 0,
        store: store,
        imageOperation: {'kind': 'from_image', 'sourceObject': 'other.png'},
      );
      await restored.restore();
      expect(restored.request!['kind'], 'regenerate_image');
      expect(restored.request!['storyId'], 9);
      await restored.recover();
      expect(api.submissions.length, 1);
      api.loseResponse = false;
      await restored.submit();
      expect(api.submissions.last, api.submissions.first);
    },
  );
  test(
    'lost acceptance recovers after restart without a second submission',
    () async {
      final api = CreationApi()..loseResponse = true, store = MemoryStore();
      addTearDown(api.close);
      final first = StoryCreation(api: api, childId: 2, store: store);
      await first.prepare('A kind dragon learns to share', null);
      await expectLater(first.submit(), throwsA(isA<ApiException>()));
      final original = api.submissions.single;
      final restored = StoryCreation(api: api, childId: 2, store: store);
      await restored.restore();
      expect(restored.request, original);
      expect((await restored.recover())!.status, 'queued');
      expect(api.submissions.length, 1);
      api.loseResponse = false;
      await restored.submit();
      expect(api.submissions.last, original);
    },
  );
  test(
    'changing actor cannot submit a saved request under a different billing identity',
    () async {
      final api = CreationApi(), store = MemoryStore();
      addTearDown(api.close);
      final creation = StoryCreation(api: api, childId: 2, store: store);
      await creation.prepare('A kind dragon learns to share', []);
      api.actor = 'device-id';
      await expectLater(
        creation.submit(),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 409)),
      );
      expect(api.submissions, isEmpty);
    },
  );
  test(
    'storage failure prevents submission and only confirmed terminal jobs can clear the request',
    () async {
      final api = CreationApi(), store = MemoryStore()..failWrite = true;
      addTearDown(api.close);
      final creation = StoryCreation(api: api, childId: 2, store: store);
      await expectLater(
        creation.prepare('A kind dragon learns to share', null),
        throwsA(isA<ApiException>()),
      );
      expect(api.submissions, isEmpty);
      store.failWrite = false;
      await creation.prepare('A kind dragon learns to share', null);
      final queued = await creation.submit();
      await expectLater(creation.finish(queued), throwsA(isA<ApiException>()));
      final cancelled = await creation.cancel(queued.id);
      await creation.finish(cancelled);
      expect(store.values, isEmpty);
    },
  );
  test('concurrent screens cannot replace a prepared request', () async {
    final api = CreationApi(), store = MemoryStore();
    addTearDown(api.close);
    final first = StoryCreation(api: api, childId: 2, store: store);
    final second = StoryCreation(api: api, childId: 2, store: store);
    final preparing = first.prepare('A kind dragon learns to share', null);
    await expectLater(
      second.prepare('A different adventure', null),
      throwsA(isA<ApiException>()),
    );
    await preparing;
    expect(second.request, first.request);
    expect(store.values.length, 1);
    expect(api.submissions, isEmpty);
  });

  test(
    'stale completion and submit cannot clear or send a replacement receipt',
    () async {
      final api = CreationApi()..status = 'succeeded', store = MemoryStore();
      addTearDown(api.close);
      final old = StoryCreation(api: api, childId: 2, store: store);
      await old.prepare('A kind dragon learns to share', null);
      final terminal = await old.submit();
      final other = StoryCreation(api: api, childId: 2, store: store);
      await other.restore();
      await other.finish(terminal);
      await other.prepare('A new adventure with a fox', null);
      final saved = Map.of(store.values);
      await expectLater(old.finish(terminal), throwsA(isA<ApiException>()));
      await expectLater(old.submit(), throwsA(isA<ApiException>()));
      expect(store.values, saved);
      expect(api.submissions.length, 1);
      await old.restore();
      expect(old.request, other.request);
    },
  );

  test('restore forgets a receipt cleared by another screen', () async {
    final api = CreationApi()..status = 'succeeded', store = MemoryStore();
    addTearDown(api.close);
    final first = StoryCreation(api: api, childId: 2, store: store);
    await first.prepare('A kind dragon learns to share', null);
    final terminal = await first.submit();
    final second = StoryCreation(api: api, childId: 2, store: store);
    await second.restore();
    await first.finish(terminal);
    await second.restore();
    expect(second.request, isNull);
  });

  for (final status in [400, 404]) {
    test(
      'rejection $status can clear only after confirming no job exists',
      () async {
        final api = CreationApi()..rejectionStatus = status,
            store = MemoryStore();
        addTearDown(api.close);
        final creation = StoryCreation(api: api, childId: 2, store: store);
        await creation.prepare('A kind dragon learns to share', null);
        await expectLater(creation.submit(), throwsA(isA<ApiException>()));
        expect(creation.rejected, isTrue);
        api.accepted = true;
        await expectLater(
          creation.discardRejected(),
          throwsA(isA<ApiException>()),
        );
        expect(store.values, isNotEmpty);
        api.accepted = false;
        api.actor = 'another-device';
        await expectLater(
          creation.discardRejected(),
          throwsA(isA<ApiException>()),
        );
        expect(store.values, isNotEmpty);
        api.actor = 'parent';
        await creation.discardRejected();
        expect(store.values, isEmpty);
        expect(creation.request, isNull);
        expect(api.submissions.length, 1);
      },
    );
  }

  for (final status in [401, 403, 409, 429, 503]) {
    test('status $status never permits discarding a saved request', () async {
      final api = CreationApi()..rejectionStatus = status,
          store = MemoryStore();
      addTearDown(api.close);
      final creation = StoryCreation(api: api, childId: 2, store: store);
      await creation.prepare('A kind dragon learns to share', null);
      await expectLater(creation.submit(), throwsA(isA<ApiException>()));
      expect(creation.rejected, isFalse);
      await expectLater(
        creation.discardRejected(),
        throwsA(isA<ApiException>()),
      );
      expect(store.values, isNotEmpty);
    });
  }

  testWidgets('polling pauses behind another route and while backgrounded', (
    tester,
  ) async {
    final api = CreationApi()..accepted = true, store = MemoryStore();
    addTearDown(api.close);
    await StoryCreation(
      api: api,
      childId: 2,
      store: store,
    ).prepare('A gentle dragon shares a book', null);
    final navigator = GlobalKey<NavigatorState>();
    final music = FakeMusic();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        home: CreateStoryScreen(
          api: api,
          childId: 2,
          store: store,
          music: music,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    expect(api.statusReads, 1);
    expect(music.playing, isTrue, reason: 'music starts with the running job');
    navigator.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Another screen')),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 12));
    expect(api.statusReads, 1);
    navigator.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    expect(api.statusReads, 2);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 12));
    expect(api.statusReads, 2);
    expect(music.playing, isFalse, reason: 'music stops in the background');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    expect(api.statusReads, 3);
    expect(music.playing, isTrue);
    await tester.tap(find.byTooltip('Turn music off'));
    await tester.pump();
    expect(music.playing, isFalse);
    await tester.tap(find.byTooltip('Turn music on'));
    await tester.pump();
    expect(music.playing, isTrue);
    expect(api.submissions, isEmpty);
    expect(store.values, isNotEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(music.events.last, 'dispose');
  });

  testWidgets('rejected request can be cleared to edit the story idea', (
    tester,
  ) async {
    final api = CreationApi()..rejectionStatus = 400, store = MemoryStore();
    addTearDown(api.close);
    await tester.pumpWidget(
      MaterialApp(
        home: CreateStoryScreen(
          api: api,
          childId: 2,
          store: store,
          music: FakeMusic(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).first,
      'A kind dragon learns to share',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Create my story'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Create my story'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Clear rejected request'));
    await tester.tap(find.text('Clear rejected request'));
    await tester.pumpAndSettle();
    expect(store.values, isNotEmpty);
    await tester.tap(find.text('Clear request'));
    await tester.pumpAndSettle();
    expect(store.values, isEmpty);
    await tester.scrollUntilVisible(
      find.text('Create my story'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Create my story'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byType(TextField).first,
      -180,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      tester.widget<TextField>(find.byType(TextField).first).enabled,
      isTrue,
    );
    expect(find.text('A kind dragon learns to share'), findsOneWidget);
  });

  testWidgets('creates a story and opens a completed result', (tester) async {
    final api = CreationApi()..status = 'succeeded';
    addTearDown(api.close);
    final music = FakeMusic();
    await tester.pumpWidget(
      MaterialApp(
        home: CreateStoryScreen(
          api: api,
          childId: 2,
          store: MemoryStore(),
          music: music,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).first,
      'A kind dragon learns to share',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Create my story'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Create my story'));
    await tester.pumpAndSettle();
    expect(find.text('Your story is ready!'), findsOneWidget);
    expect(find.text('Read my story'), findsOneWidget);
    expect(api.submissions.single['childId'], 2);
    expect(music.playing, isFalse, reason: 'a finished job is silent');
  });

  testWidgets('music plays while generating and stops when the job ends', (
    tester,
  ) async {
    final api = CreationApi();
    addTearDown(api.close);
    final music = FakeMusic();
    await tester.pumpWidget(
      MaterialApp(
        home: CreateStoryScreen(
          api: api,
          childId: 2,
          store: MemoryStore(),
          music: music,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).first,
      'A kind dragon learns to share',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Create my story'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Create my story'));
    await tester.pump();
    await tester.pump();
    expect(music.events, ['play']);
    api.status = 'succeeded';
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    expect(music.events, ['play', 'stop']);
    expect(find.text('Read my story'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
