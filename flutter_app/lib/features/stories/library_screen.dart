import 'package:flutter/material.dart';
import '../../data/mobile_api.dart';
import 'story.dart';
import 'reader_screen.dart';
import 'create_story_screen.dart';

class StoryLibraryScreen extends StatefulWidget {
  const StoryLibraryScreen({
    super.key,
    required this.api,
    required this.childId,
    required this.childName,
  });
  final MobileApi api;
  final int childId;
  final String childName;
  @override
  State<StoryLibraryScreen> createState() => _StoryLibraryScreenState();
}

class _StoryLibraryScreenState extends State<StoryLibraryScreen> {
  final List<StoryCardData> _stories = [];
  int _page = 0;
  bool _busy = false, _hasMore = true;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final page = await StoryRepository(
        widget.api,
      ).library(widget.childId, _page + 1);
      if (mounted) {
        setState(() {
          final existing = _stories.map((s) => s.id).toSet();
          _stories.addAll(page.stories.where((s) => !existing.contains(s.id)));
          _page = page.page;
          _hasMore = page.hasMore;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _create() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            CreateStoryScreen(api: widget.api, childId: widget.childId),
      ),
    );
    if (!mounted || _busy) return;
    setState(() {
      _stories.clear();
      _page = 0;
      _hasMore = true;
    });
    await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('${widget.childName}’s storybooks')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                'An adventure on every page',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  textStyle: Theme.of(context).textTheme.titleMedium,
                ),
                onPressed: _busy ? null : _create,
                icon: const Icon(Icons.auto_awesome),
                label: const Text('Create a story'),
              ),
              const SizedBox(height: 20),
              if (_stories.isEmpty && !_busy && _error == null)
                const Text(
                  'Your bookshelf is waiting for its first adventure. Tap Create a story to imagine a new one.',
                ),
              ..._stories.map(
                (story) => Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => StoryReaderScreen(
                          api: widget.api,
                          storyId: story.id,
                        ),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        StoryCover(url: story.imageUrl, height: 180),
                        Padding(
                          padding: const EdgeInsets.all(20),
                          child: Text(
                            story.title,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_busy)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
              if (_error != null)
                Semantics(liveRegion: true, child: Text(_error!)),
              if (!_busy && (_hasMore || _error != null))
                TextButton(
                  onPressed: _load,
                  child: Text(
                    _error != null ? 'Try again' : 'Load more stories',
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class StoryCover extends StatelessWidget {
  const StoryCover({super.key, required this.url, required this.height});
  final String? url;
  final double height;
  @override
  Widget build(BuildContext context) {
    Widget fallback() => Container(
      height: height,
      color: const Color(0xffddd5fa),
      alignment: Alignment.center,
      child: const Icon(
        Icons.auto_stories,
        size: 64,
        semanticLabel: 'Storybook illustration',
      ),
    );
    return url == null
        ? fallback()
        : Image.network(
            url!,
            height: height,
            width: double.infinity,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => fallback(),
          );
  }
}
