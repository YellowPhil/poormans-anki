import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/providers.dart';
import '../../sync/account.dart';
import '../../sync/sync_service.dart';
import '../../widgets/chrome.dart';

/// Syncs first; unsynced edits are deleted with the local copy, so losing
/// them needs confirmation.
Future<void> confirmSignOut(BuildContext context, WidgetRef ref) async {
  final logoutUrl = ref.read(accountProvider).value?.logoutUrl;
  if (logoutUrl == null) return;
  await ref.read(syncServiceProvider.notifier).syncNow();
  final unsynced = (await ref.read(collectionStoreProvider.future))
      .pendingCount;
  if (unsynced > 0) {
    if (!context.mounted) return;
    final confirmed = await confirmDestructive(
      context,
      title: 'Sign out without syncing?',
      body:
          '$unsynced ${unsynced == 1 ? 'change has' : 'changes have'} not '
          'reached the server. Signing out deletes '
          '${unsynced == 1 ? 'it' : 'them'} from this browser.',
      action: 'Sign out',
      confirmKey: const Key('sign-out-confirm'),
    );
    if (!confirmed) return;
  }
  ref.read(endBrowserSessionProvider)(logoutUrl);
}

/// `Synced 14:02`, `Syncing…`, `Sync off`, `Sync failed`.
String describeSyncStatus(SyncStatus status) => switch (status.phase) {
  SyncPhase.off => 'Sync off',
  SyncPhase.syncing => 'Syncing…',
  SyncPhase.idle => 'Synced ${formatClock(status.lastSyncAt)}',
  SyncPhase.error => 'Sync failed',
};

String formatClock(DateTime? time) {
  if (time == null) return 'never';
  final local = time.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.hour)}:${two(local.minute)}';
}
