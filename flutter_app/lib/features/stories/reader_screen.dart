import 'package:flutter/material.dart';
import '../../data/mobile_api.dart';
import '../../data/speech.dart';
import '../../widgets/speech_controls.dart';
import 'story.dart';
import 'library_screen.dart';

class StoryReaderScreen extends StatefulWidget {
  const StoryReaderScreen({
    super.key,
    required this.api,
    required this.storyId,
    this.speech,
  });
  final MobileApi api;
  final int storyId;
  final Speech? speech;
  @override
  State<StoryReaderScreen> createState() => _StoryReaderScreenState();
}

class _StoryReaderScreenState extends State<StoryReaderScreen> {
  late Future<StoryDetailData> _story = StoryRepository(
    widget.api,
  ).story(widget.storyId);
  final _speechKey = GlobalKey<SpeechControlsState>();
  Future<void> _wordHelp() async {
    await _speechKey.currentState?.stop();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => _WordHelp(api: widget.api, speech: widget.speech),
    );
  }

  double _fontSize = 24;
  bool _guide = false;
  int _paragraph = 0;
  final _keys = <int, GlobalKey>{};
  void _move(int index) {
    setState(() => _paragraph = index);
    final target = _keys[index]?.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        alignment: .25,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 250),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Story time'),
      actions: [
        IconButton(
          tooltip: 'Word help',
          icon: const Icon(Icons.search),
          onPressed: _wordHelp,
        ),
      ],
    ),
    body: SafeArea(
      child: FutureBuilder<StoryDetailData>(
        future: _story,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      snapshot.error is ApiException
                          ? (snapshot.error as ApiException).message
                          : 'This story could not be opened.',
                    ),
                    TextButton(
                      onPressed: () => setState(
                        () => _story = StoryRepository(
                          widget.api,
                        ).story(widget.storyId),
                      ),
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final story = snapshot.requireData;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    IconButton(
                      tooltip: 'Smaller text',
                      onPressed: _fontSize > 18
                          ? () => setState(() => _fontSize -= 2)
                          : null,
                      icon: const Icon(Icons.text_decrease),
                    ),
                    IconButton(
                      tooltip: 'Larger text',
                      onPressed: _fontSize < 36
                          ? () => setState(() => _fontSize += 2)
                          : null,
                      icon: const Icon(Icons.text_increase),
                    ),
                    FilterChip(
                      label: const Text('Reading guide'),
                      selected: _guide,
                      onSelected: (v) => setState(() => _guide = v),
                    ),
                    if (_guide) ...[
                      IconButton(
                        tooltip: 'Previous paragraph',
                        onPressed: _paragraph > 0
                            ? () => _move(_paragraph - 1)
                            : null,
                        icon: const Icon(Icons.arrow_upward),
                      ),
                      IconButton(
                        tooltip: 'Next paragraph',
                        onPressed: _paragraph < story.paragraphs.length - 1
                            ? () => _move(_paragraph + 1)
                            : null,
                        icon: const Icon(Icons.arrow_downward),
                      ),
                    ],
                  ],
                ),
              ),
              if (story.paragraphs.isNotEmpty)
                SpeechControls(
                  key: _speechKey,
                  text: story.paragraphs[_paragraph].text,
                  speech: widget.speech,
                  label: 'Listen to this paragraph',
                  onStarted: () {
                    setState(() => _guide = true);
                    _move(_paragraph);
                  },
                ),
              Expanded(
                child: SingleChildScrollView(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(24),
                              child: StoryCover(
                                url: story.imageUrl,
                                height: 240,
                              ),
                            ),
                            const SizedBox(height: 24),
                            if (story.paragraphs.isEmpty)
                              const Text(
                                'This story has no readable text yet.',
                              ),
                            ...story.paragraphs.asMap().entries.map(
                              (entry) => Container(
                                key: _keys.putIfAbsent(
                                  entry.key,
                                  () => GlobalKey(),
                                ),
                                margin: const EdgeInsets.only(bottom: 16),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: _guide && _paragraph == entry.key
                                      ? const Color(0xffffedb0)
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: SelectableText(
                                  entry.value.text,
                                  style: TextStyle(
                                    fontSize: entry.value.heading
                                        ? _fontSize + 6
                                        : _fontSize,
                                    height: 1.65,
                                    fontWeight: entry.value.heading
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _WordHelp extends StatefulWidget {
  const _WordHelp({required this.api, this.speech});
  final Speech? speech;
  final MobileApi api;
  @override
  State<_WordHelp> createState() => _WordHelpState();
}

class _WordHelpState extends State<_WordHelp> {
  final _word = TextEditingController();
  String? _definition, _error, _spokenDefinition;
  final _wordSpeech = GlobalKey<SpeechControlsState>();
  bool _busy = false;
  @override
  void dispose() {
    _word.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    final word = _word.text.trim();
    if (_busy || word.isEmpty) return;
    final stopped = _wordSpeech.currentState?.stop();
    setState(() {
      _busy = true;
      _error = null;
      _definition = null;
    });
    try {
      await stopped;
      if (!mounted) return;
      final result = await widget.api.request(
        'GET',
        '/api/define?word=${Uri.encodeQueryComponent(word)}',
      );
      if (result['definition'] is! String || result['phonetic'] is! String) {
        throw const ApiException('The definition could not be read.');
      }
      if (mounted) {
        _spokenDefinition = '$word. ${result['definition']}';
        setState(
          () =>
              _definition = '${result['phonetic']}\n\n${result['definition']}',
        );
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Discover a word'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _word,
            maxLength: 80,
            enabled: !_busy,
            onSubmitted: (_) => _lookup(),
            decoration: const InputDecoration(
              labelText: 'Word from your story',
            ),
          ),
          if (_busy) const CircularProgressIndicator(),
          if (_definition != null) ...[
            SelectableText(_definition!),
            SpeechControls(
              key: _wordSpeech,
              text: _spokenDefinition!,
              speech: widget.speech,
              label: 'Hear word and meaning',
            ),
          ],
          if (_error != null) Text(_error!),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
      FilledButton(
        onPressed: _busy ? null : _lookup,
        child: const Text('Look up'),
      ),
    ],
  );
}
