import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/design_tokens.dart';
import 'app_icons.dart';
import 'dashed_divider.dart';
import 'key_cap.dart';
import 'motion.dart';
import 'pressable.dart';

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.padding = EdgeInsets.zero});

  final String text;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: Semantics(
      header: true,
      child: Text(text.toUpperCase(), style: context.tokens.label),
    ),
  );
}

/// Full-bleed list row: hover tints the row 12px past the content edge, a
/// hairline separates it from the next row unless [last].
class ListRow extends StatelessWidget {
  const ListRow({
    super.key,
    required this.child,
    this.onTap,
    this.minHeight = 52,
    this.last = false,
    this.bleed = 12,
    this.selected = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double minHeight;
  final bool last;
  final double bleed;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget row(bool hovered) => Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: -bleed,
          right: -bleed,
          top: 0,
          bottom: 0,
          child: AnimatedContainer(
            duration: context.motion(120),
            decoration: BoxDecoration(
              color: selected
                  ? t.raised
                  : hovered
                  ? t.sunk
                  : Colors.transparent,
              border: last ? null : Border(bottom: BorderSide(color: t.border)),
            ),
          ),
        ),
        Container(
          constraints: BoxConstraints(minHeight: minHeight),
          alignment: Alignment.centerLeft,
          child: child,
        ),
      ],
    );
    if (onTap == null) return row(false);
    return Pressable(
      onTap: onTap,
      radius: 4,
      ringOffset: -2,
      builder: (_, state) => row(state.hovered),
    );
  }
}

/// Desktop page header: 55px, crumbs left, actions right, optional session
/// progress drawn as a 2px line over the bottom hairline.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.icon,
    this.parent,
    this.onParent,
    this.subtitle,
    this.actions = const [],
    this.progress,
  });

  final String title;
  final IconData? icon;

  /// Breadcrumb before [title], e.g. `Today / Review`.
  final String? parent;
  final VoidCallback? onParent;
  final String? subtitle;
  final List<Widget> actions;

  /// 0..1; null draws no line.
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      constraints: const BoxConstraints(minHeight: 55),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.border)),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: t.muted),
                  const SizedBox(width: 10),
                ],
                if (parent != null) ...[
                  Pressable(
                    onTap: onParent,
                    radius: 4,
                    builder: (_, state) => Text(
                      parent!,
                      style: TextStyle(
                        color: state.hovered ? t.text : t.muted,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text('/', style: TextStyle(color: t.muted)),
                  ),
                ],
                Flexible(
                  child: Text(
                    title,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(width: 12),
                  Text(
                    subtitle!,
                    style: TextStyle(fontSize: 13, color: t.muted),
                  ),
                ],
                const Spacer(),
                for (final (i, a) in actions.indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  a,
                ],
              ],
            ),
          ),
          if (progress != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: -1,
              child: ProgressLine(fraction: progress!),
            ),
        ],
      ),
    );
  }
}

class ProgressLine extends StatelessWidget {
  const ProgressLine({super.key, required this.fraction});

  final double fraction;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Session progress',
    value: '${(fraction * 100).round()}%',
    child: Align(
      alignment: Alignment.centerLeft,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: fraction.clamp(0, 1)),
        duration: context.motion(300),
        curve: Curves.easeOut,
        builder: (context, value, _) => FractionallySizedBox(
          widthFactor: value,
          child: Container(height: 2, color: context.tokens.text),
        ),
      ),
    ),
  );
}

/// Phone header: 48px, title left, optional back and trailing actions.
class MobileHeader extends StatelessWidget {
  const MobileHeader({
    super.key,
    required this.title,
    this.onBack,
    this.backLabel = 'Back',
    this.trailing = const [],
    this.titleWidget,
    this.progress,
  });

  final String title;
  final VoidCallback? onBack;
  final String backLabel;
  final List<Widget> trailing;

  /// Replaces the plain [title] text.
  final Widget? titleWidget;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      height: 48,
      padding: EdgeInsets.fromLTRB(onBack == null ? 20 : 4, 0, 8, 0),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.border)),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Row(
            children: [
              if (onBack != null) BackTarget(onTap: onBack!, label: backLabel),
              Expanded(
                child:
                    titleWidget ??
                    Text(
                      title,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        letterSpacing: t.tracking(-0.2),
                      ),
                    ),
              ),
              ...trailing,
            ],
          ),
          if (progress != null)
            Positioned(
              left: onBack == null ? -20 : -4,
              right: -8,
              bottom: -1,
              child: ProgressLine(fraction: progress!),
            ),
        ],
      ),
    );
  }
}

class BackTarget extends StatelessWidget {
  const BackTarget({super.key, required this.onTap, required this.label});

  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    tooltip: label,
    semanticLabel: label,
    builder: (_, _) => SizedBox.square(
      dimension: 44,
      child: Icon(AppIcons.back, size: 22, color: context.tokens.muted),
    ),
  );
}

/// Bottom-of-screen action area above the tab bar or home indicator.
class PinnedAction extends StatelessWidget {
  const PinnedAction({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
    decoration: BoxDecoration(
      color: context.tokens.canvas,
      border: Border(top: BorderSide(color: context.tokens.border)),
    ),
    child: child,
  );
}

/// Dashed rectangle with a plus, for "New card" / "New deck" entry points.
class DashedTile extends StatelessWidget {
  const DashedTile({
    super.key,
    required this.label,
    required this.onTap,
    this.height = 52,
    this.radius = 12,
    this.keyLabel,
    this.centered = false,
  });

  final String label;
  final VoidCallback onTap;
  final double height;
  final double radius;
  final String? keyLabel;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Pressable(
      onTap: onTap,
      radius: radius,
      builder: (context, state) => DashedBorder(
        radius: radius,
        color: state.hovered ? t.muted : t.borderStrong,
        child: AnimatedContainer(
          duration: context.motion(120),
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: state.hovered ? t.sunk : Colors.transparent,
            borderRadius: t.corners(radius),
          ),
          child: Row(
            mainAxisAlignment: centered
                ? MainAxisAlignment.center
                : MainAxisAlignment.start,
            children: [
              Icon(AppIcons.add, size: 16, color: t.muted),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: t.muted, fontSize: 15),
                ),
              ),
              if (keyLabel != null) ...[
                const SizedBox(width: 10),
                KeyCap(keyLabel!),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Modal panel used for every desktop window (search, editor, appearance,
/// shortcuts): title row with an ESC cap, body, optional sunk footer.
class WindowPanel extends StatelessWidget {
  const WindowPanel({
    super.key,
    required this.child,
    this.title,
    this.titleTrailing,
    this.footer,
    this.width = 560,
    this.background,
  });

  final String? title;
  final Widget? titleTrailing;
  final Widget child;
  final Widget? footer;
  final double width;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: width),
          child: Material(
            color: background ?? t.raised,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: t.corners(12),
              side: BorderSide(color: t.borderStrong),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (title != null)
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: t.border)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            title!,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              letterSpacing: t.tracking(-0.1),
                            ),
                          ),
                        ),
                        titleTrailing ?? const KeyCap('ESC'),
                      ],
                    ),
                  ),
                Flexible(child: child),
                if (footer != null)
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                    decoration: BoxDecoration(
                      color: t.sunk,
                      border: Border(top: BorderSide(color: t.border)),
                    ),
                    child: footer,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Fades and lifts a desktop window in; reduced motion shows it at once.
Future<T?> showWindow<T>(BuildContext context, WidgetBuilder builder) =>
    showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close',
      barrierColor: Colors.black.withValues(alpha: 0.5),
      transitionDuration: context.motion(180),
      transitionBuilder: (_, animation, _, child) {
        final rise = CurvedAnimation(parent: animation, curve: Curves.easeOut);
        return FadeTransition(
          opacity: rise,
          child: AnimatedBuilder(
            animation: rise,
            builder: (_, child) => Transform.translate(
              offset: Offset(0, 6 * (1 - rise.value)),
              child: child,
            ),
            child: child,
          ),
        );
      },
      pageBuilder: (dialogContext, _, _) => CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () =>
              Navigator.of(dialogContext).maybePop(),
        },
        child: Builder(builder: builder),
      ),
    );

/// Phone bottom sheet with a grabber, title and muted subtitle.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required String title,
  String? subtitle,
  required WidgetBuilder builder,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: false,
  builder: (sheetContext) {
    final t = sheetContext.tokens;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.fromLTRB(0, 8, 0, 6),
              decoration: BoxDecoration(
                color: t.borderStrong,
                borderRadius: t.corners(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    letterSpacing: t.tracking(-0.2),
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 13, color: t.muted),
                  ),
              ],
            ),
          ),
          Flexible(child: Builder(builder: builder)),
        ],
      ),
    );
  },
);

/// Row of a bottom sheet action list (54px, 16px text).
class SheetAction extends StatelessWidget {
  const SheetAction({
    super.key,
    required this.label,
    required this.onTap,
    this.danger = false,
    this.last = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool danger;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Pressable(
      onTap: onTap,
      radius: 0,
      ringOffset: -2,
      builder: (context, state) => Container(
        height: 52,
        margin: const EdgeInsets.symmetric(horizontal: 20),
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(
          border: last ? null : Border(bottom: BorderSide(color: t.border)),
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 16, color: danger ? t.danger : t.text),
        ),
      ),
    );
  }
}

/// Confirmation window: title, muted body, sunk footer with Cancel (ESC)
/// and an outlined danger action. Resolves true on confirm.
Future<bool> confirmDestructive(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
  Key? confirmKey,
}) async {
  final confirmed = await showWindow<bool>(
    context,
    (dialogContext) => WindowPanel(
      width: 420,
      footer: _ConfirmFooter(
        action: action,
        confirmKey: confirmKey,
        onCancel: () => Navigator.of(dialogContext).pop(false),
        onConfirm: () => Navigator.of(dialogContext).pop(true),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                letterSpacing: dialogContext.tokens.tracking(-0.1),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              body,
              style: TextStyle(fontSize: 13, color: dialogContext.tokens.muted),
            ),
          ],
        ),
      ),
    ),
  );
  return confirmed ?? false;
}

class _ConfirmFooter extends StatelessWidget {
  const _ConfirmFooter({
    required this.action,
    required this.onCancel,
    required this.onConfirm,
    this.confirmKey,
  });

  final String action;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;
  final Key? confirmKey;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.end,
    children: [
      _TextAction(label: 'Cancel', keyLabel: 'ESC', onTap: onCancel),
      const SizedBox(width: 8),
      _DangerAction(key: confirmKey, label: action, onTap: onConfirm),
    ],
  );
}

class _TextAction extends StatelessWidget {
  const _TextAction({required this.label, required this.onTap, this.keyLabel});

  final String label;
  final VoidCallback onTap;
  final String? keyLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Pressable(
      onTap: onTap,
      builder: (context, state) => AnimatedContainer(
        duration: context.motion(120),
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: state.hovered ? t.hover : Colors.transparent,
          borderRadius: t.corners(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(color: t.muted, fontWeight: FontWeight.w500),
            ),
            if (keyLabel != null) ...[
              const SizedBox(width: 8),
              KeyCap(keyLabel!),
            ],
          ],
        ),
      ),
    );
  }
}

class _DangerAction extends StatelessWidget {
  const _DangerAction({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Pressable(
      onTap: onTap,
      autofocus: true,
      builder: (context, state) => AnimatedContainer(
        duration: context.motion(120),
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: state.hovered ? t.hover : Colors.transparent,
          borderRadius: t.corners(8),
          border: Border.all(color: t.danger),
        ),
        child: Text(
          label,
          style: TextStyle(color: t.danger, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
