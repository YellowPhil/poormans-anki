import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poormans_anki/features/decks/decks_view.dart';
import 'package:poormans_anki/features/search/collection_search.dart';
import 'package:poormans_anki/features/search/search_palette.dart';
import 'package:poormans_anki/features/search/search_view.dart';

import '../test_harness.dart';

void main() {
  final spanish = deck('d1', 'Spanish basics', [
    card('c1', 'd1', 'agua', 'water'),
    card('c2', 'd1', 'el águila', 'the eagle'),
    card('c3', 'd1', 'hola', 'hello'),
  ]);
  final capitals = deck('d2', 'Capitals', [
    card('c4', 'd2', 'Managua', 'capital of Nicaragua'),
    card('c5', 'd2', 'Lima', 'Peru, by the agua'),
  ]);

  test('front matches rank before back-only matches', () {
    final found = searchCollection([spanish, capitals], 'AGU');
    expect([for (final c in found.cards) c.id], ['c1', 'c4', 'c5']);
    expect(found.decks, isEmpty);
    expect(searchCollection([spanish], '  ').cards, isEmpty);
    expect(searchCollection([spanish, capitals], 'cap').decks.single.id, 'd2');
  });

  testWidgets('palette lists matching cards and opens the first on Enter', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = await storeWith([spanish, capitals]);
    await tester.pumpWidget(
      harness(
        store,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showSearchPalette(context),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('search-palette-field')),
      'agu',
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('palette-card-c1')), findsOneWidget);
    expect(find.byKey(const Key('palette-card-c4')), findsOneWidget);
    expect(find.byKey(const Key('palette-card-c3')), findsNothing);
    expect(find.text('3 cards'), findsOneWidget);
    expect(find.text('“agu”'), findsOneWidget);

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('search-palette-field')), findsNothing);
    expect(find.byKey(const Key('card-detail-edit')), findsOneWidget);
    expect(
      find.text('capital of Nicaragua', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('phone search filters and offers a new card for the query', (
    tester,
  ) async {
    final store = await storeWith([spanish, capitals]);
    await tester.pumpWidget(harness(store, const SearchView()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('search-field')), 'hol');
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('search-hit-c3')), findsOneWidget);
    expect(find.byKey(const Key('search-hit-c1')), findsNothing);
    expect(find.text('New card “hol”'), findsOneWidget);
  });

  testWidgets('decks list shows card and due counts', (tester) async {
    final store = await storeWith([spanish, capitals]);
    await tester.pumpWidget(harness(store, const DecksView()));
    await tester.pumpAndSettle();

    expect(find.text('Spanish basics'), findsOneWidget);
    expect(find.text('3 cards'), findsOneWidget);
    expect(find.text('3 due'), findsOneWidget);
    expect(find.text('2 due'), findsOneWidget);
    expect(find.byKey(const Key('new-deck-tile')), findsOneWidget);
  });

  testWidgets('decks search filters in place and clears back to the list', (
    tester,
  ) async {
    final store = await storeWith([spanish, capitals]);
    await tester.pumpWidget(harness(store, const DecksView()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('decks-search')), 'hol');
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('search-hit-c3')), findsOneWidget);
    expect(find.byKey(const Key('new-deck-tile')), findsNothing);

    await tester.tap(find.byKey(const Key('decks-search-clear')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('search-hit-c3')), findsNothing);
    expect(find.text('Capitals'), findsOneWidget);
  });

  testWidgets('typing a name into the new deck row creates the deck', (
    tester,
  ) async {
    final store = await storeWith([spanish]);
    await tester.pumpWidget(harness(store, const DecksView()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('new-deck-tile')), 'Verbs');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.text('Verbs'), findsOneWidget);
  });
}
