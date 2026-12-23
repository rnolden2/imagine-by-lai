import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imagine_by_lai/data/mobile_api.dart';
import 'package:imagine_by_lai/features/parent/utilities_screen.dart';
import 'package:imagine_by_lai/features/parent/allowance_reset.dart';
import 'support/memory_store.dart';

class UtilityApi extends MobileApi {
  UtilityApi() : super(Uri.parse('https://app.example'));
  bool fail = false;
  final writes = <Map<String, dynamic>>[];
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    if (method == 'POST') {
      writes.add(Map.of(body!));
      if (fail) throw const ApiException('Response lost', 503);
      return {'ok': true};
    }
    return {
      'children': [
        {'id': 2, 'name': 'Sam'},
      ],
      'lessons': [],
      'devices': [],
      'nextLessonOffset': null,
      'nextDeviceOffset': null,
    };
  }
}

void main() {
  test(
    'allowance reset keeps its key after lost acceptance and storage failure prevents POST',
    () async {
      final api = UtilityApi()..fail = true, store = MemoryStore();
      addTearDown(api.close);
      await expectLater(
        AllowanceReset(api, store: store).submit(),
        throwsA(isA<ApiException>()),
      );
      api.fail = false;
      await AllowanceReset(api, store: store).submit();
      expect(api.writes.last, api.writes.first);
      expect(store.values, isEmpty);
      store.failWrite = true;
      await expectLater(
        AllowanceReset(api, store: store).submit(),
        throwsA(isA<ApiException>()),
      );
      expect(api.writes.length, 2);
    },
  );
  testWidgets('history clearing explains its scope and requires confirmation', (
    tester,
  ) async {
    final api = UtilityApi();
    addTearDown(api.close);
    await tester.pumpWidget(MaterialApp(home: UtilitiesScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear learning history'));
    await tester.pumpAndSettle();
    final clear = find.text('Clear this child’s math history');
    await tester.scrollUntilVisible(
      clear,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(api.writes, isEmpty);
    expect(find.textContaining('math results for Sam'), findsOneWidget);
    await tester.tap(find.text('Go back'));
    await tester.pumpAndSettle();
    expect(api.writes, isEmpty);
    await tester.tap(clear);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm change'));
    await tester.pumpAndSettle();
    expect(api.writes.single, {
      'action': 'math_clear',
      'childId': 2,
      'confirmation': 'CLEAR',
    });
  });
}
