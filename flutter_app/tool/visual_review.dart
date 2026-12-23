// Run: flutter test tool/visual_review.dart --update-goldens
// Review generated PNGs in build/visual-review; this is a visual inspection tool.
import 'dart:io';
import 'package:imagine_by_lai/features/parent/recipe_editor_screen.dart';
import '../test/recipe_editor_test.dart' as editor_fixture;
import 'dart:convert';
import 'package:imagine_by_lai/features/science/catalog.dart';
import 'package:imagine_by_lai/features/science/science_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imagine_by_lai/main.dart';
import 'package:imagine_by_lai/features/kitchen/cooking_gesture.dart';
import 'package:imagine_by_lai/features/parent/profiles_screen.dart';
import 'package:imagine_by_lai/data/mobile_api.dart';
import 'package:imagine_by_lai/features/math/math_practice_screen.dart';
import 'package:imagine_by_lai/features/spelling/spelling_screen.dart';
import 'package:imagine_by_lai/features/stories/reader_screen.dart';
import 'package:imagine_by_lai/features/stories/create_story_screen.dart';
import '../test/math_practice_test.dart' show MathFixture;
import '../test/spelling_test.dart' show SpellingFixture, SilentSpeech;
import '../test/stories_test.dart' show StoryFixture;
import '../test/story_creation_test.dart' show CreationApi;
import '../test/support/memory_store.dart';
import 'package:imagine_by_lai/features/parent/utilities_screen.dart';
import '../test/utilities_test.dart' show UtilityApi;
import 'package:imagine_by_lai/features/parent/reports_screen.dart';
import '../test/reports_test.dart' show ReportApi;
import 'package:imagine_by_lai/features/parent/kitchen_settings_screen.dart';
import '../test/kitchen_settings_test.dart' show PreferencesApi;
import 'package:imagine_by_lai/features/parent/spelling_settings_screen.dart';
import '../test/spelling_settings_test.dart' show WordsApi;
import 'package:imagine_by_lai/features/parent/recipe_reviews_screen.dart';
import '../test/recipe_reviews_test.dart' show ReviewApi;
import 'package:imagine_by_lai/features/parent/story_admin_screen.dart';
import '../test/story_admin_test.dart' show AdminApi;

void main() {
  late ScienceCatalog science;
  setUpAll(() async {
    science = ScienceCatalog.fromJson(
      jsonDecode(await File('assets/science.json').readAsString())
          as Map<String, dynamic>,
    );
    final root =
        Platform.environment['FLUTTER_ROOT'] ??
        Platform.environment['FLUTTER_SDK'];
    if (root == null) {
      throw StateError('Set FLUTTER_SDK to your Flutter SDK directory.');
    }
    for (final font in {
      'Roboto': 'Roboto-Regular.ttf',
      'MaterialIcons': 'MaterialIcons-Regular.otf',
    }.entries) {
      final loader = FontLoader(font.key)
        ..addFont(
          File(
            '$root/bin/cache/artifacts/material_fonts/${font.value}',
          ).readAsBytes().then((bytes) => ByteData.sublistView(bytes)),
        );
      await loader.load();
    }
  });
  for (final size in [
    const Size(320, 700),
    const Size(390, 844),
    const Size(768, 1024),
  ]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('layouts at width ${size.width} and text scale $scale', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetViewInsets);
        final api = MobileApi(Uri.parse('https://app.example'));
        addTearDown(api.close);
        final math = MathFixture(), spelling = SpellingFixture();
        final stories = StoryFixture(), creation = CreationApi();
        for (final client in [math, spelling, stories, creation]) {
          addTearDown(client.close);
        }
        final utilities = UtilityApi(),
            reports = ReportApi(),
            preferences = PreferencesApi(),
            words = WordsApi(),
            reviews = ReviewApi(),
            admin = AdminApi();
        for (final client in [
          utilities,
          reports,
          preferences,
          words,
          reviews,
          admin,
        ]) {
          addTearDown(client.close);
        }
        final editor = editor_fixture.EditorApi();
        addTearDown(editor.close);
        final screens = <String, Widget>{
          'recipe-editor': RecipeEditorScreen(
            api: editor,
            revision: editor_fixture.revision,
            recipe: {
              ...editor_fixture.recipe,
              'title': 'Moonlight muffins for a curious little chef',
              'vocabulary': [
                {
                  'id': 'ingredients',
                  'word': 'ingredients',
                  'definition':
                      'The foods we put together to make a recipe, such as flour, fruit, and milk.',
                },
              ],
            },
          ),
          'science': ScienceScreen(catalog: science),
          'science-detail': ScienceDetail(
            catalog: science,
            activity: science.activities.firstWhere(
              (a) => a.id == 'ice-insulation',
            ),
          ),
          'utilities': UtilitiesScreen(api: utilities),
          'reports': ReportsScreen(api: reports),
          'kitchen-settings': KitchenSettingsScreen(
            api: preferences,
            childId: 2,
          ),
          'spelling-settings': SpellingSettingsScreen(api: words, grade: 'K'),
          'recipe-review': RecipeReviewScreen(
            api: reviews,
            revisionId: 'revision',
          ),
          'story-admin': StoryAdminScreen(api: admin),
          'math': MathPracticeScreen(
            api: math,
            childId: 2,
            childName: 'Lai',
            practiceStore: MemoryStore(),
          ),
          'spelling': SpellingScreen(
            api: spelling,
            childId: 2,
            childName: 'Lai',
            practiceStore: MemoryStore(),
            speech: SilentSpeech(),
          ),
          'reader': StoryReaderScreen(
            api: stories,
            storyId: 7,
            speech: SilentSpeech(),
          ),
          'story-creation': CreateStoryScreen(
            api: creation,
            childId: 2,
            store: MemoryStore(),
          ),
          'home': const ExploreScreen(),
          'cooking': Scaffold(
            appBar: AppBar(title: const Text('Moon muffins')),
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: CookingGesture(
                mechanic: 'whisk',
                label: 'Whisk the batter',
                onComplete: () {},
              ),
            ),
          ),
          'profile': ProfileEditor(api: api),
        };
        for (final entry in screens.entries) {
          await tester.pumpWidget(
            MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ThemeData(
                useMaterial3: true,
                fontFamily: 'Roboto',
                colorScheme: ColorScheme.fromSeed(
                  seedColor: const Color(0xff7354c7),
                ),
                scaffoldBackgroundColor: const Color(0xfffffaf2),
              ),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: RepaintBoundary(
                key: ValueKey(entry.key),
                child: entry.value,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await expectLater(
            find.byKey(ValueKey(entry.key)),
            matchesGoldenFile(
              '../build/visual-review/${entry.key}-${size.width.toInt()}-$scale.png',
            ),
          );
          if (entry.key == 'science') {
            await tester.scrollUntilVisible(
              find.byType(TextField),
              200,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.enterText(find.byType(TextField), 'Keep an ice cube');
            tester.testTextInput.hide();
            FocusManager.instance.primaryFocus?.unfocus();
            await tester.pumpAndSettle();
          }
          if (entry.key == 'science') {
            await tester.scrollUntilVisible(
              find.text('All: Adult support'),
              180,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.tap(find.text('All: Adult support'));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            await tester.tap(find.text('Adult nearby').last);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }
          if (entry.key == 'science-detail') {
            for (final title in [
              'Before you begin',
              'Gather your materials',
              'Try it together',
              'The science',
              'Keep exploring',
            ]) {
              await tester.scrollUntilVisible(
                find.text(title),
                250,
                maxScrolls: 60,
                scrollable: find.byType(Scrollable).first,
              );
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
              if (title == 'Before you begin' || title == 'Try it together') {
                await expectLater(
                  find.byKey(ValueKey(entry.key)),
                  matchesGoldenFile(
                    '../build/visual-review/science-${title == 'Before you begin' ? 'safety' : 'steps'}-${size.width.toInt()}-$scale.png',
                  ),
                );
              }
            }
          }
          if (entry.key == 'utilities') {
            for (final title in [
              'Story lessons',
              'Authorized child devices',
              'Clear learning history',
            ]) {
              await tester.scrollUntilVisible(
                find.text(title),
                150,
                scrollable: find.byType(Scrollable).first,
              );
              await Scrollable.ensureVisible(
                tester.element(find.text(title)),
                alignment: 0.5,
              );
              await tester.pumpAndSettle();
              await tester.tap(find.text(title));
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
            }
          }
          if (entry.key == 'recipe-editor') {
            await tester.scrollUntilVisible(
              find.text('Meaning of ingredients'),
              200,
              scrollable: find.byType(Scrollable).first,
            );
            final field = find.ancestor(
              of: find.text('Meaning of ingredients'),
              matching: find.byType(TextFormField),
            );
            await Scrollable.ensureVisible(
              tester.element(field),
              alignment: 0.5,
            );
            await tester.pumpAndSettle();
            await tester.tap(field);
            await tester.pumpAndSettle();
            expect(tester.testTextInput.isVisible, isTrue);
            tester.view.viewInsets = const FakeViewPadding(bottom: 300);
            await tester.pumpAndSettle();
            // Drag in the list's margin rather than inside the multiline field,
            // which has its own scroll gesture when the keyboard is visible.
            for (
              var i = 0;
              i < 20 &&
                  find
                      .text('Save new revision')
                      .hitTestable()
                      .evaluate()
                      .isEmpty;
              i++
            ) {
              await tester.dragFrom(
                tester.getTopLeft(find.byType(ListView).first) +
                    const Offset(10, 200),
                const Offset(0, -150),
              );
              await tester.pumpAndSettle();
            }
            expect(
              find.text('Save new revision').hitTestable(),
              findsOneWidget,
            );
            expect(tester.takeException(), isNull);
            await expectLater(
              find.byKey(ValueKey(entry.key)),
              matchesGoldenFile(
                '../build/visual-review/recipe-editor-${size.width.toInt()}-$scale-keyboard.png',
              ),
            );
            tester.view.resetViewInsets();
            tester.testTextInput.hide();
            FocusManager.instance.primaryFocus?.unfocus();
            await tester.pumpAndSettle();
          }
          if (entry.key == 'spelling') {
            final input = find.byType(TextField).first;
            await tester.ensureVisible(input);
            await tester.tap(input);
            await tester.enterText(input, 'cat');
            tester.view.viewInsets = const FakeViewPadding(bottom: 300);
            await tester.pumpAndSettle();
            await tester.scrollUntilVisible(
              find.text('Check spelling'),
              120,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            await expectLater(
              find.byKey(ValueKey(entry.key)),
              matchesGoldenFile(
                '../build/visual-review/spelling-${size.width.toInt()}-$scale-keyboard.png',
              ),
            );
            tester.view.resetViewInsets();
            tester.testTextInput.hide();
            FocusManager.instance.primaryFocus?.unfocus();
            await tester.pumpAndSettle();
          }
          final scrollables = find.byType(Scrollable);
          if (scrollables.evaluate().isNotEmpty) {
            final state = tester.state<ScrollableState>(scrollables.first);
            // Incremental scrolling also builds lazily laid-out rows and controls.
            for (
              var step = 0;
              step < 20 && state.position.extentAfter > 0;
              step++
            ) {
              await tester.drag(scrollables.first, const Offset(0, -500));
              await tester.pumpAndSettle();
              expect(
                tester.takeException(),
                isNull,
                reason: '${entry.key} after scrolling',
              );
            }
            await expectLater(
              find.byKey(ValueKey(entry.key)),
              matchesGoldenFile(
                '../build/visual-review/${entry.key}-${size.width.toInt()}-$scale-bottom.png',
              ),
            );
          }
        }
      });
    }
  }
}
