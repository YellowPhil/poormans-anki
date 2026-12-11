import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/design_tokens.dart';
import 'card_status.dart';

/// New: dashed ring. Learning: ring, half filled. Review: ring with a dot.
class StatusGlyph extends StatelessWidget {
  const StatusGlyph(this.phase, {super.key, this.size = 14});

  final CardPhase phase;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      label: switch (phase) {
        CardPhase.fresh => 'New',
        CardPhase.learning => 'Learning',
        CardPhase.review => 'Review',
      },
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _GlyphPainter(
            phase,
            phase == CardPhase.fresh ? t.muted : t.text,
          ),
        ),
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.phase, this.color);

  final CardPhase phase;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 14;
    final center = size.center(Offset.zero);
    final r = 5 * scale;
    final stroke = Paint()
      ..color = color
      ..strokeWidth = 1.5 * scale
      ..style = PaintingStyle.stroke;
    final fill = Paint()..color = color;
    switch (phase) {
      case CardPhase.fresh:
        final circumference = 2 * math.pi * r;
        final dash = 2.2 * scale;
        final count = (circumference / (2 * dash)).floor();
        final sweep = 2 * math.pi / count;
        for (var i = 0; i < count; i++) {
          canvas.drawArc(
            Rect.fromCircle(center: center, radius: r),
            i * sweep - math.pi / 2,
            sweep / 2,
            false,
            stroke,
          );
        }
      case CardPhase.learning:
        canvas.drawCircle(center, r, stroke);
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: r),
          -math.pi / 2,
          math.pi,
          true,
          fill,
        );
      case CardPhase.review:
        canvas.drawCircle(center, r, stroke);
        canvas.drawCircle(center, 2.2 * scale, fill);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.phase != phase || old.color != color;
}
