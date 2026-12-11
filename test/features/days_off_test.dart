import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poormans_anki/features/study_plan/days_off.dart';
import 'package:poormans_anki/features/today/today_view.dart';
import 'package:poormans_anki/state/providers.dart';
import 'package:poormans_anki/state/study_day.dart';

import 'test_harness.dart';

/// Every op gets its own timestamp, so last-writer-wins never ties.
DateTime Function() tickingClock() {
  var ticks = 0;
  return () => testNow.add(Duration(milliseconds: ticks++));
}

void main() {
  group('typed dates', () {
    final today = DateTime(2026, 12, 11);

    test('accepts ISO, named and numeric dates', () {
      expect(parseTypedDate('2027-02-14', today), DateTime(2027, 2, 14));
      expect(parseTypedDate('14 Feb 2027', today), DateTime(2027, 2, 14));
      expect(parseTypedDate('14 february', today), DateTime(2027, 2, 14));
      expect(parseTypedDate('24 Dec', today), DateTime(2026, 12, 24));
      expect(parseTypedDate('14.02.2027', today), DateTime(2027, 2, 14));
      expect(parseTypedDate('14/02', today), DateTime(2027, 2, 14));
    });

    test('rejects text that is not a date', () {
      expect(parseTypedDate('', today), isNull);
      expect(parseTypedDate('soon', today), isNull);
      expect(parseTypedDate('31 Feb 2027', today), isNull);
      expect(parseTypedDate('14 Foo 2027', today), isNull);
    });
  });

  group('editor', () {
    Future<ProviderContainer> pumpEditor(WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = await storeWith([deck('d1', 'Deck', const [])]);
      await tester.pumpWidget(
        harness(
          store,
          const SingleChildScrollView(child: DaysOffEditor(compact: false)),
          clock: tickingClock(),
        ),
      );
      await tester.pumpAndSettle();
      return ProviderScope.containerOf(
        tester.element(find.byType(DaysOffEditor)),
      );
    }

    testWidgets('weekday toggles save weekly days off', (tester) async {
      final container = await pumpEditor(tester);
      await tester.tap(find.byKey(const Key('weekday-off-6')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('weekday-off-7')));
      await tester.pumpAndSettle();

      expect(container.read(studyPreferencesProvider).weeklyDaysOff, {6, 7});
      expect(
        find.textContaining('No reviews on Saturday and Sunday.'),
        findsOneWidget,
      );
    });

    testWidgets('quick toggles in a row all land', (tester) async {
      final container = await pumpEditor(tester);
      await tester.tap(find.byKey(const Key('weekday-off-5')));
      await tester.tap(find.byKey(const Key('weekday-off-6')));
      await tester.tap(find.byKey(const Key('weekday-off-7')));
      await tester.pumpAndSettle();

      expect(container.read(studyPreferencesProvider).weeklyDaysOff, {5, 6, 7});
    });

    testWidgets('the last study day cannot be turned off', (tester) async {
      final container = await pumpEditor(tester);
      for (var day = 1; day <= 7; day++) {
        await tester.tap(find.byKey(Key('weekday-off-$day')));
        await tester.pumpAndSettle();
      }
      expect(container.read(studyPreferencesProvider).weeklyDaysOff, {
        1,
        2,
        3,
        4,
        5,
        6,
      });
    });

    testWidgets('typed From and To add a merged planned span', (tester) async {
      final container = await pumpEditor(tester);
      await tester.enterText(
        find.byKey(const Key('day-off-from')).last,
        '24 Dec 2026',
      );
      await tester.enterText(
        find.byKey(const Key('day-off-to')).last,
        '2 Jan 2027',
      );
      await tester.tap(find.byKey(const Key('day-off-add')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('day-off-from')).last,
        '3 Jan 2027',
      );
      await tester.tap(find.byKey(const Key('day-off-add')));
      await tester.pumpAndSettle();

      expect(container.read(studyPreferencesProvider).plannedDaysOff, [
        DayOffSpan(DateTime(2026, 12, 24), DateTime(2027, 1, 3)),
      ]);
      expect(find.text('24 Dec – 3 Jan'), findsOneWidget);
      expect(find.text('11 days'), findsOneWidget);

      await tester.tap(find.byKey(const Key('day-off-remove-2026-12-24')));
      await tester.pumpAndSettle();
      expect(container.read(studyPreferencesProvider).plannedDaysOff, isEmpty);
    });

    testWidgets('To before From is rejected', (tester) async {
      final container = await pumpEditor(tester);
      await tester.enterText(
        find.byKey(const Key('day-off-from')).last,
        '10 Oct 2026',
      );
      await tester.enterText(
        find.byKey(const Key('day-off-to')).last,
        '1 Oct 2026',
      );
      await tester.tap(find.byKey(const Key('day-off-add')));
      await tester.pumpAndSettle();

      expect(find.text('“To” is before “From”.'), findsOneWidget);
      expect(container.read(studyPreferencesProvider).plannedDaysOff, isEmpty);
    });
  });

  testWidgets('Today says it is a day off and offers Study anyway', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = await storeWith([
      deck('d1', 'Deck', [card('c1', 'd1', 'front', 'back')]),
    ]);
    await tester.pumpWidget(
      harness(store, const TodayView(compact: false), clock: tickingClock()),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(TodayView)),
    );
    await container
        .read(decksProvider.notifier)
        .savePreferences(
          const StudyPreferences().copyWith(
            weeklyDaysOff: {studyDayOf(testNow).weekday},
          ),
        );
    await tester.pumpAndSettle();

    expect(find.text('Day off'), findsOneWidget);
    expect(find.byKey(const Key('today-start-review')), findsNothing);

    await tester.tap(find.byKey(const Key('today-study-anyway')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('today-start-review')), findsOneWidget);
  });
}
