import 'dart:convert';

import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poormans_anki/features/inbox/inbox_tab.dart';
import 'package:poormans_anki/state/providers.dart';

import 'test_harness.dart';

void main() {
  testWidgets('lowering the budget creates a backlog that spreads out', (
    tester,
  ) async {
    final ids = [for (var i = 0; i < 4; i++) 'c$i'];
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
    await tester.pumpWidget(harness(store, const InboxTab()));
    await tester.pumpAndSettle();
    expect(find.text('4 today'), findsOneWidget);
    expect(find.byKey(const Key('inbox-backlog')), findsNothing);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(InboxTab)),
    );
    await container
        .read(decksProvider.notifier)
        .savePreferences(const StudyPreferences(reviewBudget: 1));
    await tester.pumpAndSettle();
    expect(find.text('1 today'), findsOneWidget);

    await tester.tap(find.byKey(const Key('inbox-backlog')));
    await tester.pumpAndSettle();
    expect(find.textContaining('3 reviews are past'), findsOneWidget);
    expect(
      find.textContaining('reschedules 3 over the next 3 days'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('plan-spread')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('inbox-backlog')), findsNothing);
    expect(container.read(studyQueueProvider).backlog, isEmpty);
    expect(find.text('1 today'), findsOneWidget);
  });
}
