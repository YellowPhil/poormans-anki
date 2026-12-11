import 'dart:async';

import 'package:anki_core/anki_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../data/collection_store.dart';
import '../storage/file_store.dart';
import 'decks_notifier.dart';
import 'study_day.dart';
import 'study_queue.dart';

/// Must be overridden at the root `ProviderScope`; there is no default backend.
final fileStoreProvider = Provider<FileStore>(
  (_) => throw UnimplementedError('fileStoreProvider must be overridden'),
);

final clockProvider = Provider<DateTime Function()>(
  (_) =>
      () => DateTime.now().toUtc(),
);

final schedulerProvider = Provider<CardScheduler>((_) => CardScheduler());

final newIdProvider = Provider<String Function()>((_) => const Uuid().v4);

final collectionStoreProvider = FutureProvider<CollectionStore>((ref) async {
  final store = CollectionStore(
    ref.watch(fileStoreProvider),
    scheduler: ref.watch(schedulerProvider),
    newId: ref.watch(newIdProvider),
  );
  ref.onDispose(store.dispose);
  await store.open();
  return store;
});

final decksProvider = AsyncNotifierProvider<DecksNotifier, List<Deck>>(
  DecksNotifier.new,
);

/// Recomputed on every collection change via [decksProvider].
final reviewsProvider = Provider<List<ReviewEntry>>((ref) {
  ref.watch(decksProvider);
  return ref.watch(collectionStoreProvider).value?.view.reviews ?? const [];
});

final allCardsProvider = Provider<List<Flashcard>>((ref) {
  final decks = ref.watch(decksProvider).value ?? const [];
  return [for (final d in decks) ...d.cards];
});

/// Wall time for due-ness, re-read every [tick] and on [refresh]: derived
/// providers otherwise recompute only on collection changes and go stale.
class NowNotifier extends Notifier<DateTime> {
  static const tick = Duration(minutes: 1);

  @override
  DateTime build() {
    final clock = ref.watch(clockProvider);
    final timer = Timer.periodic(tick, (_) => state = clock());
    ref.onDispose(timer.cancel);
    return clock();
  }

  void refresh() => state = ref.read(clockProvider)();
}

final nowProvider = NotifierProvider<NowNotifier, DateTime>(NowNotifier.new);

final studyPreferencesProvider = Provider<StudyPreferences>((ref) {
  ref.watch(decksProvider);
  return ref.watch(collectionStoreProvider).value?.view.preferences ??
      const StudyPreferences();
});

/// The study day on which the user chose "Study anyway" despite a day off;
/// device-local and forgotten on restart.
class StudyAnywayNotifier extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;

  void studyToday() => state = studyDayOf(ref.read(nowProvider));
}

final studyAnywayProvider = NotifierProvider<StudyAnywayNotifier, DateTime?>(
  StudyAnywayNotifier.new,
);

final studyQueueProvider = Provider<StudyQueue>((ref) {
  if (!ref.watch(decksProvider).hasValue) return StudyQueue.empty;
  final now = ref.watch(nowProvider);
  return StudyQueue.plan(
    cards: ref.watch(allCardsProvider),
    reviews: ref.watch(reviewsProvider),
    preferences: ref.watch(studyPreferencesProvider),
    scheduler: ref.watch(schedulerProvider),
    now: now,
    studyOnDayOff: ref.watch(studyAnywayProvider) == studyDayOf(now),
  );
});

final queuedCountByDeckProvider = Provider<Map<String, int>>((ref) {
  final counts = <String, int>{};
  for (final c in ref.watch(studyQueueProvider).cards) {
    counts.update(c.deckId, (n) => n + 1, ifAbsent: () => 1);
  }
  return counts;
});
