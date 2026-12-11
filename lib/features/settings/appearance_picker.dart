import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/appearance.dart';
import '../../theme/design_tokens.dart';
import '../../theme/theme_preset.dart';
import '../../widgets/motion.dart';
import '../../widgets/pressable.dart';

const _modeOrder = [ThemeMode.dark, ThemeMode.light, ThemeMode.system];

String modeLabel(ThemeMode mode) => switch (mode) {
  ThemeMode.dark => 'Dark',
  ThemeMode.light => 'Light',
  ThemeMode.system => 'System',
};

/// Three-way Dark / Light / System control; inert for dark-only presets.
class ModeSegments extends ConsumerWidget {
  const ModeSegments({super.key, this.background});

  /// Track colour behind the segments.
  final Color? background;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final appearance =
        ref.watch(appearanceProvider).value ?? const Appearance();
    final darkOnly = appearance.preset.light == null;
    final selected = appearance.effectiveMode;
    return Semantics(
      label: 'Mode',
      container: true,
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: background ?? t.surface,
          borderRadius: t.corners(10),
          border: Border.all(color: t.border),
        ),
        child: Row(
          children: [
            for (final (i, mode) in _modeOrder.indexed) ...[
              if (i > 0) const SizedBox(width: 2),
              Expanded(
                child: _Segment(
                  key: Key('theme-mode-${mode.name}'),
                  label: modeLabel(mode),
                  selected: mode == selected,
                  onTap: darkOnly
                      ? null
                      : () => ref
                            .read(appearanceProvider.notifier)
                            .selectMode(mode),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Pressable(
      onTap: onTap,
      builder: (context, state) => Semantics(
        selected: selected,
        child: AnimatedContainer(
          duration: context.motion(120),
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? t.text
                : state.hovered
                ? t.hover
                : Colors.transparent,
            borderRadius: t.corners(8),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected
                  ? t.canvas
                  : t.muted.withValues(alpha: onTap == null ? 0.5 : 1),
            ),
          ),
        ),
      ),
    );
  }
}

/// Explains why the mode control is inert, or null when it is live.
String? darkOnlyNote(ThemePreset preset) =>
    preset.light == null ? '${preset.label} is dark in every mode.' : null;

/// One selectable preset: dark and light previews, name, note, check.
class PresetTile extends ConsumerWidget {
  const PresetTile({super.key, required this.preset, this.compact = false});

  final ThemePreset preset;

  /// Phone sheet: narrower previews.
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final current = ref.watch(appearanceProvider).value?.preset;
    final selected = (current ?? ThemePreset.legacy) == preset;
    final previewWidth = compact ? 120.0 : 232.0;
    final previewHeight = compact ? 56.0 : 76.0;
    return Pressable(
      key: Key('theme-preset-${preset.name}'),
      onTap: () => ref.read(appearanceProvider.notifier).selectPreset(preset),
      radius: 10,
      semanticLabel: preset.label,
      builder: (context, state) => Semantics(
        selected: selected,
        child: AnimatedContainer(
          duration: context.motion(120),
          padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
          decoration: BoxDecoration(
            color: state.hovered ? t.hover : t.surface,
            borderRadius: t.corners(10),
            border: Border.all(color: selected ? t.text : t.border),
          ),
          child: Row(
            children: [
              Container(
                width: previewWidth,
                height: previewHeight + 2,
                decoration: BoxDecoration(
                  borderRadius: t.corners(8),
                  border: Border.all(color: t.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _Preview(
                        tokens: preset.dark,
                        compact: compact,
                        left: true,
                      ),
                    ),
                    Expanded(
                      child: switch (preset.light) {
                        final light? => _Preview(
                          tokens: light,
                          compact: compact,
                          left: false,
                        ),
                        null => Container(
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            border: Border(
                              left: BorderSide(color: t.borderStrong),
                            ),
                          ),
                          child: Text(
                            'dark only',
                            style: TextStyle(fontSize: 12, color: t.muted),
                          ),
                        ),
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      preset.label,
                      style: const TextStyle(fontWeight: FontWeight.w500),
                    ),
                    Text(
                      preset.note,
                      style: TextStyle(fontSize: 12, color: t.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Opacity(
                opacity: selected ? 1 : 0,
                child: Text(
                  '✓',
                  style: TextStyle(fontWeight: FontWeight.w600, color: t.text),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Miniature card drawn in the preset's own colours, whatever the active
/// theme is.
class _Preview extends StatelessWidget {
  const _Preview({
    required this.tokens,
    required this.compact,
    required this.left,
  });

  final DesignTokens tokens;
  final bool compact;
  final bool left;

  @override
  Widget build(BuildContext context) {
    final outer = context.tokens.radius(7);
    final inner = tokens.radius(5);
    final bar = tokens.radius(2);
    return ExcludeSemantics(
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: tokens.canvas,
          borderRadius: BorderRadius.horizontal(
            left: Radius.circular(left ? outer : 0),
            right: Radius.circular(left ? 0 : outer),
          ),
        ),
        child: Container(
          width: compact ? 44 : 78,
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 7 : 12,
            vertical: compact ? 7 : 11,
          ),
          decoration: BoxDecoration(
            color: tokens.surface,
            borderRadius: BorderRadius.circular(inner),
            border: Border.all(color: tokens.borderStrong),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 4,
                      decoration: BoxDecoration(
                        color: tokens.text,
                        borderRadius: BorderRadius.circular(bar),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: tokens.warm,
                      borderRadius: BorderRadius.circular(bar),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Container(
                width: compact ? 18 : 34,
                height: 4,
                decoration: BoxDecoration(
                  color: tokens.muted,
                  borderRadius: BorderRadius.circular(bar),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PresetList extends StatelessWidget {
  const PresetList({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final (i, preset) in ThemePreset.values.indexed) ...[
        if (i > 0) const SizedBox(height: 8),
        PresetTile(preset: preset, compact: compact),
      ],
    ],
  );
}
