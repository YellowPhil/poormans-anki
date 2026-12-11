import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poormans_anki/features/settings/appearance_picker.dart';
import 'package:poormans_anki/features/settings/appearance_window.dart';
import 'package:poormans_anki/features/settings/settings_view.dart';
import 'package:poormans_anki/theme/appearance.dart';
import 'package:poormans_anki/theme/design_tokens.dart';
import 'package:poormans_anki/theme/theme_preset.dart';

import '../test_harness.dart';

void main() {
  testWidgets('Settings theme sheet switches the preset and persists it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = await storeWith([deck('d1', 'Deck', [])]);
    await tester.pumpWidget(harness(store, const SettingsView()));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(SettingsView)),
    );

    expect(find.text('Legacy is dark in every mode.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('theme-mode-light')));
    await tester.pumpAndSettle();
    expect(container.read(appearanceProvider).value!.mode, ThemeMode.dark);

    await tester.tap(find.byKey(const Key('settings-theme')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('theme-preset-moss')));
    await tester.pumpAndSettle();
    expect(container.read(appearanceProvider).value!.preset, ThemePreset.moss);

    Navigator.of(tester.element(find.byType(PresetTile).first)).pop();
    await tester.pumpAndSettle();
    expect(find.text('Moss · Lichen'), findsOneWidget);
    await tester.tap(find.byKey(const Key('theme-mode-light')));
    await tester.pumpAndSettle();

    expect(jsonDecode(store.files[AppearanceNotifier.path]!), {
      'preset': 'moss',
      'mode': 'light',
    });
  });

  testWidgets('Appearance window applies the picked preset at once', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = await storeWith([]);
    await tester.pumpWidget(
      harness(
        store,
        Consumer(
          builder: (context, ref, _) {
            final preset =
                (ref.watch(appearanceProvider).value ?? const Appearance())
                    .preset;
            return Theme(
              data: ThemeData(extensions: [preset.dark]),
              child: Builder(
                builder: (context) => TextButton(
                  key: const Key('open'),
                  onPressed: () => showAppearanceWindow(context),
                  child: Text('canvas ${context.tokens.canvas.toARGB32()}'),
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('theme-preset-terminal')));
    await tester.pumpAndSettle();

    expect(
      find.text('canvas ${ThemePreset.terminal.dark.canvas.toARGB32()}'),
      findsOneWidget,
    );
    expect(
      jsonDecode(store.files[AppearanceNotifier.path]!)['preset'],
      'terminal',
    );
  });
}
