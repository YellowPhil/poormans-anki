import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poormans_anki/features/review/review_view.dart';
import 'package:poormans_anki/state/review_session.dart';
import 'package:poormans_anki/storage/memory_file_store.dart';

import '../test_harness.dart';

void main() {
  Future<MemoryFileStore> pumpReview(
    WidgetTester tester,
    List<Flashcard> cards, {
    DateTime Function()? clock,
  }) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = await storeWith([deck('d1', 'Deck', cards)]);
    await tester.pumpWidget(harness(store, const ReviewView(), clock: clock));
    await tester.pumpAndSettle();
    return store;
  }

  Future<void> commitRatings(WidgetTester tester) async {
    await tester.pump(ReviewSessionNotifier.undoWindow);
    await tester.pumpAndSettle();
  }

  testWidgets('reveals, rates Easy, persists after the undo window', (
    tester,
  ) async {
    final store = await pumpReview(tester, [
      card('c1', 'd1', 'front text', 'back text'),
    ]);

    expect(find.text('front text'), findsOneWidget);
    expect(find.text('back text'), findsNothing);
    expect(find.byKey(const Key('rate-easy')), findsNothing);

    await tester.tap(find.byKey(const Key('show-answer')));
    await tester.pumpAndSettle();

    expect(find.text('back text'), findsOneWidget);
    for (final label in ['Again', 'Hard', 'Good', 'Easy']) {
      expect(find.text(label), findsOneWidget);
    }

    await tester.tap(find.byKey(const Key('rate-easy')));
    await tester.pumpAndSettle();

    expect(find.text('Done for today'), findsOneWidget);
    expect(find.textContaining('Easy · returns in'), findsOneWidget);
    expect(await persistedRatings(store), isEmpty);

    await commitRatings(tester);

    expect(await persistedRatings(store), [Rating.easy]);
    final saved = (await persistedDecks(store)).single.cards.single;
    expect(saved.due.isAfter(testNow), isTrue);
    expect(find.textContaining('returns in'), findsNothing);
  });

  testWidgets('Undo returns the card unrated to the front of the queue', (
    tester,
  ) async {
    final store = await pumpReview(tester, [
      card('c1', 'd1', 'first', 'first back'),
      card('c2', 'd1', 'second', 'second back'),
    ]);

    await tester.tap(find.byKey(const Key('show-answer')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('rate-good')));
    await tester.pumpAndSettle();
    expect(find.text('second'), findsOneWidget);

    await tester.tap(find.byKey(const Key('toast-undo')));
    await tester.pumpAndSettle();

    expect(find.text('first'), findsOneWidget);
    expect(find.text('first back'), findsOneWidget);
    await commitRatings(tester);
    expect(await persistedRatings(store), isEmpty);
  });

  testWidgets('next card starts hidden after rating the previous one', (
    tester,
  ) async {
    var ticks = 0;
    await pumpReview(tester, [
      card('c1', 'd1', 'first', 'first back'),
      card('c2', 'd1', 'second', 'second back'),
    ], clock: () => testNow.add(Duration(seconds: ticks++)));

    await tester.tap(find.byKey(const Key('show-answer')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('rate-easy')));
    await tester.pumpAndSettle();

    expect(find.text('second'), findsOneWidget);
    expect(find.text('second back'), findsNothing);
    expect(find.byKey(const Key('show-answer')), findsOneWidget);
    await commitRatings(tester);
  });

  testWidgets('shows session progress as done / total', (tester) async {
    await pumpReview(tester, [
      card('c1', 'd1', 'a', 'b'),
      card('c2', 'd1', 'c', 'd'),
    ]);

    expect(find.text('0 / 2'), findsOneWidget);

    await tester.tap(find.byKey(const Key('show-answer')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('rate-good')));
    await tester.pumpAndSettle();

    expect(find.text('1 / 2'), findsOneWidget);
    await commitRatings(tester);
  });

  testWidgets('renders front and back as markdown', (tester) async {
    await pumpReview(tester, [
      card('c1', 'd1', '**bold** front', '- item one\n- item two'),
    ]);

    final front = tester.widget<MarkdownBody>(find.byType(MarkdownBody));
    expect(front.data, '**bold** front');

    await tester.tap(find.byKey(const Key('show-answer')));
    await tester.pumpAndSettle();

    final bodies = tester
        .widgetList<MarkdownBody>(find.byType(MarkdownBody))
        .toList();
    expect(bodies.map((b) => b.data), [
      '**bold** front',
      '- item one\n- item two',
    ]);
  });

  testWidgets('a card without a back shows rating buttons immediately', (
    tester,
  ) async {
    await pumpReview(tester, [card('c1', 'd1', 'lone note', '')]);

    expect(find.byKey(const Key('show-answer')), findsNothing);
    expect(find.byKey(const Key('rate-good')), findsOneWidget);
  });

  testWidgets('space reveals, 1-4 rate, Z undoes', (tester) async {
    final store = await pumpReview(tester, [
      card('c1', 'd1', 'first', 'first back'),
      card('c2', 'd1', 'second', 'second back'),
    ]);

    await tester.sendKeyEvent(LogicalKeyboardKey.digit4);
    await tester.pumpAndSettle();
    expect(find.text('first'), findsOneWidget);
    expect(find.text('first back'), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(find.text('first back'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.digit4);
    await tester.pumpAndSettle();
    expect(find.text('second'), findsOneWidget);
    expect(find.text('second back'), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.pumpAndSettle();
    expect(find.text('first'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
    await tester.pumpAndSettle();
    await commitRatings(tester);
    expect(await persistedRatings(store), [Rating.good]);
  });

  testWidgets('session summary counts cards and first-try recalls', (
    tester,
  ) async {
    var ticks = 0;
    await pumpReview(tester, [
      card('c1', 'd1', 'first', 'first back'),
      card('c2', 'd1', 'second', 'second back'),
    ], clock: () => testNow.add(Duration(seconds: ticks++)));

    var rating = 'rate-again';
    for (
      var i = 0;
      i < 8 && find.byKey(const Key('show-answer')).evaluate().isNotEmpty;
      i++
    ) {
      await tester.tap(find.byKey(const Key('show-answer')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key(rating)));
      await tester.pumpAndSettle();
      await commitRatings(tester);
      rating = 'rate-easy';
    }

    expect(find.text('Done for today'), findsOneWidget);
    expect(
      find.text('2 cards in 1 minute. 1 remembered on the first try.'),
      findsOneWidget,
    );
    expect(find.text('Tomorrow'), findsOneWidget);
    expect(find.text('Backlog'), findsOneWidget);
    expect(find.text('Streak'), findsOneWidget);
    expect(find.text('1 day'), findsOneWidget);
  });

  testWidgets('an empty queue without ratings shows the caught-up state', (
    tester,
  ) async {
    await pumpReview(tester, const []);

    expect(find.text('All caught up'), findsOneWidget);
    expect(find.byKey(const Key('back-to-today')), findsOneWidget);
  });
}
