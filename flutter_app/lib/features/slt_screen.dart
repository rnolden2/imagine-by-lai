import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/speech.dart';

class SltScreen extends StatefulWidget {
  const SltScreen({super.key});

  @override
  State<SltScreen> createState() => _SltScreenState();
}

class _SltScreenState extends State<SltScreen> {
  static const size = 5;
  final speech = NativeSpeech();
  late final bank = rootBundle
      .loadString('assets/slt.json')
      .then((data) => jsonDecode(data) as Map<String, dynamic>);
  String? grade;
  List<Map<String, dynamic>> deck = [];
  List<String> choices = [];
  int index = 0;
  int score = 0;
  String? chosen;
  bool paused = false;
  bool speaking = false;

  void prepareChoices() {
    final q = deck[index];
    choices = [q['answer'] as String, ...List<String>.from(q['alternatives'])]
      ..shuffle();
  }

  void start(String level, List<dynamic> questions) {
    setState(() {
      grade = level;
      deck = questions.cast<Map<String, dynamic>>().toList()..shuffle();
      index = score = 0;
      chosen = null;
      paused = false;
      prepareChoices();
    });
  }

  void stop() {
    if (speaking) speech.stop().catchError((Object _) {});
    speaking = false;
  }

  Future<void> listen(Map<String, dynamic> q) async {
    final text = chosen == null
        ? "${q['prompt']} ${[for (final (i, option) in choices.indexed) '${i + 1}. $option.'].join(' ')}"
        : "${q['answer']}. ${q['why']}";
    try {
      speaking = true;
      await speech.say(text, slow: grade == 'TK' || grade == 'K');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Read aloud is unavailable on this device.'),
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }

  void advance() {
    stop();
    if (index == deck.length) return start(grade!, deck);
    setState(() {
      if (paused) {
        score = 0;
        paused = false;
      } else {
        chosen = null;
        index++;
        paused = index % size == 0;
      }
      if (!paused) prepareChoices();
    });
  }

  @override
  Widget build(BuildContext context) {
    final title = Theme.of(context).textTheme.headlineSmall;
    return Scaffold(
      appBar: AppBar(title: const Text('SLT')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: FutureBuilder<Map<String, dynamic>>(
              future: bank,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Text('Could not open the questions.');
                }
                final data = snapshot.data;
                if (data == null) return const CircularProgressIndicator();
                return ListView(
                  key: ValueKey((grade, index, paused)),
                  padding: const EdgeInsets.all(20),
                  children: [
                    Text('System Level Thinking', style: title),
                    const SizedBox(height: 16),
                    if (grade == null) ...[
                      const Text(
                        'A system is a group of parts that work together. Change one part and see what happens to the others.',
                      ),
                      const SizedBox(height: 16),
                      const Text('Pick your grade · 3 rounds of 5 questions'),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final level in data.keys)
                            FilledButton.tonal(
                              onPressed: () => start(level, data[level]),
                              child: Text(level),
                            ),
                        ],
                      ),
                    ] else ...[
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '$grade · Round ${(paused ? index - 1 : index) ~/ size + 1} of ${deck.length ~/ size}',
                          ),
                          TextButton(
                            onPressed: () {
                              stop();
                              setState(() => grade = null);
                            },
                            child: const Text('Change grade'),
                          ),
                        ],
                      ),
                      if (paused) ...[
                        Text(
                          index == deck.length
                              ? 'All rounds complete!'
                              : 'Round complete!',
                          style: title,
                        ),
                        Text('You got $score out of $size right this round.'),
                        const Text(
                          'Can you tell someone how one change led to another?',
                        ),
                      ] else
                        ...question(deck[index], title),
                      if (paused || chosen != null) ...[
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: advance,
                          child: Text(
                            index == deck.length
                                ? 'Play again'
                                : paused
                                ? 'Next round'
                                : (index + 1) % size == 0
                                ? 'See results'
                                : 'Next question',
                          ),
                        ),
                      ],
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> question(Map<String, dynamic> q, TextStyle? title) => [
    Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('Question ${index % size + 1} of $size'),
        TextButton.icon(
          onPressed: () => listen(q),
          icon: const Icon(Icons.volume_up),
          label: Text(chosen == null ? 'Listen' : 'Hear why'),
        ),
      ],
    ),
    Text("${q['icon']}  ${q['prompt']}", style: title),
    for (final (i, option) in choices.indexed)
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.all(16),
            disabledForegroundColor: Colors.black87,
            backgroundColor: chosen != null && option == q['answer']
                ? Colors.teal.shade100
                : chosen == option
                ? Colors.amber.shade100
                : null,
          ),
          onPressed: chosen != null
              ? null
              : () {
                  stop();
                  setState(() {
                    chosen = option;
                    if (option == q['answer']) score++;
                  });
                },
          child: Text(
            '${i + 1}.  $option',
            style: const TextStyle(fontSize: 18),
          ),
        ),
      ),
    if (chosen != null) ...[
      const SizedBox(height: 16),
      Semantics(
        liveRegion: true,
        child: Text(
          "${chosen == q['answer'] ? 'You got it!' : 'Good try! The answer is “${q['answer']}”.'}  ${q['why']}",
          style: const TextStyle(fontSize: 18),
        ),
      ),
    ],
  ];
}
