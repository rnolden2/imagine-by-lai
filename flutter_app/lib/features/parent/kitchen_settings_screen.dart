import '../../widgets/labeled_control.dart';
import 'package:flutter/material.dart';
import '../../data/mobile_api.dart';

class KitchenSettingsScreen extends StatefulWidget {
  const KitchenSettingsScreen({
    super.key,
    required this.api,
    required this.childId,
  });
  final MobileApi api;
  final int childId;
  @override
  State<KitchenSettingsScreen> createState() => _KitchenSettingsScreenState();
}

class _KitchenSettingsScreenState extends State<KitchenSettingsScreen> {
  Map<String, dynamic>? _settings;
  List<Map<String, dynamic>> _choices = [];
  final _excluded = <String>{};
  bool _busy = true, _mustReload = false, _saved = false;
  String? _error, _notice;
  int _loadVersion = 0;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
      _saved = false;
    });
    try {
      final data = await widget.api.request(
        'GET',
        '/api/settings/mobile/kitchen?childId=${widget.childId}',
      );
      if (!mounted) return;
      setState(() {
        _settings = Map<String, dynamic>.from(data['settings'] as Map);
        _choices = (data['exclusions'] as List).cast<Map<String, dynamic>>();
        _excluded
          ..clear()
          ..addAll(
            (_settings!['excludedFoodConceptIds'] as List).cast<String>(),
          );
        _notice = data['notice'] as String?;
        _mustReload = false;
        _loadVersion++;
      });
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is ApiException
              ? e.message
              : 'Preferences could not be loaded.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (_busy || _mustReload || _settings == null) return;
    setState(() {
      _busy = true;
      _saved = false;
      _error = null;
    });
    try {
      await widget.api.request(
        'POST',
        '/api/settings/games',
        body: {
          'action': 'settings',
          'childId': widget.childId,
          'settings': {
            ..._settings!,
            'excludedFoodConceptIds': _excluded.toList(),
          },
        },
      );
      if (!mounted) return;
      await _load();
      if (mounted) {
        setState(() {
          _saved = _error == null;
          _mustReload = _error != null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _mustReload = true;
          _error = e.status == 409
              ? 'Preferences changed elsewhere. Reload before editing again.'
              : '${e.message} Reload preferences to confirm what was saved.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Kitchen preferences')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              if (_busy) const LinearProgressIndicator(),
              if (_error != null)
                Semantics(liveRegion: true, child: Text(_error!)),
              if (_saved)
                const Text(
                  'Saved. Ask a parent to unlock child devices again before playing.',
                ),
              TextButton(
                onPressed: _busy ? null : _load,
                child: const Text('Reload preferences'),
              ),
              if (_settings != null) ...[
                DropdownButtonFormField<String>(
                  key: ValueKey('difficulty-$_loadVersion'),
                  isExpanded: true,
                  initialValue: _settings!['difficulty'] as String,
                  decoration: const InputDecoration(
                    labelText: 'Practice difficulty',
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'supported',
                      child: Text('Supported'),
                    ),
                    DropdownMenuItem(
                      value: 'standard',
                      child: Text('Standard'),
                    ),
                    DropdownMenuItem(
                      value: 'challenge',
                      child: Text('Challenge'),
                    ),
                  ],
                  onChanged: _busy || _mustReload
                      ? null
                      : (v) => setState(() {
                          _settings!['difficulty'] = v;
                          _saved = false;
                        }),
                ),
                const SizedBox(height: 20),
                LabeledControl(
                  label: 'Preferred recipe length',
                  child: DropdownButtonFormField<int>(
                    key: ValueKey('duration-$_loadVersion'),
                    isExpanded: true,
                    initialValue: _settings!['targetMinutes'] as int,
                    items: [5, 8, 10]
                        .map(
                          (n) => DropdownMenuItem(
                            value: n,
                            child: Text('$n minutes'),
                          ),
                        )
                        .toList(),
                    onChanged: _busy || _mustReload
                        ? null
                        : (v) => setState(() {
                            _settings!['targetMinutes'] = v;
                            _saved = false;
                          }),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Exclude foods from play',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const Text(
                  'These preferences apply to pretend games. They are not dietary advice.',
                ),
                if (_notice != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(_notice!),
                  ),
                ..._choices.map(
                  (item) => CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(item['label'] as String),
                    value: _excluded.contains(item['id']),
                    onChanged: _busy || _mustReload
                        ? null
                        : (value) => setState(() {
                            _saved = false;
                            if (value == true) {
                              _excluded.add(item['id'] as String);
                            } else {
                              _excluded.remove(item['id']);
                            }
                          }),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Saving preferences locks child devices again and prevents older recipe sessions from continuing with outdated preferences.',
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _busy || _mustReload ? null : _save,
                  child: const Text('Save kitchen preferences'),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
