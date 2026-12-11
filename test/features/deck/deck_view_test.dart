import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poormans_anki/features/deck/card_detail.dart';
import 'package:poormans_anki/features/deck/deck_view.dart';
import 'package:poormans_anki/features/deck/import_dialog.dart';

import '../test_harness.dart';

void main() {
  final flashcards = deck('d1', 'Flashcards', [
    card('c1', 'd1', 'la poubelle', 'rubbish bin'),
    card('c2', 'd1', 'la terre', 'earth'),
    card('c3', 'd1', 'lone note', ''),
  ]);

  Future<void> pumpDeck(
    WidgetTester tester, {
    PickedTextFile? picked,
    Size size = const Size(1400, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = await storeWith([flashcards]);
    await tester.pumpWidget(
      harness(
        store,
        const DeckView(deckId: 'd1'),
        overrides: [
          pickMarkdownFileProvider.overrideWithValue(() async => picked),
        ],
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openDeckMenuItem(WidgetTester tester, Key item) async {
    await tester.tap(find.byKey(const Key('deck-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(item));
    await tester.pumpAndSettle();
  }

  testWidgets('table lists every card with status and due columns', (
    tester,
  ) async {
    await pumpDeck(tester);

    expect(find.text('la poubelle'), findsNWidgets(2));
    expect(find.text('la terre'), findsOneWidget);
    expect(find.text('lone note'), findsOneWidget);
    expect(find.text('Queued'), findsNWidgets(4));
    expect(find.text('3 of 3'), findsOneWidget);
    expect(find.byType(CardDetail), findsOneWidget);
  });

  testWidgets('tapping a row shows its back side in the aside', (tester) async {
    await pumpDeck(tester);

    await tester.tap(find.text('la terre'));
    await tester.pumpAndSettle();

    expect(find.text('earth'), findsNWidgets(2));
    expect(find.text('la terre'), findsNWidgets(2));
  });

  testWidgets('arrow keys move the selection', (tester) async {
    await pumpDeck(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(find.text('la terre'), findsNWidgets(2));

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(find.text('la poubelle'), findsNWidgets(2));
  });

  testWidgets('search filters rows across front and back', (tester) async {
    await pumpDeck(tester);

    await tester.enterText(find.byKey(const Key('deck-search')), 'EARTH');
    await tester.pumpAndSettle();

    expect(find.text('1 of 3'), findsOneWidget);
    expect(find.text('lone note'), findsNothing);
  });

  testWidgets('filter tabs narrow to new cards', (tester) async {
    await pumpDeck(tester);

    await tester.tap(find.byKey(const Key('filter-review')));
    await tester.pumpAndSettle();
    expect(find.text('0 of 3'), findsOneWidget);

    await tester.tap(find.byKey(const Key('filter-fresh')));
    await tester.pumpAndSettle();
    expect(find.text('3 of 3'), findsOneWidget);
  });

  testWidgets('quick add appends a card to this deck', (tester) async {
    await pumpDeck(tester);

    await tester.enterText(find.byKey(const Key('quick-add-front')), 'le ciel');
    await tester.enterText(find.byKey(const Key('quick-add-back')), 'sky');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.text('le ciel'), findsWidgets);
    expect(find.text('4 of 4'), findsOneWidget);
  });

  testWidgets('new card button opens the editor window for this deck', (
    tester,
  ) async {
    await pumpDeck(tester);

    await tester.tap(find.byKey(const Key('new-card-button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('card-front-field')), findsOneWidget);
    expect(find.byKey(const Key('deck-chip')), findsOneWidget);
    expect(find.text('Flashcards'), findsWidgets);
  });

  testWidgets('review button shows the due count', (tester) async {
    await pumpDeck(tester);

    expect(
      find.descendant(
        of: find.byKey(const Key('review-button')),
        matching: find.text('Review 3'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('Edit in the aside saves the card in place', (tester) async {
    await pumpDeck(tester);

    await tester.tap(find.text('la terre'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('card-detail-edit')));
    await tester.pumpAndSettle();

    final back = find.byKey(const Key('card-back-field'));
    expect(tester.widget<TextField>(back).controller!.text, 'earth');
    await tester.enterText(back, 'the earth');
    await tester.tap(find.byKey(const Key('card-editor-save')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('card-back-field')), findsNothing);
    expect(find.text('the earth'), findsNWidgets(2));
  });

  testWidgets('Remove in the aside deletes after confirmation', (tester) async {
    await pumpDeck(tester);

    await tester.tap(find.text('lone note'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('card-detail-remove')));
    await tester.pumpAndSettle();
    expect(find.text('Remove card?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-remove')));
    await tester.pumpAndSettle();

    expect(find.text('lone note'), findsNothing);
    expect(find.text('2 of 2'), findsOneWidget);
  });

  testWidgets('Backspace removes the selected card after confirmation', (
    tester,
  ) async {
    await pumpDeck(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-remove')));
    await tester.pumpAndSettle();

    expect(find.text('la poubelle'), findsNothing);
  });

  testWidgets('import adds one card per separated chunk', (tester) async {
    await pumpDeck(
      tester,
      picked: (
        name: 'cards.md',
        content: "what's A\n---\nB\n;;;\nwhat's C\n---\nC\n",
      ),
    );

    await tester.tap(find.byKey(const Key('import-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('import-pick-file')));
    await tester.pumpAndSettle();
    expect(find.text('cards.md'), findsOneWidget);
    expect(find.text('2 cards found'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('import-separator')), '---');
    await tester.pumpAndSettle();
    expect(find.text('3 cards found'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('import-separator')), ';;;');
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('import-confirm')));
    await tester.pumpAndSettle();

    expect(find.text('5 of 5'), findsOneWidget);
    expect(find.text("what's C"), findsWidgets);
    expect(find.text('Imported 2 cards'), findsOneWidget);
  });

  testWidgets('rename from the deck menu renames the deck', (tester) async {
    await pumpDeck(tester);

    await openDeckMenuItem(tester, const Key('rename-deck-button'));
    await tester.enterText(
      find.byKey(const Key('deck-name-field')),
      'Français',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('deck-name-submit')));
    await tester.pumpAndSettle();

    expect(find.text('Français'), findsWidgets);
    expect(find.text('Flashcards'), findsNothing);
  });

  testWidgets('delete removes the deck after confirmation', (tester) async {
    await pumpDeck(tester);

    await openDeckMenuItem(tester, const Key('delete-deck-button'));
    expect(find.text('Delete “Flashcards”?'), findsOneWidget);
    expect(
      find.text(
        '3 cards and their review history are removed on every synced '
        'device.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('confirm-delete-deck')));
    await tester.pumpAndSettle();

    expect(find.text('Deck not found'), findsOneWidget);
  });

  testWidgets('cancelling delete keeps the deck', (tester) async {
    await pumpDeck(tester);

    await openDeckMenuItem(tester, const Key('delete-deck-button'));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('3 of 3'), findsOneWidget);
  });

  testWidgets('phone layout pins the review action and lists cards', (
    tester,
  ) async {
    await pumpDeck(tester, size: const Size(390, 844));

    expect(find.text('Review 3'), findsOneWidget);
    expect(find.text('of 3 cards'), findsOneWidget);
    expect(find.text('rubbish bin'), findsOneWidget);
    expect(find.byKey(const Key('deck-search')), findsNothing);
  });
}
