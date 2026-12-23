import 'package:flutter/material.dart';
import '../../data/mobile_api.dart';
import '../math/curriculum.dart';

class MathSettingsScreen extends StatefulWidget {
  const MathSettingsScreen({
    super.key,
    required this.api,
    required this.childId,
  });
  final MobileApi api;
  final int childId;
  @override
  State<MathSettingsScreen> createState() => _MathSettingsScreenState();
}

class _MathSettingsScreenState extends State<MathSettingsScreen> {
  final _operations = <String>{}, _denominators = <int>{};
  int _max = 10, _minute = 15, _count = 10;
  bool _busy = true, _loaded = false, _saved = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.api.request(
        'GET',
        '/api/mobile/math?childId=${widget.childId}',
      );
      final settings = CurriculumSettings.fromJson(
        result['settings'] as Map<String, dynamic>,
      );
      if (mounted) {
        setState(() {
          _operations
            ..clear()
            ..addAll(settings.operations);
          _denominators
            ..clear()
            ..addAll(settings.denominators);
          _max = settings.maxNumber;
          _minute = settings.minuteStep;
          _count = settings.recognitionMax;
          _loaded = true;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is ApiException
              ? e.message
              : 'Settings could not be loaded.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    if (_operations.isEmpty || _denominators.isEmpty) {
      setState(
        () => _error =
            'Choose at least one math mode and one fraction denominator.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _saved = false;
      _error = null;
    });
    try {
      await widget.api.request(
        'POST',
        '/api/settings/mobile/math',
        body: {
          'childId': widget.childId,
          'operations': _operations.toList(),
          'maxNumber': _max,
          'denominators': _denominators.toList(),
          'minuteStep': _minute,
          'recognitionMax': _count,
        },
      );
      if (mounted) setState(() => _saved = true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Math settings')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              if (_busy) const LinearProgressIndicator(),
              if (_loaded) ...[
                Text(
                  'Practice modes',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                ...curriculumOperations.map(
                  (op) => CheckboxListTile(
                    title: Text(op.replaceAll('-', ' ')),
                    value: _operations.contains(op),
                    onChanged: _busy
                        ? null
                        : (v) => setState(() {
                            _saved = false;
                            if (v == true) {
                              _operations.add(op);
                            } else {
                              _operations.remove(op);
                            }
                          }),
                  ),
                ),
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: _max,
                  decoration: const InputDecoration(labelText: 'Number range'),
                  items: [10, 20, 100, 1000]
                      .map(
                        (n) =>
                            DropdownMenuItem(value: n, child: Text('Up to $n')),
                      )
                      .toList(),
                  onChanged: _busy
                      ? null
                      : (v) => setState(() {
                          _saved = false;
                          _max = v!;
                        }),
                ),
                const SizedBox(height: 20),
                const Text('Fraction denominators'),
                Wrap(
                  spacing: 8,
                  children: List.generate(11, (i) {
                    final n = i + 2;
                    return FilterChip(
                      label: Text('$n'),
                      selected: _denominators.contains(n),
                      onSelected: _busy
                          ? null
                          : (v) => setState(() {
                              _saved = false;
                              if (v) {
                                _denominators.add(n);
                              } else {
                                _denominators.remove(n);
                              }
                            }),
                    );
                  }),
                ),
                const SizedBox(height: 20),
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: _minute,
                  decoration: const InputDecoration(
                    labelText: 'Clock interval',
                  ),
                  items: [5, 15, 30, 60]
                      .map(
                        (n) => DropdownMenuItem(
                          value: n,
                          child: Text('$n minutes'),
                        ),
                      )
                      .toList(),
                  onChanged: _busy
                      ? null
                      : (v) => setState(() {
                          _saved = false;
                          _minute = v!;
                        }),
                ),
                const SizedBox(height: 20),
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: _count,
                  decoration: const InputDecoration(
                    labelText: 'Counting maximum',
                  ),
                  items: List.generate(
                    19,
                    (i) =>
                        DropdownMenuItem(value: i + 2, child: Text('${i + 2}')),
                  ),
                  onChanged: _busy
                      ? null
                      : (v) => setState(() {
                          _saved = false;
                          _count = v!;
                        }),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _busy ? null : _save,
                  child: const Text('Save math settings'),
                ),
                if (_saved)
                  const Text(
                    'Saved. New practice sessions use these settings.',
                  ),
              ],
              if (_error != null)
                Semantics(liveRegion: true, child: Text(_error!)),
              if (!_loaded && !_busy)
                TextButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      ),
    ),
  );
}
