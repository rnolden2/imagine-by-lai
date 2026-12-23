import 'dart:async';
import 'package:flutter/material.dart';
import '../../data/mobile_api.dart';
import 'recipe_generation.dart';
import 'allowance_reset.dart';
import 'recipe_reviews_screen.dart';

class GenerationScreen extends StatefulWidget {
  const GenerationScreen({
    super.key,
    required this.api,
    required this.childId,
    this.generation,
  });
  final MobileApi api;
  final int childId;
  final RecipeGeneration? generation;
  @override
  State<GenerationScreen> createState() => _GenerationScreenState();
}

class _GenerationScreenState extends State<GenerationScreen> {
  late final _generation =
      widget.generation ??
      RecipeGeneration(api: widget.api, childId: widget.childId);
  final _food = TextEditingController();
  Map<String, dynamic>? _data, _job;
  String? _error;
  bool _busy = true;
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!_busy &&
          _error == null &&
          mounted &&
          ModalRoute.of(context)?.isCurrent == true &&
          (_data?['jobs'] as List? ?? []).any(
            (j) => !RecipeGeneration.terminal(j as Map),
          )) {
        _refresh();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _food.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() work) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is ApiException
              ? e.message
              : 'The recipe service could not connect. Please retry.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() async {
    await _generation.restore();
    final data = await widget.api.request(
      'GET',
      '/api/settings/mobile/generation?childId=${widget.childId}',
    );
    final job = await _generation.recover();
    if (mounted) {
      setState(() {
        _data = data;
        _job = job;
      });
    }
  }

  Future<void> _refresh() => _run(_load);
  Future<void> _add() => _run(() async {
    if (_food.text.trim().isEmpty) return;
    await widget.api.request(
      'POST',
      '/api/settings/games',
      body: {
        'action': 'favorite',
        'childId': widget.childId,
        'name': _food.text.trim(),
      },
    );
    _food.clear();
    await _load();
  });
  Future<bool> _confirm(String title, String text, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Go back'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;
  Future<void> _start(Map favorite) async {
    if (!await _confirm(
          'Create a recipe?',
          'This uses your recipe-generation allowance. The new recipe must be reviewed before children can play it.',
          'Create recipe',
        ) ||
        !mounted) {
      return;
    }
    await _run(() async {
      await _generation.prepare(favorite['id'] as String);
      await _generation.submit();
      await _load();
    });
  }

  Future<void> _cancel(Map job) async {
    if (!await _confirm(
          'Cancel recipe generation?',
          'Completed work may still count toward the generation allowance.',
          'Cancel generation',
        ) ||
        !mounted) {
      return;
    }
    await _run(() async {
      await widget.api.request(
        'POST',
        '/api/settings/games',
        body: {'action': 'cancel', 'jobId': job['id']},
      );
      await _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final quota = _data?['quota'] as Map?;
    return Scaffold(
      appBar: AppBar(title: const Text('Favorite food recipes')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const Text(
                  'Turn a favorite food into a pretend cooking and spelling game.',
                ),
                if (quota != null)
                  Text(
                    '${quota['remaining']} of ${quota['limit']} recipe requests remaining. Resets ${quota['resetsAt']}.',
                  ),
                if (quota != null) ...[
                  const Text(
                    'Failed and cancelled requests count. The allowance renews at midnight UTC. Resetting permits more starts today; separate service spending limits still apply and history remains.',
                  ),
                  TextButton(
                    onPressed: _busy || quota['used'] == 0
                        ? null
                        : () async {
                            if (await _confirm(
                                  'Reset daily recipe allowance?',
                                  'Allow more recipe starts today across all children? This does not erase jobs or bypass service spending limits.',
                                  'Reset allowance',
                                ) &&
                                mounted) {
                              await _run(() async {
                                await AllowanceReset(widget.api).submit();
                                await _load();
                              });
                            }
                          },
                    child: const Text('Reset daily recipe allowance'),
                  ),
                ],
                if (_busy) const LinearProgressIndicator(),
                if (_error != null)
                  Semantics(liveRegion: true, child: Text(_error!)),
                TextButton(
                  onPressed: _busy ? null : _refresh,
                  child: const Text('Refresh recipe jobs'),
                ),
                if (_generation.request != null) ...[
                  const Text('A recipe request is saved on this device.'),
                  if (_job == null)
                    FilledButton(
                      onPressed: _busy
                          ? null
                          : () => _run(() async {
                              await _generation.submit();
                              await _load();
                            }),
                      child: const Text('Retry saved request'),
                    ),
                  if (_generation.rejected)
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () async {
                              if (await _confirm(
                                    'Clear rejected request?',
                                    'The server rejected this request. We will verify that no job exists before clearing it.',
                                    'Clear request',
                                  ) &&
                                  mounted) {
                                await _run(() async {
                                  await _generation.discardRejected();
                                  await _load();
                                });
                              }
                            },
                      child: const Text('Clear rejected request'),
                    ),
                  if (_job != null && RecipeGeneration.terminal(_job!))
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => _run(() async {
                              await _generation.finish();
                              await _load();
                            }),
                      child: const Text('Finish this request'),
                    ),
                ],
                const SizedBox(height: 16),
                TextField(
                  controller: _food,
                  enabled: !_busy,
                  maxLength: 120,
                  decoration: const InputDecoration(labelText: 'Favorite food'),
                  onSubmitted: (_) {
                    if (!_busy) _add();
                  },
                ),
                FilledButton(
                  onPressed: _busy ? null : _add,
                  child: const Text('Save favorite food'),
                ),
                ...(_data?['favorites'] as List? ?? []).map(
                  (favorite) => Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            favorite['display_name'] as String,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          Wrap(
                            spacing: 8,
                            children: [
                              FilledButton(
                                onPressed:
                                    _busy ||
                                        _generation.request != null ||
                                        quota == null ||
                                        (quota['remaining'] as num) <= 0
                                    ? null
                                    : () => _start(favorite as Map),
                                child: const Text('Create recipe'),
                              ),
                              TextButton(
                                onPressed: _busy || _generation.request != null
                                    ? null
                                    : () async {
                                        if (await _confirm(
                                              'Remove favorite food?',
                                              'This removes the favorite from this child’s list. Existing recipes remain.',
                                              'Remove food',
                                            ) &&
                                            mounted) {
                                          await _run(() async {
                                            await widget.api.request(
                                              'DELETE',
                                              '/api/settings/mobile/generation',
                                              body: {
                                                'childId': widget.childId,
                                                'id': favorite['id'],
                                              },
                                            );
                                            await _load();
                                          });
                                        }
                                      },
                                child: const Text('Remove food'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Recent recipe jobs',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const Text('Showing up to 30 recent requests for this child.'),
                ...(_data?['jobs'] as List? ?? []).map(
                  (job) => Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            job['favoriteName'] as String? ?? 'Recipe',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text((job['status'] as String).replaceAll('_', ' ')),
                          if (job['errorCode'] != null)
                            const Text(
                              'This request needs attention. Review preferences and the favorite food before creating another recipe.',
                            ),
                          if (job['revisionId'] != null)
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () async {
                                      await Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => RecipeReviewScreen(
                                            api: widget.api,
                                            revisionId:
                                                job['revisionId'] as String,
                                          ),
                                        ),
                                      );
                                      if (mounted) await _refresh();
                                    },
                              child: const Text('Review recipe'),
                            ),
                          if (!RecipeGeneration.terminal(job as Map))
                            TextButton(
                              onPressed:
                                  _busy || job['status'] == 'cancel_requested'
                                  ? null
                                  : () => _cancel(job),
                              child: const Text('Cancel generation'),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
