import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:imagine_by_lai/data/mobile_api.dart';
import 'package:imagine_by_lai/data/parent_session.dart';

void main() {
  test(
    'locking drops parent credentials, scopes device access and rejects foreign origins',
    () async {
      final origin = Uri.parse('https://app.example');
      final client = MockClient((request) async {
        expect(request.headers['origin'], origin.origin);
        expect(request.followRedirects, isFalse);
        if (request.url.path == '/api/mobile/session' &&
            request.method == 'POST') {
          return http.Response(
            '{}',
            200,
            headers: {'set-cookie': 'session=admin_token; Path=/; HttpOnly'},
          );
        }
        if (request.url.path == '/api/mobile/session') {
          expect(request.headers['cookie'], 'session=admin_token');
          return http.Response('{"childIds":[1]}', 200);
        }
        if (request.url.path == '/api/mobile/device' &&
            request.method == 'POST') {
          expect(request.headers['cookie'], 'session=admin_token');
          return http.Response(
            '{}',
            200,
            headers: {'set-cookie': 'word_kitchen_device=device_token; Path=/'},
          );
        }
        expect(request.headers['cookie'], 'word_kitchen_device=device_token');
        return http.Response('{}', 200);
      });
      final session = WebParentSession(origin, client: client);
      final api = MobileApi(origin, auth: session, client: client);
      addTearDown(session.close);
      await session.signIn('parent', 'fixture');
      expect(session.parentUnlocked, isTrue);
      api.lockParentLocally();
      expect(session.parentUnlocked, isFalse);
      await api.request('GET', '/api/mobile/bootstrap');
      await expectLater(
        api.request('GET', 'https://foreign.example/'),
        throwsArgumentError,
      );
      await session.signOut();
      expect(session.signedIn, isFalse);
    },
  );
}
