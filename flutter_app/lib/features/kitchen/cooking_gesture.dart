import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';

/// A pretend cooking interaction; completion is still validated by the server.
class CookingGesture extends StatefulWidget {
  const CookingGesture({
    super.key,
    required this.mechanic,
    required this.label,
    required this.onComplete,
    this.object,
    this.disabled = false,
  });
  final String mechanic, label;
  final VoidCallback onComplete;
  final Widget? object;
  final bool disabled;
  @override
  State<CookingGesture> createState() => _CookingGestureState();
}

class _CookingGestureState extends State<CookingGesture>
    with WidgetsBindingObserver {
  double _progress = 0;
  bool _sent = false, _foreground = true;
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startTimer();
  }

  void _startTimer() {
    if (widget.mechanic != 'timer') return;
    _timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted || widget.disabled || !_foreground || _progress >= 1) return;
      setState(() => _progress = (_progress + 1 / 30).clamp(0, 1));
    });
  }

  @override
  void didUpdateWidget(CookingGesture old) {
    super.didUpdateWidget(old);
    // A rejected attempt or a resolved retry can make the same step available again.
    if (old.disabled && !widget.disabled) {
      _sent = false;
      _progress = 0;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _finish() {
    if (widget.disabled || _sent || !_foreground) return;
    setState(() {
      _sent = true;
      _progress = 1;
    });
    widget.onComplete();
  }

  void _move(DragUpdateDetails details) {
    if (widget.disabled ||
        _sent ||
        !_foreground ||
        widget.mechanic == 'timer') {
      return;
    }
    final delta = details.delta;
    final distance = switch (widget.mechanic) {
      'slice' || 'drag_to_bowl' || 'measure' => delta.dx.abs(),
      'pour' => math.max(0.0, delta.dy),
      _ => delta.distance,
    };
    setState(() => _progress = (_progress + distance / 200).clamp(0, 1));
    if (_progress >= 1) _finish();
  }

  String get _instruction => switch (widget.mechanic) {
    'measure' => 'Slide sideways to fill to the line',
    'slice' => 'Swipe across to pretend slice',
    'stir' || 'whisk' => 'Move in little circles to mix',
    'pour' => 'Drag down to pour',
    'drag_to_bowl' => 'Drag across to add your ingredient',
    'timer' => _progress >= 1 ? 'Ready!' : 'A little pretend cooking time…',
    _ => 'Move your finger to cook',
  };
  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final angle = reduced
        ? 0.0
        : switch (widget.mechanic) {
            'stir' || 'whisk' => _progress * math.pi * 4,
            'pour' => _progress * 0.8,
            _ => 0.0,
          };
    final offset = reduced
        ? Offset.zero
        : switch (widget.mechanic) {
            'drag_to_bowl' => Offset((_progress - 0.5) * 90, 0),
            'slice' => Offset(math.sin(_progress * math.pi * 4) * 30, 0),
            'pour' => Offset(0, _progress * 20),
            _ => Offset.zero,
          };
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xffeee3c9),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          Text(
            _instruction,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Semantics(
            label: widget.label,
            button: true,
            enabled: !widget.disabled,
            onTap: widget.disabled ? null : _finish,
            child: ExcludeSemantics(
              child: GestureDetector(
                key: const ValueKey('cooking-touch-area'),
                behavior: HitTestBehavior.opaque,
                onPanUpdate: _move,
                child: SizedBox(
                  height: 190,
                  width: double.infinity,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned(
                        bottom: 16,
                        child: Container(
                          width: 180,
                          height: 50,
                          decoration: BoxDecoration(
                            color: const Color(0xff80afa0),
                            borderRadius: BorderRadius.circular(50),
                          ),
                        ),
                      ),
                      if (widget.mechanic == 'timer')
                        SizedBox(
                          width: 100,
                          height: 100,
                          child: CircularProgressIndicator(
                            value: _progress,
                            strokeWidth: 10,
                          ),
                        ),
                      Transform.translate(
                        offset: offset,
                        child: Transform.rotate(
                          angle: angle,
                          child: SizedBox(
                            width: 110,
                            height: 110,
                            child:
                                widget.object ??
                                Icon(
                                  widget.mechanic == 'timer'
                                      ? Icons.timer_outlined
                                      : Icons.restaurant,
                                  size: 70,
                                  color: const Color(0xff805231),
                                ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          LinearProgressIndicator(
            value: _progress,
            semanticsLabel: 'Cooking progress',
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: widget.disabled || _sent ? null : _finish,
            child: Text(
              widget.mechanic == 'timer'
                  ? '${widget.label} (skip wait)'
                  : widget.label,
            ),
          ),
        ],
      ),
    );
  }
}
