import 'dart:math' as math;

import 'package:anki_core/anki_core.dart';
import 'package:fsrs/fsrs.dart' as fsrs;

import 'study_day.dart';

/// - **Budget**: at most `reviewBudget` review cards per study day; the rest
///   wait in [backlog] instead of all showing as due.
/// - **Priority**: recoverable cards (retrievability ≥ [recoverableFloor])
///   weakest first, then likely-forgotten cards strongest first.
/// - **New cards**: throttled to [throttledNewCardsPerDay] while the backlog
///   holds at least [backlogThrottle] cards.
class StudyQueue {
  const StudyQueue({
    required this.cards,
    required this.backlog,
    required this.reviewsLeft,
    required this.newCardsLeft,
    required this.backlogClearDays,
    this.isDayOff = false,
  });

  factory StudyQueue.plan({
    required Iterable<Flashcard> cards,
    required List<ReviewEntry> reviews,
    required StudyPreferences preferences,
    required CardScheduler scheduler,
    required DateTime now,
    bool studyOnDayOff = false,
  }) {
    final dayEnd = studyDayEnd(now);
    final dayStart = dayEnd.subtract(const Duration(days: 1));
    final horizon = now.add(learnAheadWindow);
    final firstReviewAt = <String, DateTime>{};
    final reviewedToday = <String>{};
    for (final r in reviews) {
      final first = firstReviewAt.putIfAbsent(r.cardId, () => r.reviewedAt);
      final today =
          !r.reviewedAt.isBefore(dayStart) && r.reviewedAt.isBefore(dayEnd);
      if (today && first.isBefore(dayStart)) reviewedToday.add(r.cardId);
    }
    final introducedToday = firstReviewAt.values
        .where((t) => !t.isBefore(dayStart) && t.isBefore(dayEnd))
        .length;

    final learningNow = <Flashcard>[];
    final learningAhead = <Flashcard>[];
    final dueReviews = <Flashcard>[];
    final unseen = <Flashcard>[];
    var upcomingWeek = 0;
    final weekEnd = dayEnd.add(const Duration(days: 7));
    for (final c in cards) {
      final state = c.scheduling.state;
      if (c.scheduling.lastReview == null) {
        unseen.add(c);
      } else if (state != fsrs.State.review) {
        if (!c.due.isAfter(now)) {
          learningNow.add(c);
        } else if (!c.due.isAfter(horizon)) {
          learningAhead.add(c);
        }
      } else if (c.due.isBefore(dayEnd)) {
        dueReviews.add(c);
      } else if (c.due.isBefore(weekEnd)) {
        upcomingWeek++;
      }
    }

    final recall = {
      for (final c in dueReviews)
        c.id: scheduler.retrievability(c.scheduling, now),
    };
    int byPriority(Flashcard a, Flashcard b) {
      final ra = recall[a.id]!;
      final rb = recall[b.id]!;
      final recoverableA = ra >= recoverableFloor;
      final recoverableB = rb >= recoverableFloor;
      if (recoverableA != recoverableB) return recoverableA ? -1 : 1;
      final byRecall = recoverableA ? ra.compareTo(rb) : rb.compareTo(ra);
      return byRecall != 0 ? byRecall : a.id.compareTo(b.id);
    }

    dueReviews.sort(byPriority);
    final reviewsLeft = math.max(
      0,
      preferences.reviewBudget - reviewedToday.length,
    );
    final today = dueReviews.take(reviewsLeft).toList();
    final backlog = dueReviews.skip(reviewsLeft).toList();

    final newPerDay = backlog.length >= backlogThrottle
        ? math.min(throttledNewCardsPerDay, preferences.newCardsPerDay)
        : preferences.newCardsPerDay;
    final newCardsLeft = math.max(0, newPerDay - introducedToday);
    unseen.sort((a, b) {
      final byCreated = a.createdAt.compareTo(b.createdAt);
      return byCreated != 0 ? byCreated : a.id.compareTo(b.id);
    });

    int byDue(Flashcard a, Flashcard b) => a.due.compareTo(b.due);
    final studyDay = studyDayOf(now);
    final studyDaysNextWeek = [
      for (var i = 1; i <= 7; i++)
        DateTime(studyDay.year, studyDay.month, studyDay.day + i),
    ].where((d) => !preferences.isDayOff(d)).length;
    final spare =
        (preferences.reviewBudget * studyDaysNextWeek - upcomingWeek) / 7;
    final resting = preferences.isDayOff(studyDay) && !studyOnDayOff;
    return StudyQueue(
      cards: resting
          ? const []
          : [
              ...learningNow..sort(byDue),
              ...today,
              ...unseen.take(newCardsLeft),
              ...learningAhead..sort(byDue),
            ],
      backlog: backlog,
      reviewsLeft: resting ? 0 : reviewsLeft - today.length,
      newCardsLeft: resting ? 0 : newCardsLeft,
      isDayOff: resting,
      backlogClearDays: backlog.isEmpty
          ? 0
          : spare <= 0
          ? null
          : (backlog.length / spare).ceil(),
    );
  }

  static const empty = StudyQueue(
    cards: [],
    backlog: [],
    reviewsLeft: 0,
    newCardsLeft: 0,
    backlogClearDays: 0,
  );

  static const recoverableFloor = 0.5;
  static const backlogThrottle = 50;
  static const throttledNewCardsPerDay = 3;
  static const learnAheadWindow = Duration(minutes: 20);

  /// Today's session in study order.
  final List<Flashcard> cards;

  /// Today is a day off and the user has not chosen to study anyway; [cards]
  /// is empty and due cards wait for the next study day.
  final bool isDayOff;

  /// Review cards due today beyond the budget, in priority order.
  final List<Flashcard> backlog;
  final int reviewsLeft;
  final int newCardsLeft;

  /// Days to clear [backlog] at the budget, net of the next week's average
  /// load; null when the budget cannot keep up.
  final int? backlogClearDays;
}
