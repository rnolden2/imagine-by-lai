import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:imagine_by_lai/main.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('native home, math, science and parent navigation', (
    tester,
  ) async {
    await tester.pumpWidget(const ImagineApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('My learning'));
    await tester.pumpAndSettle();
    expect(find.text('Parent connection'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Space Math'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Space Math'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('A little hint'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('A little hint'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Start at'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Science Constellation'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Science Constellation'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byType(TextField),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(find.byType(TextField), 'Keep an ice cube');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Keep an ice cube frozen'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Keep an ice cube frozen'));
    await tester.pumpAndSettle();
    expect(find.text('Before you begin'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Try it together'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('Place equal ice cubes'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
