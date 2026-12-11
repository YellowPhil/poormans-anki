import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poormans_anki/state/providers.dart';
import 'package:poormans_anki/storage/memory_file_store.dart';
import 'package:poormans_anki/theme/appearance.dart';
import 'package:poormans_anki/theme/theme_preset.dart';

void main() {
  ProviderContainer containerFor(MemoryFileStore store) {
    final container = ProviderContainer(
      overrides: [fileStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('defaults to Legacy in dark mode', () async {
    final appearance = await containerFor(MemoryFileStore())
        .read(appearanceProvider.future);

    expect(appearance.preset, ThemePreset.legacy);
    expect(appearance.mode, ThemeMode.dark);
    expect(appearance.effectiveMode, ThemeMode.dark);
  });

  test('persists preset and mode across launches', () async {
    final store = MemoryFileStore();
    final first = containerFor(store);
    await first.read(appearanceProvider.future);
    await first
        .read(appearanceProvider.notifier)
        .selectPreset(ThemePreset.espresso);
    await first.read(appearanceProvider.notifier).selectMode(ThemeMode.light);

    expect(jsonDecode(store.files[AppearanceNotifier.path]!), {
      'preset': 'espresso',
      'mode': 'light',
    });
    final reopened = await containerFor(store).read(appearanceProvider.future);
    expect(reopened.preset, ThemePreset.espresso);
    expect(reopened.mode, ThemeMode.light);
    expect(reopened.effectiveMode, ThemeMode.light);
  });

  test('dark-only presets keep the chosen mode but render dark', () async {
    final container = containerFor(MemoryFileStore());
    await container.read(appearanceProvider.future);
    final notifier = container.read(appearanceProvider.notifier);
    await notifier.selectMode(ThemeMode.light);
    await notifier.selectPreset(ThemePreset.terminal);

    final appearance = container.read(appearanceProvider).value!;
    expect(appearance.mode, ThemeMode.light);
    expect(appearance.effectiveMode, ThemeMode.dark);
  });

  test('unreadable or unknown values fall back to the defaults', () async {
    final corrupt = MemoryFileStore();
    await corrupt.write(AppearanceNotifier.path, '{not json');
    expect(
      await containerFor(corrupt).read(appearanceProvider.future),
      const Appearance(),
    );

    final unknown = MemoryFileStore();
    await unknown.write(
      AppearanceNotifier.path,
      jsonEncode({'preset': 'neon', 'mode': 'sepia'}),
    );
    expect(
      await containerFor(unknown).read(appearanceProvider.future),
      const Appearance(),
    );
  });
}
