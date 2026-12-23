import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'parent_session.dart';

class ApiException implements Exception {
  const ApiException(this.message, [this.status]);
  final String message;
  final int? status;
  @override
  String toString() => message;
}

class MobileApi {
  MobileApi(
    this.origin, {
    this.auth,
    http.Client? client,
    bool allowLoopbackHttp = false,
  }) : _client = client ?? http.Client() {
    final local = [
      'localhost',
      '127.0.0.1',
      '::1',
      '10.0.2.2',
    ].contains(origin.host);
    if (origin.host.isEmpty ||
        origin.userInfo.isNotEmpty ||
        origin.hasQuery ||
        origin.hasFragment ||
        !['', '/'].contains(origin.path) ||
        !(origin.scheme == 'https' ||
            allowLoopbackHttp && local && origin.scheme == 'http')) {
      throw ArgumentError(
        'API origin must be an HTTPS origin without a path or credentials.',
      );
    }
  }

  factory MobileApi.forSession(WebParentSession session) =>
      MobileApi(session.origin, auth: session, allowLoopbackHttp: true);
  final http.Client _client;
  final Uri origin;
  final ParentAuth? auth;

  bool _closed = false;

  /// Hides parent settings until the password is entered again.
  void lockParentLocally() => auth?.lockParent();

  void close() {
    _closed = true;
    _client.close();
  }

  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    if (_closed) throw const ApiException('Connection is closed.');
    final target = origin.resolve(path);
    if (target.origin != origin.origin) {
      throw ArgumentError('Cross-origin requests are forbidden.');
    }
    final confirmation =
        auth is WebParentSession &&
            method == 'POST' &&
            target.path == '/api/mobile/science/images'
        ? (auth as WebParentSession).takeScienceConfirmation()
        : null;
    final cookie = confirmation ?? await auth?.accessToken();
    if (cookie == null) throw const ApiException('Sign in to continue.', 401);
    try {
      final req = http.Request(method, target)..followRedirects = false;
      req.headers.addAll({
        'Origin': origin.origin,
        'Cookie': cookie,
        'Content-Type': 'application/json',
      });
      if (body != null) req.body = jsonEncode(body);
      final response = await _client
          .send(req)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 25));
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode >= 300) {
        throw ApiException(
          _message(response.statusCode, data),
          response.statusCode,
        );
      }
      if (data is! Map<String, dynamic>) {
        throw const ApiException('Unexpected server response.');
      }
      return data;
    } on http.ClientException {
      throw const ApiException('Could not connect.');
    } on TimeoutException {
      throw const ApiException('The connection timed out. Please try again.');
    } on FormatException {
      throw const ApiException('Unexpected server response.');
    }
  }

  static String _message(int status, Object? details) {
    if (details is Map && details['error'] is String) {
      final text = (details['error'] as String).trim();
      if (text.isNotEmpty && text.length <= 300) return text;
    }
    return switch (status) {
      401 => 'Sign in again to continue.',
      403 => 'This account is not a parent account for this family.',
      404 => 'The requested content is unavailable.',
      429 => 'Too many attempts. Please wait a few minutes.',
      _ => 'The server is unavailable. Please try again.',
    };
  }
}
