import 'package:anki_core/anki_core.dart';
import 'package:fsrs/fsrs.dart' as fsrs;
import 'package:test/test.dart';

import 'fixtures.dart';

CardPostponed postponed(String cardId, DateTime due, {required int minutes}) =>
    CardPostponed(
      id: nextId(),
      issuedAt: at(minutes),
      cardId: cardId,
      due: due,
    );

PreferencesChanged preferencesChanged(int budget, {required int minutes}) =>
    PreferencesChanged(
      id: nextId(),
      issuedAt: at(minutes),
      preferences: StudyPreferences(reviewBudget: budget),
    );

/// A card in review state after two good reviews a day apart.
List<Op> graduated() => [
  deckCreated('d1'),
  cardAdded('c1', 'd1'),
  reviewed('c1', minutes: 1),
  reviewed('c1', minutes: 24 * 60),
];

void main() {
  final later = DateTime.utc(2026, 12, 1, 4);
  final latest = DateTime.utc(2026, 12, 20, 4);

  group('postponement', () {
    test('moves a review card until its next review', () {
      final c = reduce([...graduated(), postponed('c1', later, minutes: 3000)]);
      expect(c.card('c1')!.scheduling.state, fsrs.State.review);
      expect(c.card('c1')!.due, later);

      c.apply(reviewed('c1', minutes: 4000));
      expect(c.card('c1')!.due, isNot(later));
    });

    test('latest issue wins in any delivery order', () {
      final first = postponed('c1', later, minutes: 3000);
      final second = postponed('c1', latest, minutes: 3001);
      for (final order in [
        [first, second],
        [second, first],
      ]) {
        final c = reduce([...graduated(), ...order, ...order]);
        expect(c.card('c1')!.due, latest);
      }
    });

    test('survives snapshot round-trip and export', () {
      final c = reduce([...graduated(), postponed('c1', later, minutes: 3000)]);
      final restored = Collection.fromJson(
        c.toJson(),
        scheduler: CardScheduler(),
      );
      expect(restored.card('c1')!.due, later);
      expect(fingerprint(reduce(c.export(nextId))), fingerprint(c));
    });

    test('leaves learning cards alone', () {
      final c = reduce([
        deckCreated('d1'),
        cardAdded('c1', 'd1'),
        postponed('c1', later, minutes: 3),
      ]);
      expect(c.card('c1')!.due, isNot(later));
    });
  });

  group('preferences', () {
    test('default until changed, then latest issue wins', () {
      final c = reduce([deckCreated('d1')]);
      expect(c.preferences.reviewBudget, StudyPreferences.defaultReviewBudget);

      final older = preferencesChanged(20, minutes: 1);
      final newer = preferencesChanged(80, minutes: 2);
      c
        ..apply(newer)
        ..apply(older);
      expect(c.preferences.reviewBudget, 80);
      expect(reduce(c.export(nextId)).preferences.reviewBudget, 80);
      expect(Collection.fromJson(c.toJson()).preferences.reviewBudget, 80);
    });

    test('ignores malformed values', () {
      final p = StudyPreferences.fromJson({
        'reviewBudget': -3,
        'newCardsPerDay': 0,
        'daysOff': ['2026-12-24', 'tomorrow', 7],
      });
      expect(p.reviewBudget, StudyPreferences.defaultReviewBudget);
      expect(p.newCardsPerDay, 0);
      expect(p.plannedDaysOff, [DayOffSpan(DateTime(2026, 12, 24))]);
      expect(p.isDayOff(DateTime(2026, 12, 24)), isTrue);
    });

    test('weekly and planned days off round-trip through JSON', () {
      final p = const StudyPreferences().copyWith(
        weeklyDaysOff: {DateTime.sunday, DateTime.saturday},
        plannedDaysOff: [
          DayOffSpan(DateTime(2026, 12, 24), DateTime(2027, 1, 2)),
        ],
      );
      final json = p.toJson();
      expect(json['weeklyDaysOff'], [6, 7]);
      expect(json['plannedDaysOff'], [
        {'from': '2026-12-24', 'to': '2027-01-02'},
      ]);
      expect((json['daysOff'] as List).length, 10);
      final back = StudyPreferences.fromJson(json);
      expect(back.weeklyDaysOff, {6, 7});
      expect(back.plannedDaysOff, p.plannedDaysOff);
      expect(back.toJson(), json);
    });

    test('planned spans prefer the span list over legacy dates', () {
      final p = StudyPreferences.fromJson({
        'plannedDaysOff': [
          {'from': '2026-12-24', 'to': '2026-12-26'},
          {'from': '2026-12-27'},
          {'from': '2026-12-30', 'to': '2026-12-29'},
          {'from': 'soon'},
        ],
        'daysOff': ['2026-01-01'],
      });
      expect(p.plannedDaysOff, [
        DayOffSpan(DateTime(2026, 12, 24), DateTime(2026, 12, 27)),
      ]);
      expect(p.isDayOff(DateTime(2026, 1, 1)), isFalse);
    });

    test('overlapping and touching spans merge', () {
      final merged = StudyPreferences.mergeSpans([
        DayOffSpan(DateTime(2027, 3, 5), DateTime(2027, 3, 9)),
        DayOffSpan(DateTime(2027, 3, 1), DateTime(2027, 3, 4)),
        DayOffSpan(DateTime(2027, 3, 7)),
        DayOffSpan(DateTime(2027, 3, 20)),
      ]);
      expect(merged, [
        DayOffSpan(DateTime(2027, 3, 1), DateTime(2027, 3, 9)),
        DayOffSpan(DateTime(2027, 3, 20)),
      ]);
      expect(
        () => DayOffSpan(DateTime(2027, 3, 2), DateTime(2027, 3, 1)),
        throwsArgumentError,
      );
    });

    test('a week of only days off is dropped', () {
      final p = StudyPreferences.fromJson({
        'weeklyDaysOff': [1, 2, 3, 4, 5, 6, 7, 9],
      });
      expect(p.weeklyDaysOff, isEmpty);
    });

    test('studyDayFrom skips weekly and planned days off', () {
      final p = const StudyPreferences().copyWith(
        weeklyDaysOff: {DateTime.saturday, DateTime.sunday},
        plannedDaysOff: [DayOffSpan(DateTime(2026, 12, 14))],
      );
      expect(p.studyDayFrom(DateTime(2026, 12, 11)), DateTime(2026, 12, 11));
      expect(p.studyDayFrom(DateTime(2026, 12, 12)), DateTime(2026, 12, 15));
    });

    test('round-trips through op JSON', () {
      final op = PreferencesChanged(
        id: 'p',
        issuedAt: t0,
        preferences: StudyPreferences(
          reviewBudget: 30,
          newCardsPerDay: 4,
          weeklyDaysOff: const {DateTime.sunday},
          plannedDaysOff: [
            DayOffSpan(DateTime(2026, 12, 31)),
            DayOffSpan(DateTime(2026, 12, 24)),
          ],
        ),
      );
      expect(Op.fromJson(op.toJson()).toJson(), op.toJson());
    });
  });

  group('load balancing', () {
    final scheduler = CardScheduler();
    final card = reduce(graduated()).card('c1')!.scheduling;
    ReviewEntry entry(String id) => ReviewEntry(
      id: id,
      cardId: 'c1',
      deckId: 'd1',
      rating: Rating.good,
      reviewedAt: t0.add(const Duration(days: 30)),
    );

    test('picks the lightest day inside the fuzz window', () {
      final review = entry('r1');
      final (shortest, longest) = CardScheduler.fuzzRange(
        scheduler
            .balancedDue(card, review, loadOf: (_) => 0)!
            .difference(review.reviewedAt)
            .inDays,
      );
      expect(longest, greaterThan(shortest));
      final quiet = review.reviewedAt.add(Duration(days: longest));
      final due = scheduler.balancedDue(
        card,
        review,
        loadOf: (d) => d == quiet ? 1 : 5,
      );
      expect(due, quiet);
    });

    test('skips days off and records the choice on the review', () {
      final review = entry('r2');
      final due = scheduler.balancedDue(
        card,
        review,
        loadOf: (_) => double.infinity,
      );
      expect(due, isNull);

      final balanced = scheduler.balancedDue(card, review, loadOf: (_) => 0)!;
      final folded = scheduler.review(
        card,
        ReviewEntry(
          id: review.id,
          cardId: 'c1',
          deckId: 'd1',
          rating: Rating.good,
          reviewedAt: review.reviewedAt,
          due: balanced,
        ),
      );
      expect(folded.due, balanced);
    });

    test('balanced due travels with the review op', () {
      final op = CardReviewed(
        id: 'r',
        issuedAt: t0,
        cardId: 'c1',
        deckId: 'd1',
        rating: Rating.good,
        reviewedAt: t0,
        due: later,
      );
      expect(Op.fromJson(op.toJson()).toJson(), op.toJson());
    });
  });

  test('recall deadline is where retrievability crosses the floor', () {
    final scheduler = CardScheduler();
    final card = reduce(graduated()).card('c1')!.scheduling;
    final deadline = scheduler.recallDeadline(card, 0.7)!;
    expect(scheduler.retrievability(card, deadline), greaterThanOrEqualTo(0.7));
    expect(
      scheduler.retrievability(card, deadline.add(const Duration(days: 1))),
      lessThan(0.7),
    );
  });
}
