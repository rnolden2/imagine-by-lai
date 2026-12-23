import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

import 'device_session_store.dart';
import 'mobile_api.dart';

/// The parent session on this phone.
///
/// Signing in keeps a session on the device so children can open their
/// activities without a parent present. Parent settings sit behind a local lock
/// that re-checks the password with the server before unlocking.
abstract interface class ParentAuth {
  /// The web application URL. Also namespaces device-local receipts.
  Uri get origin;
  bool get signedIn;
  bool get parentUnlocked;
  String? get email;

  /// Fires after sign-in, sign-out, lock and unlock.
  Stream<void> get changes;
  Future<void> restore();
  Future<void> signIn(String email, String password);
  Future<void> unlockParent(String password);

  /// Re-checks the parent's password for a single protected action without
  /// unlocking the parent settings.
  Future<void> confirmParent(String password);
  void lockParent();
  Future<void> signOut();

  /// A current access token for the mobile-api function, or null when signed out.
  Future<String?> accessToken();
  Future<void> close();
}

class WebParentSession implements ParentAuth {
  WebParentSession(
    this.origin, {
    DeviceSessionStore? store,
    http.Client? client,
  }) : _store = store,
       _client = client ?? http.Client() {
    MobileApi(origin, allowLoopbackHttp: true).close();
  }
  @override
  final Uri origin;
  final DeviceSessionStore? _store;
  final http.Client _client;
  final _changes = StreamController<void>.broadcast();
  String? _parent, _device, _confirmation;
  DateTime? _confirmedAt;
  String? takeScienceConfirmation() {
    final cookie = _confirmation;
    _confirmation = null;
    return _confirmedAt != null &&
            DateTime.now().difference(_confirmedAt!) <
                const Duration(seconds: 30)
        ? cookie
        : null;
  }

  @override
  String? email;
  @override
  bool get signedIn => _parent != null || _device != null;
  @override
  bool get parentUnlocked => _parent != null;
  @override
  Stream<void> get changes => _changes.stream;
  @override
  Future<String?> accessToken() async => _parent ?? _device;
  @override
  Future<void> restore() async {
    _device = await _store?.read(origin.origin);
    if (_device != null) {
      try {
        await _call('GET', '/api/mobile/session', cookie: _device);
      } on ApiException catch (e) {
        if (e.status == 403 || e.status == 401) {
          _device = null;
          await _store?.delete(origin.origin);
        } else {
          rethrow;
        }
      }
    }
    _changes.add(null);
  }

  Future<http.Response> _call(
    String method,
    String path, {
    String? cookie,
    Map<String, dynamic>? body,
  }) async {
    final r = http.Request(method, origin.resolve(path))
      ..followRedirects = false;
    r.headers.addAll({
      'Origin': origin.origin,
      'Content-Type': 'application/json',
      'Cookie': ?cookie,
    });
    if (body != null) r.body = jsonEncode(body);
    late http.Response response;
    try {
      response = await _client
          .send(r)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 25));
    } on TimeoutException {
      throw const ApiException('The connection timed out.');
    } on http.ClientException {
      throw const ApiException('Could not connect.');
    }
    if (response.statusCode >= 300) {
      throw ApiException(
        response.statusCode == 401
            ? 'Invalid parent password.'
            : 'Unable to verify access.',
        response.statusCode,
      );
    }
    return response;
  }

  String _cookie(http.Response r, String name) {
    final match = RegExp(
      '(?:^|, *)$name=([A-Za-z0-9._-]+)',
    ).firstMatch(r.headers['set-cookie'] ?? '');
    if (match == null) throw const ApiException('Missing session.');
    return '$name=${match.group(1)}';
  }

  Future<String> _login(String password) async => _cookie(
    await _call('POST', '/api/mobile/session', body: {'password': password}),
    'session',
  );
  @override
  Future<void> confirmParent(String password) async {
    _confirmation = await _login(password);
    _confirmedAt = DateTime.now();
  }

  @override
  Future<void> signIn(String email, String password) async {
    final parent = await _login(password);
    final info = jsonDecode(
      (await _call('GET', '/api/mobile/session', cookie: parent)).body,
    );
    final ids = info['childIds'] as List;
    if (ids.isNotEmpty) {
      final response = await _call(
        'POST',
        '/api/mobile/device',
        cookie: parent,
        body: {'childIds': ids},
      );
      _device = _cookie(response, 'word_kitchen_device');
      await _store?.write(origin.origin, _device!);
    }
    _parent = parent;
    this.email = email;
    _changes.add(null);
  }

  @override
  Future<void> unlockParent(String password) async {
    _parent = await _login(password);
    _changes.add(null);
  }

  @override
  void lockParent() {
    _confirmation = null;
    _parent = null;
    _changes.add(null);
  }

  @override
  Future<void> signOut() async {
    final device = _device;
    _device = null;
    _confirmation = null;
    _parent = null;
    email = null;
    await _store?.delete(origin.origin);
    _changes.add(null);
    if (device != null) {
      await _call('DELETE', '/api/mobile/device', cookie: device);
    }
  }

  @override
  Future<void> close() async {
    _client.close();
    await _changes.close();
  }
}
