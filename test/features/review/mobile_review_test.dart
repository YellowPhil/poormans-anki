import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poormans_anki/features/review/mobile_review.dart';
import 'package:poormans_anki/state/review_session.dart';
import 'package:poormans_anki/storage/memory_file_store.dart';

import '../test_harness.dart';

void main() {
  Future<MemoryFileStore> pumpReview(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = await storeWith([
      deck('d1', 'French', [
        card('c1', 'd1', 'vouloir', 'to want'),
        card('c2', 'd1', 'pouvoir', 'to be able'),
      ]),
    ]);
    await tester.pumpWidget(harness(store, const MobileReview()));
    await tester.pumpAndSettle();
    return store;
  }

  Future<void> commitRatings(WidgetTester tester) async {
    await tester.pump(ReviewSessionNotifier.undoWindow);
    await tester.pumpAndSettle();
  }

  testWidgets('tap flips the card, Easy rates and advances', (tester) async {
    final store = await pumpReview(tester);

    expect(find.text('0 / 2'), findsOneWidget);
    expect(find.text('French'), findsOneWidget);
    expect(find.text('vouloir'), findsOneWidget);
    expect(find.text('to want'), findsNothing);
    expect(find.text('2 left'), findsOneWidget);

    await tester.tap(find.byKey(const Key('review-card')));
    await tester.pumpAndSettle();
    expect(find.text('to want'), findsOneWidget);
    for (final label in ['Again', 'Hard', 'Good', 'Easy']) {
      expect(find.text(label), findsOneWidget);
    }

    await tester.tap(find.byKey(const Key('rate-easy')));
    await tester.pumpAndSettle();
    expect(find.text('1 / 2'), findsOneWidget);
    expect(find.text('pouvoir'), findsOneWidget);
    expect(find.text('to be able'), findsNothing);
    expect(find.text('Undo Easy'), findsOneWidget);

    await commitRatings(tester);
    expect(await persistedRatings(store), [Rating.easy]);
    expect(find.text('1 left'), findsOneWidget);
  });

  testWidgets('a tap below the card reveals the answer', (tester) async {
    await pumpReview(tester);

    await tester.tapAt(const Offset(195, 740));
    await tester.pumpAndSettle();

    expect(find.text('to want'), findsOneWidget);
  });

  testWidgets('Good is the widest rating target', (tester) async {
    await pumpReview(tester);
    await tester.tap(find.byKey(const Key('show-answer')));
    await tester.pumpAndSettle();

    final good = tester.getSize(find.byKey(const Key('rate-good'))).width;
    final easy = tester.getSize(find.byKey(const Key('rate-easy'))).width;
    expect(good / easy, closeTo(1.6, 0.05));
  });

  testWidgets('Undo puts the rated card back unsaved', (tester) async {
    final store = await pumpReview(tester);

    await tester.tap(find.byKey(const Key('show-answer')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('rate-again')));
    await tester.pumpAndSettle();
    expect(find.text('pouvoir'), findsOneWidget);

    await tester.tap(find.byKey(const Key('review-undo')));
    await tester.pumpAndSettle();
    expect(find.text('vouloir'), findsOneWidget);
    expect(find.text('0 / 2'), findsOneWidget);

    await commitRatings(tester);
    expect(await persistedRatings(store), isEmpty);
  });

  testWidgets(
    'Again keeps the card in the session without inflating progress',
    (tester) async {
      final store = await pumpReview(tester);

      await tester.tap(find.byKey(const Key('show-answer')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rate-again')));
      await tester.pumpAndSettle();
      await commitRatings(tester);
      expect(find.text('1 / 2'), findsOneWidget);
      expect(await persistedRatings(store), [Rating.again]);
    },
  );

  testWidgets('card actions remove the current card', (tester) async {
    final store = await pumpReview(tester);

    await tester.tap(find.byKey(const Key('card-actions-c1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('card-actions-remove')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-remove')));
    await tester.pumpAndSettle();

    expect(find.text('vouloir'), findsNothing);
    expect(find.text('pouvoir'), findsOneWidget);
    final saved = (await persistedDecks(store)).single;
    expect(saved.cards.map((c) => c.id), ['c2']);
  });

  testWidgets('finishing the queue shows the session summary', (tester) async {
    await pumpReview(tester);

    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byKey(const Key('show-answer')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rate-easy')));
      await tester.pumpAndSettle();
    }
    await commitRatings(tester);

    expect(find.text('Done for today'), findsOneWidget);
    expect(
      find.text('2 cards in 1 minute. 2 remembered on the first try.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('back-to-today')), findsOneWidget);
  });
}
