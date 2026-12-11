import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/navigation.dart';
import '../../state/providers.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/pressable.dart';
import '../add/new_deck_dialog.dart';

/// Phone list of every deck; desktop lists decks in the sidebar instead.
class DecksView extends ConsumerWidget {
  const DecksView({super.key});

  Future<void> _newDeck(BuildContext context, WidgetRef ref) async {
    final name = await showNewDeckDialog(context);
    if (name == null) return;
    final deck = await ref.read(decksProvider.notifier).createDeck(name);
    ref.read(destinationProvider.notifier).go(DeckDestination(deck.id));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final decks = ref.watch(decksProvider).value ?? const [];
    final dueByDeck = ref.watch(queuedCountByDeckProvider);
    void go(Destination d) => ref.read(destinationProvider.notifier).go(d);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const MobileHeader(title: 'Decks'),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            children: [
              Pressable(
                key: const Key('decks-search'),
                onTap: () => go(const SearchDestination()),
                radius: 12,
                builder: (_, _) => Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: t.surface,
                    borderRadius: t.corners(12),
                    border: Border.all(color: t.border),
                  ),
                  child: Row(
                    children: [
                      Icon(AppIcons.search, size: 16, color: t.muted),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Search cards and decks',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: t.muted),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SectionLabel(
                'Decks',
                padding: EdgeInsets.only(top: 22, bottom: 2),
              ),
              for (final (i, deck) in decks.indexed)
                ListRow(
                  key: Key('deck-row-${deck.id}'),
                  minHeight: 58,
                  bleed: 20,
                  last: i == decks.length - 1,
                  onTap: () => go(DeckDestination(deck.id)),
                  child: Row(
                    children: [
                      Icon(AppIcons.deck, size: 18, color: t.muted),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              deck.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w500,
                                height: 1.35,
                              ),
                            ),
                            Text(
                              deck.cards.length == 1
                                  ? '1 card'
                                  : '${deck.cards.length} cards',
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.35,
                                color: t.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(switch (dueByDeck[deck.id] ?? 0) {
                        0 => 'done',
                        final n => '$n due',
                      }, style: TextStyle(fontSize: 14, color: t.muted)),
                      const SizedBox(width: 8),
                      Icon(AppIcons.chevron, size: 16, color: t.muted),
                    ],
                  ),
                ),
              if (decks.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text('No decks yet', style: TextStyle(color: t.muted)),
                ),
              const SizedBox(height: 12),
              DashedTile(
                key: const Key('new-deck-tile'),
                label: 'New deck',
                onTap: () => _newDeck(context, ref),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
