import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/navigation.dart';
import '../../state/providers.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/dashed_divider.dart';
import '../../widgets/soft_keyboard.dart';
import '../search/search_view.dart';

/// Phone list of every deck; desktop lists decks in the sidebar instead.
/// Search and the new-deck name are fields that always exist, because a
/// mobile browser opens the keyboard only from a tap that lands on a field.
class DecksView extends ConsumerStatefulWidget {
  const DecksView({super.key});

  @override
  ConsumerState<DecksView> createState() => _DecksViewState();
}

class _DecksViewState extends ConsumerState<DecksView> {
  final _query = TextEditingController();
  final _newDeckName = TextEditingController();

  @override
  void initState() {
    super.initState();
    _query.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _query.dispose();
    _newDeckName.dispose();
    super.dispose();
  }

  Future<void> _createDeck() async {
    final name = _newDeckName.text.trim();
    if (name.isEmpty) return;
    _newDeckName.clear();
    final deck = await ref.read(decksProvider.notifier).createDeck(name);
    ref.read(destinationProvider.notifier).go(DeckDestination(deck.id));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final decks = ref.watch(decksProvider).value ?? const [];
    final dueByDeck = ref.watch(queuedCountByDeckProvider);
    final query = _query.text.trim();
    void go(Destination d) => ref.read(destinationProvider.notifier).go(d);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const MobileHeader(title: 'Decks'),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            children: [
              Container(
                height: 44,
                padding: const EdgeInsets.only(left: 14, right: 4),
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
                      child: TextField(
                        key: const Key('decks-search'),
                        controller: _query,
                        autocorrect: false,
                        textInputAction: TextInputAction.search,
                        style: const TextStyle(fontSize: 16),
                        decoration: borderlessInput(
                          hintText: 'Search cards and decks',
                          hintStyle: TextStyle(fontSize: 16, color: t.muted),
                        ),
                      ),
                    ),
                    if (_query.text.isNotEmpty)
                      AppIconButton(
                        key: const Key('decks-search-clear'),
                        icon: Icons.close_rounded,
                        tooltip: 'Clear search',
                        size: 36,
                        iconSize: 16,
                        onPressed: _query.clear,
                      ),
                  ],
                ),
              ),
              if (query.isNotEmpty)
                SearchHits(query: query)
              else ...[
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
                    child: Text(
                      'No decks yet',
                      style: TextStyle(color: t.muted),
                    ),
                  ),
                const SizedBox(height: 12),
                DashedBorder(
                  radius: 12,
                  color: t.borderStrong,
                  child: Container(
                    height: 52,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      children: [
                        Icon(AppIcons.add, size: 16, color: t.muted),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            key: const Key('new-deck-tile'),
                            controller: _newDeckName,
                            textCapitalization: TextCapitalization.sentences,
                            textInputAction: TextInputAction.done,
                            style: const TextStyle(fontSize: 16),
                            decoration: borderlessInput(
                              hintText: 'New deck',
                              hintStyle: TextStyle(
                                fontSize: 16,
                                color: t.muted,
                              ),
                            ),
                            onSubmitted: (_) => _createDeck(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
