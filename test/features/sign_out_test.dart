import 'dart:convert';

import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poormans_anki/app.dart';
import 'package:poormans_anki/state/providers.dart';
import 'package:poormans_anki/storage/memory_file_store.dart';
import 'package:poormans_anki/sync/account.dart';
import 'package:poormans_anki/sync/sync_client.dart';
import 'package:poormans_anki/sync/sync_service.dart';

const _logoutUrl = 'https://auth.example/logout';

class _ServerClient implements SyncClient {
  final server = MemorySyncServer();
  bool reachable = true;

  @override
  Future<SyncPull> sync(SyncPush push) =>
      reachable ? server.sync('me@x.io', push) : throw StateError('offline');

  @override
  Future<CollectionSnapshot> collection() =>
      reachable ? server.collection('me@x.io') : throw StateError('offline');
}

void main() {
  late MemoryFileStore store;
  late _ServerClient client;
  late List<String> exits;

  setUp(() async {
    store = MemoryFileStore();
    await store.write(
      'sync/settings.json',
      jsonEncode({'serverUrl': 'http://localhost:8080'}),
    );
    client = _ServerClient();
    exits = [];
  });

  Future<ProviderContainer> launch(
    WidgetTester tester, {
    Account? account = const Account(email: 'me@x.io', logoutUrl: _logoutUrl),
  }) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          fileStoreProvider.overrideWithValue(store),
          syncClientFactoryProvider.overrideWithValue((_) => client),
          accountProvider.overrideWith((_) async => account),
          endBrowserSessionProvider.overrideWithValue(exits.add),
        ],
        child: const App(),
      ),
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(tester.element(find.byType(App)));
  }

  testWidgets('hidden without a logout URL', (tester) async {
    await launch(tester, account: const Account(email: 'me@x.io'));
    expect(find.byKey(const Key('sidebar-sign-out')), findsNothing);
  });

  testWidgets('synced collection signs out at once', (tester) async {
    await launch(tester);
    await tester.tap(find.byKey(const Key('sidebar-sign-out')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(exits, [_logoutUrl]);
  });

  testWidgets('unsynced changes need confirmation', (tester) async {
    final container = await launch(tester);
    client.reachable = false;
    await container.read(decksProvider.notifier).createDeck('Offline');
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('sidebar-sign-out')));
    await tester.pumpAndSettle();
    expect(find.text('Sign out without syncing?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(exits, isEmpty);

    await tester.tap(find.byKey(const Key('sidebar-sign-out')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sign-out-confirm')));
    await tester.pumpAndSettle();
    expect(exits, [_logoutUrl]);
  });
}
