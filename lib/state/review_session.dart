import 'dart:async';

import 'package:anki_core/anki_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers.dart';

class PendingRating {
  const PendingRating(this.card, this.rating);

  final Flashcard card;
  final Rating rating;
}

class ReviewSession {
  const ReviewSession({this.startedAt, this.ratings = const [], this.pending});

  /// Set by the first rating, not by opening the review.
  final DateTime? startedAt;

  /// Every rating of the session in order, [pending] included.
  final List<PendingRating> ratings;
  final PendingRating? pending;

  int get reviewedCount => {for (final r in ratings) r.card.id}.length;

  /// Cards whose first rating in this session was not Again.
  int get firstTryRemembered {
    final firstByCard = <String, Rating>{};
    for (final r in ratings) {
      firstByCard.putIfAbsent(r.card.id, () => r.rating);
    }
    return firstByCard.values.where((r) => r != Rating.again).length;
  }

  ReviewSession withPending(
    PendingRating? pending,
    List<PendingRating> ratings,
  ) => ReviewSession(startedAt: startedAt, ratings: ratings, pending: pending);
}

/// - **Undo**: a rating is held for [undoWindow] before it is dispatched, so
///   Undo cancels it instead of needing an inverse op the sync log lacks.
/// - **Commit**: the next rating, [commit], or the timer flushes the pending one.
class ReviewSessionNotifier extends Notifier<ReviewSession> {
  static const undoWindow = Duration(seconds: 5);

  Timer? _timer;

  @override
  ReviewSession build() {
    ref.onDispose(() => _timer?.cancel());
    return const ReviewSession();
  }

  Future<void> rate(Flashcard card, Rating rating) async {
    final previous = state.pending;
    final rated = PendingRating(card, rating);
    state = ReviewSession(
      startedAt: state.startedAt ?? ref.read(clockProvider)(),
      ratings: [...state.ratings, rated],
      pending: rated,
    );
    _timer?.cancel();
    _timer = Timer(undoWindow, commit);
    if (previous != null) await _dispatch(previous);
  }

  void undo() {
    final pending = state.pending;
    if (pending == null) return;
    _timer?.cancel();
    state = state.withPending(null, [
      ...state.ratings.take(state.ratings.length - 1),
    ]);
  }

  Future<void> commit() async {
    _timer?.cancel();
    final pending = state.pending;
    if (pending == null) return;
    state = state.withPending(null, state.ratings);
    await _dispatch(pending);
  }

  /// Flushes any pending rating and forgets the session's history.
  Future<void> restart() async {
    await commit();
    state = const ReviewSession();
  }

  Future<void> _dispatch(PendingRating rated) =>
      ref.read(decksProvider.notifier).rateCard(rated.card, rated.rating);
}

final reviewSessionProvider =
    NotifierProvider<ReviewSessionNotifier, ReviewSession>(
      ReviewSessionNotifier.new,
    );

/// Time to the next due date after each rating, as the scheduler would set
/// it without fuzz.
Map<Rating, Duration> nextIntervals(Flashcard card, DateTime now) => {
  for (final rating in Rating.values)
    rating: CardScheduler(fuzz: false)
        .review(
          card.scheduling,
          ReviewEntry(
            id: 'preview',
            cardId: card.id,
            deckId: card.deckId,
            rating: rating,
            reviewedAt: now,
          ),
        )
        .due
        .difference(now),
};

/// `<10m`, `12m`, `3h`, `4d`, `2mo`, `1.2y`.
String intervalLabel(Duration interval) {
  final minutes = interval.inMinutes;
  if (minutes < 10) return '<10m';
  if (minutes < 60) return '${minutes}m';
  final hours = interval.inHours;
  if (hours < 24) return '${hours}h';
  final days = (interval.inHours / 24).round();
  if (days < 31) return '${days}d';
  if (days < 365) return '${(days / 30).round()}mo';
  return '${(days / 365).toStringAsFixed(1)}y';
}
