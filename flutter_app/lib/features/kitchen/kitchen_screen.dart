import 'package:flutter/material.dart';
import '../../data/mobile_api.dart';
import '../../widgets/speech_controls.dart';
import 'kitchen_client.dart';
import 'cooking_gesture.dart';

class KitchenScreen extends StatefulWidget {
  const KitchenScreen({
    super.key,
    required this.api,
    required this.childId,
    this.client,
    this.previewRevision,
    this.previewDuration = 5,
  });
  final MobileApi api;
  final int childId;
  final KitchenClient? client;
  final String? previewRevision;
  final int previewDuration;
  @override
  State<KitchenScreen> createState() => _KitchenScreenState();
}

class _KitchenScreenState extends State<KitchenScreen> {
  late final _client =
      widget.client ?? KitchenClient(api: widget.api, childId: widget.childId);
  final _answer = TextEditingController();
  final _speech = GlobalKey<SpeechControlsState>();
  final _tiles = <String>{};
  Map<String, dynamic>? _library, _game;
  bool _busy = true;
  String? _error;
  @override
  void initState() {
    super.initState();
    if (widget.previewRevision == null) {
      _refresh();
    } else {
      _run(() async {
        await _client.restore();
        if (_client.pending != null) {
          throw const ApiException(
            'Recover the saved kitchen move before starting a preview.',
          );
        }
        await _accepted(
          await _client.start(
            widget.previewRevision!,
            widget.previewDuration,
            preview: true,
          ),
        );
      });
    }
  }

  @override
  void dispose() {
    _answer.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() work) async {
    if (mounted) {
      setState(() {
        _busy = true;
        _error = null;
      });
    }
    await _speech.currentState?.stop();
    try {
      await work();
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is ApiException
              ? e.message
              : 'The kitchen could not connect. Please retry.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refresh() => _run(() async {
    await _client.restore();
    final library = await widget.api.request(
      'GET',
      '/api/mobile/kitchen?childId=${widget.childId}',
    );
    if (mounted) setState(() => _library = library);
  });
  Future<void> _open(String id) => _run(() async {
    final game = await _client.load(id);
    if (mounted) {
      setState(() {
        _game = game;
        _answer.clear();
        _tiles.clear();
      });
    }
  });
  Future<void> _accepted(Map<String, dynamic> result) async {
    if (mounted) {
      setState(() {
        _game = result;
        _answer.clear();
        _tiles.clear();
      });
    }
    final game = await _client.load(result['id'] as String);
    if (mounted) setState(() => _game = game);
  }

  Future<void> _start(Map card, int duration) => _run(
    () async =>
        _accepted(await _client.start(card['revisionId'] as String, duration)),
  );
  Future<void> _send(String type, [Map<String, dynamic> payload = const {}]) =>
      _run(() async => _accepted(await _client.move(_game!, type, payload)));
  Future<void> _retry() => _run(() async => _accepted(await _client.retry()));
  Future<void> _leave() async {
    await _speech.currentState?.stop();
    if (mounted) setState(() => _game = null);
    await _refresh();
  }

  Widget _asset(dynamic source, {double height = 130}) {
    if (source is! String || source.isEmpty) {
      return const Icon(Icons.restaurant, size: 72);
    }
    final uri = widget.api.origin.resolve(source);
    if (uri.scheme != 'https') return const Icon(Icons.restaurant, size: 72);
    return Image.network(
      uri.toString(),
      height: height,
      fit: BoxFit.contain,
      errorBuilder: (_, e, s) => const Icon(Icons.restaurant, size: 72),
    );
  }

  Widget? _cookingObject(Map step, Map manifest) {
    final mechanic = step['mechanic'];
    final concept = switch (mechanic) {
      'stir' => 'tool:spoon',
      'whisk' => 'tool:whisk',
      'measure' || 'pour' => 'tool:cup',
      'timer' => step['actionObject'] ?? 'tool:pan',
      _ => step['actionObject'],
    };
    final matches = manifest.values.where(
      (asset) => asset['conceptId'] == concept,
    );
    if (matches.isNotEmpty) return _asset(matches.first['url'], height: 110);
    final ingredients = manifest.values.where(
      (asset) => (asset['conceptId'] as String).startsWith('ingredient:'),
    );
    return ingredients.isEmpty
        ? null
        : _asset(ingredients.first['url'], height: 110);
  }

  Widget _button(String text, VoidCallback action) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: FilledButton(
      style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
      onPressed: _busy || _client.pending != null ? null : action,
      child: Text(text),
    ),
  );

  /// The recipe's dish with the child's decorations placed on it. Before the
  /// dish is plated the mixing bowl stands in. Null when the recipe has
  /// neither sprite and nothing has been decorated.
  Widget? _dish(
    Map game,
    Map manifest, {
    required bool plated,
    double size = 220,
    Key? key,
  }) {
    Map? find(bool Function(String concept) test) {
      for (final asset in manifest.values) {
        if (test(asset['conceptId'] as String)) return asset as Map;
      }
      return null;
    }

    final base = plated
        ? find((c) => c.startsWith('dish:'))
        : find((c) => c == 'tool:bowl');
    final decorations = game['decorations'] as List? ?? [];
    if (base == null && decorations.isEmpty) return null;
    final piece = size * 0.22;
    return Semantics(
      key: key,
      image: true,
      label: base?['label'] as String? ?? 'Your decorated dish',
      child: Center(
        child: SizedBox(
          width: size,
          height: size,
          child: Stack(
            children: [
              Positioned.fill(
                child: base == null
                    ? Icon(
                        Icons.circle,
                        size: size * 0.9,
                        color: const Color(0xfffff9ee),
                      )
                    : _asset(base['url'], height: size),
              ),
              ...decorations.map((p) {
                final sprite = find((c) => c == p['conceptId']);
                if (sprite == null) return const SizedBox.shrink();
                return Positioned(
                  left: (p['x'] as num).toDouble() * (size - piece),
                  top: (p['y'] as num).toDouble() * (size - piece),
                  width: piece,
                  height: piece,
                  child: _asset(sprite['url'], height: piece),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final game = _game,
        step = game?['step'] as Map?,
        results = game?['results'] as Map?;
    final manifest = game?['manifest'] as Map? ?? {};
    final cards = (_library?['cards'] as List? ?? []).cast<Map>();
    final finished = game != null && game['status'] == 'completed'
        ? _dish(game, manifest, plated: true, key: const Key('finished-dish'))
        : null;
    final sceneDish = game != null && step != null
        ? _dish(
            game,
            manifest,
            plated: step['kind'] == 'decoration' || step['kind'] == 'finish',
            size: 180,
            key: const Key('scene-dish'),
          )
        : null;
    return Scaffold(
      backgroundColor: const Color(0xfffff5e7),
      appBar: AppBar(
        title: Text(game?['title'] as String? ?? 'Word Kitchen'),
        actions: [
          if (game != null)
            IconButton(
              tooltip: 'Recipe book',
              onPressed: _busy ? null : _leave,
              icon: const Icon(Icons.menu_book),
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                if (_busy) const LinearProgressIndicator(),
                if (_error != null)
                  Semantics(liveRegion: true, child: Text(_error!)),
                if (_client.pending != null) ...[
                  const Text(
                    'A kitchen move is saved on this device. Recover it before continuing.',
                  ),
                  FilledButton(
                    onPressed: _busy ? null : _retry,
                    child: const Text('Retry saved move'),
                  ),
                ],
                if (_client.rejected)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () async {
                            final confirmed = await showDialog<bool>(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: const Text('Clear rejected move?'),
                                content: const Text(
                                  'The server rejected this saved move. Clear it and reload the latest kitchen state before continuing.',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pop(context, false),
                                    child: const Text('Keep move'),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pop(context, true),
                                    child: const Text('Clear rejected move'),
                                  ),
                                ],
                              ),
                            );
                            if (confirmed == true && mounted) {
                              await _run(() async {
                                await _client.discardRejected();
                                if (_game != null) {
                                  final updated = await _client.load(
                                    _game!['id'] as String,
                                  );
                                  if (mounted) setState(() => _game = updated);
                                }
                              });
                            }
                          },
                    child: const Text('Clear rejected move'),
                  ),
                if (game == null) ...[
                  Text(
                    'A little spelling. A little stirring.',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const Text(
                    'This is a pretend kitchen. Choose a recipe and make something wonderful.',
                  ),
                  TextButton(
                    onPressed: _busy ? null : _refresh,
                    child: const Text('Refresh recipe book'),
                  ),
                  ...(_library?['active'] as List? ?? []).map(
                    (active) => Card(
                      child: ListTile(
                        leading: const Icon(Icons.play_circle),
                        title: Text(active['title'] as String),
                        subtitle: const Text('Continue cooking'),
                        onTap: _busy || _client.pending != null
                            ? null
                            : () => _open(active['id'] as String),
                      ),
                    ),
                  ),
                  if (cards.isEmpty && !_busy && _error == null)
                    const Text(
                      'No recipes are available for this profile yet. Ask a parent to check the recipe library and food preferences.',
                    ),
                  ...cards.map(
                    (card) => Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Center(child: _asset(card['hero'], height: 180)),
                            Text(
                              card['title'] as String,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            Text(card['description'] as String),
                            if (card['notice'] != null)
                              Text(card['notice'].toString()),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: (card['durations'] as List)
                                  .map(
                                    (duration) => _button(
                                      '$duration minute recipe',
                                      () => _start(card, duration as int),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ] else ...[
                  LinearProgressIndicator(
                    value:
                        (game['completedSteps'] as num) /
                        (game['totalSteps'] as num),
                  ),
                  if (game['preview'] == true)
                    const Text(
                      'Parent preview — points and practice are not saved.',
                    ),
                  if (results != null) ...[
                    const SizedBox(height: 16),
                    if (finished != null)
                      finished
                    else
                      const Icon(
                        Icons.emoji_events_rounded,
                        size: 90,
                        color: Color(0xffd18b24),
                      ),
                    const SizedBox(height: 16),
                    Text(
                      game['status'] == 'completed'
                          ? 'Look what you made!'
                          : 'Thanks for cooking with us.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${game['preview'] == true ? 0 : results['points']} Chef Points • ${results['uniqueWords']} words practiced',
                      textAlign: TextAlign.center,
                    ),
                    Text(
                      '${results['firstTryIndependent']} first-try answers',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: _busy ? null : _leave,
                      child: const Text('Back to the recipe book'),
                    ),
                  ] else if (step != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: const Color(0xffdcebd8),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Column(
                        children: [
                          const Text('✦ YOUR PRETEND KITCHEN ✦'),
                          if (sceneDish != null) ...[
                            const SizedBox(height: 12),
                            sceneDish,
                          ],
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: (step['assetRoles'] as List? ?? [])
                                .where((r) => manifest[r] != null)
                                .map(
                                  (r) =>
                                      _asset(manifest[r]['url'], height: 100),
                                )
                                .toList(),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      'Step ${step['position']} of ${game['totalSteps']}',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    Text(
                      step['instruction'] as String,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    if (game['feedback'] != '')
                      Semantics(
                        liveRegion: true,
                        child: Text(game['feedback'] as String? ?? ''),
                      ),
                    if (game['status'] == 'paused')
                      _button('Ready to continue', () => _send('resume'))
                    else ...[
                      if (game['speech'] is String)
                        SpeechControls(
                          key: _speech,
                          text: game['speech'] as String,
                          label: 'Hear it',
                        ),
                      if (step['kind'] == 'challenge') ...[
                        if (step['revealedAnswer'] != null) ...[
                          Text(
                            step['revealedAnswer'] as String,
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                          _button(
                            'Continue together',
                            () => _send('submit_answer', {
                              'answer': '__guided_continue__',
                            }),
                          ),
                        ] else if ((step['choices'] as List).isNotEmpty)
                          ...(step['choices'] as List).map(
                            (choice) => _button(
                              choice['label'] as String,
                              () => _send('submit_answer', {
                                'answer': choice['id'],
                              }),
                            ),
                          )
                        else ...[
                          if (step['mask'] != null)
                            Text('Fill the missing letters: ${step['mask']}'),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: (step['tiles'] as List)
                                .map(
                                  (tile) => OutlinedButton(
                                    onPressed:
                                        _busy ||
                                            _client.pending != null ||
                                            _tiles.contains(tile['id'])
                                        ? null
                                        : () => setState(() {
                                            _tiles.add(tile['id'] as String);
                                            _answer.text +=
                                                tile['letter'] as String;
                                          }),
                                    child: Text(tile['letter'] as String),
                                  ),
                                )
                                .toList(),
                          ),
                          TextField(
                            controller: _answer,
                            enabled: !_busy && _client.pending == null,
                            maxLength: 240,
                            autocorrect: false,
                            enableSuggestions: false,
                            decoration: const InputDecoration(
                              labelText: 'Your spelling',
                            ),
                          ),
                          TextButton(
                            onPressed: _busy
                                ? null
                                : () => setState(() {
                                    _answer.clear();
                                    _tiles.clear();
                                  }),
                            child: const Text('Clear letters'),
                          ),
                          _button('Check my word', () {
                            if (_answer.text.trim().isNotEmpty) {
                              _send('submit_answer', {'answer': _answer.text});
                            }
                          }),
                        ],
                        if (step['hint'] != null) Text(step['hint'] as String),
                        _button('A little hint', () => _send('request_hint')),
                        _button('Show me', () => _send('reveal_answer')),
                      ] else ...[
                        if (step['mechanic'] == 'decorate') ...[
                          ...(step['assetRoles'] as List)
                              .where((r) => manifest[r] != null)
                              .map(
                                (role) => _button(
                                  'Add ${manifest[role]['label']}',
                                  () {
                                    final placements = List<dynamic>.from(
                                      game['decorations'] as List,
                                    );
                                    if (placements.length < 12) {
                                      placements.add({
                                        'conceptId':
                                            manifest[role]['conceptId'],
                                        'x':
                                            0.2 + (placements.length % 4) * 0.2,
                                        'y':
                                            0.25 +
                                            (placements.length ~/ 4) * 0.2,
                                      });
                                      _send('set_decoration', {
                                        'placements': placements,
                                      });
                                    }
                                  },
                                ),
                              ),
                          _button(
                            'Start decoration over',
                            () => _send('set_decoration', {'placements': []}),
                          ),
                        ],
                        if (step['quantityLabel'] != null)
                          Text(step['quantityLabel'] as String),
                        if (step['kind'] == 'action')
                          CookingGesture(
                            key: ValueKey(step['id']),
                            mechanic: step['mechanic'] as String,
                            label: step['action'] as String,
                            disabled: _busy || _client.pending != null,
                            object: _cookingObject(step, manifest),
                            onComplete: () => _send('complete_action', {
                              'action': step['mechanic'],
                            }),
                          )
                        else
                          _button(
                            step['mechanic'] == 'decorate'
                                ? 'Finish decorating'
                                : step['action'] as String,
                            () => _send('complete_action', {
                              'action': step['mechanic'],
                            }),
                          ),
                      ],
                      const SizedBox(height: 20),
                      _button('Take a break', () => _send('pause')),
                    ],
                    TextButton(
                      onPressed: _busy || _client.pending != null
                          ? null
                          : () async {
                              final confirmed = await showDialog<bool>(
                                context: context,
                                builder: (context) => AlertDialog(
                                  title: const Text('Finish cooking for now?'),
                                  content: const Text(
                                    'This ends the recipe. You can choose a new one from the recipe book.',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(context, false),
                                      child: const Text('Keep cooking'),
                                    ),
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(context, true),
                                      child: const Text('Finish for now'),
                                    ),
                                  ],
                                ),
                              );
                              if (confirmed == true && mounted) {
                                _send('abandon');
                              }
                            },
                      child: const Text('Finish for now'),
                    ),
                    TextButton(
                      onPressed: _busy || _client.pending != null
                          ? null
                          : () => _open(game['id'] as String),
                      child: const Text('Refresh kitchen'),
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
