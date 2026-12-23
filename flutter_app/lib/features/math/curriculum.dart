import 'dart:math';

const curriculumOperations = [
  'addition',
  'subtraction',
  'multiplication',
  'division',
  'fractions',
  'time',
  'number-recognition',
];

class CurriculumSettings {
  CurriculumSettings.fromJson(Map<String, dynamic> data)
    : operations = (data['operations'] as List).cast<String>(),
      maxNumber = data['maxNumber'] as int,
      denominators = (data['denominators'] as List).cast<int>(),
      minuteStep = data['minuteStep'] as int,
      recognitionMax = data['recognitionMax'] as int {
    if (operations.isEmpty ||
        operations.any((op) => !curriculumOperations.contains(op)) ||
        ![10, 20, 100, 1000].contains(maxNumber) ||
        denominators.isEmpty ||
        denominators.any((n) => n < 2 || n > 12) ||
        ![5, 15, 30, 60].contains(minuteStep) ||
        recognitionMax < 2 ||
        recognitionMax > 20) {
      throw const FormatException('Invalid math settings');
    }
  }
  final List<String> operations;
  final List<int> denominators;
  final int maxNumber, minuteStep, recognitionMax;
}

class CurriculumProblem {
  const CurriculumProblem(
    this.operation,
    this.prompt,
    this.answer,
    this.state,
    this.choices,
    this.hint,
  );
  final String operation, prompt, answer, hint;
  final Map<String, int> state;
  final List<String> choices;
  factory CurriculumProblem.generate(
    CurriculumSettings settings,
    Random random,
  ) {
    int pick(int max) => random.nextInt(max) + 1;
    final op = settings.operations[random.nextInt(settings.operations.length)];
    late String prompt, answer, hint;
    late Map<String, int> state;
    final alternatives = <String>[];
    if (op == 'fractions') {
      final d = settings
              .denominators[random.nextInt(settings.denominators.length)],
          n = pick(d - 1);
      prompt = 'What fraction is shaded?';
      answer = '$n/$d';
      state = {'numerator': n, 'denominator': d};
      hint =
          'Count the shaded pieces for the top number. Count all equal pieces for the bottom number.';
      alternatives.addAll(List.generate(d + 1, (i) => '$i/$d'));
    } else if (op == 'time') {
      final h = pick(12),
          m = random.nextInt(60 ~/ settings.minuteStep) * settings.minuteStep;
      String time(int hour, int minute) =>
          '$hour:${minute.toString().padLeft(2, '0')}';
      prompt = 'What time is shown?';
      answer = time(h, m);
      state = {'hour': h, 'minute': m};
      hint =
          'The short hand tells the hour. Count by five around the clock for the long hand’s minutes.';
      alternatives.addAll([
        time(h % 12 + 1, m),
        time(h, (m + 15) % 60),
        time((h + 10) % 12 + 1, (m + 30) % 60),
      ]);
    } else if (op == 'number-recognition') {
      final n = pick(settings.recognitionMax);
      prompt = 'How many stars can you count?';
      answer = '$n';
      state = {'number': n};
      hint =
          'Count each star once. The last number you say tells you how many.';
      alternatives.addAll(
        List.generate(settings.recognitionMax, (i) => '${i + 1}'),
      );
    } else {
      var a = pick(settings.maxNumber), b = pick(settings.maxNumber);
      late int result;
      String symbol;
      switch (op) {
        case 'subtraction':
          a = random.nextInt(settings.maxNumber - 1) + 2;
          b = pick(a - 1);
          result = a - b;
          symbol = '−';
          hint = 'Start at $a and take away $b.';
        case 'multiplication':
          a = pick(min(settings.maxNumber, 12));
          b = pick(min(settings.maxNumber, 12));
          result = a * b;
          symbol = '×';
          hint = 'Imagine $a groups with $b stars in each.';
        case 'division':
          b = pick(min(settings.maxNumber, 12));
          result = pick(min(settings.maxNumber, 12));
          a = b * result;
          symbol = '÷';
          hint = 'Share $a equally among $b groups.';
        default:
          result = a + b;
          symbol = '+';
          hint = 'Start at $a and count $b more.';
      }
      prompt = '$a $symbol $b = ?';
      answer = '$result';
      state = {'num1': a, 'num2': b};
      for (var offset = -3; offset <= 3; offset++) {
        if (result + offset >= 0) alternatives.add('${result + offset}');
      }
    }
    final distractors = alternatives.toSet().where((v) => v != answer).toList()
      ..shuffle(random);
    final choices = [answer, ...distractors.take(3)]..shuffle(random);
    return CurriculumProblem(
      op,
      prompt,
      answer,
      Map.unmodifiable(state),
      List.unmodifiable(choices),
      hint,
    );
  }
}
