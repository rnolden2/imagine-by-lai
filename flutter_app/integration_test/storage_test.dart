import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:imagine_by_lai/data/device_session_store.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('platform secure storage roundtrip and origin isolation', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(child: Text('Secure storage verification')),
        ),
      ),
    );
    const store = SecureDeviceSessionStore();
    final key =
        'https://storage-test-${DateTime.now().microsecondsSinceEpoch}.invalid';
    try {
      await store.write(key, 'disposable-test-value');
      expect(
        await const SecureDeviceSessionStore().read(key),
        'disposable-test-value',
      );
      expect(await store.read('$key/other-origin'), isNull);
      await store.delete(key);
      expect(await store.read(key), isNull);
    } finally {
      await store.delete(key);
    }
  });
}
