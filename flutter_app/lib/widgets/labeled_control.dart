import 'package:flutter/material.dart';

/// Keeps long labels above their controls so enlarged text can wrap naturally.
class LabeledControl extends StatelessWidget {
  const LabeledControl({super.key, required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ExcludeSemantics(child: Text(label)),
      const SizedBox(height: 8),
      Semantics(label: label, child: child),
    ],
  );
}
