import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imagine_by_lai/data/mobile_api.dart';
import 'package:imagine_by_lai/features/science/catalog.dart';
import 'package:imagine_by_lai/features/science/science_images.dart';
import 'package:imagine_by_lai/features/science/science_screen.dart';
import 'support/fake_auth.dart';

class ScienceApi extends MobileApi {
  ScienceApi(FakeAuth auth)
    : super(Uri.parse('https://project.example'), auth: auth);
  final posts = <Map<String, dynamic>>[];
  final images = <Map<String, dynamic>>[];
  int lists = 0;
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    if (path != '/api/mobile/science/images') {
      throw ApiException('Unexpected path $path', 404);
    }
    if (method == 'POST') {
      posts.add(Map.of(body!));
      final row = {
        'activityId': body['activityId'],
        'kind': body['kind'],
        'status': 'pending',
        'url': null,
        'errorCode': null,
      };
      images.add(row);
      return {'image': row};
    }
    lists++;
    return {'images': images};
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'full catalog retains instructions, safety, and related links',
    () async {
      final catalog = await ScienceCatalog.load();
      expect(catalog.activities.length, 148);
      expect(catalog.activities.map((a) => a.id).toSet().length, 148);
      for (final a in catalog.activities) {
        expect(a.strings('steps').length, greaterThanOrEqualTo(3));
        expect(a.strings('safety'), isNotEmpty);
        expect(a.records('materials'), isNotEmpty);
        expect(catalog.subjects.any((s) => s.id == a.subject), isTrue);
        expect(catalog.related(a).any((r) => r.id == a.id), isFalse);
      }
    },
  );
  test('search and filters combine', () async {
    final catalog = await ScienceCatalog.load();
    expect(
      catalog.filter(query: 'ice cube').any((a) => a.id == 'ice-insulation'),
      isTrue,
    );
    expect(catalog.filter(query: 'zzzzzz'), isEmpty);
    final results = catalog.filter(
      age: 5,
      setting: 'indoor',
      maxMinutes: 30,
      adult: 'nearby',
    );
    expect(results, isNotEmpty);
    for (final a in results) {
      expect(a.number('ageMin'), lessThanOrEqualTo(5));
      expect(a.number('activeMinutes'), lessThanOrEqualTo(30));
      expect(['indoor', 'either'], contains(a.text('setting')));
      expect(a.text('adult'), 'nearby');
    }
  });
  testWidgets('search opens activity instructions', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ScienceScreen()));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byType(TextField),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(find.byType(TextField), 'Keep an ice cube');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Keep an ice cube frozen'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Keep an ice cube frozen'));
    await tester.pumpAndSettle();
    expect(find.text('Before you begin'), findsOneWidget);
    expect(find.textContaining('Keep meltwater'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Try it together'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(
      find.textContaining('Place equal ice cubes', skipOffstage: false),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Place equal ice cubes'), findsOneWidget);
  });

  testWidgets('phone layout keeps filters in a drawer with a count badge', (
    tester,
  ) async {
    final catalog = (await tester.runAsync(ScienceCatalog.load))!;
    Future<void> settle() => tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 10),
    );
    await tester.pumpWidget(MaterialApp(home: ScienceScreen(catalog: catalog)));
    await settle();
    expect(find.text('Filters'), findsNothing);
    await tester.tap(find.byTooltip('Filters'));
    await settle();
    expect(find.text('Filters'), findsOneWidget);
    await tester.tap(find.text('Physics').last);
    await settle();
    expect(find.text('Filters'), findsNothing, reason: 'drawer closes');
    await tester.scrollUntilVisible(
      find.text('Clear filters'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Clear filters'), findsOneWidget);
    expect(find.byType(Badge), findsOneWidget);
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isTrue);
  });

  testWidgets('wide layout shows the filter panel and activity menu inline', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1300, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final catalog = (await tester.runAsync(ScienceCatalog.load))!;
    await tester.pumpWidget(MaterialApp(home: ScienceScreen(catalog: catalog)));
    await tester.pumpAndSettle();
    expect(find.text('Filters'), findsOneWidget);
    expect(find.byTooltip('Filters'), findsNothing);
    await tester.tap(find.text('Keep an ice cube frozen'));
    await tester.pumpAndSettle();
    expect(find.text('On this page'), findsOneWidget);
    expect(find.byTooltip('Activity menu'), findsNothing);
    expect(
      find.textContaining('Connect a parent account'),
      findsWidgets,
      reason: 'offline hint in the menu',
    );
    final tile = tester.widget<ListTile>(
      find.widgetWithText(ListTile, 'Generate experiment picture'),
    );
    expect(tile.enabled, isFalse);
  });

  testWidgets(
    'generating a picture asks for the parent password and shows the result',
    (tester) async {
      final auth = FakeAuth(signedIn: true, unlocked: false);
      final api = ScienceApi(auth);
      addTearDown(api.close);
      addTearDown(auth.close);
      final catalog = (await tester.runAsync(ScienceCatalog.load))!;
      final activity = catalog.activities.firstWhere(
        (a) => a.id == 'ice-insulation',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: ScienceDetail(catalog: catalog, activity: activity, api: api),
        ),
      );
      await tester.pumpAndSettle();
      expect(api.lists, 1, reason: 'pictures load with the screen');
      expect(find.textContaining('No pictures yet'), findsOneWidget);
      await tester.tap(find.byTooltip('Activity menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Generate experiment picture'));
      await tester.pumpAndSettle();
      expect(find.text('Parent check'), findsOneWidget);
      expect(api.posts, isEmpty);
      await tester.enterText(find.byType(TextField), 'wrong');
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Incorrect email or password'),
        findsOneWidget,
      );
      expect(api.posts, isEmpty);
      await tester.enterText(find.byType(TextField), 'secret');
      await tester.tap(find.text('Continue'));
      // A pending picture shows an indeterminate progress bar, so settle by
      // pumping fixed frames instead of waiting for animations to stop.
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.text('Parent check'), findsNothing);
      expect(auth.confirmations, 1);
      expect(auth.parentUnlocked, isFalse, reason: 'settings stay locked');
      expect(api.posts.single, {
        'activityId': 'ice-insulation',
        'kind': 'experiment',
      });
      expect(find.textContaining('Painting now'), findsOneWidget);
      api.images[0] = {
        'activityId': 'ice-insulation',
        'kind': 'experiment',
        'status': 'ready',
        'url':
            'https://project.example/storage/v1/object/public/science-images/ice-insulation/experiment-1.png',
        'errorCode': null,
      };
      await tester.pump(const Duration(seconds: 4));
      await tester.pump();
      expect(find.byKey(const Key('science-image-experiment')), findsOneWidget);
      expect(find.textContaining('Painting now'), findsNothing);
      await tester.tap(find.byTooltip('Activity menu'));
      await tester.pumpAndSettle();
      expect(find.text('Repaint experiment picture'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('an unlocked parent is not asked again and refusals are shown', (
    tester,
  ) async {
    final auth = FakeAuth(signedIn: true, unlocked: true);
    final api = ScienceApi(auth);
    addTearDown(api.close);
    addTearDown(auth.close);
    final catalog = (await tester.runAsync(ScienceCatalog.load))!;
    final activity = catalog.activities.first;
    api.images.add({
      'activityId': activity.id,
      'kind': 'supplies',
      'status': 'failed',
      'url': null,
      'errorCode': 'REFUSED',
    });
    await tester.pumpWidget(
      MaterialApp(
        home: ScienceDetail(catalog: catalog, activity: activity, api: api),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('illustrator declined'), findsOneWidget);
    await tester.tap(find.byTooltip('Activity menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Generate supplies picture'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('Parent check'), findsNothing);
    expect(api.posts.single['kind'], 'supplies');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('untrusted picture addresses are dropped', () async {
    final auth = FakeAuth(signedIn: true);
    final api = ScienceApi(auth)
      ..images.add({
        'activityId': 'x',
        'kind': 'experiment',
        'status': 'ready',
        'url': 'https://evil.example/x.png',
        'errorCode': null,
      });
    addTearDown(api.close);
    addTearDown(auth.close);
    final images = ScienceImages(api);
    addTearDown(images.dispose);
    await images.refresh();
    expect(images.of('x', ScienceImageKind.experiment)?.ready, isFalse);
    expect(images.of('x', ScienceImageKind.experiment)?.url, isNull);
  });
}
