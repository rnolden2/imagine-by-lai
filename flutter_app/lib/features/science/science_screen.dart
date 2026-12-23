import 'package:flutter/material.dart';
import '../../data/mobile_api.dart';
import '../../data/parent_session.dart';
import 'catalog.dart';
import 'science_images.dart';

/// Widths from which the filter panel and the activity menu stay on screen
/// as side bars instead of opening as drawers.
const scienceWideLayout = 900.0;

class ScienceScreen extends StatefulWidget {
  const ScienceScreen({super.key, this.catalog, this.api, this.images});
  final ScienceCatalog? catalog;

  /// Connected parent session, or null when the app runs offline. Pictures
  /// for activities need it; the activities themselves do not.
  final MobileApi? api;
  final ScienceImages? images;
  @override
  State<ScienceScreen> createState() => _ScienceScreenState();
}

class _ScienceScreenState extends State<ScienceScreen> {
  Future<ScienceCatalog> _loadCatalog() => widget.catalog == null
      ? ScienceCatalog.load()
      : Future.value(widget.catalog);
  late Future<ScienceCatalog> _catalog = _loadCatalog();
  late final ScienceImages? _images =
      widget.images ?? (widget.api == null ? null : ScienceImages(widget.api!));
  final _search = TextEditingController();
  String? _subject, _setting, _adult;
  int? _age, _minutes;

  @override
  void initState() {
    super.initState();
    _images?.addListener(_changed);
    _images?.attach();
  }

  @override
  void dispose() {
    _search.dispose();
    _images?.removeListener(_changed);
    _images?.detach();
    if (widget.images == null) _images?.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  int get _activeFilters =>
      [_subject, _setting, _adult, _age, _minutes].nonNulls.length;

  void _clear() => setState(() {
    _search.clear();
    _subject = null;
    _setting = null;
    _adult = null;
    _age = null;
    _minutes = null;
  });

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= scienceWideLayout;
    return FutureBuilder<ScienceCatalog>(
      future: _catalog,
      builder: (context, snapshot) {
        final catalog = snapshot.data;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Science Constellation'),
            actions: [
              if (!wide && catalog != null)
                Builder(
                  builder: (context) => IconButton(
                    tooltip: 'Filters',
                    icon: Badge(
                      isLabelVisible: _activeFilters > 0,
                      label: Text('$_activeFilters'),
                      child: const Icon(Icons.tune),
                    ),
                    onPressed: () => Scaffold.of(context).openEndDrawer(),
                  ),
                ),
            ],
          ),
          endDrawer: wide || catalog == null
              ? null
              : Drawer(
                  child: SafeArea(child: _filters(catalog, closeAfter: true)),
                ),
          body: SafeArea(
            child: snapshot.hasError
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('The science library could not be loaded.'),
                        TextButton(
                          onPressed: () =>
                              setState(() => _catalog = _loadCatalog()),
                          child: const Text('Try again'),
                        ),
                      ],
                    ),
                  )
                : catalog == null
                ? const Center(child: CircularProgressIndicator())
                : wide
                ? Row(
                    children: [
                      SizedBox(
                        width: 320,
                        child: Material(
                          color: Theme.of(
                            context,
                          ).colorScheme.surfaceContainerLow,
                          child: _filters(catalog),
                        ),
                      ),
                      const VerticalDivider(width: 1),
                      Expanded(child: _results(catalog)),
                    ],
                  )
                : _results(catalog),
          ),
        );
      },
    );
  }

  Widget _filters(ScienceCatalog catalog, {bool closeAfter = false}) =>
      _FilterPanel(
        catalog: catalog,
        subject: _subject,
        setting: _setting,
        adult: _adult,
        age: _age,
        minutes: _minutes,
        onChanged: (subject, setting, adult, age, minutes) => setState(() {
          _subject = subject;
          _setting = setting;
          _adult = adult;
          _age = age;
          _minutes = minutes;
        }),
        onClear: _clear,
        closeAfter: closeAfter,
      );

  Widget _results(ScienceCatalog catalog) {
    final activities = catalog.filter(
      query: _search.text,
      subject: _subject,
      age: _age,
      setting: _setting,
      maxMinutes: _minutes,
      adult: _adult,
    );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 800),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Small questions. Big discoveries.',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 8),
            const Text(
              'Explore together with an adult. Choose a subject, gather your materials, and make a prediction.',
            ),
            const SizedBox(height: 20),
            SubjectConstellation(
              subjects: catalog.subjects,
              selected: _subject,
              onSelected: (id) =>
                  setState(() => _subject = _subject == id ? null : id),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Search activities or materials',
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(_search.clear),
                      ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      '${activities.length} ${activities.length == 1 ? 'activity' : 'activities'}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ),
                if (_activeFilters > 0)
                  TextButton.icon(
                    onPressed: _clear,
                    icon: const Icon(Icons.filter_alt_off),
                    label: const Text('Clear filters'),
                  ),
              ],
            ),
            if (activities.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No discoveries match yet. Try another material or clear a filter.',
                ),
              ),
            ...activities.map(
              (a) => _ActivityCard(
                activity: a,
                subject: catalog.subjects.firstWhere((s) => s.id == a.subject),
                picture: _images?.of(a.id, ScienceImageKind.experiment),
                onTap: () => _open(context, catalog, a),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _open(
    BuildContext context,
    ScienceCatalog catalog,
    ScienceActivity activity,
  ) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ScienceDetail(
        catalog: catalog,
        activity: activity,
        api: widget.api,
        images: _images,
      ),
    ),
  );
}

class _FilterPanel extends StatelessWidget {
  const _FilterPanel({
    required this.catalog,
    required this.subject,
    required this.setting,
    required this.adult,
    required this.age,
    required this.minutes,
    required this.onChanged,
    required this.onClear,
    required this.closeAfter,
  });
  final ScienceCatalog catalog;
  final String? subject, setting, adult;
  final int? age, minutes;
  final void Function(
    String? subject,
    String? setting,
    String? adult,
    int? age,
    int? minutes,
  )
  onChanged;
  final VoidCallback onClear;

  /// True inside the drawer: choosing a subject closes it.
  final bool closeAfter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget dropdown<T>(
      String label,
      T? value,
      Map<T, String> choices,
      void Function(T?) change,
    ) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: DropdownButtonFormField<T>(
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        onChanged: change,
        items: [
          DropdownMenuItem<T>(value: null, child: Text('All: $label')),
          ...choices.entries.map(
            (e) => DropdownMenuItem<T>(value: e.key, child: Text(e.value)),
          ),
        ],
      ),
    );
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 12),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Text('Filters', style: theme.textTheme.titleLarge),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text('Subject', style: theme.textTheme.labelLarge),
        ),
        ...catalog.subjects.map(
          (s) => ListTile(
            leading: CircleAvatar(radius: 10, backgroundColor: Color(s.color)),
            title: Text(s.label),
            selected: subject == s.id,
            onTap: () {
              onChanged(
                subject == s.id ? null : s.id,
                setting,
                adult,
                age,
                minutes,
              );
              if (closeAfter) Navigator.of(context).pop();
            },
          ),
        ),
        const Divider(),
        dropdown<int>('Age', age, {
          for (var years = 5; years <= 10; years++) years: '$years years',
        }, (v) => onChanged(subject, setting, adult, v, minutes)),
        dropdown<String>('Setting', setting, {
          'indoor': 'Indoors',
          'outdoor': 'Outdoors',
        }, (v) => onChanged(subject, v, adult, age, minutes)),
        dropdown<int>('Active time', minutes, {
          15: 'Up to 15 min',
          30: 'Up to 30 min',
          60: 'Up to 60 min',
        }, (v) => onChanged(subject, setting, adult, age, v)),
        dropdown<String>('Adult support', adult, {
          'nearby': 'Adult nearby',
          'help': 'Adult helps',
          'demonstration': 'Adult demonstrates',
        }, (v) => onChanged(subject, setting, v, age, minutes)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: OutlinedButton.icon(
            onPressed: () {
              onClear();
              if (closeAfter) Navigator.of(context).pop();
            },
            icon: const Icon(Icons.filter_alt_off),
            label: const Text('Clear filters'),
          ),
        ),
      ],
    );
  }
}

class _ActivityCard extends StatelessWidget {
  const _ActivityCard({
    required this.activity,
    required this.subject,
    required this.picture,
    required this.onTap,
  });
  final ScienceActivity activity;
  final ScienceSubject subject;
  final ScienceImage? picture;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final a = activity;
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: 84,
                  height: 84,
                  child: picture?.ready == true
                      ? Image.network(
                          picture!.url!,
                          fit: BoxFit.cover,
                          excludeFromSemantics: true,
                          errorBuilder: (_, _, _) => _tile(),
                        )
                      : _tile(),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a.title, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(a.text('question')),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _Tag(subject.label, color: Color(subject.color)),
                        _Tag(
                          'Ages ${a.number('ageMin')}–${a.number('ageMax')}',
                        ),
                        _Tag('${a.number('activeMinutes')} active min'),
                      ],
                    ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 30),
                child: Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tile() => Container(
    color: Color(subject.color).withValues(alpha: .35),
    alignment: Alignment.center,
    child: Icon(
      Icons.science_outlined,
      size: 36,
      color: Color(subject.color).withValues(alpha: 1),
    ),
  );
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, {this.color});
  final String text;
  final Color? color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color:
          color?.withValues(alpha: .35) ??
          Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(text, style: Theme.of(context).textTheme.labelMedium),
  );
}

/// One activity with a side menu (a drawer on phones, a panel on wide
/// screens) that jumps between sections and lets a parent add pictures.
class ScienceDetail extends StatefulWidget {
  const ScienceDetail({
    super.key,
    required this.catalog,
    required this.activity,
    this.api,
    this.images,
  });
  final ScienceCatalog catalog;
  final ScienceActivity activity;
  final MobileApi? api;
  final ScienceImages? images;
  @override
  State<ScienceDetail> createState() => _ScienceDetailState();
}

class _MenuSection {
  const _MenuSection(this.title, this.icon);
  final String title;
  final IconData icon;
}

const _menuSections = [
  _MenuSection('Pictures', Icons.image_outlined),
  _MenuSection('Before you begin', Icons.health_and_safety_outlined),
  _MenuSection('Gather your materials', Icons.checklist),
  _MenuSection('Make a prediction', Icons.lightbulb_outline),
  _MenuSection('Try it together', Icons.format_list_numbered),
  _MenuSection('What did you notice?', Icons.visibility_outlined),
  _MenuSection('The science', Icons.school_outlined),
  _MenuSection('Keep it a fair test', Icons.balance),
  _MenuSection('For explorers', Icons.groups_outlined),
  _MenuSection('Keep exploring', Icons.explore_outlined),
];

class _ScienceDetailState extends State<ScienceDetail> {
  final _anchors = {for (final s in _menuSections) s.title: GlobalKey()};
  final _gathered = <int>{};
  late final ScienceImages? _images =
      widget.images ?? (widget.api == null ? null : ScienceImages(widget.api!));
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _images?.addListener(_changed);
    _images?.attach();
  }

  @override
  void dispose() {
    _images?.removeListener(_changed);
    _images?.detach();
    if (widget.images == null) _images?.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _jumpTo(String title) {
    final target = _anchors[title]?.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      alignment: .04,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 250),
    );
  }

  void _notice(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  /// Parent-only. The parent password is required unless parent settings are
  /// already unlocked in this session.
  Future<void> _generate(ScienceImageKind kind) async {
    final api = widget.api, images = _images;
    if (api == null || images == null) {
      _notice('Connect a parent account in My learning to add pictures.');
      return;
    }
    final auth = api.auth;
    if (auth == null || !auth.signedIn) {
      _notice('Sign in as a parent in My learning to add pictures.');
      return;
    }
    if (!auth.parentUnlocked) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (_) => _ParentCheckDialog(auth: auth, purpose: kind.label),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      await images.request(widget.activity.id, kind);
      if (mounted) {
        _notice(
          'Painting the ${kind.label.toLowerCase()}. It appears here in about a minute.',
        );
      }
    } on ApiException catch (e) {
      if (mounted) _notice(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= scienceWideLayout;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Let’s discover'),
        actions: [
          if (!wide)
            Builder(
              builder: (context) => IconButton(
                tooltip: 'Activity menu',
                icon: const Icon(Icons.menu),
                onPressed: () => Scaffold.of(context).openEndDrawer(),
              ),
            ),
        ],
      ),
      endDrawer: wide
          ? null
          : Drawer(child: SafeArea(child: _menu(closeAfter: true))),
      body: SafeArea(
        child: wide
            ? Row(
                children: [
                  Expanded(child: _content()),
                  const VerticalDivider(width: 1),
                  SizedBox(
                    width: 300,
                    child: Material(
                      color: Theme.of(context).colorScheme.surfaceContainerLow,
                      child: _menu(),
                    ),
                  ),
                ],
              )
            : _content(),
      ),
    );
  }

  Widget _menu({bool closeAfter = false}) {
    final theme = Theme.of(context);
    final connected = widget.api != null && _images != null;
    void close(BuildContext context) {
      if (closeAfter) Navigator.of(context).pop();
    }

    Widget pictureItem(ScienceImageKind kind) {
      final existing = _images?.of(widget.activity.id, kind);
      final verb = existing?.ready == true || existing?.pending == true
          ? 'Repaint'
          : 'Generate';
      return Builder(
        builder: (context) => ListTile(
          leading: const Icon(Icons.lock_outline),
          title: Text('$verb ${kind.label.toLowerCase()}'),
          subtitle: Text(
            existing?.pending == true
                ? 'Painting now…'
                : kind == ScienceImageKind.experiment
                ? 'A scene of the activity in progress'
                : 'Everything you need, laid out',
          ),
          enabled: connected && !_busy && existing?.pending != true,
          onTap: () {
            close(context);
            _generate(kind);
          },
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 12),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text(
            widget.activity.title,
            style: theme.textTheme.titleMedium,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(
            widget.catalog.subjects
                .firstWhere((s) => s.id == widget.activity.subject)
                .label,
            style: theme.textTheme.bodySmall,
          ),
        ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text('Pictures (parents)', style: theme.textTheme.labelLarge),
        ),
        pictureItem(ScienceImageKind.experiment),
        pictureItem(ScienceImageKind.supplies),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(
            connected
                ? 'Pictures are painted by the story illustrator and shown to every child. The parent password is required.'
                : 'Connect a parent account in My learning to add pictures.',
            style: theme.textTheme.bodySmall,
          ),
        ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text('On this page', style: theme.textTheme.labelLarge),
        ),
        ..._menuSections.map(
          (s) => Builder(
            builder: (context) => ListTile(
              dense: true,
              leading: Icon(s.icon),
              title: Text(s.title),
              onTap: () {
                close(context);
                WidgetsBinding.instance.addPostFrameCallback(
                  (_) => _jumpTo(s.title),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _content() {
    final a = widget.activity;
    final theme = Theme.of(context);
    Widget heading(String title) => Padding(
      key: _anchors[title],
      padding: const EdgeInsets.only(top: 28, bottom: 10),
      child: Text(title, style: theme.textTheme.titleLarge),
    );
    Widget prose(String title, String body) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        heading(title),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SelectableText(body, style: theme.textTheme.bodyLarge),
          ),
        ),
      ],
    );
    final materials = a.records('materials');
    final steps = a.strings('steps');
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(a.title, style: theme.textTheme.headlineMedium),
            const SizedBox(height: 10),
            Text(a.text('question'), style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _Tag('Ages ${a.number('ageMin')}–${a.number('ageMax')}'),
                _Tag('${a.number('activeMinutes')} active min'),
                _Tag('${a.number('waitMinutes')} waiting min'),
                _Tag(switch (a.text('setting')) {
                  'outdoor' => 'Outdoors',
                  'indoor' => 'Indoors',
                  _ => 'Indoors or outdoors',
                }),
                _Tag(a.text('kind')),
              ],
            ),
            heading('Pictures'),
            _Pictures(
              images: _images,
              activityId: a.id,
              connected: widget.api != null,
            ),
            prose(
              'Before you begin',
              '${switch (a.text('adult')) {
                'help' => 'An adult helps with this activity.',
                'demonstration' => 'An adult demonstrates this activity.',
                _ => 'Keep an adult nearby.',
              }}\n${a.strings('safety').join('\n')}',
            ),
            heading('Gather your materials'),
            Card(
              child: Column(
                children: [
                  ListTile(
                    title: Text(
                      '${_gathered.length} of ${materials.length} ready',
                    ),
                    subtitle: const Text('Tick each item as you find it.'),
                    trailing: _gathered.isEmpty
                        ? null
                        : TextButton(
                            onPressed: () => setState(_gathered.clear),
                            child: const Text('Reset'),
                          ),
                  ),
                  ...materials.asMap().entries.map(
                    (entry) => CheckboxListTile(
                      value: _gathered.contains(entry.key),
                      onChanged: (checked) => setState(() {
                        checked == true
                            ? _gathered.add(entry.key)
                            : _gathered.remove(entry.key);
                      }),
                      title: Text(entry.value['name'] as String),
                      secondary: Text(entry.value['quantity'] as String),
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                  ),
                ],
              ),
            ),
            prose('Make a prediction', a.text('prediction')),
            heading('Try it together'),
            ...steps.asMap().entries.map(
              (entry) => Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  leading: CircleAvatar(child: Text('${entry.key + 1}')),
                  title: Text(entry.value, style: theme.textTheme.bodyLarge),
                ),
              ),
            ),
            prose('What did you notice?', a.text('observe')),
            prose('The science', a.text('explanation')),
            prose('Keep it a fair test', a.text('fairTest')),
            heading('For explorers'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Younger explorers',
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    SelectableText(a.text('younger')),
                    const SizedBox(height: 12),
                    Text('Older explorers', style: theme.textTheme.titleSmall),
                    const SizedBox(height: 4),
                    SelectableText(a.text('older')),
                  ],
                ),
              ),
            ),
            if (a.records('sources').isNotEmpty)
              prose(
                'Sources',
                a
                    .records('sources')
                    .map((s) => '${s['title']}\n${s['url']}')
                    .join('\n\n'),
              ),
            heading('Keep exploring'),
            const Text('Follow a shared idea to another discovery.'),
            ...widget.catalog
                .related(a)
                .map(
                  (related) => Card(
                    child: ListTile(
                      title: Text(related.title),
                      trailing: const Icon(Icons.arrow_forward),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ScienceDetail(
                            catalog: widget.catalog,
                            activity: related,
                            api: widget.api,
                            images: _images,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _Pictures extends StatelessWidget {
  const _Pictures({
    required this.images,
    required this.activityId,
    required this.connected,
  });
  final ScienceImages? images;
  final String activityId;
  final bool connected;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pictures = ScienceImageKind.values
        .map((kind) => images?.of(activityId, kind))
        .nonNulls
        .toList();
    if (pictures.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const Icon(Icons.image_outlined, size: 40),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  connected
                      ? 'No pictures yet. A parent can add an experiment or supplies picture from the activity menu.'
                      : 'Pictures appear here once a parent account is connected and a parent adds them.',
                ),
              ),
            ],
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final twoUp = constraints.maxWidth >= 560 && pictures.length > 1;
        final width = twoUp
            ? (constraints.maxWidth - 12) / 2
            : constraints.maxWidth;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: pictures
              .map(
                (picture) => SizedBox(
                  width: width,
                  child: Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AspectRatio(
                          aspectRatio: 4 / 3,
                          child: picture.url == null
                              ? Container(
                                  color: theme.colorScheme.surfaceContainerHigh,
                                  alignment: Alignment.center,
                                  child: Icon(
                                    picture.failed
                                        ? Icons.broken_image_outlined
                                        : Icons.brush_outlined,
                                    size: 48,
                                  ),
                                )
                              : Image.network(
                                  picture.url!,
                                  key: Key('science-image-${picture.kind.id}'),
                                  fit: BoxFit.cover,
                                  semanticLabel:
                                      '${picture.kind.label} for this activity',
                                  errorBuilder: (_, _, _) => Container(
                                    color:
                                        theme.colorScheme.surfaceContainerHigh,
                                    alignment: Alignment.center,
                                    child: const Icon(
                                      Icons.broken_image_outlined,
                                      size: 48,
                                    ),
                                  ),
                                ),
                        ),
                        if (picture.pending) const LinearProgressIndicator(),
                        ListTile(
                          title: Text(picture.kind.label),
                          subtitle: Text(
                            picture.pending
                                ? 'Painting now. This takes about a minute.'
                                : picture.failed
                                ? (picture.errorCode == 'REFUSED'
                                      ? 'The illustrator declined this scene. A parent can try again from the menu.'
                                      : 'The picture could not be painted. A parent can try again from the menu.')
                                : picture.kind == ScienceImageKind.experiment
                                ? 'What the activity looks like'
                                : 'What to gather first',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }
}

/// Re-checks the parent password for one protected action.
class _ParentCheckDialog extends StatefulWidget {
  const _ParentCheckDialog({required this.auth, required this.purpose});
  final ParentAuth auth;
  final String purpose;
  @override
  State<_ParentCheckDialog> createState() => _ParentCheckDialogState();
}

class _ParentCheckDialogState extends State<_ParentCheckDialog> {
  final _password = TextEditingController();
  String? _error;
  bool _busy = false;
  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_busy || _password.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.auth.confirmParent(_password.text);
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Parent check'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Enter the parent password to paint the ${widget.purpose.toLowerCase()}. Pictures use the story illustrator and are shown to every child.',
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _password,
          autofocus: true,
          obscureText: true,
          enabled: !_busy,
          autocorrect: false,
          enableSuggestions: false,
          onSubmitted: (_) => _confirm(),
          decoration: InputDecoration(
            labelText: 'Parent password',
            errorText: _error,
            border: const OutlineInputBorder(),
          ),
        ),
        if (_busy)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: LinearProgressIndicator(),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _busy ? null : _confirm,
        child: const Text('Continue'),
      ),
    ],
  );
}

class SubjectConstellation extends StatelessWidget {
  const SubjectConstellation({
    super.key,
    required this.subjects,
    required this.selected,
    required this.onSelected,
  });
  final List<ScienceSubject> subjects;
  final String? selected;
  final ValueChanged<String> onSelected;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: const Color(0xff211c48),
      borderRadius: BorderRadius.circular(28),
    ),
    child: Column(
      children: [
        SizedBox(
          height: 150,
          child: CustomPaint(
            size: const Size(double.infinity, 150),
            painter: _ConstellationPainter(subjects, selected),
          ),
        ),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: subjects
              .map(
                (s) => FilterChip(
                  label: Text(s.label),
                  selected: selected == s.id,
                  backgroundColor: Color(s.color),
                  onSelected: (_) => onSelected(s.id),
                ),
              )
              .toList(),
        ),
      ],
    ),
  );
}

class _ConstellationPainter extends CustomPainter {
  _ConstellationPainter(this.subjects, this.selected);
  final List<ScienceSubject> subjects;
  final String? selected;
  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < 40; i++) {
      canvas.drawCircle(
        Offset(
          (i * 137 % 100) / 100 * size.width,
          (i * 71 % 100) / 100 * size.height,
        ),
        1,
        Paint()..color = const Color(0xffa5b4fc),
      );
    }
    for (var i = 0; i < subjects.length; i++) {
      final s = subjects[i], next = subjects[(i + 1) % subjects.length];
      final point = Offset(s.x * size.width, s.y * size.height);
      canvas.drawLine(
        point,
        Offset(next.x * size.width, next.y * size.height),
        Paint()
          ..color = const Color(0xff655a91)
          ..strokeWidth = 1.5,
      );
      canvas.drawCircle(
        point,
        selected == s.id ? 12 : 7,
        Paint()..color = Color(s.color),
      );
    }
  }

  @override
  bool shouldRepaint(_ConstellationPainter oldDelegate) =>
      oldDelegate.selected != selected || oldDelegate.subjects != subjects;
}
