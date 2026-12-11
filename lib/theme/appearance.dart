import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/providers.dart';
import 'theme_preset.dart';

/// Device-local: stored next to the sync settings, never sent to the server.
class Appearance {
  const Appearance({
    this.preset = ThemePreset.legacy,
    this.mode = ThemeMode.dark,
  });

  factory Appearance.fromJson(Map<String, dynamic> json) => Appearance(
    preset:
        ThemePreset.values.asNameMap()[json['preset']] ?? ThemePreset.legacy,
    mode: ThemeMode.values.asNameMap()[json['mode']] ?? ThemeMode.dark,
  );

  final ThemePreset preset;
  final ThemeMode mode;

  /// Dark-only presets ignore [mode].
  ThemeMode get effectiveMode => preset.light == null ? ThemeMode.dark : mode;

  Appearance copyWith({ThemePreset? preset, ThemeMode? mode}) =>
      Appearance(preset: preset ?? this.preset, mode: mode ?? this.mode);

  Map<String, dynamic> toJson() => {'preset': preset.name, 'mode': mode.name};

  @override
  bool operator ==(Object other) =>
      other is Appearance && other.preset == preset && other.mode == mode;

  @override
  int get hashCode => Object.hash(preset, mode);
}

class AppearanceNotifier extends AsyncNotifier<Appearance> {
  static const path = 'settings/appearance.json';

  @override
  Future<Appearance> build() async {
    final raw = await ref.watch(fileStoreProvider).read(path);
    if (raw == null) return const Appearance();
    try {
      return Appearance.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on FormatException {
      return const Appearance();
    }
  }

  Future<void> selectPreset(ThemePreset preset) =>
      _save((state.value ?? const Appearance()).copyWith(preset: preset));

  Future<void> selectMode(ThemeMode mode) =>
      _save((state.value ?? const Appearance()).copyWith(mode: mode));

  Future<void> _save(Appearance appearance) async {
    state = AsyncData(appearance);
    await ref
        .read(fileStoreProvider)
        .write(path, jsonEncode(appearance.toJson()));
  }
}

final appearanceProvider =
    AsyncNotifierProvider<AppearanceNotifier, Appearance>(
      AppearanceNotifier.new,
    );
