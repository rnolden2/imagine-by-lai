import 'dart:math';
import 'data/mobile_api.dart';
import 'data/device_session_store.dart';
import 'data/parent_session.dart';
import 'features/account/account_screen.dart';
import 'features/science/science_screen.dart';
import 'features/slt_screen.dart';
import 'navigation.dart';
import 'package:flutter/material.dart';

void main() => runApp(const ImagineApp());

class ImagineApp extends StatefulWidget {
  const ImagineApp({super.key, this.api});

  /// Optional caller-owned connection for embedding and integration checks.
  final MobileApi? api;
  @override
  State<ImagineApp> createState() => _ImagineAppState();
}

class _ImagineAppState extends State<ImagineApp> with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  final _routes = RouteStackObserver();
  MobileApi? _api;
  WebParentSession? _session;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _api = widget.api;
    const url = String.fromEnvironment('API_ORIGIN');
    if (_api == null && url.isNotEmpty) {
      _session = WebParentSession(
        Uri.parse(url),
        store: const SecureDeviceSessionStore(),
      );
      _api = MobileApi.forSession(_session!);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget.api == null) {
      _api?.close();
      _session?.close();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      // Parent settings lock when the app leaves the foreground; open parent
      // screens close so they cannot be resumed without the password. Child
      // activities and offline games keep their place.
      _api?.lockParentLocally();
      _routes.popParentRoutes(_navigator.currentState);
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    navigatorKey: _navigator,
    navigatorObservers: [_routes],
    title: 'Imagine by Lai',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff7354c7)),
      scaffoldBackgroundColor: const Color(0xfffffaf2),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(70, 56)),
      ),
    ),
    home: ExploreScreen(api: _api),
  );
}

class ExploreScreen extends StatelessWidget {
  const ExploreScreen({super.key, this.api});
  final MobileApi? api;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      actions: [
        IconButton(
          tooltip: 'Parent connection',
          icon: const Icon(Icons.lock_outline),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => AccountScreen(api: api)),
          ),
        ),
      ],
      title: const Text(
        'Imagine by Lai',
        style: TextStyle(fontWeight: FontWeight.w900),
      ),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                'A little curiosity.\nA world of possibilities.',
                style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Read, discover, and play your way to something wonderful.',
              ),
              const SizedBox(height: 28),
              Card(
                color: const Color(0xffffe2b5),
                child: ListTile(
                  contentPadding: const EdgeInsets.all(20),
                  leading: const Icon(Icons.auto_awesome, size: 40),
                  title: const Text('My learning'),
                  subtitle: const Text(
                    'Storybooks, Spelling, Math, and Word Kitchen',
                  ),
                  trailing: const Icon(Icons.arrow_forward),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => AccountScreen(api: api),
                    ),
                  ),
                ),
              ),
              Card(
                color: const Color(0xffddd5fa),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SpaceMathScreen(),
                    ),
                  ),
                  child: const Padding(
                    padding: EdgeInsets.all(24),
                    child: Row(
                      children: [
                        Icon(Icons.rocket_launch_rounded, size: 48),
                        SizedBox(width: 20),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Space Math',
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              SizedBox(height: 8),
                              Text('Count down to your next adventure'),
                            ],
                          ),
                        ),
                        Icon(Icons.arrow_forward),
                      ],
                    ),
                  ),
                ),
              ),
              Card(
                color: const Color(0xffcceedd),
                child: ListTile(
                  contentPadding: const EdgeInsets.all(20),
                  leading: const Icon(Icons.science_outlined, size: 40),
                  title: const Text('Science Constellation'),
                  subtitle: const Text('148 discoveries to explore together'),
                  trailing: const Icon(Icons.arrow_forward),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ScienceScreen(api: api),
                    ),
                  ),
                ),
              ),
              Card(
                color: const Color(0xffede9fe),
                child: ListTile(
                  contentPadding: const EdgeInsets.all(20),
                  leading: const Icon(Icons.hub_outlined, size: 40),
                  title: const Text('SLT · System Level Thinking'),
                  subtitle: const Text('Find connections from TK to grade 5'),
                  trailing: const Icon(Icons.arrow_forward),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const SltScreen()),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'Explore offline',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'Space Math, Science Constellation, and SLT work offline. Open My learning for activities connected to your child’s profile.',
              ),
              const SizedBox(height: 8),
              const Text(
                'Offline Space Math practice is not saved to a child’s account.',
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

enum MathOperation {
  addition('Addition', '+'),
  subtraction('Subtraction', '−'),
  multiplication('Multiplication', '×'),
  division('Division', '÷');

  const MathOperation(this.label, this.symbol);
  final String label;
  final String symbol;
}

class MathProblem {
  const MathProblem(
    this.operation,
    this.first,
    this.second,
    this.answer,
    this.choices,
  );
  final MathOperation operation;
  final int first, second, answer;
  final List<int> choices;
  String get hint => switch (operation) {
    MathOperation.addition => 'Start at $first and count $second more.',
    MathOperation.subtraction => 'Start at $first and take away $second.',
    MathOperation.multiplication =>
      'Imagine $first groups with $second stars in each.',
    MathOperation.division =>
      'Share $first stars equally among $second groups.',
  };
  factory MathProblem.generate(Random random, MathOperation operation) {
    int pick() => random.nextInt(10) + 1;
    var first = pick(), second = pick();
    late int answer;
    switch (operation) {
      case MathOperation.addition:
        answer = first + second;
      case MathOperation.subtraction:
        first = random.nextInt(9) + 2;
        second = random.nextInt(first - 1) + 1;
        answer = first - second;
      case MathOperation.multiplication:
        answer = first * second;
      case MathOperation.division:
        answer = pick();
        first = answer * second;
    }
    final alternatives = [
      for (var offset = -2; offset <= 2; offset++)
        if (offset != 0 && answer + offset >= 0) answer + offset,
    ]..shuffle(random);
    final choices = [answer, ...alternatives.take(2)]..shuffle(random);
    return MathProblem(
      operation,
      first,
      second,
      answer,
      List.unmodifiable(choices),
    );
  }
}

class SpaceMathScreen extends StatefulWidget {
  const SpaceMathScreen({super.key});
  @override
  State<SpaceMathScreen> createState() => _SpaceMathScreenState();
}

class _SpaceMathScreenState extends State<SpaceMathScreen> {
  final _random = Random();
  MathOperation _operation = MathOperation.addition;
  late MathProblem _problem;
  int _visited = 0;
  bool _landed = false, _showHint = false;
  String _feedback = '';
  static const _planets = ['Moonbeam', 'Peach', 'Lagoon', 'Clover', 'Rose'];
  @override
  void initState() {
    super.initState();
    _next();
  }

  void _next() {
    _problem = MathProblem.generate(_random, _operation);
    _landed = false;
    _showHint = false;
    _feedback = '';
  }

  void _answer(int value) {
    if (_landed) return;
    setState(() {
      if (value == _problem.answer) {
        _landed = true;
        _visited++;
        _feedback = 'You landed! Wonderful exploring.';
      } else {
        _feedback = 'Not quite. Try again — you can do it!';
        _showHint = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Space Math')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                'Next stop: ${_planets[(_landed ? _visited - 1 : _visited) % _planets.length]}',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text('$_visited planets visited • Offline practice'),
              const SizedBox(height: 20),
              ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: SizedBox(
                  height: 190,
                  child: LayoutBuilder(
                    builder: (context, bounds) => Stack(
                      children: [
                        Positioned.fill(
                          child: CustomPaint(painter: SpacePainter()),
                        ),
                        AnimatedPositioned(
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 1100),
                          curve: Curves.easeInOut,
                          left: _landed ? bounds.maxWidth * .65 : 24,
                          top: _landed ? 40 : 115,
                          child: const ExcludeSemantics(
                            child: Icon(
                              Icons.rocket_launch_rounded,
                              size: 44,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: MathOperation.values
                    .map(
                      (op) => ChoiceChip(
                        label: Text(op.label),
                        selected: _operation == op,
                        onSelected: (_) => setState(() {
                          _operation = op;
                          _next();
                        }),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 28),
              Text(
                '${_problem.first} ${_operation.symbol} ${_problem.second} = ?',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 24),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 12,
                children: _problem.choices
                    .map(
                      (value) => FilledButton(
                        onPressed: _landed ? null : () => _answer(value),
                        child: Text(
                          '$value',
                          style: const TextStyle(fontSize: 26),
                        ),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 16),
              Semantics(
                liveRegion: true,
                child: Text(_feedback, textAlign: TextAlign.center),
              ),
              if (_showHint)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_problem.hint, textAlign: TextAlign.center),
                ),
              if (!_landed)
                TextButton.icon(
                  onPressed: () => setState(() => _showHint = !_showHint),
                  icon: const Icon(Icons.lightbulb_outline),
                  label: Text(_showHint ? 'Hide hint' : 'A little hint'),
                ),
              if (_landed)
                FilledButton.icon(
                  onPressed: () => setState(_next),
                  icon: const Icon(Icons.arrow_forward),
                  label: const Text('Explore another planet'),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class SpacePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xff211c48),
    );
    for (var i = 0; i < 32; i++) {
      canvas.drawCircle(
        Offset(
          ((i * 137 + 29) % 640) / 640 * size.width,
          ((i * 53 + 17) % 190).toDouble(),
        ),
        i % 3 == 0 ? 2 : 1,
        Paint()..color = const Color(0xffc7d2fe),
      );
    }
    final center = Offset(size.width * .8, 82);
    canvas.drawCircle(center, 45, Paint()..color = const Color(0xffa5b4fc));
    canvas.drawOval(
      Rect.fromCenter(center: center, width: 115, height: 25),
      Paint()
        ..color = const Color(0xffc4b5fd)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );
    canvas.drawCircle(
      center + const Offset(-12, -17),
      8,
      Paint()..color = const Color(0xff8c88bf),
    );
  }

  @override
  bool shouldRepaint(SpacePainter oldDelegate) => false;
}
