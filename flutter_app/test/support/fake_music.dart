import 'package:imagine_by_lai/data/music.dart';

class FakeMusic implements Music {
  final events = <String>[];
  bool playing = false;
  @override
  Future<void> play() async {
    if (!playing) events.add('play');
    playing = true;
  }

  @override
  Future<void> stop() async {
    if (playing) events.add('stop');
    playing = false;
  }

  @override
  Future<void> dispose() async {
    playing = false;
    events.add('dispose');
  }
}
