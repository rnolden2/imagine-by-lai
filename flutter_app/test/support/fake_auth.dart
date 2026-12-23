import 'dart:async';
import 'package:imagine_by_lai/data/mobile_api.dart';
import 'package:imagine_by_lai/data/parent_session.dart';

/// In-memory parent account for widget tests.
class FakeAuth implements ParentAuth {
  FakeAuth({
    this.signedIn = false,
    bool unlocked = false,
    this.password = 'secret',
  }) : _unlocked = unlocked;
  @override
  bool signedIn;
  bool _unlocked;
  final String password;
  int locks = 0;
  final _changes = StreamController<void>.broadcast();
  @override
  Uri get origin => Uri.parse('https://project.example');
  @override
  bool get parentUnlocked => signedIn && _unlocked;
  @override
  String? get email => signedIn ? 'parent@example.com' : null;
  @override
  Stream<void> get changes => _changes.stream;
  @override
  Future<void> restore() async {}
  @override
  Future<void> signIn(String email, String givenPassword) async {
    if (givenPassword != password) {
      throw const ApiException(
        'Incorrect email or password. Please try again.',
        400,
      );
    }
    signedIn = true;
    _unlocked = true;
    _changes.add(null);
  }

  @override
  Future<void> unlockParent(String givenPassword) =>
      signIn('parent@example.com', givenPassword);
  int confirmations = 0;
  @override
  Future<void> confirmParent(String givenPassword) async {
    if (!signedIn) throw const ApiException('Sign in to continue.', 401);
    if (givenPassword != password) {
      throw const ApiException(
        'Incorrect email or password. Please try again.',
        400,
      );
    }
    confirmations++;
  }

  @override
  void lockParent() {
    _unlocked = false;
    locks++;
    _changes.add(null);
  }

  @override
  Future<void> signOut() async {
    signedIn = false;
    _unlocked = false;
    _changes.add(null);
  }

  @override
  Future<String?> accessToken() async => signedIn ? 'token' : null;
  @override
  Future<void> close() => _changes.close();
}
