import 'dart:async';
import 'package:flutter/material.dart';
import '../../data/mobile_api.dart';
import '../../data/device_session_store.dart';
import '../../data/music.dart';
import 'story_creation.dart';
import 'reader_screen.dart';

class CreateStoryScreen extends StatefulWidget {
  const CreateStoryScreen({
    super.key,
    required this.api,
    required this.childId,
    this.store,
    this.imageOperation,
    this.initialPrompt = '',
    this.music,
  });
  final MobileApi api;
  final String initialPrompt;
  final int childId;
  final DeviceSessionStore? store;
  final Map<String, dynamic>? imageOperation;

  /// Plays while a job is generating; defaults to the bundled waiting tune.
  final Music? music;
  @override
  State<CreateStoryScreen> createState() => _CreateStoryScreenState();
}

class _CreateStoryScreenState extends State<CreateStoryScreen>
    with WidgetsBindingObserver {
  late final _creation = StoryCreation(
    api: widget.api,
    childId: widget.childId,
    store: widget.store,
    imageOperation: widget.imageOperation,
  );
  bool get _regenerate =>
      (_creation.request?['kind'] ?? widget.imageOperation?['kind']) ==
      'regenerate_image';
  final _prompt = TextEditingController(), _theme = TextEditingController();
  bool _busy = false, _restoring = true, _ready = false, _noThemes = false;
  String? _error;
  StoryJobStatus? _job;
  Timer? _timer;
  bool _active = true;
  Music? _player;
  Music get _music => _player ??= widget.music ?? NativeMusic();
  bool _generating = false;
  @override
  void initState() {
    super.initState();
    _prompt.text = widget.initialPrompt;
    WidgetsBinding.instance.addObserver(this);
    _active =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _restore();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _prompt.dispose();
    _theme.dispose();
    _player?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    if (_active) {
      _schedule();
    } else {
      _timer?.cancel();
    }
    _syncMusic();
  }

  /// Music plays only while a story or illustration is being generated, the
  /// app is in the foreground and this screen is the visible one.
  void _syncMusic({bool covered = false}) {
    final wanted =
        musicEnabled &&
        _active &&
        !covered &&
        _job != null &&
        !_job!.terminal &&
        _error == null;
    if (wanted == _generating) return;
    _generating = wanted;
    wanted ? _music.play() : _music.stop();
  }

  Future<void> _openReader(int storyId) async {
    _syncMusic(covered: true);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StoryReaderScreen(api: widget.api, storyId: storyId),
      ),
    );
    if (mounted) _syncMusic();
  }

  Future<void> _restore() async {
    await _run(() async {
      await _creation.restore();
      if (_creation.request != null) {
        _prompt.text = _creation.request!['prompt'] as String;
        _job = await _creation.recover();
      }
      _ready = true;
    });
    if (mounted) setState(() => _restoring = false);
  }

  void _schedule() {
    _timer?.cancel();
    if (mounted &&
        _active &&
        !_busy &&
        _job != null &&
        !_job!.terminal &&
        _error == null) {
      _timer = Timer(const Duration(seconds: 4), () {
        if (!mounted || !_active) return;
        if (ModalRoute.of(context)?.isCurrent == true) {
          _refresh();
        } else {
          // A reader or dialog is above this route. Check visibility later,
          // without issuing status requests behind the visible screen.
          _schedule();
        }
      });
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    _timer?.cancel();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on ApiException catch (e) {
      if (mounted) _error = e.message;
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _schedule();
        _syncMusic();
      }
    }
  }

  Future<void> _submit() async {
    if (!_regenerate &&
        _creation.request == null &&
        (_prompt.text.trim().length < 10 ||
            _prompt.text.trim().length > 4000)) {
      setState(
        () => _error = 'Tell us a little more: use 10–4,000 characters.',
      );
      return;
    }
    await _run(() async {
      if (_creation.request == null) {
        await _creation.prepare(
          _prompt.text,
          _noThemes
              ? []
              : _theme.text.trim().isEmpty
              ? null
              : [_theme.text.trim()],
        );
      }
      _job = await _creation.submit();
    });
  }

  Future<void> _refresh() => _run(() async {
    _job = _job == null
        ? await _creation.recover()
        : await _creation.refresh(_job!.id);
  });
  Future<void> _discardRejected() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear rejected request?'),
        content: const Text(
          'We will check that no story job was created before clearing this saved request. You can then edit your idea and try again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep request'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear request'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _run(() async {
        await _creation.discardRejected();
        _job = null;
        if (widget.imageOperation != null && mounted) Navigator.pop(context);
      });
    }
  }

  Future<void> _cancel() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel this story?'),
        content: const Text(
          'Work already started may still incur generation costs.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep creating'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancel story'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _run(() async {
        _job = await _creation.cancel(_job!.id);
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.imageOperation == null
            ? 'Imagine a story'
            : 'Story illustration request',
      ),
      actions: [
        IconButton(
          tooltip: musicEnabled ? 'Turn music off' : 'Turn music on',
          icon: Icon(musicEnabled ? Icons.music_note : Icons.music_off),
          onPressed: () {
            setState(() => musicEnabled = !musicEnabled);
            _syncMusic();
          },
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const Icon(
                Icons.auto_awesome,
                size: 64,
                color: Color(0xff7354c7),
              ),
              const SizedBox(height: 20),
              Text(
                _job?.label ??
                    (_regenerate
                        ? 'Paint a new illustration'
                        : 'Where will your imagination go?'),
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 20),
              if (_regenerate)
                Text(
                  'Illustration for story #${_creation.request?['storyId'] ?? widget.imageOperation?['storyId']}',
                ),
              if (widget.imageOperation != null)
                const Text(
                  'Your illustration request is saved on this device. You can leave and return here to check its progress.',
                ),
              if (!_restoring && _ready && _job == null) ...[
                if (!_regenerate)
                  TextField(
                    controller: _prompt,
                    enabled: !_busy && _creation.request == null,
                    maxLength: 4000,
                    minLines: 4,
                    maxLines: 7,
                    decoration: InputDecoration(
                      labelText: widget.imageOperation?['kind'] == 'from_image'
                          ? 'Edit recovery prompt'
                          : 'Your story idea',
                      hintText: 'A gentle dragon who learns to share…',
                      border: OutlineInputBorder(),
                    ),
                  ),
                if (_creation.request == null &&
                    widget.imageOperation == null) ...[
                  TextField(
                    controller: _theme,
                    enabled: !_busy && !_noThemes,
                    maxLength: 200,
                    decoration: const InputDecoration(
                      labelText: 'An optional theme',
                    ),
                  ),
                  CheckboxListTile(
                    value: _noThemes,
                    onChanged: _busy
                        ? null
                        : (v) => setState(() => _noThemes = v ?? false),
                    title: const Text('Use no themes'),
                  ),
                  const Text(
                    'Leaving the theme blank uses the child’s saved preferences. Story length and reading level also follow their profile.',
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: Text(
                    _creation.request == null
                        ? (_regenerate
                              ? 'Regenerate illustration'
                              : 'Create my story')
                        : 'Submit saved request',
                  ),
                ),
                if (_creation.request != null)
                  TextButton(
                    onPressed: _busy ? null : _refresh,
                    child: const Text('Check accepted request'),
                  ),
                if (_creation.rejected)
                  TextButton(
                    onPressed: _busy ? null : _discardRejected,
                    child: const Text('Clear rejected request'),
                  ),
              ],
              if (_job != null) ...[
                Text(
                  'Current step: ${_job!.stage == 'text' ? 'story text' : 'illustration'}',
                ),
                if (_job!.errorCode != null)
                  const Text(
                    'The request stopped safely. A parent can review this job before starting another story.',
                  ),
                if (!_job!.terminal) ...[
                  const SizedBox(height: 20),
                  const LinearProgressIndicator(),
                  const SizedBox(height: 16),
                  const Text(
                    'You can leave this screen. Reopening story creation will recover this request.',
                  ),
                  if (musicEnabled)
                    const Text(
                      'Enjoy a little music while you wait. The note button turns it off.',
                    ),
                  TextButton(
                    onPressed: _busy ? null : _refresh,
                    child: const Text('Refresh status'),
                  ),
                  TextButton(
                    onPressed: _busy ? null : _cancel,
                    child: const Text('Cancel generation'),
                  ),
                ],
                if (_job!.storyId != null)
                  FilledButton(
                    onPressed: () => _openReader(_job!.storyId!),
                    child: const Text('Read my story'),
                  ),
                if (_job!.terminal)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                            await _creation.finish(_job!);
                            if (widget.imageOperation != null &&
                                context.mounted) {
                              Navigator.pop(context);
                              return;
                            }
                            _job = null;
                            _prompt.clear();
                            _theme.clear();
                          }),
                    child: Text(
                      widget.imageOperation == null
                          ? 'Start a new story'
                          : 'Done',
                    ),
                  ),
              ],
              if (_busy)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Center(child: CircularProgressIndicator()),
                ),
              if (_error != null)
                Semantics(liveRegion: true, child: Text(_error!)),
              if (!_ready && _error != null)
                TextButton(
                  onPressed: _restore,
                  child: const Text('Retry recovery'),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
