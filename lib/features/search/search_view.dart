import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/navigation.dart';
import '../../state/providers.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/pressable.dart';
import '../deck/card_detail.dart';
import '../deck/card_status.dart';
import '../deck/status_glyph.dart';
import 'collection_search.dart';
import '../../widgets/soft_keyboard.dart';

/// Phone search page; Cancel returns to Decks.
class SearchView extends ConsumerStatefulWidget {
  const SearchView({super.key});

  @override
  ConsumerState<SearchView> createState() => _SearchViewState();
}

class _SearchViewState extends ConsumerState<SearchView> {
  String _query = '';

  void _go(Destination destination) =>
      ref.read(destinationProvider.notifier).go(destination);

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final decks = ref.watch(decksProvider).value ?? const <Deck>[];
    final deckNames = {for (final d in decks) d.id: d.name};
    final query = _query.trim();
    final found = searchCollection(decks, query);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 56,
          padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: t.border)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: t.surface,
                    borderRadius: t.corners(12),
                    border: Border.all(color: t.borderStrong),
                  ),
                  child: Row(
                    children: [
                      Icon(AppIcons.search, size: 16, color: t.muted),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          key: const Key('search-field'),
                          autofocus: canAutofocusFields,
                          autocorrect: false,
                          textInputAction: TextInputAction.search,
                          style: const TextStyle(fontSize: 16),
                          decoration: borderlessInput(
                            hintText: 'Search cards and decks',
                            hintStyle: TextStyle(fontSize: 16, color: t.muted),
                          ),
                          onChanged: (v) => setState(() => _query = v),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Pressable(
                key: const Key('search-cancel'),
                onTap: () => _go(const DecksDestination()),
                builder: (_, _) => Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  alignment: Alignment.center,
                  child: Text('Cancel', style: TextStyle(color: t.muted)),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            children: [
              if (found.decks.isNotEmpty) ...[
                SectionLabel(
                  found.decks.length == 1
                      ? '1 deck'
                      : '${found.decks.length} decks',
                  padding: const EdgeInsets.only(top: 18, bottom: 2),
                ),
                for (final (i, d) in found.decks.indexed)
                  ListRow(
                    bleed: 20,
                    last: i == found.decks.length - 1,
                    onTap: () => _go(DeckDestination(d.id)),
                    child: Row(
                      children: [
                        Icon(AppIcons.deck, size: 16, color: t.muted),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            d.name,
                            style: const TextStyle(fontWeight: FontWeight.w500),
                          ),
                        ),
                        Icon(AppIcons.chevron, size: 16, color: t.muted),
                      ],
                    ),
                  ),
              ],
              if (query.isNotEmpty)
                SectionLabel(
                  found.cards.length == 1
                      ? '1 card'
                      : '${found.cards.length} cards',
                  padding: const EdgeInsets.only(top: 18, bottom: 2),
                ),
              for (final (i, c) in found.cards.indexed)
                ListRow(
                  key: Key('search-hit-${c.id}'),
                  bleed: 20,
                  last: i == found.cards.length - 1,
                  onTap: () => showCardDetail(
                    context,
                    card: c,
                    deckName: deckNames[c.deckId] ?? '',
                  ),
                  child: Row(
                    children: [
                      StatusGlyph(cardStatus(c).phase),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Text(
                          c.front,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w500),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          c.back,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: t.muted),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        deckNames[c.deckId] ?? '',
                        style: TextStyle(fontSize: 12, color: t.muted),
                      ),
                    ],
                  ),
                ),
              if (query.isNotEmpty) ...[
                const SizedBox(height: 12),
                DashedTile(
                  key: const Key('search-new-card'),
                  label: 'New card “$query”',
                  onTap: () => _go(AddDestination(front: query)),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
