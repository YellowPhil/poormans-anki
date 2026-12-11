import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poormans_anki/features/statistics/statistics_tab.dart';
import 'package:poormans_anki/state/providers.dart';

import '../test_harness.dart';

void main() {
  ReviewEntry review(String id, int daysAgo, Rating rating) => ReviewEntry(
    id: id,
    cardId: 'c1',
    deckId: 'd1',
    rating: rating,
    reviewedAt: testNow.subtract(Duration(days: daysAgo)),
  );

  Future<void> pump(
    WidgetTester tester,
    List<ReviewEntry> reviews, {
    bool compact = false,
  }) async {
    tester.view.physicalSize = compact
        ? const Size(390, 844)
        : const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = await storeWith([
      deck('d1', 'French', [
        card('c1', 'd1', 'a', 'b'),
        card('c2', 'd1', 'c', 'd'),
      ]),
    ]);
    await tester.pumpWidget(
      harness(
        store,
        StatisticsTab(compact: compact),
        overrides: [reviewsProvider.overrideWithValue(reviews)],
      ),
    );
    await tester.pumpAndSettle();
  }

  final reviews = [
    review('r1', 0, Rating.good),
    review('r2', 0, Rating.again),
    review('r3', 1, Rating.easy),
    review('r4', 2, Rating.hard),
  ];

  testWidgets('summarises retention, streak, cards and decks', (tester) async {
    await pump(tester, reviews);

    expect(find.text('75% retained'), findsOneWidget);
    expect(
      find.text('4 reviews in the last 30 days · 3-day streak · 2 today'),
      findsOneWidget,
    );
    String within(String key) => tester
        .widgetList<Text>(
          find.descendant(
            of: find.byKey(Key(key)),
            matching: find.byType(Text),
          ),
        )
        .map((t) => t.data)
        .join('|');
    expect(within('stat-cards'), contains('Review|0|Learning|0|New|2'));
    expect(within('stat-decks'), contains('French|2|75%|—|'));
    expect(find.byKey(const Key('stat-reviews-per-day')), findsOneWidget);

    await tester.tap(find.byKey(const Key('stats-range-year')));
    await tester.pumpAndSettle();
    expect(find.textContaining('in the last year'), findsOneWidget);
  });

  testWidgets('phone layout lists retention by deck', (tester) async {
    await pump(tester, reviews, compact: true);

    expect(find.text('4 reviews · 3-day streak'), findsOneWidget);
    expect(find.text('RETAINED BY DECK'), findsOneWidget);
    expect(find.text('75%'), findsOneWidget);
  });

  testWidgets('renders an empty state without reviews', (tester) async {
    await pump(tester, []);

    expect(find.text('No reviews yet'), findsOneWidget);
    expect(
      find.text('0 reviews in the last 30 days · 0-day streak · 0 today'),
      findsOneWidget,
    );
  });
}
