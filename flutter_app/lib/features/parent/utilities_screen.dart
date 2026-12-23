import '../../widgets/labeled_control.dart';
import 'package:flutter/material.dart';
import '../../data/mobile_api.dart';

class UtilitiesScreen extends StatefulWidget {
  const UtilitiesScreen({super.key, required this.api});
  final MobileApi api;
  @override
  State<UtilitiesScreen> createState() => _UtilitiesScreenState();
}

class _UtilitiesScreenState extends State<UtilitiesScreen> {
  final _lesson = TextEditingController();
  final _lessons = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _children = [];
  int? _nextLesson, _child;
  String _grade = 'all';
  bool _busy = true;
  String? _error, _message;
  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _lesson.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() work) async {
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    try {
      await work();
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is ApiException
              ? e.message
              : 'The change could not be confirmed. Refresh and check before trying again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load({String? more}) async {
    final result = await widget.api.request(
      'GET',
      '/api/settings/mobile/utilities?lessonOffset=${more == 'lessons' ? _nextLesson ?? 0 : 0}',
    );
    if (!mounted) return;
    setState(() {
      _children = (result['children'] as List).cast<Map<String, dynamic>>();
      if (!_children.any((child) => child['id'] == _child)) {
        _child = _children.isEmpty ? null : _children.first['id'] as int;
      }
      if (more != 'lessons') _lessons.clear();
      _lessons.addAll((result['lessons'] as List).cast<Map<String, dynamic>>());
      _nextLesson = result['nextLessonOffset'] as int?;
    });
  }

  Future<void> _refresh() => _run(_load);
  Future<void> _change(
    Map<String, dynamic> body,
    String explanation, {
    bool games = false,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm this change'),
        content: Text(explanation),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Go back'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm change'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(() async {
      await widget.api.request(
        'POST',
        games ? '/api/settings/games' : '/api/settings/mobile/utilities',
        body: body,
      );
      await _load();
      if (mounted) setState(() => _message = 'Change saved.');
    });
  }

  String _names(List ids) => ids
      .map((id) {
        final matches = _children.where((child) => child['id'] == id);
        return matches.isEmpty ? 'Child $id' : matches.first['name'];
      })
      .join(', ');
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Parent utilities')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              TextButton.icon(
                onPressed: _busy ? null : _refresh,
                icon: const Icon(Icons.refresh),
                label: const Text('Refresh utilities'),
              ),
              if (_busy) const LinearProgressIndicator(),
              if (_error != null) Text(_error!),
              if (_message != null)
                Semantics(liveRegion: true, child: Text(_message!)),
              ExpansionTile(
                title: const Text('Story lessons'),
                children: [
                  TextField(
                    controller: _lesson,
                    enabled: !_busy,
                    maxLength: 1000,
                    minLines: 2,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      labelText: 'A lesson for stories',
                    ),
                  ),
                  FilledButton(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                            if (_lesson.text.trim().isEmpty) return;
                            await widget.api.request(
                              'POST',
                              '/api/settings/mobile/utilities',
                              body: {
                                'action': 'lesson_add',
                                'lesson': _lesson.text.trim(),
                              },
                            );
                            _lesson.clear();
                            await _load();
                          }),
                    child: const Text('Add lesson'),
                  ),
                  ..._lessons.map(
                    (lesson) => ListTile(
                      title: Text(lesson['lesson'] as String),
                      trailing: IconButton(
                        tooltip: 'Delete lesson',
                        onPressed: _busy
                            ? null
                            : () => _change(
                                {
                                  'action': 'lesson_delete',
                                  'id': lesson['id'],
                                  'confirmation': 'DELETE',
                                },
                                'Remove this lesson from future story generation? Existing stories remain.',
                              ),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ),
                  ),
                  if (_nextLesson != null)
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => _run(() => _load(more: 'lessons')),
                      child: const Text('More lessons'),
                    ),
                ],
              ),
              ExpansionTile(
                title: const Text('Clear learning history'),
                children: [
                  const Text(
                    'These changes permanently remove saved results. Unsynced activity on a device may be saved later.',
                  ),
                  LabeledControl(
                    label: 'Child for math or kitchen history',
                    child: DropdownButtonFormField<int>(
                      key: ValueKey('child-$_child'),
                      isExpanded: true,
                      initialValue: _child,
                      items: _children
                          .map(
                            (child) => DropdownMenuItem(
                              value: child['id'] as int,
                              child: Text(child['name'] as String),
                            ),
                          )
                          .toList(),
                      onChanged: _busy
                          ? null
                          : (id) => setState(() => _child = id),
                    ),
                  ),
                  TextButton(
                    onPressed: _busy || _child == null
                        ? null
                        : () => _change(
                            {
                              'action': 'math_clear',
                              'childId': _child,
                              'confirmation': 'CLEAR',
                            },
                            'Permanently clear all math results for ${_names([_child])}?',
                          ),
                    child: const Text('Clear this child’s math history'),
                  ),
                  TextButton(
                    onPressed: _busy || _child == null
                        ? null
                        : () => _change(
                            {
                              'action': 'clear_history',
                              'childId': _child,
                              'confirmation': 'CLEAR',
                            },
                            'Permanently clear all Word Kitchen sessions, evidence, and rewards for ${_names([_child])}? This also revokes their child-device access.',
                            games: true,
                          ),
                    child: const Text('Clear this child’s kitchen history'),
                  ),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _grade,
                    decoration: const InputDecoration(
                      labelText: 'Spelling history scope',
                    ),
                    items:
                        [
                              'all',
                              'TK',
                              'K',
                              '1',
                              '2',
                              '3',
                              '4',
                              '5',
                              '6',
                              '7',
                              '8',
                            ]
                            .map(
                              (grade) => DropdownMenuItem(
                                value: grade,
                                child: Text(
                                  grade == 'all'
                                      ? 'All grades'
                                      : 'Grade $grade',
                                ),
                              ),
                            )
                            .toList(),
                    onChanged: _busy
                        ? null
                        : (grade) => setState(() => _grade = grade!),
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _change(
                            {
                              'action': 'spelling_clear',
                              'grade': _grade == 'all' ? null : _grade,
                              'confirmation': 'CLEAR',
                            },
                            'Permanently clear spelling results for ${_grade == 'all' ? 'all grades' : 'grade $_grade'}? This also clears all kitchen history for children with kitchen sessions in that scope and revokes their device access.',
                          ),
                    child: const Text('Clear spelling history'),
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
