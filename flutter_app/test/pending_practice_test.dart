import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:imagine_by_lai/data/mobile_api.dart';
import 'package:imagine_by_lai/data/pending_practice.dart';
import 'support/memory_store.dart';

class PracticeApi extends MobileApi {
  PracticeApi() : super(Uri.parse('https://app.example'));
  bool offline = false;
  final receipts = <Map<String, dynamic>>[];
  Completer<void>? responseGate;
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    receipts.add(Map.of(body!));
    if (offline) throw const ApiException('Offline', 503);
    await responseGate?.future;
    return {'success': true};
  }
}

Map<String, dynamic> receipt(int child, String id, {DateTime? at}) => {
  'eventId': id,
  'childId': child,
  'occurredAt': (at ?? DateTime.now()).toUtc().toIso8601String(),
  'sessionId': 'session-id',
  'word': 'cat',
  'givenAnswer': 'cat',
  'grade': '2',
  'attemptsUsed': 1,
};
void main() {
  test(
    'recovers the exact receipt after a lost response and a new repository instance',
    () async {
      final api = PracticeApi(), store = MemoryStore();
      addTearDown(api.close);
      final first = PendingPractice(
        api: api,
        childId: 2,
        kind: 'spelling',
        store: store,
      );
      final original = receipt(2, 'event-1');
      await first.enqueue(original);
      api.offline = true;
      await expectLater(first.flush(), throwsA(isA<ApiException>()));
      expect(store.values.length, 1);
      final restarted = PendingPractice(
        api: api,
        childId: 2,
        kind: 'spelling',
        store: store,
      );
      api.offline = false;
      expect(await restarted.flush(), true);
      expect(api.receipts, [original, original]);
      expect(store.values, isEmpty);
    },
  );
  test(
    'does not replace a pending event or flush another child’s result',
    () async {
      final api = PracticeApi(), store = MemoryStore();
      addTearDown(api.close);
      final a = PendingPractice(
        api: api,
        childId: 2,
        kind: 'spelling',
        store: store,
      );
      final b = PendingPractice(
        api: api,
        childId: 3,
        kind: 'spelling',
        store: store,
      );
      await a.enqueue(receipt(2, 'event-1'));
      await expectLater(
        a.enqueue(receipt(2, 'event-2')),
        throwsA(isA<ApiException>()),
      );
      expect(await b.flush(), false);
      expect(api.receipts, isEmpty);
      expect(await a.hasPending(), true);
    },
  );
  test(
    'retains expired events for explicit discard and never posts them',
    () async {
      final api = PracticeApi(), store = MemoryStore();
      addTearDown(api.close);
      final pending = PendingPractice(
        api: api,
        childId: 2,
        kind: 'spelling',
        store: store,
      );
      await pending.enqueue(
        receipt(
          2,
          'event-1',
          at: DateTime.now().subtract(const Duration(days: 2)),
        ),
      );
      await expectLater(
        pending.flush(),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 409)),
      );
      expect(await pending.hasPending(), true);
      expect(api.receipts, isEmpty);
      await pending.discard();
      expect(await pending.hasPending(), false);
    },
  );
  test('storage failure does not submit an unpersisted event', () async {
    final api = PracticeApi(), store = MemoryStore()..failWrite = true;
    addTearDown(api.close);
    final pending = PendingPractice(
      api: api,
      childId: 2,
      kind: 'spelling',
      store: store,
    );
    await expectLater(
      pending.enqueue(receipt(2, 'event-1')),
      throwsA(isA<ApiException>()),
    );
    expect(api.receipts, isEmpty);
  });
  test(
    'concurrent recovery does not erase or duplicate a later result',
    () async {
      final api = PracticeApi(), store = MemoryStore();
      addTearDown(api.close);
      final a = PendingPractice(
        api: api,
        childId: 2,
        kind: 'spelling',
        store: store,
      );
      final b = PendingPractice(
        api: api,
        childId: 2,
        kind: 'spelling',
        store: store,
      );
      await a.enqueue(receipt(2, 'event-1'));
      api.responseGate = Completer<void>();
      final sending = a.flush();
      final next = b.enqueue(receipt(2, 'event-2'));
      api.responseGate!.complete();
      await sending;
      await next;
      expect(await b.hasPending(), true);
      api.responseGate = null;
      await b.flush();
      expect(api.receipts.map((r) => r['eventId']).toList(), [
        'event-1',
        'event-2',
      ]);
    },
  );
}
