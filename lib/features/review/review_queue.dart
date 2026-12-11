import 'package:anki_core/anki_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/providers.dart';
import '../../state/review_session.dart';
import '../../state/study_day.dart';
import '../../widgets/chrome.dart';

/// [done] counts distinct cards rated this session, so a card rated Again
/// that comes back is counted once in [total].
class ReviewQueue {
  const ReviewQueue({
    required this.due,
    required this.done,
    required this.total,
  });

  final List<Flashcard> due;
  final int done;
  final int total;

  Flashcard? get current => due.firstOrNull;

  double get progress => total == 0 ? 1 : done / total;
}

/// The pending rating's card is left out: it is rated, only not yet saved.
final reviewQueueProvider = Provider.family<ReviewQueue, String?>((
  ref,
  deckId,
) {
  final session = ref.watch(reviewSessionProvider);
  final pendingId = session.pending?.card.id;
  final due = [
    for (final c in ref.watch(studyQueueProvider).cards)
      if ((deckId == null || c.deckId == deckId) && c.id != pendingId) c,
  ];
  final ratedIds = {
    for (final r in session.ratings)
      if (deckId == null || r.card.deckId == deckId) r.card.id,
  };
  return ReviewQueue(
    due: due,
    done: ratedIds.length,
    total: {...ratedIds, for (final c in due) c.id}.length,
  );
});

/// A session left open overnight starts over on the next study day.
void restartStaleSession(WidgetRef ref) {
  final session = ref.read(reviewSessionProvider);
  final startedAt = session.startedAt;
  if (startedAt == null || session.pending != null) return;
  if (studyDayOf(startedAt) == studyDayOf(ref.read(nowProvider))) return;
  WidgetsBinding.instance.addPostFrameCallback(
    (_) => ref.read(reviewSessionProvider.notifier).restart(),
  );
}

String ratingLabel(Rating rating) => switch (rating) {
  Rating.again => 'Again',
  Rating.hard => 'Hard',
  Rating.good => 'Good',
  Rating.easy => 'Easy',
};

String pendingMessage(PendingRating pending, DateTime now) {
  final interval = nextIntervals(pending.card, now)[pending.rating]!;
  return '${ratingLabel(pending.rating)} · returns in ${intervalLabel(interval)}';
}

Future<void> confirmRemoveCard(
  BuildContext context,
  WidgetRef ref,
  Flashcard card,
) async {
  final confirmed = await confirmDestructive(
    context,
    title: 'Remove card?',
    body: 'The card and its review history leave this deck on every device.',
    action: 'Remove',
    confirmKey: const Key('confirm-remove'),
  );
  if (confirmed) await ref.read(decksProvider.notifier).deleteCard(card);
}
