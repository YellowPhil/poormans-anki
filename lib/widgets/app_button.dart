import 'package:flutter/material.dart';

import '../theme/design_tokens.dart';
import 'key_cap.dart';
import 'motion.dart';
import 'pressable.dart';

enum ButtonKind {
  /// Text-coloured block: the one primary action per screen.
  fill,
  outline,

  /// Borderless, muted.
  text,

  /// Outlined in the danger colour; only for destructive confirmation.
  danger,
}

class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = ButtonKind.outline,
    this.keyLabel,
    this.icon,
    this.trailing,
    this.height = 34,
    this.radius = 8,
    this.fontSize = 14,
    this.expand = false,
    this.tooltip,
  });

  /// Pinned mobile call to action: 54px tall, full width.
  const AppButton.cta({
    super.key,
    required this.label,
    required this.onPressed,
    this.trailing,
    this.kind = ButtonKind.fill,
    this.tooltip,
  }) : keyLabel = null,
       icon = null,
       height = 54,
       radius = 14,
       fontSize = 16,
       expand = true;

  final String label;
  final VoidCallback? onPressed;
  final ButtonKind kind;
  final String? keyLabel;
  final IconData? icon;

  /// Secondary text after the label, drawn lighter (e.g. `about 9 min`).
  final String? trailing;
  final double height;
  final double radius;
  final double fontSize;
  final bool expand;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Pressable(
      onTap: onPressed,
      radius: radius,
      tooltip: tooltip,
      builder: (context, state) {
        final (background, foreground, border) = switch (kind) {
          ButtonKind.fill => (t.text, t.canvas, t.text),
          ButtonKind.outline => (
            state.hovered ? t.hover : t.surface,
            t.text,
            t.borderStrong,
          ),
          ButtonKind.text => (
            state.hovered ? t.hover : Colors.transparent,
            t.muted,
            Colors.transparent,
          ),
          ButtonKind.danger => (
            state.hovered ? t.hover : Colors.transparent,
            t.danger,
            t.danger,
          ),
        };
        final weight = kind == ButtonKind.fill || kind == ButtonKind.danger
            ? FontWeight.w600
            : FontWeight.w500;
        return AnimatedOpacity(
          duration: context.motion(120),
          opacity: !state.enabled
              ? 0.45
              : kind == ButtonKind.fill && state.hovered
              ? 0.88
              : 1,
          child: AnimatedContainer(
            duration: context.motion(120),
            height: height,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: background,
              borderRadius: t.corners(radius),
              border: Border.all(color: border),
            ),
            child: DefaultTextStyle.merge(
              style: TextStyle(
                color: foreground,
                fontSize: fontSize,
                fontWeight: weight,
              ),
              child: Row(
                mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 16, color: foreground),
                    const SizedBox(width: 8),
                  ],
                  Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
                  if (trailing != null) ...[
                    const SizedBox(width: 10),
                    Text(
                      trailing!,
                      style: TextStyle(
                        fontWeight: FontWeight.w400,
                        color: foreground.withValues(alpha: 0.75),
                      ),
                    ),
                  ],
                  if (keyLabel != null) ...[
                    const SizedBox(width: 8),
                    KeyCap(keyLabel!, onFill: kind == ButtonKind.fill),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Square, borderless icon target (44px on phones, 28-34px on desktop).
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.tooltip,
    this.size = 34,
    this.iconSize = 16,
    this.color,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String tooltip;
  final double size;
  final double iconSize;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Pressable(
      onTap: onPressed,
      tooltip: tooltip,
      semanticLabel: tooltip,
      builder: (context, state) => AnimatedContainer(
        duration: context.motion(120),
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: state.hovered ? t.raised : Colors.transparent,
          borderRadius: t.corners(8),
        ),
        child: Icon(icon, size: iconSize, color: color ?? t.muted),
      ),
    );
  }
}

/// `•••` overflow trigger drawn as text, as in the mockups.
class MoreGlyph extends StatelessWidget {
  const MoreGlyph({super.key, this.color});

  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Text(
      '•••',
      style: TextStyle(
        color: color ?? t.muted,
        letterSpacing: t.tracking(1),
        fontSize: 13,
      ),
    );
  }
}
