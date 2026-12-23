import 'package:flutter/material.dart';
import '../../data/mobile_api.dart';

/// Saves a new unpublished revision; a lost response must be checked in the list.
class RecipeEditorScreen extends StatefulWidget {
  const RecipeEditorScreen({
    super.key,
    required this.api,
    required this.revision,
    required this.recipe,
  });
  final MobileApi api;
  final Map revision, recipe;
  @override
  State<RecipeEditorScreen> createState() => _RecipeEditorScreenState();
}

class _RecipeEditorScreenState extends State<RecipeEditorScreen> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(
    text: widget.recipe['title'] as String,
  );
  late final _description = TextEditingController(
    text: widget.recipe['description'] as String,
  );
  late final _words = (widget.recipe['vocabulary'] as List).cast<Map>();
  late final _definitions = _words
      .map((word) => TextEditingController(text: word['definition'] as String))
      .toList();
  bool _busy = false, _uncertain = false, _stale = false;
  String? _error;
  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    for (final controller in _definitions) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || _uncertain || _stale || !_form.currentState!.validate()) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.api.request(
        'POST',
        '/api/settings/games',
        body: {
          'action': 'revise',
          'revisionId': widget.revision['id'],
          'checksum': widget.revision['checksum'],
          'title': _title.text.trim(),
          'description': _description.text.trim(),
          'definitions': [
            for (var i = 0; i < _words.length; i++)
              {
                'id': _words[i]['id'],
                'definition': _definitions[i].text.trim(),
              },
          ],
        },
      );
      final id = result['id'];
      if (id is! String || id.isEmpty) {
        throw const ApiException('The new revision could not be confirmed.');
      }
      if (mounted) Navigator.pop(context, id);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _uncertain = e.status == null || e.status! >= 500;
          _stale = e.status == 409;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(
    TextEditingController controller,
    String label,
    int limit, {
    int lines = 1,
  }) => TextFormField(
    controller: controller,
    enabled: !_busy && !_uncertain && !_stale,
    maxLength: limit,
    minLines: lines,
    maxLines: lines + 2,
    decoration: InputDecoration(labelText: label),
    validator: (value) =>
        value == null || value.trim().isEmpty ? 'Enter $label.' : null,
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Edit a new revision')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const Text(
                  'Edits create a new revision for review. Existing games keep their original words and pictures. Saving does not publish the changes.',
                ),
                const SizedBox(height: 20),
                _field(_title, 'Recipe title', 80),
                _field(_description, 'Description', 400, lines: 3),
                for (var i = 0; i < _words.length; i++)
                  _field(
                    _definitions[i],
                    'Meaning of ${_words[i]['word']}',
                    240,
                    lines: 2,
                  ),
                if (_busy) const LinearProgressIndicator(),
                if (_error != null)
                  Semantics(liveRegion: true, child: Text(_error!)),
                if (_uncertain || _stale) ...[
                  Text(
                    _uncertain
                        ? 'Saving could not be confirmed. Check the recipe list for a new revision before editing again.'
                        : 'This recipe changed. Return to the recipe list and open the latest revision.',
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context, ''),
                    child: const Text('Check recipe list'),
                  ),
                ] else
                  FilledButton(
                    onPressed: _busy ? null : _save,
                    child: const Text('Save new revision'),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
