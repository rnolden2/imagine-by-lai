import 'package:flutter/material.dart';
import '../data/speech.dart';

class SpeechControls extends StatefulWidget {
  const SpeechControls({
    super.key,
    required this.text,
    this.speech,
    this.onStarted,
    this.label = 'Listen',
  });
  final String text, label;
  final Speech? speech;
  final VoidCallback? onStarted;
  @override
  State<SpeechControls> createState() => SpeechControlsState();
}

class SpeechControlsState extends State<SpeechControls>
    with WidgetsBindingObserver {
  Speech? _engine;
  bool _speaking = false;
  String? _error;
  int _generation = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(SpeechControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      stop();
      _error = null;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      stop();
    }
  }

  Future<void> stop() async {
    _generation++;
    if (mounted) setState(() => _speaking = false);
    try {
      await _engine?.stop();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Speech could not be stopped. Check your phone’s audio controls.',
        );
      }
    }
  }

  Future<void> _say(bool slow) async {
    if (_speaking || widget.text.trim().isEmpty) return;
    final generation = ++_generation;
    _engine ??= widget.speech ?? NativeSpeech();
    setState(() {
      _speaking = true;
      _error = null;
    });
    widget.onStarted?.call();
    try {
      await _engine!.say(widget.text, slow: slow);
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(
          () => _error =
              'Speech is unavailable. Check your phone’s voice settings and try again.',
        );
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _speaking = false);
      }
    }
  }

  @override
  void dispose() {
    _generation++;
    WidgetsBinding.instance.removeObserver(this);
    _engine?.stop().catchError((Object _) {});
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          TextButton.icon(
            onPressed: _speaking ? null : () => _say(false),
            icon: const Icon(Icons.volume_up),
            label: Text(widget.label),
          ),
          TextButton(
            onPressed: _speaking ? null : () => _say(true),
            child: const Text('Listen slowly'),
          ),
          if (_speaking)
            TextButton.icon(
              onPressed: stop,
              icon: const Icon(Icons.stop_circle_outlined),
              label: const Text('Stop reading'),
            ),
        ],
      ),
      if (_error != null) Semantics(liveRegion: true, child: Text(_error!)),
    ],
  );
}
