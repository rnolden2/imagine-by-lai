import 'package:flutter/material.dart';
import '../../data/mobile_api.dart';
import 'math_settings_screen.dart';
import 'spelling_settings_screen.dart';
import 'kitchen_settings_screen.dart';
import 'generation_screen.dart';

class ProfilesScreen extends StatefulWidget {
  const ProfilesScreen({super.key, required this.api});
  final MobileApi api;
  @override
  State<ProfilesScreen> createState() => _ProfilesScreenState();
}

class _ProfilesScreenState extends State<ProfilesScreen> {
  List<Map<String, dynamic>> _profiles = [];
  bool _busy = true;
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
      final data = await widget.api.request(
        'GET',
        '/api/settings/mobile/profiles',
      );
      if (mounted) {
        setState(
          () => _profiles = (data['profiles'] as List)
              .cast<Map<String, dynamic>>(),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is ApiException
              ? e.message
              : 'Profiles could not be loaded.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit(Map<String, dynamic>? profile) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProfileEditor(api: widget.api, profile: profile),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Child profiles')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              FilledButton.icon(
                onPressed: _busy ? null : () => _edit(null),
                icon: const Icon(Icons.person_add_alt),
                label: const Text('Add child'),
              ),
              if (_busy) const LinearProgressIndicator(),
              if (_error != null) ...[
                Text(_error!),
                TextButton(
                  onPressed: _load,
                  child: const Text('Refresh profiles'),
                ),
              ],
              ..._profiles.map(
                (profile) => Card(
                  child: Column(
                    children: [
                      ListTile(
                        title: Text(profile['name'] as String),
                        subtitle: Text(
                          'Grade ${profile['grade']} • ${profile['story_length_minutes']} minute stories',
                        ),
                        leading: const Icon(Icons.face),
                        trailing: const Icon(Icons.edit),
                        onTap: () => _edit(profile),
                      ),
                      TextButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => MathSettingsScreen(
                              api: widget.api,
                              childId: profile['id'] as int,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.calculate_outlined),
                        label: const Text('Math settings'),
                      ),
                      TextButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => GenerationScreen(
                              api: widget.api,
                              childId: profile['id'] as int,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.auto_awesome),
                        label: const Text('Favorite food recipes'),
                      ),
                      TextButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => KitchenSettingsScreen(
                              api: widget.api,
                              childId: profile['id'] as int,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.restaurant_menu),
                        label: const Text('Kitchen preferences'),
                      ),
                      TextButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => SpellingSettingsScreen(
                              api: widget.api,
                              grade: profile['grade'] as String,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.spellcheck),
                        label: const Text('Spelling words'),
                      ),
                    ],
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

class ProfileEditor extends StatefulWidget {
  const ProfileEditor({super.key, required this.api, this.profile});
  final MobileApi api;
  final Map<String, dynamic>? profile;
  @override
  State<ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<ProfileEditor> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: widget.profile?['name'] as String? ?? '',
  );
  late final _description = TextEditingController(
    text: widget.profile?['character_description'] as String? ?? '',
  );
  late final _themes = TextEditingController(
    text: (widget.profile?['story_themes'] as List? ?? ['space']).join('\n'),
  );
  late String _grade = widget.profile?['grade'] as String? ?? 'K',
      _gender = widget.profile?['gender'] as String? ?? 'girl';
  late int _minutes = widget.profile?['story_length_minutes'] as int? ?? 5;
  bool _busy = false, _uncertainCreate = false;
  String? _error;
  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _themes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    final themes = _themes.text
        .split('\n')
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toSet()
        .toList();
    if (themes.length > 10 ||
        themes.any((t) => t.length > 200) ||
        themes.join(',').length > 2000) {
      setState(
        () => _error = 'Use up to 10 themes, each under 200 characters.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.request(
        widget.profile == null ? 'POST' : 'PATCH',
        '/api/settings/mobile/profiles',
        body: {
          if (widget.profile != null) 'id': widget.profile!['id'],
          'profile': {
            'name': _name.text.trim(),
            'grade': _grade,
            'gender': _gender,
            'character_description': _description.text.trim().isEmpty
                ? null
                : _description.text.trim(),
            'story_themes': themes,
            'story_length_minutes': _minutes,
          },
        },
      );
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _uncertainCreate =
              widget.profile == null && (e.status == null || e.status! >= 500);
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${widget.profile!['name']}?'),
        content: const Text(
          'This permanently deletes the child profile and its associated stories and practice history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep profile'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete profile'),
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
        '/api/settings/mobile/profiles',
        body: {'id': widget.profile!['id'], 'confirmation': 'DELETE'},
      );
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.profile == null ? 'Add an explorer' : 'Edit explorer'),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                TextFormField(
                  controller: _name,
                  enabled: !_busy,
                  maxLength: 120,
                  decoration: const InputDecoration(labelText: 'Child’s name'),
                  validator: (v) =>
                      v == null || v.trim().isEmpty ? 'Enter a name.' : null,
                ),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _grade,
                  decoration: const InputDecoration(labelText: 'Grade'),
                  items: ['TK', 'K', '1', '2', '3', '4', '5', '6', '7', '8']
                      .map((g) => DropdownMenuItem(value: g, child: Text(g)))
                      .toList(),
                  onChanged: _busy ? null : (v) => setState(() => _grade = v!),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _gender,
                  decoration: const InputDecoration(
                    labelText: 'Character profile',
                  ),
                  items: const [
                    DropdownMenuItem(value: 'girl', child: Text('Girl')),
                    DropdownMenuItem(value: 'boy', child: Text('Boy')),
                  ],
                  onChanged: _busy ? null : (v) => setState(() => _gender = v!),
                ),
                TextFormField(
                  controller: _description,
                  enabled: !_busy,
                  maxLength: 2000,
                  minLines: 2,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'Character description',
                  ),
                ),
                TextFormField(
                  controller: _themes,
                  enabled: !_busy,
                  minLines: 2,
                  maxLines: 6,
                  maxLength: 2000,
                  decoration: const InputDecoration(
                    labelText: 'Story themes — one per line',
                  ),
                ),
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: _minutes,
                  decoration: const InputDecoration(
                    labelText: 'Story reading time',
                  ),
                  items: [3, 5, 8, 10]
                      .map(
                        (n) => DropdownMenuItem(
                          value: n,
                          child: Text('$n minutes'),
                        ),
                      )
                      .toList(),
                  onChanged: _busy
                      ? null
                      : (v) => setState(() => _minutes = v!),
                ),
                const SizedBox(height: 24),
                if (_busy) const LinearProgressIndicator(),
                if (_error != null) Text(_error!),
                if (_uncertainCreate) ...[
                  const Text(
                    'Creation could not be confirmed. Return to the profile list and refresh before adding this child again.',
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Check profile list'),
                  ),
                ] else
                  FilledButton(
                    onPressed: _busy ? null : _save,
                    child: const Text('Save profile'),
                  ),
                if (widget.profile != null)
                  TextButton(
                    onPressed: _busy ? null : _delete,
                    child: const Text('Delete child profile'),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
