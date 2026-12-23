import 'package:flutter/material.dart';
import '../../data/mobile_api.dart';
import '../../data/pending_practice.dart';
import '../../data/device_session_store.dart';
import '../../data/speech.dart';
import 'spelling_session.dart';

class SpellingScreen extends StatefulWidget {
  const SpellingScreen({
    super.key,
    required this.api,
    required this.childId,
    required this.childName,
    this.speech,
    this.practiceStore,
  });
  final MobileApi api;
  final int childId;
  final String childName;
  final Speech? speech;
  final DeviceSessionStore? practiceStore;
  @override
  State<SpellingScreen> createState() => _SpellingScreenState();
}

class _SpellingScreenState extends State<SpellingScreen> {
  late final Speech _speech = widget.speech ?? NativeSpeech();
  late final _pending = PendingPractice(
    api: widget.api,
    childId: widget.childId,
    kind: 'spelling',
    store: widget.practiceStore,
  );
  bool _queued = false, _recovered = false, _canDiscard = false;
  final _answer = TextEditingController();
  SpellingSession? _session;
  bool _loading = true, _speaking = false, _saving = false;
  String? _error, _speechError, _saveError;
  String _feedback = '';
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _speech.stop().catchError((Object _) {});
    _answer.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _canDiscard = false;
    });
    try {
      _recovered = await _pending.flush() || _recovered;
      final data = await widget.api.request(
        'GET',
        '/api/mobile/spelling?childId=${widget.childId}',
      );
      final words = (data['words'] as List).cast<String>();
      final session = SpellingSession(
        childId: widget.childId,
        grade: data['grade'] as String,
        words: words,
      );
      if (mounted) setState(() => _session = session);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e is ApiException
              ? e.message
              : 'The word list could not be loaded.';
          _canDiscard =
              e is ApiException && (e.status == 409 || e.status == 400);
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _say({bool slow = false}) async {
    if (_speaking || _session == null || _session!.finished) return;
    setState(() {
      _speaking = true;
      _speechError = null;
    });
    try {
      await _speech.say(_session!.word, slow: slow);
    } catch (_) {
      if (mounted) {
        setState(
          () => _speechError =
              'Speech is unavailable. Check your phone’s voice settings and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _speaking = false);
    }
  }

  Future<void> _submit() async {
    final s = _session!;
    if (s.answered ||
        _answer.text.trim().isEmpty ||
        _answer.text.trim().length > 80) {
      return;
    }
    final success = s.submit(_answer.text);
    setState(() {
      _feedback = success
          ? 'You spelled it! Wonderful work.'
          : s.answered
          ? 'The word is ${s.word}. Keep exploring!'
          : 'Try again. Listen carefully to each sound.';
    });
    if (s.answered) await _save();
  }

  Future<void> _save() async {
    final s = _session!;
    if (_saving || s.receipt == null || s.saved) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      await _pending.enqueue(s.receipt!);
      _queued = true;
      await _pending.flush();
      if (mounted) setState(() => s.saved = true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _saveError = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _discard() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard this unsaved result?'),
        content: const Text(
          'This result will not appear in practice history. You can begin a new session afterward.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep result'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard result'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _pending.discard();
      if (mounted) await _load();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _session;
    return Scaffold(
      appBar: AppBar(title: Text('${widget.childName}’s spelling')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660),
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
                  'Listen. Imagine. Spell.',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 20),
                if (_recovered)
                  const Text(
                    'A previous practice result was recovered and saved.',
                  ),
                if (_canDiscard && !_loading)
                  TextButton(
                    onPressed: _discard,
                    child: const Text('Discard unsaved result'),
                  ),
                if (_loading) const Center(child: CircularProgressIndicator()),
                if (_error != null) ...[
                  Text(_error!),
                  TextButton(onPressed: _load, child: const Text('Try again')),
                ],
                if (!_loading && _error == null && s != null) ...[
                  if (s.finished) ...[
                    Text(
                      s.words.isEmpty
                          ? 'No words are available for this grade yet.'
                          : 'You explored ${s.words.length} words and spelled ${s.correct} correctly!',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    if (s.words.isNotEmpty)
                      const Text('All results saved to your practice history.'),
                    TextButton(
                      onPressed: _load,
                      child: const Text('Start another session'),
                    ),
                  ] else ...[
                    Text(
                      'Word ${s.index + 1} of ${s.words.length} • Grade ${s.grade}',
                    ),
                    const SizedBox(height: 12),
                    LinearProgressIndicator(value: s.index / s.words.length),
                    const SizedBox(height: 24),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        FilledButton.icon(
                          onPressed: _speaking ? null : () => _say(),
                          icon: const Icon(Icons.volume_up),
                          label: const Text('Hear the word'),
                        ),
                        OutlinedButton(
                          onPressed: _speaking ? null : () => _say(slow: true),
                          child: const Text('Say it slowly'),
                        ),
                      ],
                    ),
                    if (_speechError != null) Text(_speechError!),
                    const SizedBox(height: 24),
                    TextField(
                      controller: _answer,
                      enabled: !s.answered,
                      autocorrect: false,
                      enableSuggestions: false,
                      maxLength: 80,
                      onSubmitted: (_) => _submit(),
                      decoration: const InputDecoration(
                        labelText: 'Spell the word',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    if (!s.answered)
                      FilledButton(
                        onPressed: _submit,
                        child: const Text('Check spelling'),
                      ),
                    const SizedBox(height: 16),
                    Semantics(liveRegion: true, child: Text(_feedback)),
                    if (_saving) const Text('Saving your result…'),
                    if (s.saved) const Text('Saved to practice history'),
                    if (_saveError != null) ...[
                      Text(_saveError!),
                      Text(
                        _queued
                            ? 'Your result is stored securely on this phone. Retry now, or reopen spelling later to save it within 24 hours.'
                            : 'Keep this screen open until the result is stored securely. Retry saving before leaving.',
                      ),
                      TextButton(
                        onPressed: _saving ? null : _save,
                        child: const Text('Retry saving'),
                      ),
                    ],
                    if (s.saved)
                      FilledButton.icon(
                        onPressed: () => setState(() {
                          s.next();
                          _queued = false;
                          _answer.clear();
                          _feedback = '';
                          _speechError = null;
                        }),
                        icon: const Icon(Icons.arrow_forward),
                        label: Text(
                          s.index == s.words.length - 1
                              ? 'See my progress'
                              : 'Next word',
                        ),
                      ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
