import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imagine_by_lai/data/mobile_api.dart';
import 'package:imagine_by_lai/main.dart';
import 'support/fake_auth.dart';

class LifecycleApi extends MobileApi {
  LifecycleApi(FakeAuth auth)
    : super(Uri.parse('https://project.example'), auth: auth);
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async => {
    'parent': true,
    'children': [
      {'id': 2, 'name': 'Lai', 'grade': '2'},
    ],
    'profiles': <Map<String, dynamic>>[],
  };
}

Future<(FakeAuth, LifecycleApi)> openAccount(WidgetTester tester) async {
  final auth = FakeAuth(signedIn: true, unlocked: true);
  final api = LifecycleApi(auth);
  addTearDown(api.close);
  addTearDown(auth.close);
  tester.view.physicalSize = const Size(800, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ImagineApp(api: api));
  await tester.tap(find.text('My learning'));
  await tester.pumpAndSettle();
  return (auth, api);
}

Future<void> background(WidgetTester tester) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
  await tester.pumpAndSettle();
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'backgrounding locks parent settings but keeps the account screen',
    (tester) async {
      final (auth, _) = await openAccount(tester);
      expect(find.text('Lock parent access'), findsOneWidget);

      await background(tester);
      expect(auth.locks, 1);
      expect(auth.parentUnlocked, isFalse);
      expect(auth.signedIn, isTrue);
      expect(find.text('Parent connection'), findsOneWidget);
      expect(find.text('Lai'), findsOneWidget);
      expect(find.text('Unlock parent settings'), findsOneWidget);
      expect(find.text('Manage child profiles'), findsNothing);
    },
  );

  testWidgets('backgrounding closes an open parent screen', (tester) async {
    final (auth, _) = await openAccount(tester);
    await tester.tap(find.text('Manage child profiles'));
    await tester.pumpAndSettle();
    expect(find.text('Child profiles'), findsOneWidget);

    await background(tester);
    expect(auth.parentUnlocked, isFalse);
    expect(find.text('Child profiles'), findsNothing);
    expect(find.text('Parent connection'), findsOneWidget);
    expect(find.text('Unlock parent settings'), findsOneWidget);
  });

  testWidgets('backgrounding keeps a child where they were', (tester) async {
    final (auth, _) = await openAccount(tester);
    await tester.tap(find.text('Lai'));
    await tester.pumpAndSettle();
    expect(find.text('Hello, Lai'), findsOneWidget);

    await background(tester);
    expect(auth.parentUnlocked, isFalse);
    expect(find.text('Hello, Lai'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Parent connection'), findsOneWidget);
    expect(find.text('Manage child profiles'), findsNothing);
  });

  testWidgets('backgrounding keeps offline Space Math where it was', (
    tester,
  ) async {
    await tester.pumpWidget(const ImagineApp());
    await tester.tap(find.text('Space Math'));
    await tester.pumpAndSettle();
    await background(tester);
    expect(find.text('Explore another planet'), findsNothing);
    expect(find.textContaining('planets visited'), findsOneWidget);
  });
}
