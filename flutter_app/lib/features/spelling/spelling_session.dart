import 'dart:math';
import 'package:unorm_dart/unorm_dart.dart' as unicode;
import 'package:uuid/uuid.dart';

String normalizedWord(String word) => unicode.nfc(word.trim()).toLowerCase();

class SpellingSession {
  SpellingSession({
    required this.childId,
    required this.grade,
    required List<String> words,
    Random? random,
  }) : words =
           (words
                   .map(normalizedWord)
                   .where((w) => w.isNotEmpty)
                   .toSet()
                   .toList()
                 ..shuffle(random))
               .take(10)
               .toList();
  final int childId;
  final String grade;
  final List<String> words;
  final sessionId = const Uuid().v4();
  int index = 0, attempts = 0, correct = 0;
  Map<String, dynamic>? receipt;
  bool saved = false;
  bool get finished => index >= words.length;
  String get word => words[index];
  bool get answered => receipt != null;
  bool submit(String input) {
    if (finished || answered || input.trim().isEmpty) return false;
    attempts++;
    final success = normalizedWord(input) == word;
    if (success || attempts == 3) {
      if (success) correct++;
      receipt = Map.unmodifiable({
        'eventId': const Uuid().v4(),
        'occurredAt': DateTime.now().toUtc().toIso8601String(),
        'childId': childId,
        'sessionId': sessionId,
        'word': word,
        'grade': grade,
        'attemptsUsed': attempts,
        'givenAnswer': input.trim(),
      });
    }
    return success;
  }

  void next() {
    if (!answered || !saved) return;
    index++;
    attempts = 0;
    receipt = null;
    saved = false;
  }
}
