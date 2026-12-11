import 'dart:convert';

import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poormans_anki/features/study_plan/study_plan_view.dart';
import 'package:poormans_anki/features/today/today_view.dart';
import 'package:poormans_anki/state/navigation.dart';
import 'package:poormans_anki/state/providers.dart';
import 'package:poormans_anki/storage/memory_file_store.dart';

import 'test_harness.dart';

Future<MemoryFileStore> _reviewedStore(List<String> ids) async {
  final store = await storeWith([
    deck('d1', 'Deck', [for (final id in ids) card(id, 'd1', id, 'back')]),
  ]);
  await store.write(
    'reviews.jsonl',
    [
      for (final id in ids)
        for (final daysAgo in [60, 59])
          '${jsonEncode({'cardId': id, 'deckId': 'd1', 'rating': 3, 'reviewedAt': testNow.subtract(Duration(days: daysAgo)).toIso8601String()})}\n',
    ].join(),
  );
  return store;
}

void main() {
  final ids = [for (var i = 0; i < 4; i++) 'c$i'];

  void desktop(WidgetTester tester) {
    tester.view.physicalSize = const Size(1400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('lowering the budget previews and applies a catch-up plan', (
    tester,
  ) async {
    desktop(tester);
    final store = await _reviewedStore(ids);
    await tester.pumpWidget(harness(store, const StudyPlanView()));
    await tester.pumpAndSettle();
    expect(find.text('On track'), findsOneWidget);
    expect(find.byKey(const Key('plan-spread')), findsNothing);

    await tester.enterText(find.byKey(const Key('plan-review-budget')), '1');
    await tester.pumpAndSettle();
    expect(find.text('3 reviews behind'), findsOneWidget);
    expect(find.textContaining('Spread over 3 study days'), findsOneWidget);

    await tester.tap(find.byKey(const Key('plan-spread')));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(StudyPlanView)),
    );
    expect(container.read(studyPreferencesProvider).reviewBudget, 1);
    expect(container.read(studyQueueProvider).backlog, isEmpty);
    expect(find.text('On track'), findsOneWidget);
  });

  testWidgets('saving the budget alone keeps the backlog', (tester) async {
    desktop(tester);
    final store = await _reviewedStore(ids);
    await tester.pumpWidget(harness(store, const StudyPlanView()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('plan-review-budget')), '2');
    await tester.enterText(find.byKey(const Key('plan-new-cards')), '0');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('plan-save')));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(StudyPlanView)),
    );
    final saved = container.read(studyPreferencesProvider);
    expect(saved.reviewBudget, 2);
    expect(saved.newCardsPerDay, 0);
    expect(container.read(studyQueueProvider).backlog, hasLength(2));
  });

  testWidgets('Today shows the backlog and the phone sheet spreads it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = await _reviewedStore(ids);
    await tester.pumpWidget(harness(store, const TodayView(compact: true)));
    await tester.pumpAndSettle();
    expect(find.text('4 cards today'), findsOneWidget);
    expect(find.byKey(const Key('today-backlog')), findsNothing);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(TodayView)),
    );
    await container
        .read(decksProvider.notifier)
        .savePreferences(const StudyPreferences(reviewBudget: 1));
    await tester.pumpAndSettle();
    expect(find.text('1 card today'), findsOneWidget);

    await tester.tap(find.byKey(const Key('today-backlog')));
    await tester.pumpAndSettle();
    expect(find.text('Catch up on 3 reviews'), findsOneWidget);
    expect(find.byKey(const Key('catch-up-day-2')), findsOneWidget);

    await tester.tap(find.byKey(const Key('plan-spread')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('today-backlog')), findsNothing);
    expect(container.read(studyQueueProvider).backlog, isEmpty);
  });

  testWidgets('desktop Today links the backlog to the study plan', (
    tester,
  ) async {
    desktop(tester);
    final store = await _reviewedStore(ids);
    await tester.pumpWidget(harness(store, const TodayView(compact: false)));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(TodayView)),
    );
    await container
        .read(decksProvider.notifier)
        .savePreferences(const StudyPreferences(reviewBudget: 1));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('waiting beyond today’s budget of 1'),
      findsOneWidget,
    );
    expect(find.text('Spread over 3 days'), findsOneWidget);
    await tester.tap(find.byKey(const Key('today-backlog')));
    await tester.pumpAndSettle();
    expect(container.read(destinationProvider), const StudyPlanDestination());
  });
}
