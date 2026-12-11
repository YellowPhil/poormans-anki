import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/design_tokens.dart';
import 'motion.dart';

@immutable
class PressState {
  const PressState({
    required this.hovered,
    required this.pressed,
    required this.focused,
    required this.enabled,
  });

  final bool hovered;
  final bool pressed;

  /// Keyboard focus only; pointer focus never shows the ring.
  final bool focused;
  final bool enabled;
}

/// Hover, press (1px sink), keyboard focus ring and Enter/Space activation
/// shared by every custom control.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.onTap,
    required this.builder,
    this.radius = 8,
    this.focusNode,
    this.autofocus = false,
    this.semanticLabel,
    this.tooltip,
    this.ringOffset = 2,
  });

  final VoidCallback? onTap;
  final Widget Function(BuildContext context, PressState state) builder;

  /// Corner radius of the focus ring before [DesignTokens.radius] applies.
  final double radius;
  final FocusNode? focusNode;
  final bool autofocus;
  final String? semanticLabel;
  final String? tooltip;
  final double ringOffset;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  bool get _enabled => widget.onTap != null;

  void _activate() => widget.onTap?.call();

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final state = PressState(
      hovered: _hovered && _enabled,
      pressed: _pressed && _enabled,
      focused: _focused && _enabled,
      enabled: _enabled,
    );
    Widget body = FocusableActionDetector(
      enabled: _enabled,
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      mouseCursor: _enabled ? SystemMouseCursors.click : MouseCursor.defer,
      onShowHoverHighlight: (v) => setState(() => _hovered = v),
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            _activate();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: _enabled ? (_) => setState(() => _pressed = true) : null,
        onTapUp: _enabled ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: _enabled ? () => setState(() => _pressed = false) : null,
        onTap: widget.onTap,
        child: Transform.translate(
          offset: Offset(0, state.pressed && !context.reducedMotion ? 1 : 0),
          child: widget.builder(context, state),
        ),
      ),
    );
    body = FocusRing(
      visible: state.focused,
      radius: widget.radius,
      offset: widget.ringOffset,
      color: tokens.text,
      child: body,
    );
    if (widget.tooltip != null) {
      body = Tooltip(message: widget.tooltip!, child: body);
    }
    return Semantics(
      button: true,
      enabled: _enabled,
      label: widget.semanticLabel,
      child: body,
    );
  }
}

/// 2px outline drawn outside the child, matching `:focus-visible`.
class FocusRing extends StatelessWidget {
  const FocusRing({
    super.key,
    required this.visible,
    required this.child,
    required this.color,
    this.radius = 8,
    this.offset = 2,
  });

  final bool visible;
  final Widget child;
  final Color color;
  final double radius;
  final double offset;

  @override
  Widget build(BuildContext context) {
    final r = context.tokens.radius(radius + offset);
    return CustomPaint(
      foregroundPainter: visible ? _RingPainter(color, r, offset) : null,
      child: child,
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.color, this.radius, this.offset);

  final Color color;
  final double radius;
  final double offset;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).inflate(offset + 1);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.color != color || old.radius != radius || old.offset != offset;
}
