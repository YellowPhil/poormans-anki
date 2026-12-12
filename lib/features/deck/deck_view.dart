import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/navigation.dart';
import '../../state/providers.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/dashed_divider.dart';
import '../../widgets/key_cap.dart';
import '../../widgets/motion.dart';
import '../../widgets/pressable.dart';
import '../add/new_deck_dialog.dart';
import 'card_detail.dart';
import 'card_editor.dart';
import 'card_menu.dart';
import 'card_status.dart';
import 'import_dialog.dart';
import 'new_card_dialog.dart';
import 'status_glyph.dart';
import '../../widgets/soft_keyboard.dart';

enum DeckFilter {
  all('All'),
  due('Due'),
  fresh('New'),
  learning('Learning'),
  review('Review');

  const DeckFilter(this.label);

  final String label;

  bool admits(Flashcard card, Set<String> dueIds) => switch (this) {
    DeckFilter.all => true,
    DeckFilter.due => dueIds.contains(card.id),
    DeckFilter.fresh => cardStatus(card).phase == CardPhase.fresh,
    DeckFilter.learning => cardStatus(card).phase == CardPhase.learning,
    DeckFilter.review => cardStatus(card).phase == CardPhase.review,
  };
}

bool cardMatches(Flashcard card, String needle) =>
    needle.isEmpty ||
    card.front.toLowerCase().contains(needle) ||
    card.back.toLowerCase().contains(needle);

class DeckView extends ConsumerStatefulWidget {
  const DeckView({super.key, required this.deckId});

  static const phoneWidth = 880.0;

  final String deckId;

  @override
  ConsumerState<DeckView> createState() => _DeckViewState();
}

class _DeckViewState extends ConsumerState<DeckView> {
  static const _rowHeight = 44.0;

  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _listFocus = FocusNode(debugLabel: 'deck-cards');
  final _scroll = ScrollController();
  DeckFilter _filter = DeckFilter.all;
  String? _selectedId;

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    _listFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _go(Destination destination) =>
      ref.read(destinationProvider.notifier).go(destination);

  void _review() => _go(ReviewDestination(deckId: widget.deckId));

  void _newCard() => showNewCardDialog(context, deckId: widget.deckId);

  Future<void> _rename(Deck deck) async {
    final name = await showRenameDeckDialog(context, deck.name);
    if (name == null || name == deck.name) return;
    await ref.read(decksProvider.notifier).renameDeck(deck.id, name);
  }

  Future<void> _delete(Deck deck, {required bool compact}) async {
    final count = deck.cards.length;
    final confirmed = await confirmDestructive(
      context,
      title: 'Delete “${deck.name}”?',
      body: count == 0
          ? 'The deck is removed on every synced device.'
          : '${count == 1 ? '1 card and its' : '$count cards and their'} '
                'review history are removed on every synced device.',
      action: 'Delete',
      confirmKey: const Key('confirm-delete-deck'),
    );
    if (!confirmed || !mounted) return;
    _go(compact ? const DecksDestination() : const TodayDestination());
    await ref.read(decksProvider.notifier).deleteDeck(deck.id);
  }

  Future<void> _import() async {
    final count = await showImportDialog(context, deckId: widget.deckId);
    if (count == null || !mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(count == 1 ? 'Imported 1 card' : 'Imported $count cards'),
      ),
    );
  }

  Future<void> _remove(Flashcard card) async {
    await removeCardAfterConfirm(context, ref, card);
    if (mounted) _listFocus.requestFocus();
  }

  void _select(List<Flashcard> cards, int index) {
    if (cards.isEmpty) return;
    final clamped = index.clamp(0, cards.length - 1);
    setState(() => _selectedId = cards[clamped].id);
    if (!_scroll.hasClients) return;
    final top = clamped * _rowHeight;
    final position = _scroll.position;
    if (top < position.pixels) {
      _scroll.jumpTo(top);
    } else if (top + _rowHeight >
        position.pixels + position.viewportDimension) {
      _scroll.jumpTo(top + _rowHeight - position.viewportDimension);
    }
  }

  KeyEventResult _onListKey(
    KeyEvent event,
    List<Flashcard> cards,
    Flashcard? selected,
  ) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isMetaPressed ||
        keyboard.isControlPressed ||
        keyboard.isAltPressed) {
      return KeyEventResult.ignored;
    }
    final index = selected == null ? -1 : cards.indexOf(selected);
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      _select(cards, index + 1);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _select(cards, index - 1);
    } else if (key == LogicalKeyboardKey.slash) {
      _searchFocus.requestFocus();
    } else if (selected != null &&
        (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.keyE)) {
      showCardEditor(context, selected);
    } else if (selected != null &&
        (key == LogicalKeyboardKey.backspace ||
            key == LogicalKeyboardKey.delete)) {
      _remove(selected);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final deck = ref
        .watch(decksProvider)
        .value
        ?.where((d) => d.id == widget.deckId)
        .firstOrNull;
    if (deck == null) return const Center(child: Text('Deck not found'));
    final dueIds = {
      for (final c in ref.watch(studyQueueProvider).cards)
        if (c.deckId == deck.id) c.id,
    };
    final counts = {
      for (final f in DeckFilter.values)
        f: deck.cards.where((c) => f.admits(c, dueIds)).length,
    };
    final needle = _search.text.trim().toLowerCase();
    final cards = [
      for (final c in deck.cards)
        if (_filter.admits(c, dueIds) && cardMatches(c, needle)) c,
    ];
    final compact = MediaQuery.sizeOf(context).width < DeckView.phoneWidth;
    if (compact) {
      return _MobileDeck(
        deck: deck,
        cards: cards,
        dueCount: dueIds.length,
        counts: counts,
        filter: _filter,
        onFilter: (f) => setState(() => _filter = f),
        onBack: () => _go(const DecksDestination()),
        onSearch: () => _go(const SearchDestination()),
        onReview: _review,
        onRenamed: (name) =>
            ref.read(decksProvider.notifier).renameDeck(deck.id, name),
        onImport: _import,
        onDelete: () => _delete(deck, compact: true),
      );
    }
    final selected =
        cards.where((c) => c.id == _selectedId).firstOrNull ??
        cards.firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          icon: AppIcons.deck,
          title: deck.name,
          subtitle: deck.cards.length == 1
              ? '1 card'
              : '${deck.cards.length} cards',
          actions: [
            AppButton(
              key: const Key('import-button'),
              label: 'Import',
              kind: ButtonKind.text,
              onPressed: _import,
            ),
            AppButton(
              key: const Key('new-card-button'),
              label: 'New card',
              keyLabel: 'N',
              onPressed: _newCard,
            ),
            _DeckMenu(
              onRename: () => _rename(deck),
              onDelete: () => _delete(deck, compact: false),
            ),
            AppButton(
              key: const Key('review-button'),
              label: dueIds.isEmpty ? 'Nothing due' : 'Review ${dueIds.length}',
              kind: ButtonKind.fill,
              keyLabel: dueIds.isEmpty ? null : 'R',
              onPressed: dueIds.isEmpty ? null : _review,
            ),
          ],
        ),
        _FilterBar(
          counts: counts,
          filter: _filter,
          onFilter: (f) => setState(() => _filter = f),
          search: _search,
          searchFocus: _searchFocus,
          onSearchDone: _listFocus.requestFocus,
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 860;
              final list = Focus(
                focusNode: _listFocus,
                autofocus: true,
                onKeyEvent: (_, event) => _onListKey(event, cards, selected),
                child: _CardTable(
                  cards: cards,
                  total: deck.cards.length,
                  selectedId: wide ? selected?.id : null,
                  rowHeight: _rowHeight,
                  scroll: _scroll,
                  onTap: (card) {
                    _listFocus.requestFocus();
                    if (wide) {
                      setState(() => _selectedId = card.id);
                    } else {
                      showCardDetail(context, card: card, deckName: deck.name);
                    }
                  },
                ),
              );
              return Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _QuickAdd(deckId: deck.id),
                          const SizedBox(height: 12),
                          Expanded(child: list),
                        ],
                      ),
                    ),
                    if (wide) ...[
                      const SizedBox(width: 24),
                      SizedBox(
                        width: 320,
                        child: selected == null
                            ? const SizedBox.shrink()
                            : _Aside(
                                key: ValueKey(selected.id),
                                card: selected,
                                deckName: deck.name,
                                onRemoved: _listFocus.requestFocus,
                              ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _DeckMenu extends StatelessWidget {
  const _DeckMenu({required this.onRename, required this.onDelete});

  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PopupMenuButton<VoidCallback>(
      key: const Key('deck-menu'),
      tooltip: 'Deck actions: rename, delete',
      position: PopupMenuPosition.under,
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        PopupMenuItem(
          key: const Key('rename-deck-button'),
          value: onRename,
          height: 34,
          child: const Text('Rename'),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          key: const Key('delete-deck-button'),
          value: onDelete,
          height: 34,
          child: Text('Delete deck…', style: TextStyle(color: t.danger)),
        ),
      ],
      child: const SizedBox(
        height: 34,
        width: 40,
        child: Center(child: MoreGlyph()),
      ),
    );
  }
}

class _FilterTab extends StatelessWidget {
  const _FilterTab({
    required this.filter,
    required this.count,
    required this.active,
    required this.onTap,
  });

  final DeckFilter filter;
  final int count;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Pressable(
      key: Key('filter-${filter.name}'),
      onTap: onTap,
      radius: 4,
      builder: (context, state) => Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: active ? t.text : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              filter.label,
              style: TextStyle(
                fontSize: 14,
                color: active || state.hovered ? t.text : t.muted,
                fontWeight: active ? FontWeight.w500 : FontWeight.w400,
              ),
            ),
            const SizedBox(width: 6),
            Text('$count', style: t.monoStyle(color: t.muted)),
          ],
        ),
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.counts,
    required this.filter,
    required this.onFilter,
    required this.search,
    required this.searchFocus,
    required this.onSearchDone,
  });

  final Map<DeckFilter, int> counts;
  final DeckFilter filter;
  final ValueChanged<DeckFilter> onFilter;
  final TextEditingController search;
  final FocusNode searchFocus;
  final VoidCallback onSearchDone;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final f in DeckFilter.values) ...[
                    _FilterTab(
                      filter: f,
                      count: counts[f] ?? 0,
                      active: f == filter,
                      onTap: () => onFilter(f),
                    ),
                    const SizedBox(width: 22),
                  ],
                ],
              ),
            ),
          ),
          SizedBox(
            width: 220,
            height: 30,
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.escape): () {
                  search.clear();
                  onSearchDone();
                },
              },
              child: Container(
                padding: const EdgeInsets.only(left: 10, right: 6),
                decoration: BoxDecoration(
                  color: t.surface,
                  borderRadius: t.corners(8),
                  border: Border.all(color: t.border),
                ),
                child: Row(
                  children: [
                    Icon(AppIcons.search, size: 14, color: t.muted),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        key: const Key('deck-search'),
                        controller: search,
                        focusNode: searchFocus,
                        autocorrect: false,
                        textInputAction: TextInputAction.search,
                        style: TextStyle(fontSize: typedFontSize(13)),
                        decoration: borderlessInput(
                          hintText: 'Search this deck',
                          hintStyle: TextStyle(
                            fontSize: typedFontSize(13),
                            color: t.muted,
                          ),
                        ),
                        onSubmitted: (_) => onSearchDone(),
                      ),
                    ),
                    const KeyCap('/'),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Dashed inline form: front, back, ↵ adds to this deck and keeps focus.
class _QuickAdd extends ConsumerStatefulWidget {
  const _QuickAdd({required this.deckId});

  final String deckId;

  @override
  ConsumerState<_QuickAdd> createState() => _QuickAddState();
}

class _QuickAddState extends ConsumerState<_QuickAdd> {
  final _front = TextEditingController();
  final _back = TextEditingController();
  final _frontFocus = FocusNode();
  final _backFocus = FocusNode();

  @override
  void dispose() {
    _front.dispose();
    _back.dispose();
    _frontFocus.dispose();
    _backFocus.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final front = _front.text.trim();
    if (front.isEmpty) {
      _frontFocus.requestFocus();
      return;
    }
    await ref
        .read(decksProvider.notifier)
        .addCard(widget.deckId, front, _back.text.trim());
    _front.clear();
    _back.clear();
    _frontFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    InputDecoration hint(String text) => borderlessInput(
      hintText: text,
      hintStyle: TextStyle(color: t.muted),
    );
    return DashedBorder(
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.fromLTRB(14, 8, 12, 8),
        child: Row(
          children: [
            Icon(AppIcons.add, size: 16, color: t.muted),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                key: const Key('quick-add-front'),
                controller: _front,
                focusNode: _frontFocus,
                decoration: hint('Front'),
                textInputAction: TextInputAction.next,
                onSubmitted: (_) => _backFocus.requestFocus(),
              ),
            ),
            const SizedBox(
              height: 20,
              child: DashedDivider(axis: Axis.vertical),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                key: const Key('quick-add-back'),
                controller: _back,
                focusNode: _backFocus,
                decoration: hint('Back'),
                onSubmitted: (_) => _add(),
              ),
            ),
            const SizedBox(width: 12),
            const KeyCap('↵'),
          ],
        ),
      ),
    );
  }
}

class _CardTable extends ConsumerWidget {
  const _CardTable({
    required this.cards,
    required this.total,
    required this.selectedId,
    required this.rowHeight,
    required this.scroll,
    required this.onTap,
  });

  final List<Flashcard> cards;
  final int total;
  final String? selectedId;
  final double rowHeight;
  final ScrollController scroll;
  final ValueChanged<Flashcard> onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final now = ref.watch(nowProvider);
    Widget cells(List<Widget> four) => Row(
      children: [
        Expanded(flex: 34, child: four[0]),
        Expanded(flex: 34, child: four[1]),
        Expanded(flex: 18, child: four[2]),
        Expanded(flex: 14, child: four[3]),
      ],
    );
    Widget heading(String label, {bool end = false}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Text(
        label,
        textAlign: end ? TextAlign.right : TextAlign.left,
        style: t.label,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: t.corners(10),
              border: Border.all(color: t.border),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: 36,
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: t.border)),
                  ),
                  child: cells([
                    heading('Front'),
                    heading('Back'),
                    heading('Due'),
                    heading('Interval', end: true),
                  ]),
                ),
                Flexible(
                  child: cards.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            total == 0 ? 'No cards yet' : 'No cards match',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: t.muted),
                          ),
                        )
                      : ListView.builder(
                          controller: scroll,
                          shrinkWrap: true,
                          itemExtent: rowHeight,
                          itemCount: cards.length,
                          itemBuilder: (_, i) => _CardRow(
                            key: ValueKey(cards[i].id),
                            card: cards[i],
                            selected: cards[i].id == selectedId,
                            last: i == cards.length - 1,
                            dueText: dueCell(cards[i], now),
                            cells: cells,
                            onTap: () => onTap(cards[i]),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: Text(
            '${cards.length} of $total',
            style: TextStyle(fontSize: 12, color: t.muted),
          ),
        ),
      ],
    );
  }
}

class _CardRow extends StatelessWidget {
  const _CardRow({
    super.key,
    required this.card,
    required this.selected,
    required this.last,
    required this.dueText,
    required this.cells,
    required this.onTap,
  });

  final Flashcard card;
  final bool selected;
  final bool last;
  final String dueText;
  final Widget Function(List<Widget>) cells;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget cell(Widget child, {bool end = false}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Align(
        alignment: end ? Alignment.centerRight : Alignment.centerLeft,
        child: child,
      ),
    );
    return Pressable(
      onTap: onTap,
      radius: 0,
      ringOffset: -2,
      builder: (context, state) => AnimatedContainer(
        duration: context.motion(120),
        decoration: BoxDecoration(
          color: selected
              ? t.raised
              : state.hovered
              ? t.sunk
              : Colors.transparent,
          border: last ? null : Border(bottom: BorderSide(color: t.border)),
        ),
        child: cells([
          cell(
            Row(
              children: [
                StatusGlyph(cardStatus(card).phase),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    card.front,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ),
          cell(
            Text(
              card.back,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: t.muted),
            ),
          ),
          cell(
            Text(
              dueText,
              maxLines: 1,
              style: TextStyle(color: dueText == 'Today' ? t.text : t.muted),
            ),
          ),
          cell(
            Text(intervalCell(card), style: t.monoStyle(color: t.muted)),
            end: true,
          ),
        ]),
      ),
    );
  }
}

class _Aside extends StatelessWidget {
  const _Aside({
    super.key,
    required this.card,
    required this.deckName,
    required this.onRemoved,
  });

  final Flashcard card;
  final String deckName;
  final VoidCallback onRemoved;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return RiseIn(
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: t.corners(10),
          border: Border.all(color: t.border),
        ),
        child: CardDetail(
          cardId: card.id,
          fallback: card,
          deckName: deckName,
          inWindow: false,
          onRemoved: onRemoved,
        ),
      ),
    );
  }
}

class _MobileDeck extends ConsumerWidget {
  const _MobileDeck({
    required this.deck,
    required this.cards,
    required this.dueCount,
    required this.counts,
    required this.filter,
    required this.onFilter,
    required this.onBack,
    required this.onSearch,
    required this.onReview,
    required this.onRenamed,
    required this.onImport,
    required this.onDelete,
  });

  final Deck deck;
  final List<Flashcard> cards;
  final int dueCount;
  final Map<DeckFilter, int> counts;
  final DeckFilter filter;
  final ValueChanged<DeckFilter> onFilter;
  final VoidCallback onBack;
  final VoidCallback onSearch;
  final VoidCallback onReview;
  final ValueChanged<String> onRenamed;
  final VoidCallback onImport;
  final VoidCallback onDelete;

  void _openMenu(BuildContext context) => showAppSheet<void>(
    context,
    title: deck.name,
    subtitle: deck.cards.length == 1 ? '1 card' : '${deck.cards.length} cards',
    builder: (sheetContext) {
      void run(VoidCallback action) {
        Navigator.of(sheetContext).pop();
        action();
      }

      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetAction(
            key: const Key('import-button'),
            label: 'Import cards…',
            onTap: () => run(onImport),
          ),
          SheetAction(
            key: const Key('delete-deck-button'),
            label: 'Delete deck…',
            danger: true,
            last: true,
            onTap: () => run(onDelete),
          ),
          const SizedBox(height: 8),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final now = ref.watch(nowProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MobileHeader(
          title: deck.name,
          titleWidget: _DeckNameField(name: deck.name, onRenamed: onRenamed),
          onBack: onBack,
          backLabel: 'All decks',
          trailing: [
            AppIconButton(
              icon: AppIcons.search,
              tooltip: 'Search',
              size: 44,
              iconSize: 18,
              onPressed: onSearch,
            ),
            Pressable(
              key: const Key('deck-menu'),
              onTap: () => _openMenu(context),
              semanticLabel: 'Deck actions: import, delete',
              builder: (_, _) => const SizedBox.square(
                dimension: 44,
                child: Center(child: MoreGlyph()),
              ),
            ),
          ],
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: t.border)),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final f in DeckFilter.values.take(4)) ...[
                  _FilterTab(
                    filter: f,
                    count: counts[f] ?? 0,
                    active: f == filter,
                    onTap: () => onFilter(f),
                  ),
                  const SizedBox(width: 22),
                ],
              ],
            ),
          ),
        ),
        Expanded(
          child: cards.isEmpty
              ? Center(
                  child: Text(
                    deck.cards.isEmpty ? 'No cards yet' : 'No cards here',
                    style: TextStyle(color: t.muted),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  itemCount: cards.length,
                  itemBuilder: (_, i) {
                    final card = cards[i];
                    final due = dueCell(card, now, short: true);
                    return GestureDetector(
                      onLongPress: () =>
                          showCardActionsSheet(context, ref, card),
                      child: ListRow(
                        key: ValueKey(card.id),
                        minHeight: 58,
                        bleed: 20,
                        last: i == cards.length - 1,
                        onTap: () => showCardEditor(context, card),
                        child: Row(
                          children: [
                            StatusGlyph(cardStatus(card).phase),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    card.front,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w500,
                                      height: 1.35,
                                    ),
                                  ),
                                  if (card.back.isNotEmpty)
                                    Text(
                                      card.back,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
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
                            Text(
                              due,
                              style: TextStyle(
                                fontSize: 13,
                                color: due == 'Today' ? t.text : t.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        PinnedAction(
          child: AppButton.cta(
            key: const Key('review-button'),
            label: dueCount == 0 ? 'Nothing due' : 'Review $dueCount',
            trailing: dueCount == 0 ? null : 'of ${deck.cards.length} cards',
            onPressed: dueCount == 0 ? null : onReview,
          ),
        ),
      ],
    );
  }
}

/// The phone deck title, renamed by typing into it: Done saves, leaving the
/// field without Done restores the stored name.
class _DeckNameField extends StatefulWidget {
  const _DeckNameField({required this.name, required this.onRenamed});

  final String name;
  final ValueChanged<String> onRenamed;

  @override
  State<_DeckNameField> createState() => _DeckNameFieldState();
}

class _DeckNameFieldState extends State<_DeckNameField> {
  late final _typed = TextEditingController(text: widget.name);
  late final _focus = FocusNode()..addListener(_restoreWhenBlurred);

  @override
  void didUpdateWidget(_DeckNameField old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus) _typed.text = widget.name;
  }

  @override
  void dispose() {
    _typed.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _restoreWhenBlurred() {
    if (!_focus.hasFocus) _typed.text = widget.name;
  }

  void _rename(String typed) {
    final name = typed.trim();
    if (name.isNotEmpty && name != widget.name) widget.onRenamed(name);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      label: 'Deck name',
      textField: true,
      child: TextField(
        key: const Key('deck-title-field'),
        controller: _typed,
        focusNode: _focus,
        maxLines: 1,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        onSubmitted: _rename,
        style: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: t.tracking(-0.2),
          color: t.text,
        ),
        decoration: borderlessInput(),
      ),
    );
  }
}
