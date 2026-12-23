import 'package:flutter/material.dart';
import '../../data/mobile_api.dart';
import '../stories/reader_screen.dart';
import '../stories/create_story_screen.dart';

Widget _cover(dynamic value, {double height = 150}) {
  final uri = value is String ? Uri.tryParse(value) : null;
  if (uri == null || uri.scheme != 'https') {
    return const Icon(Icons.image_outlined, size: 64);
  }
  return Image.network(
    uri.toString(),
    height: height,
    fit: BoxFit.contain,
    errorBuilder: (_, e, s) =>
        const Icon(Icons.broken_image_outlined, size: 64),
  );
}

class StoryAdminScreen extends StatefulWidget {
  const StoryAdminScreen({super.key, required this.api});
  final MobileApi api;
  @override
  State<StoryAdminScreen> createState() => _StoryAdminScreenState();
}

class _StoryAdminScreenState extends State<StoryAdminScreen> {
  final _stories = <Map<String, dynamic>>[];
  int _page = 0;
  bool _busy = true, _more = false, _missing = false;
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
      final result = await widget.api.request(
        'GET',
        '/api/settings/mobile/stories?page=${more ? _page + 1 : 1}&missing=$_missing',
      );
      if (mounted) {
        setState(() {
          if (!more) _stories.clear();
          _stories.addAll(
            (result['stories'] as List).cast<Map<String, dynamic>>(),
          );
          _page = result['page'] as int;
          _more = result['hasMore'] == true;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is ApiException
              ? e.message
              : 'Stories could not be loaded.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _assign(Map story) async {
    final image = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(builder: (_) => StoryImagePicker(api: widget.api)),
    );
    if (image == null || !mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Use this illustration?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _cover(image['url']),
            Text('Assign to “${story['title']}”?'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Go back'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Assign illustration'),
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
        'PATCH',
        '/api/settings/mobile/stories',
        body: {'storyId': story['id'], 'objectName': image['objectName']},
      );
      if (mounted) await _load();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(Map story) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this story?'),
        content: Text(
          'Permanently delete “${story['title']}”? Unused illustrations are removed later by scheduled maintenance.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep story'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete story'),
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
        '/api/settings/mobile/stories',
        body: {'storyId': story['id'], 'confirmation': 'DELETE'},
      );
      if (mounted) await _load();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _imageJob(
    Map<String, dynamic> operation, {
    String initialPrompt = '',
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CreateStoryScreen(
          api: widget.api,
          childId: 0,
          imageOperation: operation,
          initialPrompt: initialPrompt,
        ),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _fromImage() async {
    final image = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(builder: (_) => StoryImagePicker(api: widget.api)),
    );
    if (image != null && mounted) {
      await _imageJob({
        'kind': 'from_image',
        'sourceObject': image['objectName'],
      }, initialPrompt: image['prompt'] as String? ?? '');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Stories and illustrations')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              FilledButton.icon(
                onPressed: _busy ? null : _fromImage,
                icon: const Icon(Icons.auto_stories),
                label: const Text('Create story from illustration'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Only stories without illustrations'),
                value: _missing,
                onChanged: _busy
                    ? null
                    : (value) {
                        setState(() => _missing = value);
                        _load();
                      },
              ),
              TextButton(
                onPressed: _busy ? null : () => _load(),
                child: const Text('Refresh stories'),
              ),
              if (_busy) const LinearProgressIndicator(),
              if (_error != null)
                Semantics(liveRegion: true, child: Text(_error!)),
              if (_stories.isEmpty && !_busy && _error == null)
                const Text('No stories in this view.'),
              ..._stories.map(
                (story) => Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(child: _cover(story['imageUrl'])),
                        Text(
                          story['title'] as String,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          story['childId'] == null
                              ? 'Shared story'
                              : 'Child profile ${story['childId']}',
                        ),
                        Wrap(
                          spacing: 8,
                          children: [
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => StoryReaderScreen(
                                          api: widget.api,
                                          storyId: story['id'] as int,
                                        ),
                                      ),
                                    ),
                              child: const Text('Read story'),
                            ),
                            TextButton(
                              onPressed: _busy ? null : () => _assign(story),
                              child: const Text('Choose illustration'),
                            ),
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => _imageJob({
                                      'kind': 'regenerate_image',
                                      'storyId': story['id'],
                                    }),
                              child: const Text('Regenerate illustration'),
                            ),
                            TextButton(
                              onPressed: _busy ? null : () => _delete(story),
                              child: const Text('Delete story'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_more)
                TextButton(
                  onPressed: _busy ? null : () => _load(more: true),
                  child: const Text('More stories'),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class StoryImagePicker extends StatefulWidget {
  const StoryImagePicker({super.key, required this.api});
  final MobileApi api;
  @override
  State<StoryImagePicker> createState() => _StoryImagePickerState();
}

class _StoryImagePickerState extends State<StoryImagePicker> {
  final _images = <Map<String, dynamic>>[];
  String? _next, _error;
  bool _busy = true;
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
      final result = await widget.api.request(
        'GET',
        '/api/settings/mobile/images${more && _next != null ? '?pageToken=${Uri.encodeQueryComponent(_next!)}' : ''}',
      );
      if (mounted) {
        setState(() {
          if (!more) _images.clear();
          _images.addAll(
            (result['images'] as List).cast<Map<String, dynamic>>(),
          );
          _next = result['nextPageToken'] as String?;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is ApiException
              ? e.message
              : 'Illustrations could not be loaded.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Choose an illustration')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text('Available illustrations from the story image library.'),
          TextButton(
            onPressed: _busy ? null : () => _load(),
            child: const Text('Refresh illustrations'),
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null) Text(_error!),
          if (_images.isEmpty && !_busy && _error == null)
            const Text('No unused illustrations on this page.'),
          ..._images.map(
            (image) => Card(
              child: InkWell(
                onTap: _busy ? null : () => Navigator.pop(context, image),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      _cover(image['url'], height: 190),
                      Text(image['name'] as String),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_next != null)
            TextButton(
              onPressed: _busy ? null : () => _load(more: true),
              child: const Text('More illustrations'),
            ),
        ],
      ),
    ),
  );
}
