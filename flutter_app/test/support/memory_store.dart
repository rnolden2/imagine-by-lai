import 'package:imagine_by_lai/data/device_session_store.dart';

class MemoryStore implements DeviceSessionStore {
  final values = <String, String>{};
  bool failWrite = false;
  @override
  Future<String?> read(String origin) async => values[origin];
  @override
  Future<void> write(String origin, String value) async {
    if (failWrite) throw StateError('storage unavailable');
    values[origin] = value;
  }

  @override
  Future<void> delete(String origin) async {
    values.remove(origin);
  }
}
