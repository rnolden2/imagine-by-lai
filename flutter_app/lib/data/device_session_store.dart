import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class DeviceSessionStore {
  Future<String?> read(String origin);
  Future<void> write(String origin, String value);
  Future<void> delete(String origin);
}

class SecureDeviceSessionStore implements DeviceSessionStore {
  const SecureDeviceSessionStore();
  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );
  String _key(String origin) => 'imagine.device.v1.$origin';
  @override
  Future<String?> read(String origin) => _storage.read(key: _key(origin));
  @override
  Future<void> write(String origin, String value) =>
      _storage.write(key: _key(origin), value: value);
  @override
  Future<void> delete(String origin) => _storage.delete(key: _key(origin));
}
