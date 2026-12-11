import 'package:anki_core/anki_core.dart';

class SearchHits {
  const SearchHits({required this.decks, required this.cards});

  static const empty = SearchHits(decks: [], cards: []);

  final List<Deck> decks;

  /// Front matches first, then back-only matches, each in deck order.
  final List<Flashcard> cards;
}

/// Case-insensitive substring search over deck names and both card sides;
/// a blank query finds nothing.
SearchHits searchCollection(List<Deck> decks, String query) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) return SearchHits.empty;
  final frontHits = <Flashcard>[];
  final backHits = <Flashcard>[];
  for (final deck in decks) {
    for (final card in deck.cards) {
      if (card.front.toLowerCase().contains(needle)) {
        frontHits.add(card);
      } else if (card.back.toLowerCase().contains(needle)) {
        backHits.add(card);
      }
    }
  }
  return SearchHits(
    decks: [
      for (final d in decks)
        if (d.name.toLowerCase().contains(needle)) d,
    ],
    cards: [...frontHits, ...backHits],
  );
}
