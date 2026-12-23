import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:imagine_by_lai/features/kitchen/kitchen_screen.dart';
import 'package:imagine_by_lai/data/mobile_api.dart';
import 'package:imagine_by_lai/features/kitchen/kitchen_client.dart';
import 'support/memory_store.dart';

class KitchenApi extends MobileApi {
  KitchenApi() : super(Uri.parse('https://app.example'));
  String actor = 'parent';
  int? failure;
  final writes = <Map<String, dynamic>>[];
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    if (path == '/api/mobile/session') return {'actor': actor};
    if (method == 'POST') {
      writes.add(Map.from(body!));
      if (failure != null) throw ApiException('Unavailable', failure);
      return {'id': 'session', 'childId': 2};
    }
    return {'id': 'session', 'childId': 2};
  }
}

void main() {
  kitchenWidgetTests();
  test('preview start retains its no-reward flag through recovery', () async {
    final api = KitchenApi()..failure = 503, store = MemoryStore();
    addTearDown(api.close);
    final client = KitchenClient(api: api, childId: 2, store: store);
    await expectLater(
      client.start('revision', 5, preview: true),
      throwsA(isA<ApiException>()),
    );
    expect(api.writes.single['preview'], isTrue);
    api.failure = null;
    await client.retry();
    expect(api.writes.last, api.writes.first);
  });
  test('concurrent clients cannot replace an uncertain command', () async {
    final api = KitchenApi()..failure = 503, store = MemoryStore();
    addTearDown(api.close);
    final first = KitchenClient(api: api, childId: 2, store: store);
    final second = KitchenClient(api: api, childId: 2, store: store);
    final results = await Future.wait(
      [first.start('first', 5), second.start('second', 8)].map(
        (future) => future.then<Object>(
          (value) => value,
          onError: (Object error) => error,
        ),
      ),
    );
    expect(results.every((result) => result is ApiException), isTrue);
    expect(api.writes.length, 1);
    await second.restore();
    expect(second.pending!['body'], api.writes.single);
  });
  test('lost start response reuses its original key after restart', () async {
    final api = KitchenApi()..failure = 503, store = MemoryStore();
    addTearDown(api.close);
    final first = KitchenClient(api: api, childId: 2, store: store);
    await expectLater(first.start('revision', 5), throwsA(isA<ApiException>()));
    final saved = Map.of(api.writes.single);
    final restored = KitchenClient(api: api, childId: 2, store: store);
    await restored.restore();
    api.failure = null;
    await restored.retry();
    expect(api.writes.last, saved);
    expect(store.values, isEmpty);
  });
  test(
    'storage failure prevents submission and another actor cannot recover a move',
    () async {
      final api = KitchenApi(), store = MemoryStore()..failWrite = true;
      addTearDown(api.close);
      final client = KitchenClient(api: api, childId: 2, store: store);
      await expectLater(
        client.start('revision', 5),
        throwsA(isA<ApiException>()),
      );
      expect(api.writes, isEmpty);
      store.failWrite = false;
      api.failure = 503;
      await expectLater(
        client.start('revision', 5),
        throwsA(isA<ApiException>()),
      );
      api.actor = 'device';
      await expectLater(client.retry(), throwsA(isA<ApiException>()));
      expect(api.writes.length, 1);
    },
  );
  test(
    'uncertain moves cannot be discarded; explicit server rejection can',
    () async {
      final api = KitchenApi()..failure = 503, store = MemoryStore();
      addTearDown(api.close);
      final client = KitchenClient(api: api, childId: 2, store: store);
      await expectLater(
        client.move(
          {
            'id': 'session',
            'childId': 2,
            'sequence': 7,
            'step': {'id': 'step'},
          },
          'submit_answer',
          {'answer': 'cat'},
        ),
        throwsA(isA<ApiException>()),
      );
      await expectLater(client.discardRejected(), throwsA(isA<ApiException>()));
      api.failure = 409;
      await expectLater(client.retry(), throwsA(isA<ApiException>()));
      expect(api.writes.last, api.writes.first);
      await client.discardRejected();
      expect(store.values, isEmpty);
    },
  );
}

class KitchenFlowApi extends MobileApi {
  KitchenFlowApi({this.challenge = false})
    : super(Uri.parse('https://app.example'));
  final bool challenge;
  bool completed = false;
  Map<String, dynamic> get game => {
    'id': 'session',
    'childId': 2,
    'title': 'Moon muffins',
    'preview': false,
    'status': completed ? 'completed' : 'active',
    'sequence': completed ? 1 : 0,
    'totalSteps': 1,
    'completedSteps': completed ? 1 : 0,
    'manifest': {
      'dish': {
        'conceptId': 'dish:moon-muffins',
        'label': 'Moon muffins',
        'url': '/kitchen-assets/dish.png',
      },
      'sprinkles': {
        'conceptId': 'decoration:sprinkles',
        'label': 'Sprinkles',
        'url': '/kitchen-assets/sprinkles.png',
      },
    },
    'decorations': [
      {'conceptId': 'decoration:sprinkles', 'x': 0.2, 'y': 0.25},
    ],
    'feedback': '',
    'step': completed
        ? null
        : challenge
        ? {
            'id': 'spell',
            'kind': 'challenge',
            'mechanic': 'spell',
            'instruction': 'Which word is the flour?',
            'action': 'Spell it',
            'position': 1,
            'assetRoles': [],
            'choices': [
              {'id': 'flour', 'label': 'flour'},
              {'id': 'flower', 'label': 'flower'},
            ],
          }
        : {
            'id': 'serve',
            'kind': 'finish',
            'mechanic': 'serve',
            'instruction': 'Serve your muffins',
            'action': 'Serve my dish',
            'position': 1,
            'assetRoles': [],
          },
    'results': completed
        ? {'points': 10, 'uniqueWords': 1, 'firstTryIndependent': 1}
        : null,
  };
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    if (path == '/api/mobile/session') return {'actor': 'parent'};
    if (path.startsWith('/api/mobile/kitchen?')) {
      return {
        'active': [],
        'cards': [
          {
            'revisionId': 'revision',
            'title': 'Moon muffins',
            'description': 'Bake and spell',
            'durations': [5],
          },
        ],
      };
    }
    if (method == 'POST' && path.contains('/session/')) completed = true;
    return game;
  }
}

void kitchenWidgetTests() {
  testWidgets(
    'recipe selection starts a native session and serving shows results',
    (tester) async {
      final api = KitchenFlowApi();
      addTearDown(api.close);
      await tester.pumpWidget(
        MaterialApp(
          home: KitchenScreen(
            api: api,
            childId: 2,
            client: KitchenClient(api: api, childId: 2, store: MemoryStore()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('5 minute recipe'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('5 minute recipe'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('scene-dish')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Serve my dish'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Serve my dish'));
      await tester.pumpAndSettle();
      expect(find.text('Look what you made!'), findsOneWidget);
      expect(api.completed, isTrue);
      expect(find.byKey(const Key('finished-dish')), findsOneWidget);
      expect(find.byIcon(Icons.emoji_events_rounded), findsNothing);
    },
  );
  testWidgets('kitchen buttons are tall and keep a gap between them', (
    tester,
  ) async {
    final api = KitchenFlowApi(challenge: true);
    addTearDown(api.close);
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: KitchenScreen(
          api: api,
          childId: 2,
          client: KitchenClient(api: api, childId: 2, store: MemoryStore()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('5 minute recipe'));
    await tester.pumpAndSettle();
    Rect button(String label) =>
        tester.getRect(find.widgetWithText(FilledButton, label));
    for (final pair in [
      ('flour', 'flower'),
      ('A little hint', 'Show me'),
      ('Show me', 'Take a break'),
    ]) {
      final above = button(pair.$1), below = button(pair.$2);
      expect(above.height, greaterThanOrEqualTo(48), reason: pair.$1);
      expect(
        below.top - above.bottom,
        greaterThanOrEqualTo(12),
        reason: '${pair.$1} / ${pair.$2}',
      );
    }
  });
}
