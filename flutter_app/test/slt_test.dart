import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imagine_by_lai/features/slt_screen.dart';

void main() {
  testWidgets('opens the bundled bank, finishes a round and switches grades', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: SltScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('TK'));
    await tester.pumpAndSettle();
    for (var i = 1; i <= 5; i++) {
      expect(find.text('Question $i of 5'), findsOneWidget);
      expect(find.byType(OutlinedButton), findsNWidgets(2));
      await tester.tap(find.byType(OutlinedButton).first);
      await tester.pumpAndSettle();
      expect(find.text('Hear why'), findsOneWidget);
      final next = find.text(i == 5 ? 'See results' : 'Next question');
      await tester.ensureVisible(next);
      await tester.pumpAndSettle();
      await tester.tap(next);
      await tester.pumpAndSettle();
    }
    expect(find.text('Round complete!'), findsOneWidget);
    await tester.tap(find.text('Next round'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Round 2'), findsOneWidget);
    await tester.tap(find.text('Change grade'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Grade 5'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byType(OutlinedButton).at(2), 100);
    await tester.pumpAndSettle();
    expect(find.byType(OutlinedButton), findsNWidgets(3));
  });
}
