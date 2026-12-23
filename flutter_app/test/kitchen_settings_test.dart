import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imagine_by_lai/data/mobile_api.dart';
import 'package:imagine_by_lai/features/parent/kitchen_settings_screen.dart';

class PreferencesApi extends MobileApi {
  PreferencesApi() : super(Uri.parse('https://app.example'));
  bool conflict = false;
  int revision = 3;
  final writes = <Map<String, dynamic>>[];
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    if (method == 'POST') {
      writes.add(body!);
      if (conflict) throw const ApiException('STATE_CONFLICT', 409);
      revision++;
      return {};
    }
    return {
      'settings': {
        'difficulty': 'standard',
        'targetMinutes': 8,
        'locale': 'en-US',
        'revision': revision,
        'excludedFoodConceptIds': ['legacy:food'],
      },
      'exclusions': [
        {'id': 'dairy', 'label': 'All dairy'},
      ],
      'notice': 'Using grade words.',
    };
  }
}

void main() {
  testWidgets(
    'saves exclusions with the current revision and preserves unlisted exclusions',
    (tester) async {
      final api = PreferencesApi();
      addTearDown(api.close);
      await tester.pumpWidget(
        MaterialApp(home: KitchenSettingsScreen(api: api, childId: 2)),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('All dairy'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('All dairy'));
      await tester.pump();
      await tester.scrollUntilVisible(
        find.text('Save kitchen preferences'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Save kitchen preferences'));
      await tester.pumpAndSettle();
      expect(api.writes.single['childId'], 2);
      expect(api.writes.single['settings'], containsPair('revision', 3));
      expect(
        (api.writes.single['settings'] as Map)['excludedFoodConceptIds'],
        containsAll(['legacy:food', 'dairy']),
      );
    },
  );
  testWidgets('conflicting saves cannot be retried until preferences reload', (
    tester,
  ) async {
    final api = PreferencesApi()..conflict = true;
    addTearDown(api.close);
    await tester.pumpWidget(
      MaterialApp(home: KitchenSettingsScreen(api: api, childId: 2)),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Save kitchen preferences'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Save kitchen preferences'));
    await tester.pumpAndSettle();
    final save = find.widgetWithText(FilledButton, 'Save kitchen preferences');
    await tester.scrollUntilVisible(
      save,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    expect(api.writes.length, 1);
  });
}
