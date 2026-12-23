import 'dart:math';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../../data/mobile_api.dart';
import '../../data/device_session_store.dart';
import '../../data/pending_practice.dart';
import 'curriculum.dart';
import 'problem_visual.dart';

class MathPracticeScreen extends StatefulWidget {
  const MathPracticeScreen({
    super.key,
    required this.api,
    required this.childId,
    required this.childName,
    this.practiceStore,
  });
  final MobileApi api;
  final int childId;
  final String childName;
  final DeviceSessionStore? practiceStore;
  @override
  State<MathPracticeScreen> createState() => _MathPracticeScreenState();
}

class _MathPracticeScreenState extends State<MathPracticeScreen> {
  late final _pending = PendingPractice(
    api: widget.api,
    childId: widget.childId,
    kind: 'math',
    store: widget.practiceStore,
  );
  final _random = Random();
  String _sessionId = const Uuid().v4();
  CurriculumSettings? _settings;
  CurriculumProblem? _problem;
  Map<String, dynamic>? _receipt;
  bool _loading = true,
      _saving = false,
      _saved = false,
      _queued = false,
      _hint = false,
      _canDiscard = false,
      _recovered = false;
  int _completed = 0, _correct = 0;
  String? _error, _saveError, _feedback;
  @override
  void initState() {
    super.initState();
    _load();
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
        '/api/mobile/math?childId=${widget.childId}',
      );
      final settings = CurriculumSettings.fromJson(
        data['settings'] as Map<String, dynamic>,
      );
      if (mounted) {
        setState(() {
          _settings = settings;
          _sessionId = const Uuid().v4();
          _completed = 0;
          _correct = 0;
          _next();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e is ApiException
              ? e.message
              : 'Math practice could not be loaded.';
          _canDiscard =
              e is ApiException && (e.status == 400 || e.status == 409);
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _next() {
    _problem = CurriculumProblem.generate(_settings!, _random);
    _receipt = null;
    _saved = false;
    _queued = false;
    _hint = false;
    _feedback = null;
    _saveError = null;
  }

  Future<void> _answer(String value) async {
    if (_receipt != null) return;
    final p = _problem!, success = value == _problem!.answer;
    setState(() {
      _completed++;
      if (success) _correct++;
      _feedback = success
          ? 'Wonderful work!'
          : 'The answer is ${p.answer}. Keep exploring!';
      _receipt = Map.unmodifiable({
        'eventId': const Uuid().v4(),
        'occurredAt': DateTime.now().toUtc().toIso8601String(),
        'childId': widget.childId,
        'sessionId': _sessionId,
        'operation': p.operation,
        'problemState': p.state,
        'givenAnswer': value,
      });
    });
    await _save();
  }

  Future<void> _save() async {
    if (_saving || _saved || _receipt == null) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      await _pending.enqueue(_receipt!);
      _queued = true;
      await _pending.flush();
      if (mounted) setState(() => _saved = true);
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
          'It will not appear in practice history. You can start new practice afterward.',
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
    final p = _problem;
    return Scaffold(
      appBar: AppBar(title: Text('${widget.childName}’s math adventure')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const Icon(
                  Icons.rocket_launch_rounded,
                  size: 56,
                  color: Color(0xff7354c7),
                ),
                const SizedBox(height: 16),
                if (_recovered)
                  const Text('A previous math result was recovered and saved.'),
                if (_loading) const Center(child: CircularProgressIndicator()),
                if (_error != null) ...[
                  Text(_error!),
                  TextButton(onPressed: _load, child: const Text('Try again')),
                  if (_canDiscard)
                    TextButton(
                      onPressed: _discard,
                      child: const Text('Discard unsaved result'),
                    ),
                ],
                if (!_loading && _error == null && p != null) ...[
                  if (_completed == 10 && _saved) ...[
                    Text(
                      'You explored 10 problems!',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    Text(
                      '$_correct correct • All results saved to practice history.',
                    ),
                    FilledButton(
                      onPressed: _load,
                      child: const Text('Start another adventure'),
                    ),
                  ] else ...[
                    Text(
                      'Problem ${min(_completed + (_receipt == null ? 1 : 0), 10)} of 10',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      value:
                          (_completed -
                              (_saved
                                  ? 0
                                  : _receipt == null
                                  ? 0
                                  : 1)) /
                          10,
                    ),
                    const SizedBox(height: 24),
                    Text(
                      p.prompt,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    ProblemVisual(problem: p),
                    const SizedBox(height: 20),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 12,
                      runSpacing: 12,
                      children: p.choices
                          .map(
                            (value) => FilledButton(
                              onPressed: _receipt == null
                                  ? () => _answer(value)
                                  : null,
                              child: Text(
                                value,
                                style: const TextStyle(fontSize: 24),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                    TextButton.icon(
                      onPressed: () => setState(() => _hint = !_hint),
                      icon: const Icon(Icons.lightbulb_outline),
                      label: Text(_hint ? 'Hide hint' : 'A little hint'),
                    ),
                    if (_hint) Text(p.hint, textAlign: TextAlign.center),
                    if (_feedback != null)
                      Semantics(
                        liveRegion: true,
                        child: Text(_feedback!, textAlign: TextAlign.center),
                      ),
                    if (_saving) const Text('Saving your result…'),
                    if (_saveError != null) ...[
                      Text(_saveError!),
                      Text(
                        _queued
                            ? 'Your result is stored securely. Reopen math within 24 hours to retry.'
                            : 'Keep this screen open and retry storing your result.',
                      ),
                      TextButton(
                        onPressed: _saving ? null : _save,
                        child: const Text('Retry saving'),
                      ),
                    ],
                    if (_saved) ...[
                      const Text('Saved to practice history'),
                      FilledButton.icon(
                        onPressed: () => setState(_next),
                        icon: const Icon(Icons.arrow_forward),
                        label: const Text('Next problem'),
                      ),
                    ],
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
