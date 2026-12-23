import 'package:flutter/material.dart';
import '../../data/mobile_api.dart';
import '../kitchen/kitchen_screen.dart';
import 'recipe_editor_screen.dart';

class RecipeReviewsScreen extends StatefulWidget {
  const RecipeReviewsScreen({super.key, required this.api});
  final MobileApi api;
  @override
  State<RecipeReviewsScreen> createState() => _RecipeReviewsScreenState();
}

class _RecipeReviewsScreenState extends State<RecipeReviewsScreen> {
  final _recipes = <Map<String, dynamic>>[];
  int? _next;
  bool _busy = true;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool more = false}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await widget.api.request(
        'GET',
        '/api/settings/mobile/recipes?offset=${more ? _next ?? 0 : 0}',
      );
      if (mounted) {
        setState(() {
          if (!more) _recipes.clear();
          _recipes.addAll(
            (data['recipes'] as List).cast<Map<String, dynamic>>(),
          );
          _next = data['nextOffset'] as int?;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is ApiException
              ? e.message
              : 'Recipes could not be loaded.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Recipe reviews')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text(
            'Published recipes are shared with all chefs. Review pictures, words, and the play sequence before approving a generated recipe.',
          ),
          TextButton(
            onPressed: _busy ? null : () => _load(),
            child: const Text('Refresh recipes'),
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null) Text(_error!),
          if (_recipes.isEmpty && !_busy && _error == null)
            const Text('No recipes to review yet.'),
          ..._recipes.map(
            (recipe) => Card(
              child: ListTile(
                title: Text(recipe['title'] as String),
                subtitle: Text(
                  'Revision ${recipe['revision']} • ${(recipe['status'] as String).replaceAll('_', ' ')}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: _busy
                    ? null
                    : () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => RecipeReviewScreen(
                              api: widget.api,
                              revisionId: recipe['id'] as String,
                            ),
                          ),
                        );
                        if (mounted) await _load();
                      },
              ),
            ),
          ),
          if (_next != null)
            TextButton(
              onPressed: _busy ? null : () => _load(more: true),
              child: const Text('More recipes'),
            ),
        ],
      ),
    ),
  );
}

class RecipeReviewScreen extends StatefulWidget {
  const RecipeReviewScreen({
    super.key,
    required this.api,
    required this.revisionId,
  });
  final MobileApi api;
  final String revisionId;
  @override
  State<RecipeReviewScreen> createState() => _RecipeReviewScreenState();
}

class _RecipeReviewScreenState extends State<RecipeReviewScreen> {
  Map<String, dynamic>? _data;
  int? _child;
  int _duration = 5;
  bool _busy = true, _reviewed = false, _mustReload = false;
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
      _reviewed = false;
      _mustReload = true;
    });
    try {
      final data = await widget.api.request(
        'GET',
        '/api/settings/mobile/recipes/${widget.revisionId}',
      );
      if (mounted) {
        setState(() {
          _data = data;
          _child =
              (data['owner'] as Map?)?['child_id'] as int? ??
              ((data['children'] as List).isEmpty
                  ? null
                  : data['children'][0]['id'] as int);
          _duration =
              (data['recipe']['supportedDurations'] as List).first as int;
          _mustReload = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is ApiException
              ? e.message
              : 'Recipe could not be loaded.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _approve() async {
    if (_busy || !_reviewed || _mustReload || _child == null) return;
    final revision = _data!['revision'] as Map;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.request(
        'POST',
        '/api/settings/games',
        body: {
          'action': 'approve',
          'childId': _child,
          'revisionId': revision['id'],
          'checksum': revision['checksum'],
          'preferenceRevision': revision['preference_revision'],
        },
      );
      if (mounted) await _load();
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error =
              '${e.message} Reload to check the latest recipe status before approving again.';
          _mustReload = true;
          _reviewed = false;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _archive() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Archive this recipe?'),
        content: const Text(
          'Children will no longer be able to start this recipe.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep recipe'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Archive recipe'),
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
        'POST',
        '/api/settings/games',
        body: {
          'action': 'archive',
          'recipeId': _data!['revision']['recipe_id'],
        },
      );
      if (mounted) await _load();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final recipe = _data?['recipe'] as Map?,
        revision = _data?['revision'] as Map?,
        owner = _data?['owner'] as Map?;
    final archived = owner?['archived_at'] != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Review recipe')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                if (_busy) const LinearProgressIndicator(),
                if (_error != null)
                  Semantics(liveRegion: true, child: Text(_error!)),
                TextButton(
                  onPressed: _busy ? null : _load,
                  child: const Text('Reload recipe'),
                ),
                if (recipe != null && revision != null) ...[
                  Text(
                    recipe['title'] as String,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  Text(recipe['description'] as String),
                  Text(
                    'Revision ${revision['revision']} • ${(revision['status'] as String).replaceAll('_', ' ')}${archived ? ' • Archived' : ''}',
                  ),
                  const Text(
                    'Approval applies only to this exact revision and shares it with all chefs.',
                  ),
                  Wrap(
                    spacing: 12,
                    children: (_data!['manifest'] as Map).values.map((asset) {
                      final uri = widget.api.origin.resolve(
                        asset['url'] as String,
                      );
                      return SizedBox(
                        width: 130,
                        child: Column(
                          children: [
                            if (uri.scheme == 'https')
                              Image.network(
                                uri.toString(),
                                height: 100,
                                errorBuilder: (_, e, s) =>
                                    const Icon(Icons.broken_image_outlined),
                              ),
                            Text(asset['label'] as String),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Words and meanings',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  ...(recipe['vocabulary'] as List).map(
                    (word) => ListTile(
                      title: Text(word['word'] as String),
                      subtitle: Text(word['definition'] as String),
                    ),
                  ),
                  if (owner?['child_id'] == null)
                    DropdownButtonFormField<int>(
                      initialValue: _child,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Preview as',
                      ),
                      items: (_data!['children'] as List)
                          .map(
                            (c) => DropdownMenuItem(
                              value: c['id'] as int,
                              child: Text(c['name'] as String),
                            ),
                          )
                          .toList(),
                      onChanged: _busy
                          ? null
                          : (v) => setState(() => _child = v),
                    ),
                  DropdownButtonFormField<int>(
                    initialValue: _duration,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Preview duration',
                    ),
                    items: (recipe['supportedDurations'] as List)
                        .map(
                          (d) => DropdownMenuItem(
                            value: d as int,
                            child: Text('$d minutes'),
                          ),
                        )
                        .toList(),
                    onChanged: _busy
                        ? null
                        : (v) => setState(() => _duration = v!),
                  ),
                  const Text(
                    'Preview does not change learning results or award points.',
                  ),
                  FilledButton(
                    onPressed: _busy || archived || _child == null
                        ? null
                        : () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => KitchenScreen(
                                  api: widget.api,
                                  childId: _child!,
                                  previewRevision: widget.revisionId,
                                  previewDuration: _duration,
                                ),
                              ),
                            );
                            if (mounted) await _load();
                          },
                    child: const Text('Play preview'),
                  ),
                  ExpansionTile(
                    title: Text('Review the $_duration-minute sequence'),
                    children: (recipe['steps'] as List)
                        .where(
                          (s) => (s['durationPresets'] as List).contains(
                            _duration,
                          ),
                        )
                        .map(
                          (s) => ListTile(
                            title: Text(s['instruction'] as String),
                            subtitle: Text(
                              (s['mechanic'] as String).replaceAll('_', ' '),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                  if (revision['status'] == 'ready_for_preview' &&
                      !archived) ...[
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _reviewed,
                      onChanged: _busy || _mustReload
                          ? null
                          : (v) => setState(() => _reviewed = v == true),
                      title: const Text(
                        'I reviewed the pictures, words, and play sequence for the shared recipe library.',
                      ),
                    ),
                    FilledButton(
                      onPressed:
                          _busy || !_reviewed || _mustReload || _child == null
                          ? null
                          : _approve,
                      child: const Text('Approve and share with all chefs'),
                    ),
                  ],
                  if (owner?['origin'] == 'generated' && !archived)
                    TextButton.icon(
                      onPressed: _busy || _mustReload
                          ? null
                          : () async {
                              final id = await Navigator.of(context)
                                  .push<String>(
                                    MaterialPageRoute(
                                      builder: (_) => RecipeEditorScreen(
                                        api: widget.api,
                                        revision: revision,
                                        recipe: recipe,
                                      ),
                                    ),
                                  );
                              if (!context.mounted) return;
                              if (id == '') {
                                Navigator.pop(context);
                              } else if (id != null) {
                                Navigator.of(context).pushReplacement(
                                  MaterialPageRoute<void>(
                                    builder: (_) => RecipeReviewScreen(
                                      api: widget.api,
                                      revisionId: id,
                                    ),
                                  ),
                                );
                              }
                            },
                      icon: const Icon(Icons.edit_note),
                      label: const Text('Edit a new revision'),
                    ),
                  if (owner?['origin'] == 'generated' && !archived)
                    TextButton(
                      onPressed: _busy ? null : _archive,
                      child: const Text('Archive recipe'),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
