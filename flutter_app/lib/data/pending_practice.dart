import 'dart:convert';
import 'device_session_store.dart';
import 'mobile_api.dart';

/// One durable receipt per child/activity. New work cannot replace an unsaved result.
/// Operations share a queue across screen instances to avoid overwriting a late save.
class PendingPractice {
  PendingPractice({
    required this.api,
    required this.childId,
    required this.kind,
    DeviceSessionStore? store,
  }) : store = store ?? const SecureDeviceSessionStore() {
    if (childId <= 0 || !['math', 'spelling'].contains(kind)) {
      throw ArgumentError('Invalid practice scope');
    }
  }
  final MobileApi api;
  final int childId;
  final String kind;
  final DeviceSessionStore store;
  String get _key => '${api.origin.origin}/practice/v1/$kind/$childId';
  static final Map<String, Future<void>> _queues = {};

  Future<T> _serial<T>(Future<T> Function() action) {
    final previous = _queues[_key] ?? Future<void>.value();
    final result = previous.then((_) => action());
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

  Future<Map<String, dynamic>?> _read() async {
    String? value;
    try {
      value = await store.read(_key);
    } catch (_) {
      throw const ApiException(
        'The pending result could not be read securely. Please unlock your phone and try again.',
      );
    }
    if (value == null) return null;
    try {
      final receipt = jsonDecode(value) as Map<String, dynamic>;
      if (receipt['childId'] != childId ||
          receipt['eventId'] is! String ||
          receipt['occurredAt'] is! String) {
        throw const FormatException();
      }
      return receipt;
    } catch (_) {
      throw const ApiException(
        'The pending result is damaged and cannot be synced. You can discard it and start a new session.',
        409,
      );
    }
  }

  Future<void> _write(Map<String, dynamic> receipt) async {
    try {
      await store.write(_key, jsonEncode(receipt));
    } catch (_) {
      throw const ApiException(
        'The result could not be stored securely on this phone. Please try again.',
      );
    }
  }

  Future<void> _delete() async {
    try {
      await store.delete(_key);
    } catch (_) {
      throw const ApiException(
        'The saved result could not be cleared locally. Retrying is safe.',
      );
    }
  }

  Future<bool> hasPending() => _serial(() async => await _read() != null);
  Future<void> enqueue(Map<String, dynamic> receipt) => _serial(() async {
    if (receipt['childId'] != childId ||
        receipt['eventId'] is! String ||
        receipt['occurredAt'] is! String) {
      throw ArgumentError('Invalid receipt');
    }
    final pending = await _read();
    String canonical(Map<String, dynamic> data) => jsonEncode(
      Map.fromEntries(
        data.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
      ),
    );
    if (pending != null && canonical(pending) != canonical(receipt)) {
      throw const ApiException(
        'A previous result is waiting to save. Recover it before starting another.',
      );
    }
    await _write(receipt);
  });
  Future<bool> flush() => _serial(() async {
    final receipt = await _read();
    if (receipt == null) return false;
    final occurred = DateTime.tryParse(receipt['occurredAt'] as String);
    if (occurred == null ||
        DateTime.now().difference(occurred) > const Duration(hours: 24)) {
      throw const ApiException(
        'This result is too old to sync. Results must be saved within 24 hours.',
        409,
      );
    }
    final response = await api.request('POST', '/api/$kind', body: receipt);
    if (response['success'] != true) {
      throw const ApiException('The result could not be saved.');
    }
    await _delete();
    return true;
  });

  /// Only called after the user explicitly chooses to discard an expired/conflicting result.
  Future<void> discard() => _serial(_delete);
}
