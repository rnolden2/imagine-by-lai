import 'dart:math';
import 'package:flutter/material.dart';
import 'curriculum.dart';

class ProblemVisual extends StatelessWidget {
  const ProblemVisual({super.key, required this.problem});
  final CurriculumProblem problem;
  @override
  Widget build(BuildContext context) {
    final p = problem;
    if (p.operation == 'number-recognition') {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: List.generate(
            p.state['number']!,
            (_) => const Icon(
              Icons.star_rounded,
              color: Color(0xffbd8700),
              size: 34,
              semanticLabel: 'star',
            ),
          ),
        ),
      );
    }
    if (p.operation == 'fractions') {
      return Semantics(
        label:
            '${p.state['numerator']} shaded pieces out of ${p.state['denominator']} equal pieces',
        child: SizedBox(
          height: 200,
          child: CustomPaint(
            painter: _FractionPainter(
              p.state['numerator']!,
              p.state['denominator']!,
            ),
          ),
        ),
      );
    }
    if (p.operation == 'time') {
      return Semantics(
        label:
            'Clock showing hour ${p.state['hour']} and minute ${p.state['minute']}',
        child: SizedBox(
          height: 240,
          child: CustomPaint(
            painter: _ClockPainter(p.state['hour']!, p.state['minute']!),
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

class _FractionPainter extends CustomPainter {
  _FractionPainter(this.n, this.d);
  final int n, d;
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2),
        radius = min(size.width, size.height) / 2 - 12;
    final rect = Rect.fromCircle(center: center, radius: radius);
    for (var i = 0; i < d; i++) {
      canvas.drawArc(
        rect,
        -pi / 2 + i * 2 * pi / d,
        2 * pi / d,
        true,
        Paint()
          ..color = i < n ? const Color(0xff8060cc) : const Color(0xffe7dff8),
      );
      canvas.drawArc(
        rect,
        -pi / 2 + i * 2 * pi / d,
        2 * pi / d,
        true,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    }
  }

  @override
  bool shouldRepaint(_FractionPainter old) => old.n != n || old.d != d;
}

class _ClockPainter extends CustomPainter {
  _ClockPainter(this.hour, this.minute);
  final int hour, minute;
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2),
        r = min(size.width, size.height) / 2 - 12;
    canvas.drawCircle(c, r, Paint()..color = const Color(0xffffedc8));
    for (var i = 1; i <= 12; i++) {
      final angle = i * pi / 6 - pi / 2;
      final text = TextPainter(
        text: TextSpan(
          text: '$i',
          style: const TextStyle(
            color: Color(0xff33244f),
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(
        canvas,
        c +
            Offset(cos(angle), sin(angle)) * (r - 20) -
            Offset(text.width / 2, text.height / 2),
      );
    }
    void hand(double angle, double length, double width, Color color) =>
        canvas.drawLine(
          c,
          c + Offset(cos(angle - pi / 2), sin(angle - pi / 2)) * length,
          Paint()
            ..color = color
            ..strokeWidth = width
            ..strokeCap = StrokeCap.round,
        );
    hand(
      (hour % 12 + minute / 60) * pi / 6,
      r * .48,
      8,
      const Color(0xff7354c7),
    );
    hand(minute * pi / 30, r * .72, 5, const Color(0xff1f6d79));
    canvas.drawCircle(c, 6, Paint()..color = const Color(0xff33244f));
  }

  @override
  bool shouldRepaint(_ClockPainter old) =>
      old.hour != hour || old.minute != minute;
}
