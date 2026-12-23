import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imagine_by_lai/data/mobile_api.dart';
import 'package:imagine_by_lai/features/account/account_screen.dart';
import 'support/fake_auth.dart';

class AccountFixture extends MobileApi {
  AccountFixture(FakeAuth auth)
    : super(Uri.parse('https://project.example'), auth: auth);
  Map<String, bool>? games;
  final paths = <String>[];
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    paths.add(path);
    return {
      'version': 2,
      'parent': true,
      if (games != null) 'games': games,
      'children': [
        {'id': 2, 'name': 'Lai', 'grade': '2'},
      ],
    };
  }
}

void main() {
  testWidgets(
    'child menu respects disabled Word Kitchen without hiding learning',
    (tester) async {
      final auth = FakeAuth(signedIn: true);
      final api = AccountFixture(auth)
        ..games = {'games': true, 'kitchen': false, 'generation': false};
      addTearDown(api.close);
      addTearDown(auth.close);
      await tester.pumpWidget(MaterialApp(home: AccountScreen(api: api)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lai'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Word Kitchen is temporarily unavailable'),
        findsOneWidget,
      );
      expect(find.text('Word Kitchen'), findsNothing);
      for (final title in [
        'Math adventure',
        'My storybooks',
        'Spelling garden',
      ]) {
        await tester.scrollUntilVisible(
          find.text(title),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text(title), findsOneWidget);
      }
    },
  );

  testWidgets(
    'signing in lists children; parent settings lock and unlock with the password',
    (tester) async {
      final auth = FakeAuth();
      final api = AccountFixture(auth);
      addTearDown(api.close);
      addTearDown(auth.close);
      await tester.pumpWidget(MaterialApp(home: AccountScreen(api: api)));
      await tester.pumpAndSettle();
      expect(find.text('Sign in'), findsOneWidget);
      expect(find.text('Lai'), findsNothing);
      expect(api.paths, isEmpty);

      await tester.enterText(find.byType(TextField).first, 'wrong');
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Incorrect email or password'),
        findsOneWidget,
      );
      expect(auth.signedIn, isFalse);

      await tester.enterText(find.byType(TextField).first, 'secret');
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(api.paths, ['/api/mobile/bootstrap']);
      expect(find.text('Lai'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Lock parent access'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Manage child profiles'), findsOneWidget);

      await tester.tap(find.text('Lock parent access'));
      await tester.pumpAndSettle();
      expect(find.text('Manage child profiles'), findsNothing);
      expect(find.text('Lai'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Unlock parent settings'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Unlock parent settings'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'secret');
      await tester.tap(find.text('Unlock'));
      await tester.pumpAndSettle();
      expect(auth.parentUnlocked, isTrue);
      await tester.scrollUntilVisible(
        find.text('Manage child profiles'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Manage child profiles'), findsOneWidget);
    },
  );

  testWidgets('signing out requires confirmation and returns to the form', (
    tester,
  ) async {
    final auth = FakeAuth(signedIn: true, unlocked: true);
    final api = AccountFixture(auth);
    addTearDown(api.close);
    addTearDown(auth.close);
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: AccountScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out on this phone'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Stay signed in'));
    await tester.pumpAndSettle();
    expect(auth.signedIn, isTrue);
    await tester.tap(find.text('Sign out on this phone'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(auth.signedIn, isFalse);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Lai'), findsNothing);
  });
}
