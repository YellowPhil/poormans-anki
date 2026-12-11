import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'features/shell/app_shell.dart';
import 'features/sync/sync_bootstrap.dart';
import 'theme/app_theme.dart';
import 'theme/appearance.dart';

class App extends ConsumerWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appearance =
        ref.watch(appearanceProvider).value ?? const Appearance();
    final preset = appearance.preset;
    return MaterialApp(
      title: 'Poormans Anki',
      theme: buildAppTheme(preset.light ?? preset.dark),
      darkTheme: buildAppTheme(preset.dark),
      themeMode: appearance.effectiveMode,
      debugShowCheckedModeBanner: false,
      home: const SyncBootstrap(child: AppShell()),
    );
  }
}
