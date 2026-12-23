// Run twice via flutter drive --keep-app-running with the same RECOVERY_RUN
// and RECOVERY_AT: phase=prepare, force-stop the app, then phase=recover.
// flutter test uninstalls the app afterward and deletes Android storage.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:imagine_by_lai/data/mobile_api.dart';
import 'package:imagine_by_lai/data/pending_practice.dart';

class RestartApi extends MobileApi {
  RestartApi(String run, {required this.offline})
    : super(Uri.parse('https://restart-$run.invalid'));
  final bool offline;
  final writes = <Map<String, dynamic>>[];
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    expect(method, 'POST');
    expect(['/api/math', '/api/spelling'], contains(path));
    writes.add(Map.of(body!));
    if (offline) throw const ApiException('Simulated lost response', 503);
    return {'success': true};
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('practice receipts survive a separate native app launch', (
    tester,
  ) async {
    const phase = String.fromEnvironment('RECOVERY_PHASE');
    const run = String.fromEnvironment('RECOVERY_RUN');
    const at = String.fromEnvironment('RECOVERY_AT');
    expect(['prepare', 'recover'], contains(phase));
    expect(RegExp(r'^[a-z0-9-]+$').hasMatch(run), isTrue);
    expect(DateTime.tryParse(at), isNotNull);
    final api = RestartApi(run, offline: phase == 'prepare');
    addTearDown(api.close);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: Text('Practice restart: $phase'))),
    );
    for (final kind in ['math', 'spelling']) {
      final pending = PendingPractice(api: api, childId: 2, kind: kind);
      final receipt = <String, dynamic>{
        'eventId': '$run-$kind',
        'childId': 2,
        'occurredAt': at,
        'sessionId': '$run-session',
        if (kind == 'spelling') ...{
          'word': 'cat',
          'givenAnswer': 'cat',
          'grade': '2',
          'attemptsUsed': 1,
        } else ...{
          'operation': 'addition',
          'givenAnswer': '5',
          'problemState': {'first': 2, 'second': 3},
        },
      };
      if (phase == 'prepare') {
        expect(
          await pending.hasPending(),
          isFalse,
          reason: 'Use a fresh run ID.',
        );
        await pending.enqueue(receipt);
        await expectLater(pending.flush(), throwsA(isA<ApiException>()));
        expect(await pending.hasPending(), isTrue);
      } else {
        expect(
          await pending.hasPending(),
          isTrue,
          reason: 'Preparation must run in a previous app process.',
        );
        final otherChild = PendingPractice(api: api, childId: 3, kind: kind);
        expect(await otherChild.flush(), isFalse);
        expect(await pending.flush(), isTrue);
        expect(await pending.hasPending(), isFalse);
        expect(await pending.flush(), isFalse);
      }
      expect(api.writes.last, receipt);
    }
    expect(api.writes.length, 2);
  });
}
