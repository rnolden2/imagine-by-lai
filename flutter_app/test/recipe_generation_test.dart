import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:imagine_by_lai/features/parent/generation_screen.dart';
import 'package:imagine_by_lai/data/mobile_api.dart';
import 'package:imagine_by_lai/features/parent/recipe_generation.dart';
import 'support/memory_store.dart';

class GenerationApi extends MobileApi {
  GenerationApi() : super(Uri.parse('https://app.example'));
  int? failure;
  String status = 'queued';
  bool accepted = false;
  final writes = <Map<String, dynamic>>[];
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    if (method == 'POST') {
      writes.add(Map.of(body!));
      if (failure == 409) throw const ApiException('GENERATION_BUSY', 409);
      accepted = true;
      if (failure != null) throw ApiException('Connection lost', failure);
      return {'id': 'job', 'status': status};
    }
    return {
      'job': accepted ? {'id': 'job', 'status': status} : null,
    };
  }
}

void main() {
  test(
    'concurrent preparation preserves the first saved recipe request',
    () async {
      final api = GenerationApi(), store = MemoryStore();
      addTearDown(api.close);
      final first = RecipeGeneration(api: api, childId: 2, store: store);
      final other = RecipeGeneration(api: api, childId: 2, store: store);
      final preparing = first.prepare('first-food');
      await expectLater(
        other.prepare('other-food'),
        throwsA(isA<ApiException>()),
      );
      await preparing;
      expect(other.request, first.request);
      expect(first.request!['favoriteId'], 'first-food');
      expect(api.writes, isEmpty);
    },
  );

  test(
    'stale screens cannot submit, recover or finish a replacement request',
    () async {
      final api = GenerationApi()..status = 'published', store = MemoryStore();
      addTearDown(api.close);
      final first = RecipeGeneration(api: api, childId: 2, store: store);
      await first.prepare('first-food');
      await first.submit();
      final other = RecipeGeneration(api: api, childId: 2, store: store);
      await other.restore();
      await other.finish();
      await other.prepare('other-food');
      final saved = Map.of(store.values);
      for (final action in [
        first.submit,
        first.recover,
        first.finish,
        first.discardRejected,
      ]) {
        await expectLater(action(), throwsA(isA<ApiException>()));
        expect(store.values, saved);
      }
      expect(api.writes.length, 1);
      await first.restore();
      expect(first.request, other.request);
    },
  );

  test(
    'corrupt replacement fails closed without exposing invalid request data',
    () async {
      final api = GenerationApi(), store = MemoryStore();
      addTearDown(api.close);
      final client = RecipeGeneration(api: api, childId: 2, store: store);
      await client.prepare('food');
      final original = client.request;
      store.values[store.values.keys.single] =
          '{"action":"delete","childId":2}';
      await expectLater(client.submit(), throwsA(isA<ApiException>()));
      expect(client.request, original);
      expect(api.writes, isEmpty);
    },
  );

  test(
    'failed receipt deletion stays recoverable and surfaces an API error',
    () async {
      final api = GenerationApi()..status = 'published',
          store = DeleteFailingStore();
      addTearDown(api.close);
      final client = RecipeGeneration(api: api, childId: 2, store: store);
      await client.prepare('food');
      await client.submit();
      final original = client.request;
      await expectLater(client.finish(), throwsA(isA<ApiException>()));
      expect(client.request, original);
      expect(store.values, isNotEmpty);
      store.failDelete = false;
      await client.finish();
      expect(store.values, isEmpty);
    },
  );

  testWidgets(
    'generation requires confirmation and displays the recovered job',
    (tester) async {
      final api = FlowGenerationApi(), store = MemoryStore();
      addTearDown(api.close);
      await tester.pumpWidget(
        MaterialApp(
          home: GenerationScreen(
            api: api,
            childId: 2,
            generation: RecipeGeneration(api: api, childId: 2, store: store),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Create recipe'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Create recipe'));
      await tester.pumpAndSettle();
      expect(api.writes, isEmpty);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Create recipe'),
        ),
      );
      await tester.pumpAndSettle();
      expect(api.writes.single['action'], 'generate');
      expect(api.writes.single['favoriteId'], 'food');
      await tester.scrollUntilVisible(
        find.text('queued'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('queued'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  test(
    'lost acceptance is recovered read-only after restart and retries keep the key',
    () async {
      final api = GenerationApi()..failure = 503, store = MemoryStore();
      addTearDown(api.close);
      final first = RecipeGeneration(api: api, childId: 2, store: store);
      await first.prepare('food');
      await expectLater(first.submit(), throwsA(isA<ApiException>()));
      final restored = RecipeGeneration(api: api, childId: 2, store: store);
      expect((await restored.recover())!['status'], 'queued');
      expect(api.writes.length, 1);
      api.failure = null;
      await restored.submit();
      expect(api.writes.last, api.writes.first);
      await expectLater(restored.finish(), throwsA(isA<ApiException>()));
      api.status = 'ready_for_preview';
      await restored.finish();
      expect(store.values, isEmpty);
    },
  );
  test(
    'failed storage prevents requests and only rejected unaccepted jobs may be cleared',
    () async {
      final api = GenerationApi(), store = MemoryStore()..failWrite = true;
      addTearDown(api.close);
      final client = RecipeGeneration(api: api, childId: 2, store: store);
      await expectLater(client.prepare('food'), throwsA(isA<ApiException>()));
      expect(api.writes, isEmpty);
      store.failWrite = false;
      await client.prepare('food');
      await expectLater(client.discardRejected(), throwsA(isA<ApiException>()));
      api.failure = 409;
      await expectLater(client.submit(), throwsA(isA<ApiException>()));
      await client.discardRejected();
      expect(store.values, isEmpty);
    },
  );
}

class FlowGenerationApi extends GenerationApi {
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    if (method == 'GET' && !path.contains('&key=')) {
      return {
        'favorites': [
          {'id': 'food', 'display_name': 'Muffins'},
        ],
        'quota': {'remaining': 4, 'limit': 5, 'resetsAt': 'Tomorrow'},
        'jobs': accepted
            ? [
                {
                  'id': 'job',
                  'favoriteName': 'Muffins',
                  'status': 'queued',
                  'revisionId': null,
                  'errorCode': null,
                },
              ]
            : [],
      };
    }
    return super.request(method, path, body: body);
  }
}

class DeleteFailingStore extends MemoryStore {
  bool failDelete = true;
  @override
  Future<void> delete(String origin) async {
    if (failDelete) throw StateError('storage unavailable');
    await super.delete(origin);
  }
}
