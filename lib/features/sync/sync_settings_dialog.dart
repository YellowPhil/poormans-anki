import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../sync/sync_service.dart';
import '../../sync/sync_settings.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_button.dart';
import '../../widgets/chrome.dart';
import '../deck/card_editor.dart' show EditorHeader;
import 'sign_out.dart';
import '../../widgets/soft_keyboard.dart';

export 'sign_out.dart' show formatClock;

/// Phones push a full-screen page; wider layouts open a window.
Future<void> showSyncSettings(BuildContext context) {
  if (MediaQuery.sizeOf(context).width < 880) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => const Scaffold(
          body: SafeArea(child: SyncSettingsDialog(compact: true)),
        ),
      ),
    );
  }
  return showWindow<void>(context, (_) => const SyncSettingsDialog());
}

class SyncSettingsDialog extends ConsumerStatefulWidget {
  const SyncSettingsDialog({super.key, this.compact = false});

  final bool compact;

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
    final syncNow = AppButton(
      key: const Key('sync-now'),
      label: 'Sync now',
      kind: widget.compact ? ButtonKind.outline : ButtonKind.text,
      height: widget.compact ? 46 : 34,
      radius: widget.compact ? 12 : 8,
      expand: widget.compact,
      onPressed: canSync
          ? ref.read(syncServiceProvider.notifier).syncNow
          : null,
    );
    final form = Material(
      type: MaterialType.transparency,
      child: SingleChildScrollView(
        padding: EdgeInsets.all(widget.compact ? 16 : 20),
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
              textInputAction: TextInputAction.next,
              style: TextStyle(fontSize: typedFontSize(14)),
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
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
              style: TextStyle(fontSize: typedFontSize(14)),
              decoration: const InputDecoration(
                labelText: 'Email (development only)',
                helperText:
                    'Sent as Remote-Email when no auth proxy sets it for you.',
                helperMaxLines: 2,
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
            if (widget.compact) ...[const SizedBox(height: 16), syncNow],
          ],
        ),
      ),
    );
    if (widget.compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EditorHeader(
            title: 'Sync',
            onCancel: () => Navigator.of(context).pop(),
            onSave: _save,
            saveKey: const Key('sync-save'),
          ),
          Expanded(child: form),
        ],
      );
    }
    return WindowPanel(
      title: 'Sync',
      width: 480,
      footer: Row(
        children: [
          syncNow,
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
      child: form,
    );
  }

  static String _describe(SyncStatus status) => switch (status.phase) {
    SyncPhase.off => 'Sync is off.',
    SyncPhase.syncing => 'Syncing…',
    SyncPhase.idle => 'Last synced ${formatClock(status.lastSyncAt)}.',
    SyncPhase.error => status.error ?? 'Sync failed.',
  };
}
