import 'package:audioplayers/audioplayers.dart';

/// Background music for waits such as story generation.
///
/// Music is decoration: every method swallows platform failures so a missing
/// audio engine never breaks the screen that plays it.
abstract interface class Music {
  Future<void> play();
  Future<void> stop();
  Future<void> dispose();
}

/// Session-wide preference toggled from the story screen's music button.
bool musicEnabled = true;

class NativeMusic implements Music {
  NativeMusic({this.asset = 'audio/story_waiting.wav', this.volume = .45});
  final String asset;
  final double volume;
  AudioPlayer? _player;
  bool _playing = false;

  /// Ambient on iOS: respects the silent switch and mixes with other audio
  /// (including the app's own speech). No audio focus on Android so a
  /// podcast or music app is not interrupted by a children's waiting tune.
  static final _context = AudioContext(
    iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
    android: const AudioContextAndroid(
      contentType: AndroidContentType.music,
      usageType: AndroidUsageType.media,
      audioFocus: AndroidAudioFocus.none,
    ),
  );

  @override
  Future<void> play() async {
    if (_playing) return;
    _playing = true;
    try {
      final player = _player ??= AudioPlayer();
      await player.setReleaseMode(ReleaseMode.loop);
      await player.play(AssetSource(asset), volume: volume, ctx: _context);
    } catch (_) {
      _playing = false;
    }
  }

  @override
  Future<void> stop() async {
    if (!_playing) return;
    _playing = false;
    try {
      await _player?.stop();
    } catch (_) {}
  }

  @override
  Future<void> dispose() async {
    _playing = false;
    final player = _player;
    _player = null;
    try {
      await player?.dispose();
    } catch (_) {}
  }
}
