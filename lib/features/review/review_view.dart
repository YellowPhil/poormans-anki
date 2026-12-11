import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/navigation.dart';
import '../../state/providers.dart';
import '../../state/review_session.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/card_face.dart';
import '../../widgets/chrome.dart';
import '../../widgets/dashed_divider.dart';
import '../../widgets/key_cap.dart';
import '../../widgets/motion.dart';
import '../../widgets/pressable.dart';
import '../../widgets/toast.dart';
import '../deck/card_editor.dart';
import 'rating_bar.dart';
import 'review_queue.dart';
import 'session_done.dart';

/// Desktop review. Keys: SPACE reveals, 1-4 rate, Z undoes the last rating,
/// E edits, ESC ends the session. [deckId] null reviews every deck.
class ReviewView extends ConsumerStatefulWidget {
  const ReviewView({super.key, this.deckId});

  final String? deckId;

  @override
  ConsumerState<ReviewView> createState() => _ReviewViewState();
}

class _ReviewViewState extends ConsumerState<ReviewView> {
  final _focus = FocusNode(debugLabel: 'review');
  String? _revealedCardId;

  @override
  void initState() {
    super.initState();
    restartStaleSession(ref);
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  bool _isRevealed(Flashcard card) =>
      card.back.isEmpty || _revealedCardId == card.id;

  void _reveal(Flashcard? card) {
    if (card == null) return;
    setState(() => _revealedCardId = card.id);
  }

  void _rate(Flashcard? card, Rating rating) {
    if (card == null || !_isRevealed(card)) return;
    setState(() => _revealedCardId = null);
    ref.read(reviewSessionProvider.notifier).rate(card, rating);
    _focus.requestFocus();
  }

  void _undo() {
    final pending = ref.read(reviewSessionProvider).pending;
    if (pending == null) return;
    ref.read(reviewSessionProvider.notifier).undo();
    setState(() => _revealedCardId = pending.card.id);
    _focus.requestFocus();
  }

  Future<void> _edit(Flashcard? card) async {
    if (card == null) return;
    await showCardEditor(context, card);
    if (mounted) _focus.requestFocus();
  }

  void _end() =>
      ref.read(destinationProvider.notifier).go(const TodayDestination());

  static const _digits = [
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.digit4,
  ];

  @override
  Widget build(BuildContext context) {
    final decks = ref.watch(decksProvider);
    if (decks.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    final queue = ref.watch(reviewQueueProvider(widget.deckId));
    final pending = ref.watch(reviewSessionProvider.select((s) => s.pending));
    final now = ref.watch(nowProvider);
    final card = queue.current;
    final deckNames = {
      for (final d in decks.value ?? const <Deck>[]) d.id: d.name,
    };
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): () => _reveal(card),
        for (final (i, key) in _digits.indexed)
          SingleActivator(key): () => _rate(card, Rating.values[i]),
        const SingleActivator(LogicalKeyboardKey.keyZ): _undo,
        const SingleActivator(LogicalKeyboardKey.keyE): () => _edit(card),
        const SingleActivator(LogicalKeyboardKey.escape): _end,
      },
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              icon: AppIcons.today,
              parent: 'Today',
              onParent: _end,
              title: 'Review',
              progress: queue.progress,
              actions: [
                _Count(done: queue.done, total: queue.total),
                AppButton(
                  label: 'End',
                  kind: ButtonKind.text,
                  keyLabel: 'ESC',
                  onPressed: _end,
                ),
              ],
            ),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: card == null
                        ? const SessionDone(compact: false)
                        : _CardPane(
                            key: ValueKey(card.id),
                            card: card,
                            deckName: deckNames[card.deckId] ?? '',
                            revealed: _isRevealed(card),
                            intervals: nextIntervals(card, now),
                            onReveal: () => _reveal(card),
                            onRate: (rating) => _rate(card, rating),
                            onEdit: () => _edit(card),
                          ),
                  ),
                  if (pending != null)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 24,
                      child: Center(
                        child: Toast(
                          key: ValueKey(pending),
                          message: pendingMessage(pending, now),
                          onUndo: _undo,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count({required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$done',
            style: TextStyle(color: t.text),
          ),
          TextSpan(text: ' / $total'),
        ],
      ),
      style: t.monoStyle(),
    );
  }
}

class _CardPane extends StatelessWidget {
  const _CardPane({
    super.key,
    required this.card,
    required this.deckName,
    required this.revealed,
    required this.intervals,
    required this.onReveal,
    required this.onRate,
    required this.onEdit,
  });

  final Flashcard card;
  final String deckName;
  final bool revealed;
  final Map<Rating, Duration> intervals;
  final VoidCallback onReveal;
  final ValueChanged<Rating> onRate;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 32, 24, 72),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: [
                    Icon(AppIcons.deck, size: 15, color: t.muted),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        deckName,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: t.text),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: t.surface,
                  borderRadius: t.corners(10),
                  border: Border.all(color: t.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(32, 30, 20, 30),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: CardFace(
                              card.front,
                              style: TextStyle(
                                fontSize: 26,
                                letterSpacing: t.tracking(-0.3),
                                height: 1.35,
                                color: t.text,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          _CardActions(card: card, onEdit: onEdit),
                        ],
                      ),
                    ),
                    if (revealed) ...[
                      if (card.back.isNotEmpty) ...[
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 32),
                          child: DashedDivider(),
                        ),
                        RiseIn(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(32, 30, 32, 34),
                            child: CardFace(
                              card.back,
                              style: TextStyle(
                                fontSize: 21,
                                letterSpacing: t.tracking(-0.2),
                                height: 1.4,
                                color: t.text,
                              ),
                            ),
                          ),
                        ),
                      ],
                      RatingBar(intervals: intervals, onRate: onRate),
                    ] else
                      _NextSide(onTap: onReveal),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NextSide extends StatelessWidget {
  const _NextSide({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Pressable(
      key: const Key('show-answer'),
      onTap: onTap,
      radius: 0,
      ringOffset: -2,
      builder: (context, state) => AnimatedContainer(
        duration: context.motion(120),
        constraints: const BoxConstraints(minHeight: 52),
        decoration: BoxDecoration(
          color: state.hovered ? t.hover : t.sunk,
          border: Border(top: BorderSide(color: t.border)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('↓', style: TextStyle(color: t.muted)),
            const SizedBox(width: 10),
            const Text(
              'Next side',
              style: TextStyle(fontWeight: FontWeight.w500),
            ),
            const SizedBox(width: 10),
            const KeyCap('SPACE'),
          ],
        ),
      ),
    );
  }
}

class _CardActions extends ConsumerWidget {
  const _CardActions({required this.card, required this.onEdit});

  final Flashcard card;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    return MenuAnchor(
      alignmentOffset: const Offset(-120, 4),
      menuChildren: [
        MenuItemButton(
          onPressed: onEdit,
          trailingIcon: const KeyCap('E'),
          child: const Text('Edit'),
        ),
        MenuItemButton(
          key: const Key('card-actions-remove'),
          onPressed: () => confirmRemoveCard(context, ref, card),
          child: Text('Remove', style: TextStyle(color: t.danger)),
        ),
      ],
      builder: (context, controller, _) => Pressable(
        key: Key('card-actions-${card.id}'),
        tooltip: 'Card actions',
        semanticLabel: 'Card actions',
        onTap: () => controller.isOpen ? controller.close() : controller.open(),
        builder: (context, state) => Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: state.hovered ? t.hover : Colors.transparent,
            borderRadius: t.corners(6),
          ),
          child: const MoreGlyph(),
        ),
      ),
    );
  }
}
