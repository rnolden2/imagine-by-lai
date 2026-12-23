import 'package:flutter/material.dart';
import '../../data/mobile_api.dart';
import '../stories/library_screen.dart';
import '../spelling/spelling_screen.dart';
import '../math/math_practice_screen.dart';
import '../kitchen/kitchen_screen.dart';

class ChildScreen extends StatelessWidget {
  const ChildScreen({
    super.key,
    required this.api,
    required this.childId,
    required this.childName,
    this.kitchenAvailable = true,
  });
  final MobileApi api;
  final int childId;
  final String childName;
  final bool kitchenAvailable;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('Hello, $childName')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                'What will you discover today?',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 24),
              if (!kitchenAvailable)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Word Kitchen is temporarily unavailable. You can still explore math, storybooks, and spelling.',
                    ),
                  ),
                ),
              if (kitchenAvailable)
                Card(
                  color: const Color(0xffdcebd8),
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(24),
                    leading: const Icon(Icons.restaurant, size: 40),
                    title: const Text('Word Kitchen'),
                    subtitle: const Text('Cook up a little spelling adventure'),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            KitchenScreen(api: api, childId: childId),
                      ),
                    ),
                  ),
                ),
              Card(
                color: const Color(0xffcde7f6),
                child: ListTile(
                  contentPadding: const EdgeInsets.all(24),
                  leading: const Icon(Icons.rocket_launch_rounded, size: 40),
                  title: const Text('Math adventure'),
                  subtitle: const Text(
                    'Explore with your own practice settings',
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => MathPracticeScreen(
                        api: api,
                        childId: childId,
                        childName: childName,
                      ),
                    ),
                  ),
                ),
              ),
              Card(
                color: const Color(0xffddd5fa),
                child: ListTile(
                  contentPadding: const EdgeInsets.all(24),
                  leading: const Icon(Icons.auto_stories, size: 40),
                  title: const Text('My storybooks'),
                  subtitle: const Text('Step into your next adventure'),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => StoryLibraryScreen(
                        api: api,
                        childId: childId,
                        childName: childName,
                      ),
                    ),
                  ),
                ),
              ),
              Card(
                color: const Color(0xffffe2b5),
                child: ListTile(
                  contentPadding: const EdgeInsets.all(24),
                  leading: const Icon(Icons.spellcheck, size: 40),
                  title: const Text('Spelling garden'),
                  subtitle: const Text('Help your words grow'),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SpellingScreen(
                        api: api,
                        childId: childId,
                        childName: childName,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
