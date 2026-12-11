import 'package:flutter/material.dart';

import 'design_tokens.dart';

enum ThemePreset {
  legacy(
    label: 'Legacy',
    note: 'The original grey look. Dark in every mode.',
    dark: legacyDarkTokens,
  ),
  espresso(
    label: 'Espresso · Linen',
    note: 'Brown-black in dark, warm paper in light.',
    dark: espressoDarkTokens,
    light: espressoLightTokens,
  ),
  moss(
    label: 'Moss · Lichen',
    note: 'Olive in dark, pale lichen in light.',
    dark: mossDarkTokens,
    light: mossLightTokens,
  ),
  terminal(
    label: 'Terminal',
    note: 'Monospace, square corners, hairlines. Dark in every mode.',
    dark: terminalDarkTokens,
  );

  const ThemePreset({
    required this.label,
    required this.note,
    required this.dark,
    this.light,
  });

  final String label;
  final String note;
  final DesignTokens dark;

  /// Null for dark-only presets, which ignore the light and system modes.
  final DesignTokens? light;

  DesignTokens tokensFor(Brightness brightness) =>
      brightness == Brightness.light ? (light ?? dark) : dark;
}

const espressoDarkTokens = DesignTokens(
  brightness: Brightness.dark,
  canvas: Color(0xFF1A1613),
  sidebar: Color(0xFF14110E),
  surface: Color(0xFF231E1A),
  raised: Color(0xFF2D2722),
  hover: Color(0xFF38312A),
  sunk: Color(0xFF1E1A16),
  border: Color.fromRGBO(255, 236, 214, 0.09),
  borderStrong: Color.fromRGBO(255, 236, 214, 0.18),
  text: Color(0xFFF1E9DE),
  muted: Color(0xFFA2988B),
  warm: Color(0xFFE3A866),
  caution: Color(0xFFE3A866),
  danger: Color(0xFFE58374),
  cool: Color(0xFF8DB3D6),
  ok: Color(0xFF93BF8E),
  bar: Color(0xFFC9A274),
);

const espressoLightTokens = DesignTokens(
  brightness: Brightness.light,
  canvas: Color(0xFFF3EFE7),
  sidebar: Color(0xFFEAE5DA),
  surface: Color(0xFFFBF9F4),
  raised: Color(0xFFE9E3D7),
  hover: Color(0xFFDDD6C8),
  sunk: Color(0xFFF0ECE3),
  border: Color.fromRGBO(46, 36, 24, 0.11),
  borderStrong: Color.fromRGBO(46, 36, 24, 0.24),
  text: Color(0xFF27221C),
  muted: Color(0xFF6C645A),
  warm: Color(0xFF9A5B14),
  caution: Color(0xFF9A5B14),
  danger: Color(0xFFB03A2A),
  cool: Color(0xFF2C5F8E),
  ok: Color(0xFF3B7445),
  bar: Color(0xFFC49A68),
);

const mossDarkTokens = DesignTokens(
  brightness: Brightness.dark,
  canvas: Color(0xFF171915),
  sidebar: Color(0xFF111310),
  surface: Color(0xFF1F221C),
  raised: Color(0xFF292C25),
  hover: Color(0xFF33372E),
  sunk: Color(0xFF1B1D18),
  border: Color.fromRGBO(236, 240, 214, 0.09),
  borderStrong: Color.fromRGBO(236, 240, 214, 0.18),
  text: Color(0xFFECECDF),
  muted: Color(0xFF9A9D8B),
  warm: Color(0xFFD2B56A),
  caution: Color(0xFFD2B56A),
  danger: Color(0xFFE08877),
  cool: Color(0xFF8FB5C9),
  ok: Color(0xFF9CC48A),
  bar: Color(0xFF9AAB80),
);

const mossLightTokens = DesignTokens(
  brightness: Brightness.light,
  canvas: Color(0xFFEFEFE9),
  sidebar: Color(0xFFE6E7DF),
  surface: Color(0xFFF9F9F5),
  raised: Color(0xFFE3E4DB),
  hover: Color(0xFFD8DACF),
  sunk: Color(0xFFEBECE5),
  border: Color.fromRGBO(34, 40, 22, 0.11),
  borderStrong: Color.fromRGBO(34, 40, 22, 0.24),
  text: Color(0xFF20241B),
  muted: Color(0xFF626855),
  warm: Color(0xFF55683A),
  caution: Color(0xFF946312),
  danger: Color(0xFFAE3B2B),
  cool: Color(0xFF2B6079),
  ok: Color(0xFF3A7340),
  bar: Color(0xFF8FA47A),
);

const legacyDarkTokens = DesignTokens(
  brightness: Brightness.dark,
  canvas: Color(0xFF1C1C1C),
  sidebar: Color(0xFF171717),
  surface: Color(0xFF232323),
  raised: Color(0xFF2A2A2A),
  hover: Color(0xFF303030),
  sunk: Color(0xFF1F1F1F),
  border: Color.fromRGBO(255, 255, 255, 0.08),
  borderStrong: Color.fromRGBO(255, 255, 255, 0.15),
  text: Color(0xFFE8E6E3),
  muted: Color(0xFF8F8D89),
  warm: Color(0xFFD1A46A),
  caution: Color(0xFFD1A46A),
  danger: Color(0xFFD9776F),
  cool: Color(0xFF7FA7C9),
  ok: Color(0xFF86B58C),
  bar: Color(0xFFD1A46A),
);

const terminalDarkTokens = DesignTokens(
  brightness: Brightness.dark,
  canvas: Color(0xFF0B0D0E),
  sidebar: Color(0xFF0B0D0E),
  surface: Color(0xFF0B0D0E),
  raised: Color(0xFF171B1D),
  hover: Color(0xFF22282B),
  sunk: Color(0xFF0F1213),
  border: Color(0xFF2A3034),
  borderStrong: Color(0xFF3B4347),
  text: Color(0xFFD3D8DB),
  muted: Color(0xFF8C969C),
  warm: Color(0xFFF2D24B),
  caution: Color(0xFFF2D24B),
  danger: Color(0xFFFF7A6B),
  cool: Color(0xFF7FB4D9),
  ok: Color(0xFF8FCB8A),
  bar: Color(0xFFF2D24B),
  fontFamily: terminalFamily,
  square: true,
);
