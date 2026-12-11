import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poormans_anki/features/add/add_tab.dart';
import 'package:poormans_anki/features/deck/new_card_dialog.dart';

import 'test_harness.dart';

const front = Key('card-front-field');
const back = Key('card-back-field');
const deckChip = Key('deck-chip');
const saveButton = Key('save-button');
const saveAnother = Key('save-another-button');

String fieldText(WidgetTester tester, Key key) =>
    tester.widget<TextField>(find.byKey(key)).controller!.text;

void main() {
  testWidgets('Save and add another stores the card and clears the fields', (
    tester,
  ) async {
    final store = await storeWith([
      deck('d1', 'Alpha', []),
      deck('d2', 'Beta', []),
    ]);
    await tester.pumpWidget(harness(store, const AddTab()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(deckChip));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Beta').last);
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(front), "l'eau");
    await tester.enterText(find.byKey(back), 'water');
    await tester.pump();
    await tester.tap(find.byKey(saveAnother));
    await tester.pumpAndSettle();

    final decks = await persistedDecks(store);
    final beta = decks.firstWhere((d) => d.name == 'Beta');
    expect(beta.cards.single.front, "l'eau");
    expect(beta.cards.single.back, 'water');
    expect(decks.firstWhere((d) => d.name == 'Alpha').cards, isEmpty);
    expect(fieldText(tester, front), isEmpty);
    expect(find.text('Added 1 card'), findsOneWidget);
  });

  testWidgets('saving needs a front; the back is optional', (tester) async {
    final store = await storeWith([deck('d1', 'Alpha', [])]);
    var closed = 0;
    await tester.pumpWidget(harness(store, AddTab(onClose: () => closed++)));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(back), 'answer only');
    await tester.pump();
    await tester.tap(find.byKey(saveButton));
    await tester.pumpAndSettle();
    expect((await persistedDecks(store)).single.cards, isEmpty);
    expect(closed, 0);

    await tester.enterText(find.byKey(back), '');
    await tester.enterText(find.byKey(front), 'a lone note');
    await tester.pump();
    await tester.tap(find.byKey(saveButton));
    await tester.pumpAndSettle();

    final card = (await persistedDecks(store)).single.cards.single;
    expect(card.front, 'a lone note');
    expect(card.back, '');
    expect(closed, 1);
  });

  testWidgets('prefills the front from a search query', (tester) async {
    final store = await storeWith([deck('d1', 'Alpha', [])]);
    await tester.pumpWidget(harness(store, const AddTab(initialFront: 'agu')));
    await tester.pumpAndSettle();

    expect(fieldText(tester, front), 'agu');
  });

  testWidgets('Cmd+Enter saves and keeps the page open', (tester) async {
    final store = await storeWith([deck('d1', 'Alpha', [])]);
    await tester.pumpWidget(harness(store, const AddTab()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(front), 'q');
    await tester.enterText(find.byKey(back), 'a');
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pumpAndSettle();

    expect((await persistedDecks(store)).single.cards.single.front, 'q');
    expect(fieldText(tester, front), isEmpty);
  });

  testWidgets('Cancel leaves without saving', (tester) async {
    final store = await storeWith([deck('d1', 'Alpha', [])]);
    var closed = 0;
    await tester.pumpWidget(harness(store, AddTab(onClose: () => closed++)));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(front), 'draft');
    await tester.pump();
    await tester.tap(find.byKey(const Key('close-button')));
    await tester.pump();

    expect(closed, 1);
    expect((await persistedDecks(store)).single.cards, isEmpty);
  });

  testWidgets('New deck from the deck menu creates and selects the deck', (
    tester,
  ) async {
    final store = await storeWith([deck('d1', 'Alpha', [])]);
    await tester.pumpWidget(harness(store, const AddTab()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(deckChip));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New deck…'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('deck-name-field')), 'Gamma');
    await tester.pump();
    await tester.tap(find.byKey(const Key('deck-name-submit')));
    await tester.pumpAndSettle();

    expect(find.text('Gamma'), findsOneWidget);

    await tester.enterText(find.byKey(front), 'q');
    await tester.pump();
    await tester.tap(find.byKey(saveAnother));
    await tester.pumpAndSettle();
    final gamma = (await persistedDecks(store))
        .firstWhere((d) => d.name == 'Gamma');
    expect(gamma.cards, hasLength(1));
  });

  testWidgets('desktop window keeps open after save when asked to', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = await storeWith([deck('d1', 'Alpha', [])]);
    await tester.pumpWidget(
      harness(
        store,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showNewCardDialog(context, deckId: 'd1'),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(front), 'one');
    await tester.pump();
    await tester.tap(find.byKey(saveButton));
    await tester.pumpAndSettle();
    expect(find.byKey(front), findsOneWidget);
    expect(find.text('Added 1 to Alpha'), findsOneWidget);

    await tester.tap(find.byKey(const Key('keep-open')));
    await tester.enterText(find.byKey(front), 'two');
    await tester.pump();
    await tester.tap(find.byKey(saveButton));
    await tester.pumpAndSettle();

    expect(find.byKey(front), findsNothing);
    expect([
      for (final c in (await persistedDecks(store)).single.cards) c.front,
    ], unorderedEquals(['one', 'two']));
  });
}
