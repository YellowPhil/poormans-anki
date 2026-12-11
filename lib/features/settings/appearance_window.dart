import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/appearance.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/chrome.dart';
import 'appearance_picker.dart';

Future<void> showAppearanceWindow(BuildContext context) =>
    showWindow<void>(context, (_) => const AppearanceWindow());

class AppearanceWindow extends ConsumerWidget {
  const AppearanceWindow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final preset =
        (ref.watch(appearanceProvider).value ?? const Appearance()).preset;
    final note = darkOnlyNote(preset);
    return WindowPanel(
      title: 'Appearance',
      width: 560,
      child: Material(
        type: MaterialType.transparency,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionLabel('Mode', padding: EdgeInsets.only(bottom: 8)),
              const ModeSegments(),
              if (note != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    note,
                    style: TextStyle(fontSize: 12, color: t.muted),
                  ),
                ),
              const SectionLabel(
                'Theme',
                padding: EdgeInsets.only(top: 24, bottom: 8),
              ),
              const PresetList(),
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(
                  'System follows the device setting. Appearance is saved '
                  'on this device only.',
                  style: TextStyle(fontSize: 12, color: t.muted),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
