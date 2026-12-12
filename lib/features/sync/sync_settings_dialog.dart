import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../sync/sync_service.dart';
import '../../sync/sync_settings.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_button.dart';
import '../../widgets/chrome.dart';
import 'sign_out.dart';
import '../../widgets/soft_keyboard.dart';

export 'sign_out.dart' show formatClock;

Future<void> showSyncSettings(BuildContext context) =>
    showWindow<void>(context, (_) => const SyncSettingsDialog());

class SyncSettingsDialog extends ConsumerStatefulWidget {
  const SyncSettingsDialog({super.key});

  @override
  ConsumerState<SyncSettingsDialog> createState() => _SyncSettingsDialogState();
}

class _SyncSettingsDialogState extends ConsumerState<SyncSettingsDialog> {
  late final TextEditingController _url;
  late final TextEditingController _email;

  @override
  void initState() {
    super.initState();
    final current =
        ref.read(syncSettingsProvider).value ?? SyncSettings.defaults();
    _url = TextEditingController(text: current.serverUrl ?? '');
    _email = TextEditingController(text: current.email ?? '');
  }

  @override
  void dispose() {
    _url.dispose();
    _email.dispose();
    super.dispose();
  }

  String? _clean(String raw) => raw.trim().isEmpty ? null : raw.trim();

  Future<void> _save() async {
    final next = SyncSettings(
      serverUrl: _clean(_url.text),
      email: _clean(_email.text),
    );
    final service = ref.read(syncServiceProvider.notifier);
    await ref.read(syncSettingsProvider.notifier).save(next);
    if (mounted) Navigator.of(context).pop();
    service.syncNow();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final status = ref.watch(syncServiceProvider);
    final settings = ref.watch(syncSettingsProvider).value;
    final canSync =
        (settings?.enabled ?? false) && status.phase != SyncPhase.syncing;
    return WindowPanel(
      title: 'Sync',
      width: 480,
      footer: Row(
        children: [
          AppButton(
            key: const Key('sync-now'),
            label: 'Sync now',
            kind: ButtonKind.text,
            onPressed: canSync
                ? ref.read(syncServiceProvider.notifier).syncNow
                : null,
          ),
          const Spacer(),
          AppButton(
            label: 'Cancel',
            kind: ButtonKind.text,
            keyLabel: 'ESC',
            onPressed: () => Navigator.of(context).pop(),
          ),
          const SizedBox(width: 8),
          AppButton(
            key: const Key('sync-save'),
            label: 'Save',
            kind: ButtonKind.fill,
            onPressed: _save,
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('sync-url'),
                controller: _url,
                autofocus: canAutofocusFields,
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Server URL',
                  hintText: 'https://anki.example.com',
                  helperText: 'Leave empty to keep data on this device only.',
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('sync-email'),
                controller: _email,
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email (development only)',
                  helperText: 'Sent as Remote-Email when no auth proxy sets it for you.',
                ),
              ),
              const SizedBox(height: 20),
              Text(
                _describe(status),
                key: const Key('sync-status'),
                style: TextStyle(
                  fontSize: 13,
                  color: status.phase == SyncPhase.error ? t.danger : t.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _describe(SyncStatus status) => switch (status.phase) {
    SyncPhase.off => 'Sync is off.',
    SyncPhase.syncing => 'Syncing…',
    SyncPhase.idle => 'Last synced ${formatClock(status.lastSyncAt)}.',
    SyncPhase.error => status.error ?? 'Sync failed.',
  };
}
