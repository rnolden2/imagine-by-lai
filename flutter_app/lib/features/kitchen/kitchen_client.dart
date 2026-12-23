import 'dart:convert';
import 'package:uuid/uuid.dart';
import '../../data/mobile_api.dart';
import '../../data/device_session_store.dart';

/// One durable, immutable command per child. No new move can replace an uncertain one.
class KitchenClient {
  KitchenClient({
    required this.api,
    required this.childId,
    DeviceSessionStore? store,
  }) : store = store ?? const SecureDeviceSessionStore();
  final MobileApi api;
  final int childId;
  final DeviceSessionStore store;
  Map<String, dynamic>? pending;
  bool rejected = false;
  static final Map<String, Future<void>> _queues = {};
  Future<T> _serial<T>(Future<T> Function() action) {
    final result = (_queues[_key] ?? Future<void>.value()).then(
      (_) => action(),
    );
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

  Future<void> restore() => _serial(_restore);
  Future<Map<String, dynamic>> retry() => _serial(() async {
    await _restore();
    return _retry();
  });
  Future<void> discardRejected() => _serial(() async {
    final rejectedReceipt = pending == null ? null : jsonEncode(pending);
    if (!rejected || rejectedReceipt == null) {
      throw const ApiException('The move has not been confirmed rejected.');
    }
    await _restore();
    if (jsonEncode(pending) != rejectedReceipt) {
      throw const ApiException('Saved progress changed. Reload the kitchen.');
    }
    await store.delete(_key);
    pending = null;
    rejected = false;
  });

  String get _key => '${api.origin.origin}/kitchen/v1/$childId';
  Future<void> _restore() async {
    try {
      final raw = await store.read(_key);
      pending = raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
      if (pending != null &&
          (pending!['actor'] is! String ||
              pending!['body'] is! Map ||
              pending!['childId'] != childId)) {
        throw const FormatException();
      }
    } catch (_) {
      throw const ApiException(
        'Saved kitchen progress could not be read. Unlock your phone and try again.',
      );
    }
  }

  Future<String> _actor() async =>
      (await api.request('GET', '/api/mobile/session'))['actor'] as String;
  Future<Map<String, dynamic>> start(
    String revision,
    int duration, {
    bool preview = false,
  }) => _prepare(null, {
    'childId': childId,
    'revisionId': revision,
    'duration': duration,
    'key': const Uuid().v4(),
    if (preview) 'preview': true,
  });
  Future<Map<String, dynamic>> move(
    Map<String, dynamic> game,
    String type, [
    Map<String, dynamic> payload = const {},
  ]) {
    if (game['childId'] != childId) {
      throw const ApiException('This kitchen belongs to another child.');
    }
    return _prepare(game['id'] as String, {
      'eventId': const Uuid().v4(),
      'expectedSequence': game['sequence'],
      'stepId': (game['step'] as Map)['id'],
      'type': type,
      'payload': payload,
    });
  }

  Future<Map<String, dynamic>> _prepare(
    String? sessionId,
    Map<String, dynamic> body,
  ) => _serial(() async {
    await _restore();
    if (pending != null) {
      throw const ApiException('Retry the saved kitchen move first.');
    }
    final receipt = {
      'actor': await _actor(),
      'childId': childId,
      'sessionId': sessionId,
      'body': body,
    };
    try {
      await store.write(_key, jsonEncode(receipt));
    } catch (_) {
      throw const ApiException(
        'The move could not be saved securely. Nothing was submitted.',
      );
    }
    pending = receipt;
    return _retry();
  });

  Future<Map<String, dynamic>> _retry() async {
    if (pending == null) throw const ApiException('No saved kitchen move.');
    if (await _actor() != pending!['actor']) {
      throw const ApiException(
        'Sign in with the same parent or authorized device to recover this move.',
      );
    }
    final sessionId = pending!['sessionId'] as String?;
    final path = sessionId == null
        ? '/api/games/word-kitchen/start'
        : '/api/games/word-kitchen/session/$sessionId';
    late Map<String, dynamic> result;
    rejected = false;
    try {
      result = await api.request(
        'POST',
        path,
        body: Map<String, dynamic>.from(pending!['body'] as Map),
      );
    } on ApiException catch (e) {
      rejected = [400, 404, 409, 410].contains(e.status);
      rethrow;
    }
    // Only remove after acceptance. A failed delete leaves an identical retry available.
    try {
      await store.delete(_key);
    } catch (_) {
      throw const ApiException(
        'The move was accepted but its saved receipt could not be cleared. Retry when your phone is unlocked.',
      );
    }
    pending = null;
    return result;
  }

  Future<Map<String, dynamic>> load(String id) async {
    final result = await api.request('GET', '/api/mobile/kitchen/session/$id');
    if (result['childId'] != childId) {
      throw const ApiException('This kitchen belongs to another child.');
    }
    return result;
  }
}
