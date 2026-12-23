import 'package:flutter/material.dart';
import '../../data/mobile_api.dart';

class SpellingSettingsScreen extends StatefulWidget {
  const SpellingSettingsScreen({
    super.key,
    required this.api,
    required this.grade,
  });
  final MobileApi api;
  final String grade;
  @override
  State<SpellingSettingsScreen> createState() => _SpellingSettingsScreenState();
}

class _SpellingSettingsScreenState extends State<SpellingSettingsScreen> {
  final _word = TextEditingController();
  final _words = <Map<String, dynamic>>[];
  List<String> _builtIn = [];
  int? _next;
  bool _busy = true;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _word.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.api.request(
        'GET',
        '/api/settings/mobile/spelling?grade=${Uri.encodeQueryComponent(widget.grade)}&offset=${more ? _next ?? 0 : 0}',
      );
      if (!mounted) return;
      setState(() {
        if (!more) _words.clear();
        _words.addAll((result['words'] as List).cast<Map<String, dynamic>>());
        _builtIn = (result['builtInWords'] as List).cast<String>();
        _next = result['nextOffset'] as int?;
      });
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is ApiException
              ? e.message
              : 'Words could not be loaded.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add() async {
    final word = _word.text.trim();
    if (word.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.request(
        'POST',
        '/api/settings/mobile/spelling',
        body: {'grade': widget.grade, 'word': word},
      );
      if (!mounted) return;
      _word.clear();
      await _load();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(Map<String, dynamic> word) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove “${word['word']}”?'),
        content: Text(
          'This removes the custom word for every child in grade ${widget.grade}. Built-in words and past practice results remain.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep word'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove word'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.request(
        'DELETE',
        '/api/settings/mobile/spelling',
        body: {'id': word['id'], 'grade': widget.grade},
      );
      if (mounted) await _load();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('Grade ${widget.grade} spelling')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const Text(
                'Custom words are shared by all children in this grade. New practice sessions combine these with the built-in word list.',
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _word,
                enabled: !_busy,
                maxLength: 80,
                textCapitalization: TextCapitalization.none,
                decoration: const InputDecoration(
                  labelText: 'Add a practice word',
                ),
                onSubmitted: (_) => _add(),
              ),
              FilledButton.icon(
                onPressed: _busy ? null : _add,
                icon: const Icon(Icons.add),
                label: const Text('Add word'),
              ),
              if (_busy) const LinearProgressIndicator(),
              if (_error != null)
                Semantics(liveRegion: true, child: Text(_error!)),
              TextButton(
                onPressed: _busy ? null : () => _load(),
                child: const Text('Refresh words'),
              ),
              Text(
                'Custom words',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (_words.isEmpty && !_busy && _error == null)
                const Text('No custom words yet.'),
              ..._words.map(
                (word) => ListTile(
                  title: Text(word['word'] as String),
                  trailing: IconButton(
                    tooltip: 'Remove ${word['word']}',
                    onPressed: _busy ? null : () => _remove(word),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ),
              ),
              if (_next != null)
                TextButton(
                  onPressed: _busy ? null : () => _load(more: true),
                  child: const Text('More words'),
                ),
              ExpansionTile(
                title: Text('Built-in words (${_builtIn.length})'),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(_builtIn.join(' • ')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
