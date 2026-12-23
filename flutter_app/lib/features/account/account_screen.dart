import 'dart:async';
import 'package:flutter/material.dart';
import '../../data/mobile_api.dart';
import '../../navigation.dart';
import '../child/child_screen.dart';
import '../parent/profiles_screen.dart';
import '../parent/reports_screen.dart';
import '../parent/recipe_reviews_screen.dart';
import '../parent/story_admin_screen.dart';
import '../parent/utilities_screen.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key, required this.api});
  final MobileApi? api;
  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final _password = TextEditingController(),
      _unlockPassword = TextEditingController();
  StreamSubscription<void>? _authChanges;
  bool _busy = false;
  String? _error;
  Map<String, dynamic>? _data;
  bool get _signedIn => widget.api?.auth?.signedIn ?? false;
  bool get _unlocked => widget.api?.auth?.parentUnlocked ?? false;

  @override
  void initState() {
    super.initState();
    _authChanges = widget.api?.auth?.changes.listen((_) {
      if (mounted) setState(() {});
    });
    if (widget.api != null) _refresh();
  }

  @override
  void dispose() {
    _authChanges?.cancel();

    _password.dispose();
    _unlockPassword.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api!.auth?.restore();
      if (!_signedIn) {
        if (mounted) setState(() => _data = null);
        return;
      }
      final data = await widget.api!.request('GET', '/api/mobile/bootstrap');
      if (mounted) setState(() => _data = data);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _data = null;
          _error = e.message;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signIn() async {
    final auth = widget.api?.auth;
    if (_busy || auth == null || _password.text.isEmpty) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final password = _password.text;
    _password.clear();
    try {
      await auth.signIn('parent', password);
      if (mounted) await _refresh();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlock() async {
    final auth = widget.api?.auth;
    if (auth == null) return;
    final controller = _unlockPassword..clear();
    final password = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Unlock parent settings'),
        content: TextField(
          controller: controller,
          obscureText: true,
          autofocus: true,
          autocorrect: false,
          enableSuggestions: false,
          onSubmitted: (value) => Navigator.pop(context, value),
          decoration: const InputDecoration(labelText: 'Parent password'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Unlock'),
          ),
        ],
      ),
    );
    controller.clear();
    if (password == null || password.isEmpty || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await auth.unlockParent(password);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _lock() {
    widget.api?.lockParentLocally();
    setState(() {});
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out on this phone?'),
        content: const Text(
          'Children will no longer be able to open their activities on this phone until a parent signs in again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Stay signed in'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _busy = true;
      _data = null;
      _error = null;
    });
    try {
      await widget.api!.auth?.signOut();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _parentLink(
    String label,
    IconData icon,
    Widget Function() screen, {
    bool refreshAfter = false,
  }) => TextButton.icon(
    onPressed: _busy
        ? null
        : () async {
            await Navigator.of(context).push(
              MaterialPageRoute<void>(
                settings: parentRoute(label),
                builder: (_) => screen(),
              ),
            );
            if (refreshAfter && mounted) await _refresh();
          },
    icon: Icon(icon),
    label: Text(label),
  );

  @override
  Widget build(BuildContext context) {
    final api = widget.api;
    final games = _data?['games'] as Map?;
    final kitchenAvailable =
        games == null || (games['games'] == true && games['kitchen'] == true);
    return Scaffold(
      appBar: AppBar(title: const Text('Parent connection')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const Icon(Icons.family_restroom, size: 64),
                const SizedBox(height: 24),
                Text(
                  'A place for every explorer',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 16),
                if (api == null)
                  const Text(
                    'This preview is not connected to the server yet. Offline activities remain available.',
                  ),
                if (api != null && !_signedIn) ...[
                  Text(
                    'Sign in to ${api.origin.host} with the web parent password.',
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _password,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    enabled: !_busy,
                    onSubmitted: (_) => _signIn(),
                    decoration: const InputDecoration(
                      labelText: 'Parent password',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy ? null : _signIn,
                    child: const Text('Sign in'),
                  ),
                ],
                if (api != null && _signedIn) ...[
                  if (_data == null && !_busy && _error != null)
                    TextButton.icon(
                      onPressed: _refresh,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Try again'),
                    ),
                  if (_data != null) ...[
                    const Text(
                      'Connected child profiles',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if ((_data!['children'] as List).isEmpty)
                      const Text(
                        'No child profiles yet. A parent can add one using Manage child profiles.',
                      ),
                    ...(_data!['children'] as List).map(
                      (child) => ListTile(
                        leading: const CircleAvatar(child: Icon(Icons.face)),
                        title: Text(child['name'] as String),
                        subtitle: Text(
                          'Grade ${child['grade']} • Explore learning',
                        ),
                        trailing: const Icon(Icons.auto_stories),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => ChildScreen(
                              api: api,
                              childId: child['id'] as int,
                              childName: child['name'] as String,
                              kitchenAvailable: kitchenAvailable,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Choose a child for storybooks, spelling, math, and Word Kitchen.',
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (_unlocked) ...[
                    _parentLink(
                      'Parent utilities',
                      Icons.settings_outlined,
                      () => UtilitiesScreen(api: api),
                    ),
                    _parentLink(
                      'Stories and illustrations',
                      Icons.photo_library,
                      () => StoryAdminScreen(api: api),
                    ),
                    _parentLink(
                      'Recipe reviews',
                      Icons.fact_check,
                      () => RecipeReviewsScreen(api: api),
                    ),
                    _parentLink(
                      'Learning progress',
                      Icons.insights,
                      () => ReportsScreen(api: api),
                    ),
                    _parentLink(
                      'Manage child profiles',
                      Icons.manage_accounts,
                      () => ProfilesScreen(api: api),
                      refreshAfter: true,
                    ),
                    TextButton.icon(
                      onPressed: _busy ? null : _lock,
                      icon: const Icon(Icons.lock_outline),
                      label: const Text('Lock parent access'),
                    ),
                  ] else
                    TextButton.icon(
                      onPressed: _busy ? null : _unlock,
                      icon: const Icon(Icons.lock_open),
                      label: const Text('Unlock parent settings'),
                    ),
                  TextButton.icon(
                    onPressed: _busy ? null : _signOut,
                    icon: const Icon(Icons.logout),
                    label: const Text('Sign out on this phone'),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Signed in as ${api.auth?.email ?? 'parent'}. Parent settings lock when the app goes into the background; children keep their activities.',
                  ),
                ],
                if (_busy)
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                if (_error != null)
                  Semantics(
                    liveRegion: true,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(_error!),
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
