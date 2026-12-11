import 'package:flutter/material.dart';

import '../theme/design_tokens.dart';

class KeyCap extends StatelessWidget {
  const KeyCap(this.label, {super.key, this.onFill = false});

  final String label;

  /// Inside a text-coloured (fill) button: outlined in the canvas colour.
  final bool onFill;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ink = onFill ? t.canvas : t.muted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: onFill ? null : t.raised,
        border: Border.all(color: onFill ? t.canvas : t.borderStrong),
        borderRadius: t.corners(4),
      ),
      child: Text(
        label,
        style: t
            .monoStyle(fontSize: 10, color: ink, fontWeight: FontWeight.w500)
            .copyWith(letterSpacing: t.tracking(0.4), height: 1.4),
      ),
    );
  }
}
