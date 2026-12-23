import 'dart:convert';
import 'package:uuid/uuid.dart';
import '../../data/mobile_api.dart';
import '../../data/device_session_store.dart';

class RecipeGeneration {
  RecipeGeneration({
    required this.api,
    required this.childId,
    DeviceSessionStore? store,
  }) : store = store ?? const SecureDeviceSessionStore();
  final MobileApi api;
  final int childId;
  final DeviceSessionStore store;
  Map<String, dynamic>? request;
  String? _rejectedKey;
  bool get rejected => request != null && request!['key'] == _rejectedKey;
  String get _key => '${api.origin.origin}/recipe-generation/v1/$childId';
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

  Future<void> _restore() async {
    try {
      final raw = await store.read(_key);
      final parsed = raw == null
          ? null
          : jsonDecode(raw) as Map<String, dynamic>;
      if (parsed != null &&
          (parsed['action'] != 'generate' ||
              parsed['childId'] != childId ||
              parsed['key'] is! String ||
              parsed['favoriteId'] is! String)) {
        throw const FormatException();
      }
      request = parsed == null ? null : Map.unmodifiable(parsed);
    } catch (_) {
      throw const ApiException(
        'Saved recipe request could not be read. Unlock your phone and retry.',
      );
    }
  }

  Future<void> restore() => _serial(_restore);

  Future<void> _checkReceipt() async {
    final previous = request;
    await _restore();
    if (previous != null && request?['key'] != previous['key']) {
      request = previous;
      throw const ApiException(
        'The saved recipe request changed. Reopen recipe generation to recover it.',
        409,
      );
    }
  }

  Future<void> _clear() async {
    try {
      await store.delete(_key);
    } catch (_) {
      throw const ApiException(
        'The saved recipe request could not be cleared. Please retry.',
      );
    }
    request = null;
    _rejectedKey = null;
  }

  Future<void> prepare(String favoriteId) => _serial(() async {
    await _restore();
    if (request != null) {
      throw const ApiException('Resolve the saved recipe request first.');
    }
    final next = {
      'action': 'generate',
      'childId': childId,
      'favoriteId': favoriteId,
      'key': const Uuid().v4(),
    };
    try {
      await store.write(_key, jsonEncode(next));
    } catch (_) {
      throw const ApiException(
        'Request could not be stored securely. Nothing was submitted.',
      );
    }
    request = Map.unmodifiable(next);
  });
  Future<Map<String, dynamic>> submit() => _serial(() async {
    await _checkReceipt();
    if (request == null) throw const ApiException('No saved recipe request.');
    _rejectedKey = null;
    try {
      return await api.request('POST', '/api/settings/games', body: request);
    } on ApiException catch (e) {
      if ([400, 404, 409].contains(e.status)) {
        _rejectedKey = request!['key'] as String;
      }
      rethrow;
    }
  });
  Future<Map<String, dynamic>?> recover() => _serial(() async {
    await _checkReceipt();
    if (request == null) return null;
    final result = await api.request(
      'GET',
      '/api/settings/mobile/generation?childId=$childId&key=${request!['key']}',
    );
    return result['job'] as Map<String, dynamic>?;
  });
  Future<void> discardRejected() => _serial(() async {
    await _checkReceipt();
    if (!rejected) {
      throw const ApiException('The server has not confirmed rejection.');
    }
    final result = await api.request(
      'GET',
      '/api/settings/mobile/generation?childId=$childId&key=${request!['key']}',
    );
    if (result['job'] != null) {
      throw const ApiException(
        'A job exists for this request. Refresh its status instead.',
      );
    }
    await _clear();
  });
  static bool terminal(Map job) => [
    'failed',
    'cancelled',
    'published',
    'ready_for_preview',
    'needs_parent_input',
  ].contains(job['status']);
  Future<void> finish() => _serial(() async {
    await _checkReceipt();
    if (request == null) return;
    final result = await api.request(
      'GET',
      '/api/settings/mobile/generation?childId=$childId&key=${request!['key']}',
    );
    final job = result['job'];
    if (job is! Map || !terminal(job)) {
      throw const ApiException(
        'Confirm the existing job is finished before starting another.',
      );
    }
    await _clear();
  });
}
