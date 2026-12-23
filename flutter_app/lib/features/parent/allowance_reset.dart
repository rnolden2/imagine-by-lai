import 'package:uuid/uuid.dart';
import '../../data/mobile_api.dart';
import '../../data/device_session_store.dart';

class AllowanceReset {
  AllowanceReset(this.api, {DeviceSessionStore? store})
    : store = store ?? const SecureDeviceSessionStore();
  final MobileApi api;
  final DeviceSessionStore store;
  String get _key => '${api.origin.origin}/recipe-allowance-reset/v1';
  static final Map<String, Future<void>> _queues = {};
  Future<void> submit() {
    final result = (_queues[_key] ?? Future<void>.value()).then((_) async {
      String? key;
      try {
        key = await store.read(_key);
        if (key == null) {
          key = const Uuid().v4();
          await store.write(_key, key);
        }
      } catch (_) {
        throw const ApiException(
          'Reset request could not be stored securely. Unlock your phone and retry.',
        );
      }
      await api.request(
        'POST',
        '/api/settings/games',
        body: {'action': 'reset_generation_limit', 'key': key},
      );
      try {
        await store.delete(_key);
      } catch (_) {
        throw const ApiException(
          'The reset was accepted. Retry to confirm it with the same saved key.',
        );
      }
    });
    final tail = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    _queues[_key] = tail;
    tail.then((_) {
      if (identical(_queues[_key], tail)) _queues.remove(_key);
    });
    return result;
  }
}
