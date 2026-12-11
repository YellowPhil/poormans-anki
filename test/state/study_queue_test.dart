import 'package:anki_core/anki_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fsrs/fsrs.dart' as fsrs;
import 'package:poormans_anki/state/catch_up.dart';
import 'package:poormans_anki/state/study_day.dart';
import 'package:poormans_anki/state/study_queue.dart';

final now = DateTime(2026, 12, 11, 12).toUtc();

Flashcard reviewCard(
  String id, {
  required int daysOverdue,
  double stability = 10,
  int daysSinceReview = 10,
}) => Flashcard(
  id: id,
  deckId: 'd1',
  front: id,
  back: '',
  createdAt: now.subtract(const Duration(days: 200)),
  updatedAt: now,
  scheduling: fsrs.Card(
    cardId: 1,
    state: fsrs.State.review,
    stability: stability,
    difficulty: 5,
    due: now.subtract(Duration(days: daysOverdue)),
    lastReview: now.subtract(Duration(days: daysSinceReview)),
  ),
);

Flashcard unseenCard(String id, int minutes) => Flashcard(
  id: id,
  deckId: 'd1',
  front: id,
  back: '',
  createdAt: now.subtract(Duration(minutes: minutes)),
  updatedAt: now,
  scheduling: fsrs.Card(
    cardId: 1,
    due: now.subtract(Duration(minutes: minutes)),
  ),
);

ReviewEntry review(String cardId, DateTime at) => ReviewEntry(
  id: '$cardId@$at',
  cardId: cardId,
  deckId: 'd1',
  rating: Rating.good,
  reviewedAt: at,
);

StudyQueue plan(
  List<Flashcard> cards, {
  List<ReviewEntry> reviews = const [],
  StudyPreferences preferences = const StudyPreferences(reviewBudget: 3),
  bool studyOnDayOff = false,
}) => StudyQueue.plan(
  cards: cards,
  reviews: reviews,
  preferences: preferences,
  scheduler: CardScheduler(),
  now: now,
  studyOnDayOff: studyOnDayOff,
);

DateTime dayAfterToday(int offset) {
  final today = studyDayOf(now);
  return DateTime(today.year, today.month, today.day + offset);
}

void main() {
  group('study queue', () {
    test('caps reviews at the budget and keeps the rest as backlog', () {
      final queue = plan([
        for (var i = 0; i < 5; i++) reviewCard('r$i', daysOverdue: i),
      ]);
      expect(queue.cards, hasLength(3));
      expect(queue.backlog, hasLength(2));
      expect(queue.reviewsLeft, 0);
    });

    test('reviews done today use up the budget', () {
      final dayStart = studyDayEnd(now).subtract(const Duration(days: 1));
      final queue = plan(
        [for (var i = 0; i < 3; i++) reviewCard('r$i', daysOverdue: 1)],
        reviews: [
          review('done', dayStart.subtract(const Duration(days: 5))),
          review('done', dayStart.add(const Duration(hours: 1))),
        ],
      );
      expect(queue.cards, hasLength(2));
      expect(queue.backlog, hasLength(1));
    });

    test('recoverable cards come weakest first, forgotten ones last', () {
      final queue = plan([
        reviewCard('fresh', daysOverdue: 0, daysSinceReview: 10),
        reviewCard('slipping', daysOverdue: 20, daysSinceReview: 30),
        reviewCard(
          'forgotten',
          daysOverdue: 300,
          stability: 2,
          daysSinceReview: 300,
        ),
      ], preferences: const StudyPreferences(reviewBudget: 10));
      expect(queue.cards.map((c) => c.id), ['slipping', 'fresh', 'forgotten']);
    });

    test('throttles new cards while the backlog is large', () {
      final reviews = [
        for (var i = 0; i < StudyQueue.backlogThrottle + 1; i++)
          reviewCard('r$i', daysOverdue: 1),
      ];
      final unseen = [for (var i = 0; i < 10; i++) unseenCard('n$i', 10 - i)];
      final throttled = plan([
        ...reviews,
        ...unseen,
      ], preferences: const StudyPreferences(reviewBudget: 1));
      expect(throttled.newCardsLeft, StudyQueue.throttledNewCardsPerDay);
      expect(
        throttled.cards.where((c) => c.id.startsWith('n')).map((c) => c.id),
        ['n0', 'n1', 'n2'],
      );

      final calm = plan(
        unseen,
        preferences: const StudyPreferences(newCardsPerDay: 6),
      );
      expect(calm.newCardsLeft, 6);
    });

    test('estimates clearing time and flags a budget that cannot keep up', () {
      final backlog = [
        for (var i = 0; i < 7; i++) reviewCard('r$i', daysOverdue: 2),
      ];
      expect(plan(backlog).backlogClearDays, 2);
      final upcoming = [
        for (var i = 0; i < 21; i++) reviewCard('u$i', daysOverdue: -3),
      ];
      expect(plan([...backlog, ...upcoming]).backlogClearDays, isNull);
    });
  });

  group('days off', () {
    final cards = [reviewCard('r0', daysOverdue: 1), unseenCard('n0', 5)];

    test('a weekly day off asks nothing, reviews or new cards', () {
      final queue = plan(
        cards,
        preferences: StudyPreferences(weeklyDaysOff: {studyDayOf(now).weekday}),
      );
      expect(queue.isDayOff, isTrue);
      expect(queue.cards, isEmpty);
      expect(queue.newCardsLeft, 0);
    });

    test('a planned span covering today asks nothing', () {
      final queue = plan(
        cards,
        preferences: StudyPreferences(
          plannedDaysOff: [DayOffSpan(dayAfterToday(-1), dayAfterToday(2))],
        ),
      );
      expect(queue.isDayOff, isTrue);
      expect(queue.cards, isEmpty);
    });

    test('study anyway restores the session on a day off', () {
      final queue = plan(
        cards,
        preferences: StudyPreferences(weeklyDaysOff: {studyDayOf(now).weekday}),
        studyOnDayOff: true,
      );
      expect(queue.isDayOff, isFalse);
      expect(queue.cards.map((c) => c.id), ['r0', 'n0']);
    });

    test('a day off elsewhere in the week leaves today alone', () {
      final queue = plan(
        cards,
        preferences: StudyPreferences(
          weeklyDaysOff: {dayAfterToday(1).weekday},
        ),
      );
      expect(queue.isDayOff, isFalse);
      expect(queue.cards, hasLength(2));
    });

    test('cards due on a day off fill the next study day first', () {
      final dueTomorrow = [
        for (var i = 0; i < 2; i++)
          reviewCard('t$i', daysOverdue: -1, daysSinceReview: 5),
      ];
      final backlog = [reviewCard('b0', daysOverdue: 3)];
      final catchUp = CatchUpPlan.spread(
        backlog: backlog,
        cards: [...backlog, ...dueTomorrow],
        preferences: StudyPreferences(
          reviewBudget: 2,
          weeklyDaysOff: {dayAfterToday(1).weekday},
        ),
        scheduler: CardScheduler(),
        now: now,
      );
      expect(studyDaysBetween(now, catchUp.dueByCard['b0']!), 3);
    });
  });

  group('catch-up plan', () {
    test('fills spare budget day by day, skipping days off', () {
      final backlog = [
        for (var i = 0; i < 5; i++) reviewCard('b$i', daysOverdue: 3),
      ];
      final tomorrow = studyDayOf(now).add(const Duration(days: 1));
      final catchUp = CatchUpPlan.spread(
        backlog: backlog,
        cards: backlog,
        preferences: StudyPreferences(
          reviewBudget: 2,
          plannedDaysOff: [DayOffSpan(tomorrow)],
        ),
        scheduler: CardScheduler(),
        now: now,
      );
      final days = {
        for (final due in catchUp.dueByCard.values) studyDaysBetween(now, due),
      };
      expect(catchUp.dueByCard, hasLength(5));
      expect(days, {2, 3, 4});
      expect(catchUp.days, 4);
      expect(catchUp.unplaced, 0);
    });

    test('weekly days off are skipped when spreading', () {
      final backlog = [
        for (var i = 0; i < 4; i++) reviewCard('b$i', daysOverdue: 3),
      ];
      final catchUp = CatchUpPlan.spread(
        backlog: backlog,
        cards: backlog,
        preferences: StudyPreferences(
          reviewBudget: 1,
          weeklyDaysOff: {dayAfterToday(1).weekday, dayAfterToday(3).weekday},
        ),
        scheduler: CardScheduler(),
        now: now,
      );
      final days = {
        for (final due in catchUp.dueByCard.values) studyDaysBetween(now, due),
      };
      expect(days, {2, 4, 5, 6});
    });

    test('cards that can wait longest get the latest days', () {
      final urgent = reviewCard('urgent', daysOverdue: 5, stability: 3);
      final steady = reviewCard('steady', daysOverdue: 5, stability: 300);
      final catchUp = CatchUpPlan.spread(
        backlog: [steady, urgent],
        cards: [steady, urgent],
        preferences: const StudyPreferences(reviewBudget: 1),
        scheduler: CardScheduler(),
        now: now,
      );
      expect(
        catchUp.dueByCard['urgent']!.isBefore(catchUp.dueByCard['steady']!),
        isTrue,
      );
    });
  });
}
