import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imagine_by_lai/features/kitchen/cooking_gesture.dart';

void main() {
  testWidgets('gesture completes once, with a button alternative', (
    tester,
  ) async {
    var completed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CookingGesture(
            mechanic: 'stir',
            label: 'Mix the bowl',
            onComplete: () => completed++,
          ),
        ),
      ),
    );
    final target = find.byKey(const ValueKey('cooking-touch-area'));
    final gesture = await tester.startGesture(tester.getCenter(target));
    for (var i = 0; i < 8; i++) {
      await gesture.moveBy(Offset(i.isEven ? 60 : -60, 0));
      await tester.pump();
    }
    await gesture.up();
    expect(completed, 1);
    await tester.tap(find.text('Mix the bowl'));
    await tester.pump();
    expect(completed, 1);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CookingGesture(
            key: const ValueKey('new'),
            mechanic: 'pour',
            label: 'Pour into bowl',
            onComplete: () => completed++,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Pour into bowl'));
    await tester.pump();
    expect(completed, 2);
  });
  testWidgets('timer stops in the background and never automatically submits', (
    tester,
  ) async {
    var completed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CookingGesture(
            mechanic: 'timer',
            label: 'Serve it',
            onComplete: () => completed++,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    final before = tester
        .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
        .value;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 5));
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      before,
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 4));
    expect(completed, 0);
    expect(find.text('Ready!'), findsOneWidget);
    await tester.tap(find.text('Serve it (skip wait)'));
    expect(completed, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('disabled gestures cannot submit', (tester) async {
    var completed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CookingGesture(
            mechanic: 'slice',
            label: 'Slice',
            disabled: true,
            onComplete: () => completed++,
          ),
        ),
      ),
    );
    await tester.drag(
      find.byKey(const ValueKey('cooking-touch-area')),
      const Offset(300, 0),
    );
    await tester.tap(find.text('Slice'));
    expect(completed, 0);
  });
}
