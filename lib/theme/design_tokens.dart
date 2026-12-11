import 'package:flutter/material.dart';

import 'theme_preset.dart';

const monoFamily = 'Roboto Mono';

/// Terminal asks for IBM Plex Mono; until its files are bundled under
/// `fonts/`, rendering falls back to the bundled [monoFamily].
const terminalFamily = 'IBM Plex Mono';

/// Colour, corner and type tokens of the active theme preset.
/// Read through [DesignTokensContext.tokens]; never cache across rebuilds,
/// since the preset can change at runtime.
@immutable
class DesignTokens extends ThemeExtension<DesignTokens> {
  const DesignTokens({
    required this.brightness,
    required this.canvas,
    required this.sidebar,
    required this.surface,
    required this.raised,
    required this.hover,
    required this.sunk,
    required this.border,
    required this.borderStrong,
    required this.text,
    required this.muted,
    required this.warm,
    required this.caution,
    required this.danger,
    required this.cool,
    required this.ok,
    required this.bar,
    this.fontFamily,
    this.square = false,
  });

  final Brightness brightness;
  final Color canvas;
  final Color sidebar;
  final Color surface;
  final Color raised;
  final Color hover;
  final Color sunk;
  final Color border;
  final Color borderStrong;
  final Color text;
  final Color muted;
  final Color warm;

  /// Amber even where [warm] is not, as in the green-accented Lichen.
  final Color caution;
  final Color danger;
  final Color cool;
  final Color ok;
  final Color bar;

  /// Null keeps the platform's default sans-serif.
  final String? fontFamily;

  /// Zero corner radii and zero letter-spacing everywhere.
  final bool square;

  Color get barUnderBudget => bar.withValues(alpha: 0.48);

  double radius(double value) => square ? 0 : value;

  BorderRadius corners(double value) =>
      BorderRadius.all(Radius.circular(radius(value)));

  double tracking(double value) => square ? 0 : value;

  String get mono => square ? (fontFamily ?? monoFamily) : monoFamily;

  List<String> get monoFallback => const [monoFamily, 'Menlo', 'monospace'];

  TextStyle monoStyle({
    double fontSize = 12,
    Color? color,
    FontWeight? fontWeight,
  }) => TextStyle(
    fontFamily: mono,
    fontFamilyFallback: monoFallback,
    fontSize: fontSize,
    color: color ?? muted,
    fontWeight: fontWeight,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  /// Small caps-style section heading, e.g. `DECKS`.
  TextStyle get label => TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w600,
    letterSpacing: tracking(0.6),
    color: muted,
  );

  @override
  DesignTokens copyWith({
    Brightness? brightness,
    Color? canvas,
    Color? sidebar,
    Color? surface,
    Color? raised,
    Color? hover,
    Color? sunk,
    Color? border,
    Color? borderStrong,
    Color? text,
    Color? muted,
    Color? warm,
    Color? caution,
    Color? danger,
    Color? cool,
    Color? ok,
    Color? bar,
    String? fontFamily,
    bool? square,
  }) => DesignTokens(
    brightness: brightness ?? this.brightness,
    canvas: canvas ?? this.canvas,
    sidebar: sidebar ?? this.sidebar,
    surface: surface ?? this.surface,
    raised: raised ?? this.raised,
    hover: hover ?? this.hover,
    sunk: sunk ?? this.sunk,
    border: border ?? this.border,
    borderStrong: borderStrong ?? this.borderStrong,
    text: text ?? this.text,
    muted: muted ?? this.muted,
    warm: warm ?? this.warm,
    caution: caution ?? this.caution,
    danger: danger ?? this.danger,
    cool: cool ?? this.cool,
    ok: ok ?? this.ok,
    bar: bar ?? this.bar,
    fontFamily: fontFamily ?? this.fontFamily,
    square: square ?? this.square,
  );

  @override
  DesignTokens lerp(DesignTokens? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    final near = t < 0.5 ? this : other;
    return DesignTokens(
      brightness: near.brightness,
      canvas: mix(canvas, other.canvas),
      sidebar: mix(sidebar, other.sidebar),
      surface: mix(surface, other.surface),
      raised: mix(raised, other.raised),
      hover: mix(hover, other.hover),
      sunk: mix(sunk, other.sunk),
      border: mix(border, other.border),
      borderStrong: mix(borderStrong, other.borderStrong),
      text: mix(text, other.text),
      muted: mix(muted, other.muted),
      warm: mix(warm, other.warm),
      caution: mix(caution, other.caution),
      danger: mix(danger, other.danger),
      cool: mix(cool, other.cool),
      ok: mix(ok, other.ok),
      bar: mix(bar, other.bar),
      fontFamily: near.fontFamily,
      square: near.square,
    );
  }
}

extension DesignTokensContext on BuildContext {
  /// Falls back to the Legacy dark tokens when the ambient theme carries
  /// none, as in widget tests that pump a bare `MaterialApp`.
  DesignTokens get tokens =>
      Theme.of(this).extension<DesignTokens>() ?? legacyDarkTokens;
}
