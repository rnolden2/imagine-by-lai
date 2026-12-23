import 'package:flutter/material.dart';
import '../../data/mobile_api.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key, required this.api});
  final MobileApi api;
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  Map<String, dynamic>? _data;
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
      final result = await widget.api.request(
        'GET',
        '/api/settings/mobile/reports',
      );
      if (mounted) setState(() => _data = result);
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is ApiException
              ? e.message
              : 'Reports could not be loaded.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _date(dynamic value) {
    final parsed = DateTime.tryParse(value.toString())?.toLocal();
    return parsed == null
        ? 'Date unavailable'
        : '${parsed.month}/${parsed.day}/${parsed.year}';
  }

  Widget _practice(String title, List rows, dynamic count) => ExpansionTile(
    initiallyExpanded: true,
    title: Text(title),
    subtitle: Text('$count recorded attempts across all history'),
    children: [
      const Padding(
        padding: EdgeInsets.all(16),
        child: Text(
          'Up to 100 recent sessions across all children. Each session includes all its recorded attempts.',
        ),
      ),
      if (rows.isEmpty)
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text('No recorded practice yet.'),
        ),
      ...rows.map(
        (row) => ListTile(
          isThreeLine: true,
          title: Text(row['child_name'] as String? ?? 'Deleted child profile'),
          subtitle: Text(
            '${_date(row['started_at'])}${row['grade'] == null ? '' : ' • Grade ${row['grade']}'}\n${row['correct']} correct out of ${row['total']} recorded answers',
          ),
        ),
      ),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final practice = _data?['practice'] as Map?,
        kitchen = _data?['kitchen'] as Map?;
    return Scaffold(
      appBar: AppBar(title: const Text('Learning progress')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  'Every little discovery counts.',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const Text(
                  'Reports show saved activity. Offline Space Math previews are not included.',
                ),
                TextButton.icon(
                  onPressed: _busy ? null : _load,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Refresh reports'),
                ),
                if (_busy) const LinearProgressIndicator(),
                if (_error != null)
                  Semantics(liveRegion: true, child: Text(_error!)),
                if (practice != null) ...[
                  _practice(
                    'Math practice',
                    practice['mathStats'] as List,
                    practice['mathAttemptCount'],
                  ),
                  _practice(
                    'Spelling practice',
                    practice['spellingStats'] as List,
                    practice['spellingAttemptCount'],
                  ),
                ],
                if (kitchen != null) ...[
                  const SizedBox(height: 24),
                  Text(
                    'Word Kitchen',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const Text(
                    'Chef Points reflect saved rewards. Recipe familiarity describes game practice, not school spelling mastery. Details cover the latest 100 completed recipes across all children.',
                  ),
                  if (kitchen['evidenceTruncated'] == true)
                    const Text(
                      'Practice detail is limited to the latest 5,000 attempts in those recipes.',
                    ),
                  ...(kitchen['profiles'] as List).map(
                    (profile) => ExpansionTile(
                      title: Text(profile['name'] as String),
                      subtitle: Text(
                        '${profile['points']} Chef Points • Grade ${profile['grade']}',
                      ),
                      children: [
                        if ((profile['sessions'] as List).isEmpty)
                          const Padding(
                            padding: EdgeInsets.all(16),
                            child: Text(
                              'No completed recipes in the recent report.',
                            ),
                          ),
                        ...(profile['progress'] as List).map(
                          (recipe) => ListTile(
                            title: Text(recipe['title'] as String),
                            subtitle: Text(
                              (recipe['skills'] as List)
                                  .map(
                                    (skill) =>
                                        '${skill['skill']}: familiarity ${skill['level']}/3 — ${skill['firstTryIndependent']}/${skill['occurrences']} independent first-try answers',
                                  )
                                  .join('\n'),
                            ),
                          ),
                        ),
                        ExpansionTile(
                          title: const Text('Words practiced'),
                          children: (profile['words'] as List)
                              .map(
                                (word) => ListTile(
                                  title: Text(
                                    '${word['word']} • ${word['skill']}',
                                  ),
                                  subtitle: Text(
                                    '${word['correct']}/${word['independent']} independent first-try answers • ${word['assisted']} assisted attempts\nSource: ${word['source']}',
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                        ExpansionTile(
                          title: const Text('Completed recipes'),
                          children: (profile['sessions'] as List)
                              .map(
                                (session) => ListTile(
                                  title: Text(session['title'] as String),
                                  subtitle: Text(
                                    '${_date(session['date'])} • ${((session['activeMs'] as num) / 60000).toStringAsFixed(1)} active minutes',
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ),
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
