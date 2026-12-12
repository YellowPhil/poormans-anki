import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/navigation.dart';
import '../../state/providers.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/key_cap.dart';
import '../../widgets/pressable.dart';
import '../deck/card_detail.dart';
import '../deck/card_status.dart';
import '../deck/new_card_dialog.dart';
import '../deck/status_glyph.dart';
import 'collection_search.dart';
import '../../widgets/soft_keyboard.dart';

/// Desktop ⌘K window over the current page.
Future<void> showSearchPalette(BuildContext context) =>
    showWindow<void>(context, (_) => SearchPalette(host: context));

/// A selectable line of the palette; [open] runs after the window closes.
class PaletteHit {
  const PaletteHit({
    required this.key,
    required this.leading,
    required this.title,
    required this.detail,
    required this.trailing,
    required this.open,
  });

  final Key key;
  final Widget leading;
  final String title;
  final String detail;
  final Widget? trailing;
  final void Function(BuildContext host) open;
}

class SearchPalette extends ConsumerStatefulWidget {
  const SearchPalette({super.key, required this.host});

  static const shownCards = 30;

  /// Context under the window, still mounted after it closes.
  final BuildContext host;

  @override
  ConsumerState<SearchPalette> createState() => _SearchPaletteState();
}

class _SearchPaletteState extends ConsumerState<SearchPalette> {
  final _query = TextEditingController();
  int _selected = 0;

  @override
  void initState() {
    super.initState();
    _query.addListener(() => setState(() => _selected = 0));
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _open(PaletteHit hit) {
    Navigator.of(context).pop();
    hit.open(widget.host);
  }

  ({List<(String, List<PaletteHit>)> groups, int cardCount}) _hits() {
    final t = context.tokens;
    final decks = ref.watch(decksProvider).value ?? const <Deck>[];
    final deckNames = {for (final d in decks) d.id: d.name};
    final query = _query.text.trim();
    final found = searchCollection(decks, query);
    final destination = ref.watch(destinationProvider);
    final targetDeckId = destination is DeckDestination
        ? destination.deckId
        : null;
    final dueCount = ref.watch(studyQueueProvider).cards.length;
    void go(Destination d) => ref.read(destinationProvider.notifier).go(d);
    return (
      cardCount: found.cards.length,
      groups: [
        if (found.decks.isNotEmpty)
          (
            'Decks',
            [
              for (final d in found.decks)
                PaletteHit(
                  key: Key('palette-deck-${d.id}'),
                  leading: Icon(AppIcons.deck, size: 14, color: t.muted),
                  title: d.name,
                  detail: d.cards.length == 1
                      ? '1 card'
                      : '${d.cards.length} cards',
                  trailing: null,
                  open: (_) => go(DeckDestination(d.id)),
                ),
            ],
          ),
        if (found.cards.isNotEmpty)
          (
            'Cards',
            [
              for (final c in found.cards.take(SearchPalette.shownCards))
                PaletteHit(
                  key: Key('palette-card-${c.id}'),
                  leading: StatusGlyph(cardStatus(c).phase),
                  title: c.front,
                  detail: c.back,
                  trailing: Text(
                    deckNames[c.deckId] ?? '',
                    style: TextStyle(fontSize: 12, color: t.muted),
                  ),
                  open: (host) => showCardDetail(
                    host,
                    card: c,
                    deckName: deckNames[c.deckId] ?? '',
                  ),
                ),
            ],
          ),
        (
          'Actions',
          [
            PaletteHit(
              key: const Key('palette-new-card'),
              leading: Icon(AppIcons.add, size: 14, color: t.muted),
              title: 'New card',
              detail: [
                if (query.isNotEmpty) '“$query”',
                if (deckNames[targetDeckId] case final name?) 'in $name',
              ].join(' '),
              trailing: const KeyCap('N'),
              open: (host) =>
                  showNewCardDialog(host, deckId: targetDeckId, front: query),
            ),
            if (dueCount > 0)
              PaletteHit(
                key: const Key('palette-review'),
                leading: Icon(AppIcons.today, size: 14, color: t.muted),
                title: 'Start review',
                detail: dueCount == 1
                    ? '1 card today'
                    : '$dueCount cards today',
                trailing: null,
                open: (_) => go(const ReviewDestination()),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final (:groups, :cardCount) = _hits();
    final flat = [for (final (_, hits) in groups) ...hits];
    final selected = flat.isEmpty ? -1 : _selected.clamp(0, flat.length - 1);
    void move(int delta) {
      if (flat.isEmpty) return;
      setState(() => _selected = (selected + delta) % flat.length);
    }

    var index = 0;
    return WindowPanel(
      width: 600,
      background: t.surface,
      footer: DefaultTextStyle.merge(
        style: TextStyle(fontSize: 12, color: t.muted),
        child: Row(
          children: [
            const KeyCap('↑'),
            const SizedBox(width: 4),
            const KeyCap('↓'),
            const SizedBox(width: 6),
            const Text('move'),
            const SizedBox(width: 16),
            const KeyCap('↵'),
            const SizedBox(width: 6),
            const Text('open'),
            const Spacer(),
            Text(
              cardCount == 1 ? '1 card' : '$cardCount cards',
              key: const Key('palette-count'),
            ),
          ],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: t.border)),
            ),
            child: Row(
              children: [
                Icon(AppIcons.search, size: 16, color: t.muted),
                const SizedBox(width: 12),
                Expanded(
                  child: CallbackShortcuts(
                    bindings: {
                      const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                          move(1),
                      const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                          move(-1),
                    },
                    child: TextField(
                      key: const Key('search-palette-field'),
                      controller: _query,
                      autofocus: true,
                      style: const TextStyle(fontSize: 16),
                      decoration: borderlessInput(
                        hintText: 'Search cards, decks and actions',
                        hintStyle: TextStyle(fontSize: 16, color: t.muted),
                      ),
                      onSubmitted: (_) {
                        if (selected >= 0) _open(flat[selected]);
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                const KeyCap('ESC'),
              ],
            ),
          ),
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 420),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                children: [
                  for (final (label, hits) in groups) ...[
                    SectionLabel(
                      label,
                      padding: const EdgeInsets.fromLTRB(12, 14, 12, 6),
                    ),
                    for (final hit in hits)
                      _HitRow(
                        hit: hit,
                        selected: index++ == selected,
                        onTap: () => _open(hit),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HitRow extends StatelessWidget {
  const _HitRow({
    required this.hit,
    required this.selected,
    required this.onTap,
  });

  final PaletteHit hit;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Pressable(
      key: hit.key,
      onTap: onTap,
      builder: (_, state) => Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: selected || state.hovered ? t.raised : Colors.transparent,
          borderRadius: t.corners(8),
        ),
        child: Row(
          children: [
            SizedBox(width: 14, child: Center(child: hit.leading)),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                hit.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                hit.detail,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: t.muted),
              ),
            ),
            if (hit.trailing != null) ...[
              const SizedBox(width: 12),
              hit.trailing!,
            ],
          ],
        ),
      ),
    );
  }
}
