import 'package:flutter_tts/flutter_tts.dart';

abstract interface class Speech {
  Future<void> say(String text, {bool slow = false});
  Future<void> stop();
}

/// Bound utterance size for platform engines without splitting Unicode characters.
List<String> speechChunks(String text, {int maxRunes = 900}) {
  if (maxRunes < 1) throw ArgumentError.value(maxRunes);
  final chunks = <String>[];
  var current = <int>[];
  for (final word
      in text.trim().split(RegExp(r'\s+')).where((word) => word.isNotEmpty)) {
    final runes = word.runes.toList();
    if (current.isNotEmpty && current.length + 1 + runes.length > maxRunes) {
      chunks.add(String.fromCharCodes(current));
      current = [];
    }
    if (current.isNotEmpty) current.add(32);
    for (final rune in runes) {
      if (current.length == maxRunes) {
        chunks.add(String.fromCharCodes(current));
        current = [];
      }
      current.add(rune);
    }
  }
  if (current.isNotEmpty) chunks.add(String.fromCharCodes(current));
  return chunks;
}

class NativeSpeech implements Speech {
  final _tts = FlutterTts();
  int _generation = 0;
  @override
  Future<void> say(String text, {bool slow = false}) async {
    final generation = ++_generation;
    await _tts.stop();
    await _tts.setLanguage('en-US');
    await _tts.setSpeechRate(slow ? .3 : .45);
    await _tts.awaitSpeakCompletion(true);
    for (final chunk in speechChunks(text)) {
      if (generation != _generation) return;
      final result = await _tts.speak(chunk);
      if (generation != _generation) return;
      if (result != 1) throw StateError('Speech unavailable');
    }
  }

  @override
  Future<void> stop() async {
    _generation++;
    await _tts.stop();
  }
}
