import 'package:flutter/material.dart';

import '../theme/design_tokens.dart';

class DashedDivider extends StatelessWidget {
  const DashedDivider({super.key, this.color, this.axis = Axis.horizontal});

  /// Defaults to [DesignTokens.borderStrong].
  final Color? color;
  final Axis axis;

  @override
  Widget build(BuildContext context) {
    final horizontal = axis == Axis.horizontal;
    return SizedBox(
      height: horizontal ? 1 : double.infinity,
      width: horizontal ? double.infinity : 1,
      child: CustomPaint(
        painter: _DashPainter(color ?? context.tokens.borderStrong, axis),
      ),
    );
  }
}

class _DashPainter extends CustomPainter {
  const _DashPainter(this.color, this.axis);

  final Color color;
  final Axis axis;

  static const _dash = 3.0;
  static const _gap = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    final length = axis == Axis.horizontal ? size.width : size.height;
    for (var p = 0.0; p < length; p += _dash + _gap) {
      if (axis == Axis.horizontal) {
        canvas.drawLine(Offset(p, 0.5), Offset(p + _dash, 0.5), paint);
      } else {
        canvas.drawLine(Offset(0.5, p), Offset(0.5, p + _dash), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) =>
      old.color != color || old.axis != axis;
}

class DashedBorder extends StatelessWidget {
  const DashedBorder({
    super.key,
    required this.child,
    this.color,
    this.radius = 10,
  });

  final Widget child;

  /// Defaults to [DesignTokens.borderStrong].
  final Color? color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return CustomPaint(
      foregroundPainter: _DashedRRectPainter(
        color ?? t.borderStrong,
        t.radius(radius),
      ),
      child: child,
    );
  }
}

class _DashedRRectPainter extends CustomPainter {
  const _DashedRRectPainter(this.color, this.radius);

  final Color color;
  final double radius;

  static const _dash = 4.0;
  static const _gap = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(radius),
        ).deflate(0.5),
      );
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(metric.extractPath(distance, distance + _dash), paint);
        distance += _dash + _gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedRRectPainter old) =>
      old.color != color || old.radius != radius;
}
