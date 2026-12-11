import 'package:anki_core/anki_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fsrs/fsrs.dart' as fsrs;
import 'package:poormans_anki/state/providers.dart';
import 'package:poormans_anki/state/study_day.dart';

import '../features/test_harness.dart';

void main() {
  late DateTime clock;

  Future<ProviderContainer> graduatedCard() async {
    clock = testNow;
    final container = ProviderContainer(
      overrides: [
        fileStoreProvider.overrideWithValue(
          await storeWith([
            deck('d1', 'D', [card('c1', 'd1', 'f', 'b')]),
          ]),
        ),
        clockProvider.overrideWithValue(() => clock),
      ],
    );
    addTearDown(container.dispose);
    final notifier = container.read(decksProvider.notifier);
    await container.read(decksProvider.future);
    for (final days in [0, 1, 4]) {
      clock = testNow.add(Duration(days: days));
      await notifier.rateCard(
        container.read(allCardsProvider).single,
        Rating.good,
      );
    }
    clock = testNow.add(const Duration(days: 20));
    return container;
  }

  Flashcard only(ProviderContainer c) => c.read(allCardsProvider).single;

  test('a review lands on a balanced day that is not a day off', () async {
    final container = await graduatedCard();
    final notifier = container.read(decksProvider.notifier);
    expect(only(container).scheduling.state, fsrs.State.review);

    final store = await container.read(collectionStoreProvider.future);
    final scheduling = only(container).scheduling;
    DateTime plannedDay(int probe) => studyDayOf(
      CardScheduler().balancedDue(
        scheduling,
        ReviewEntry(
          id: 'probe$probe',
          cardId: 'c1',
          deckId: 'd1',
          rating: Rating.good,
          reviewedAt: clock,
        ),
        loadOf: (_) => 0,
      )!,
    );
    final plannedDays = {for (var i = 0; i < 40; i++) plannedDay(i)};
    expect(plannedDays.length, greaterThan(1));
    final allButOne = [for (final day in plannedDays.skip(1)) DayOffSpan(day)];
    await notifier.savePreferences(
      const StudyPreferences().copyWith(plannedDaysOff: allButOne),
    );

    await notifier.rateCard(only(container), Rating.good);
    expect(studyDayOf(only(container).due), plannedDays.first);
    final op = (await store.pending(100)).whereType<CardReviewed>().last;
    expect(op.due, only(container).due);
  });

  test('postponed cards leave today and come back on their day', () async {
    final container = await graduatedCard();
    clock = only(container).due.add(const Duration(days: 30));
    container.read(nowProvider.notifier).refresh();
    expect(container.read(studyQueueProvider).cards, hasLength(1));

    final later = clock.add(const Duration(days: 3));
    await container.read(decksProvider.notifier).postponeCards({'c1': later});
    expect(container.read(studyQueueProvider).cards, isEmpty);
    expect(only(container).due, later);
  });
}
