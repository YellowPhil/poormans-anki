import 'package:anki_core/anki_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fsrs/fsrs.dart' as fsrs;

import '../data/collection_store.dart';
import '../data/seed_data.dart';
import '../sync/sync_service.dart';
import 'providers.dart';
import 'study_day.dart';

/// Read-only projection of [CollectionStore.view]; mutations become ops.
class DecksNotifier extends AsyncNotifier<List<Deck>> {
  @override
  Future<List<Deck>> build() async {
    final store = await ref.watch(collectionStoreProvider.future);
    if (store.view.isPristine && store.attachedTo == null) {
      final sync = await ref.read(syncSettingsProvider.future);
      if (!sync.enabled) await store.dispatchAll(_seedOps());
    }
    final subscription = store.changes.listen(
      (_) => state = AsyncData(store.view.decks),
    );
    ref.onDispose(subscription.cancel);
    return store.view.decks;
  }

  /// Sync-enabled replicas seed only after the first pull came back empty;
  /// seed ids are deterministic, so racing devices still converge to one copy.
  Future<void> seedIfEmpty() async {
    final store = await _store();
    if (!store.view.isPristine) return;
    await store.dispatchAll(_seedOps());
    ref.read(syncServiceProvider.notifier).schedule();
  }

  Future<Deck> createDeck(String name) async {
    final deckId = _newId();
    final store = await _dispatch(
      DeckCreated(id: _newId(), issuedAt: _now(), deckId: deckId, name: name),
    );
    return store.view.decks.firstWhere((d) => d.id == deckId);
  }

  Future<Flashcard> addCard(String deckId, String front, String back) async {
    final cardId = _newId();
    final store = await _dispatch(
      CardAdded(
        id: _newId(),
        issuedAt: _now(),
        cardId: cardId,
        deckId: deckId,
        front: front,
        back: back,
      ),
    );
    return store.view.card(cardId)!;
  }

  Future<void> renameDeck(String deckId, String name) => _dispatch(
    DeckRenamed(id: _newId(), issuedAt: _now(), deckId: deckId, name: name),
  );

  Future<void> deleteDeck(String deckId) =>
      _dispatch(DeckDeleted(id: _newId(), issuedAt: _now(), deckId: deckId));

  Future<void> importCards(
    String deckId,
    List<({String front, String back})> cards,
  ) async {
    final store = await _store();
    await store.dispatchAll([
      for (final c in cards)
        CardAdded(
          id: _newId(),
          issuedAt: _now(),
          cardId: _newId(),
          deckId: deckId,
          front: c.front,
          back: c.back,
        ),
    ]);
    ref.read(syncServiceProvider.notifier).schedule();
  }

  /// Picks the least loaded study day in the FSRS fuzz window, never a day
  /// off, and records it on the op so every replica schedules the same day.
  Future<void> rateCard(Flashcard card, Rating rating) async {
    final now = _now();
    final id = _newId();
    final store = await _store();
    final scheduling = store.view.card(card.id)?.scheduling ?? card.scheduling;
    final due = ref
        .read(schedulerProvider)
        .balancedDue(
          scheduling,
          ReviewEntry(
            id: id,
            cardId: card.id,
            deckId: card.deckId,
            rating: rating,
            reviewedAt: now,
          ),
          loadOf: _reviewLoad(store.view, excluding: card.id),
        );
    await _dispatch(
      CardReviewed(
        id: id,
        issuedAt: now,
        cardId: card.id,
        deckId: card.deckId,
        rating: rating,
        reviewedAt: now,
        due: due,
      ),
    );
  }

  Future<void> savePreferences(StudyPreferences preferences) => _dispatch(
    PreferencesChanged(
      id: _newId(),
      issuedAt: _now(),
      preferences: preferences,
    ),
  );

  Future<void> _preferencesUpdate = Future.value();

  /// Applies [change] to the preferences as stored once every earlier update
  /// has landed, so rapid toggles never overwrite each other.
  Future<void> updatePreferences(
    StudyPreferences Function(StudyPreferences stored) change,
  ) {
    final update = _preferencesUpdate.then((_) async {
      final store = await _store();
      await savePreferences(change(store.view.preferences));
    });
    _preferencesUpdate = update.catchError((Object _) {});
    return update;
  }

  Future<void> postponeCards(Map<String, DateTime> dueByCard) async {
    if (dueByCard.isEmpty) return;
    final store = await _store();
    final now = _now();
    await store.dispatchAll([
      for (final MapEntry(key: cardId, value: due) in dueByCard.entries)
        CardPostponed(id: _newId(), issuedAt: now, cardId: cardId, due: due),
    ]);
    ref.read(syncServiceProvider.notifier).schedule();
  }

  double Function(DateTime due) _reviewLoad(
    Collection view, {
    required String excluding,
  }) {
    final preferences = view.preferences;
    final load = <DateTime, int>{};
    for (final deck in view.decks) {
      for (final c in deck.cards) {
        if (c.id == excluding || c.scheduling.state != fsrs.State.review) {
          continue;
        }
        load.update(studyDayOf(c.due), (n) => n + 1, ifAbsent: () => 1);
      }
    }
    return (due) {
      final day = studyDayOf(due);
      return preferences.isDayOff(day)
          ? double.infinity
          : (load[day] ?? 0).toDouble();
    };
  }

  Future<void> updateCard(Flashcard card, String front, String back) =>
      _dispatch(
        CardEdited(
          id: _newId(),
          issuedAt: _now(),
          cardId: card.id,
          front: front,
          back: back,
        ),
      );

  Future<void> deleteCard(Flashcard card) =>
      _dispatch(CardRemoved(id: _newId(), issuedAt: _now(), cardId: card.id));

  Future<CollectionStore> _dispatch(Op op) async {
    final store = await _store();
    await store.dispatch(op);
    ref.read(syncServiceProvider.notifier).schedule();
    return store;
  }

  Future<CollectionStore> _store() => ref.read(collectionStoreProvider.future);

  List<Op> _seedOps() => seedOps(_now(), _newId);

  DateTime _now() => ref.read(clockProvider)();

  String _newId() => ref.read(newIdProvider)();
}
