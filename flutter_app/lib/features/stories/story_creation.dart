import 'dart:convert';
import 'package:uuid/uuid.dart';
import '../../data/mobile_api.dart';
import '../../data/device_session_store.dart';

class StoryJobStatus {
  StoryJobStatus.fromJson(Map<String, dynamic> data)
    : id = data['id'] as String,
      status = data['status'] as String,
      stage = data['stage'] as String,
      storyId = data['storyId'] as int?,
      errorCode = data['errorCode'] as String?;
  final String id, status, stage;
  final int? storyId;
  final String? errorCode;
  bool get terminal =>
      ['succeeded', 'partial', 'failed', 'cancelled'].contains(status);
  String get label => switch (status) {
    'succeeded' => 'Your story is ready!',
    'partial' => 'Your story is ready without an illustration.',
    'failed' => 'This story could not be completed.',
    'cancelled' => 'Story creation was cancelled.',
    _ =>
      stage == 'text'
          ? 'Writing your adventure…'
          : 'Painting your illustration…',
  };
}

class StoryCreation {
  StoryCreation({
    required this.api,
    required this.childId,
    DeviceSessionStore? store,
    this.imageOperation,
  }) : store = store ?? const SecureDeviceSessionStore();
  final MobileApi api;
  final int childId;
  final DeviceSessionStore store;
  final Map<String, dynamic>? imageOperation;
  String get _storageKey => imageOperation == null
      ? '${api.origin.origin}/story-request/v1/$childId'
      : '${api.origin.origin}/story-image-request/v1';
  Map<String, dynamic>? request;
  String? _rejectedKey;
  bool get rejected => request != null && request!['key'] == _rejectedKey;
  static final Map<String, Future<void>> _queues = {};

  Future<T> _serial<T>(Future<T> Function() action) {
    final result = (_queues[_storageKey] ?? Future<void>.value()).then(
      (_) => action(),
    );
    final tail = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    _queues[_storageKey] = tail;
    tail.then((_) {
      if (identical(_queues[_storageKey], tail)) _queues.remove(_storageKey);
    });
    return result;
  }

  Future<void> restore() => _serial(_restore);
  Future<void> _restore() async {
    try {
      final raw = await store.read(_storageKey);
      if (raw == null) {
        request = null;
        return;
      }
      final parsed = jsonDecode(raw) as Map<String, dynamic>;
      if (parsed['childId'] != childId ||
          parsed['key'] is! String ||
          parsed['actor'] is! String ||
          parsed['prompt'] is! String) {
        throw const FormatException();
      }
      request = Map.unmodifiable(parsed);
    } catch (_) {
      throw const ApiException(
        'Your saved story request could not be read. Unlock your phone and try again.',
      );
    }
  }

  Future<String> _actor() async {
    final session = await api.request('GET', '/api/mobile/session');
    if (session['actor'] is! String) {
      throw const ApiException(
        'Update the server before creating stories on mobile.',
      );
    }
    return session['actor'] as String;
  }

  Future<void> prepare(
    String prompt,
    List<String>? themes,
  ) => _serial(() async {
    await _restore();
    if (request != null) {
      throw const ApiException(
        'A saved request already exists. Reopen story creation to recover it.',
      );
    }
    final actor = await _actor();
    if (imageOperation != null && actor != 'parent') {
      throw const ApiException(
        'Parent access is required for image requests.',
        403,
      );
    }
    final receipt = Map<String, dynamic>.unmodifiable({
      'key': const Uuid().v4(),
      'actor': actor,
      'childId': childId,
      'prompt': prompt.trim(),
      'themes': imageOperation == null ? themes : null,
      ...?imageOperation,
    });
    try {
      await store.write(_storageKey, jsonEncode(receipt));
    } catch (_) {
      throw const ApiException(
        'The request could not be stored securely. Nothing has been submitted.',
      );
    }
    request = receipt;
  });

  Future<void> _checkActor() async {
    if (request == null) {
      throw const ApiException('No story request to resume.');
    }
    if (await _actor() != request!['actor']) {
      throw const ApiException(
        'Restore the original parent or child-device access to resume this story. No new request was submitted.',
        409,
      );
    }
  }

  StoryJobStatus? _job(Map<String, dynamic> response) {
    if (response['job'] == null) return null;
    try {
      return StoryJobStatus.fromJson(response['job'] as Map<String, dynamic>);
    } catch (_) {
      throw const ApiException(
        'The story status could not be read. Refresh to recover the accepted request.',
      );
    }
  }

  // A screen that still holds an older receipt must never act on its replacement.
  Future<void> _checkReceipt() async {
    final previous = request;
    final expectedKey = previous?['key'];
    await _restore();
    if (request == null ||
        (expectedKey != null && request!['key'] != expectedKey)) {
      request = previous;
      throw const ApiException(
        'The saved request changed. Reopen story creation to recover it.',
        409,
      );
    }
  }

  Future<StoryJobStatus?> recover() => _serial(() async {
    await _checkReceipt();
    return _recover();
  });

  Future<StoryJobStatus?> _recover() async {
    await _checkActor();
    return _job(
      await api.request(
        'GET',
        '/api/mobile/story-requests?key=${Uri.encodeQueryComponent(request!['key'] as String)}&actor=${Uri.encodeQueryComponent(request!['actor'] as String)}',
      ),
    );
  }

  Future<StoryJobStatus> submit() => _serial(() async {
    await _checkReceipt();
    await _checkActor();
    _rejectedKey = null;
    try {
      final job = _job(
        await api.request(
          'POST',
          request!.containsKey('kind')
              ? '/api/settings/mobile/story-images'
              : '/api/mobile/story-requests',
          body: request,
        ),
      );
      if (job == null) {
        throw const ApiException(
          'Acceptance could not be confirmed. Check the request status before trying again.',
        );
      }
      return job;
    } on ApiException catch (e) {
      // Authentication, conflicts, limits and network failures are recoverable;
      // they must never offer to forget an uncertain accepted request.
      if ([400, 404].contains(e.status)) {
        _rejectedKey = request!['key'] as String;
      }
      rethrow;
    }
  });

  Future<void> discardRejected() => _serial(() async {
    await _checkReceipt();
    if (!rejected) {
      throw const ApiException('The server has not confirmed rejection.');
    }
    if (await _recover() != null) {
      throw const ApiException(
        'A story job exists for this request. Check its status instead.',
      );
    }
    try {
      await store.delete(_storageKey);
    } catch (_) {
      throw const ApiException(
        'The rejected request could not be cleared. Please retry.',
      );
    }
    request = null;
    _rejectedKey = null;
  });

  Future<StoryJobStatus> refresh(String id) async {
    final job = _job(await api.request('GET', '/api/mobile/story-jobs/$id'));
    if (job == null) throw const ApiException('Story job is unavailable.');
    return job;
  }

  Future<StoryJobStatus> cancel(String id) async {
    final job = _job(await api.request('DELETE', '/api/mobile/story-jobs/$id'));
    if (job == null) {
      throw const ApiException(
        'Cancellation could not be confirmed. Refresh the status.',
      );
    }
    return job;
  }

  Future<void> finish(StoryJobStatus status) => _serial(() async {
    await _checkReceipt();
    if (!status.terminal) {
      throw const ApiException('The accepted job is still running.');
    }
    // Match the server job to this exact receipt before clearing it. An old
    // screen's completion must not erase a newer request from another screen.
    final recovered = await _recover();
    if (recovered == null || recovered.id != status.id) {
      throw const ApiException(
        'This completion does not match the saved story request.',
        409,
      );
    }
    if (!recovered.terminal) {
      throw const ApiException('The story is still running.');
    }
    try {
      await store.delete(_storageKey);
    } catch (_) {
      throw const ApiException(
        'The finished request could not be cleared locally. Please retry.',
      );
    }
    request = null;
  });
}
