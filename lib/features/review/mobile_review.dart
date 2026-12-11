import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
import '../../widgets/motion.dart';
import '../../widgets/pressable.dart';
import '../deck/card_editor.dart';
import 'rating_bar.dart';
import 'review_queue.dart';
import 'session_done.dart';

/// Phone review: the card is as tall as its text and rests above the
/// screen's centre, ratings follow the answer. A tap anywhere around the card
/// reveals the answer. [deckId] null reviews every
/// deck.
class MobileReview extends ConsumerStatefulWidget {
  const MobileReview({super.key, this.deckId});

  final String? deckId;

  @override
  ConsumerState<MobileReview> createState() => _MobileReviewState();
}

class _MobileReviewState extends ConsumerState<MobileReview> {
  String? _revealedCardId;

  @override
  void initState() {
    super.initState();
    restartStaleSession(ref);
  }

  bool _isRevealed(Flashcard card) =>
      card.back.isEmpty || _revealedCardId == card.id;

  void _rate(Flashcard card, Rating rating) {
    setState(() => _revealedCardId = null);
    ref.read(reviewSessionProvider.notifier).rate(card, rating);
  }

  void _undo() {
    final pending = ref.read(reviewSessionProvider).pending;
    if (pending == null) return;
    ref.read(reviewSessionProvider.notifier).undo();
    setState(() => _revealedCardId = pending.card.id);
  }

  void _end() =>
      ref.read(destinationProvider.notifier).go(const TodayDestination());

  Future<void> _showActions(Flashcard card, String deckName) =>
      showAppSheet<void>(
        context,
        title: card.front,
        subtitle: [if (card.back.isNotEmpty) card.back, deckName].join(' · '),
        builder: (sheetContext) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SheetAction(
              label: 'Edit',
              onTap: () {
                Navigator.of(sheetContext).pop();
                showCardEditor(context, card);
              },
            ),
            SheetAction(
              key: const Key('card-actions-remove'),
              label: 'Remove',
              danger: true,
              last: true,
              onTap: () {
                Navigator.of(sheetContext).pop();
                confirmRemoveCard(context, ref, card);
              },
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final decks = ref.watch(decksProvider);
    if (decks.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    final queue = ref.watch(reviewQueueProvider(widget.deckId));
    final pending = ref.watch(reviewSessionProvider.select((s) => s.pending));
    final card = queue.current;
    final deckNames = {
      for (final d in decks.value ?? const <Deck>[]) d.id: d.name,
    };
    final deckName = card == null ? 'Review' : deckNames[card.deckId] ?? '';
    final count = Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '${queue.done}',
            style: TextStyle(color: t.text, fontWeight: FontWeight.w500),
          ),
          TextSpan(text: ' / ${queue.total}'),
        ],
      ),
      style: t.monoStyle(fontSize: 13),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MobileHeader(
          title: deckName,
          onBack: _end,
          backLabel: 'End session',
          progress: queue.progress,
          titleWidget: Row(
            children: [
              Icon(AppIcons.deck, size: 15, color: t.muted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  deckName,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
          trailing: [
            Padding(padding: const EdgeInsets.only(right: 8), child: count),
          ],
        ),
        Expanded(
          child: card == null
              ? const SessionDone(compact: true)
              : GestureDetector(
                  key: const Key('review-card'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _revealedCardId = card.id),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                    child: _CardPlacement(
                      key: ValueKey(card.id),
                      revealed: _isRevealed(card),
                      child: _CardSheet(
                        card: card,
                        revealed: _isRevealed(card),
                        onReveal: () =>
                            setState(() => _revealedCardId = card.id),
                        onRate: (rating) => _rate(card, rating),
                        onActions: () =>
                            _showActions(card, deckNames[card.deckId] ?? ''),
                      ),
                    ),
                  ),
                ),
        ),
        if (card != null || pending != null)
          _SessionLine(
            undoneRating: pending?.rating,
            onUndo: _undo,
            cardsLeft: card == null ? null : queue.due.length,
          ),
      ],
    );
  }
}

const _upperShare = 0.3;

/// Rests the card above the centre: [_upperShare] of the free height goes
/// above it. The top edge found for the front is held once the answer shows,
/// unless the grown card would no longer fit.
class _CardPlacement extends SingleChildRenderObjectWidget {
  const _CardPlacement({super.key, required this.revealed, super.child});

  final bool revealed;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderCardPlacement(isRevealed: revealed);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderCardPlacement renderObject,
  ) {
    if (renderObject.isRevealed == revealed) return;
    renderObject
      ..isRevealed = revealed
      ..markNeedsLayout();
  }
}

class _RenderCardPlacement extends RenderShiftedBox {
  _RenderCardPlacement({required this.isRevealed}) : super(null);

  /// The caller marks layout dirty after changing it.
  bool isRevealed;
  double? _frontTop;

  @override
  void performLayout() {
    size = constraints.biggest;
    final card = child;
    if (card == null) return;
    card.layout(
      BoxConstraints(
        minWidth: size.width,
        maxWidth: size.width,
        maxHeight: size.height,
      ),
      parentUsesSize: true,
    );
    final freeHeight = size.height - card.size.height;
    final heldTop = _frontTop;
    final top = isRevealed && heldTop != null && heldTop <= freeHeight
        ? heldTop
        : freeHeight * _upperShare;
    if (!isRevealed) _frontTop = top;
    (card.parentData! as BoxParentData).offset = Offset(0, top);
  }
}

double _frontFontSize(String front) => switch (front.length) {
  <= 24 => 44,
  <= 80 => 32,
  _ => 28,
};

double _backFontSize(String back) => switch (back.length) {
  <= 24 => 34,
  <= 80 => 28,
  _ => 20,
};

const _scrollFadeHeight = 24.0;

class _CardSheet extends StatelessWidget {
  const _CardSheet({
    required this.card,
    required this.revealed,
    required this.onReveal,
    required this.onRate,
    required this.onActions,
  });

  final Flashcard card;
  final bool revealed;
  final VoidCallback onReveal;
  final ValueChanged<Rating> onRate;
  final VoidCallback onActions;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final frontFontSize = _frontFontSize(card.front);
    final backFontSize = _backFontSize(card.back);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: t.corners(16),
        border: Border.all(color: t.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 4, 0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Pressable(
                  key: Key('card-actions-${card.id}'),
                  onTap: onActions,
                  semanticLabel: 'Card actions',
                  builder: (_, _) => const SizedBox.square(
                    dimension: 44,
                    child: Center(child: MoreGlyph()),
                  ),
                ),
              ],
            ),
          ),
          Flexible(
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: const [Colors.white, Colors.white, Colors.transparent],
                stops: [
                  0,
                  bounds.height <= _scrollFadeHeight
                      ? 0
                      : 1 - _scrollFadeHeight / bounds.height,
                  1,
                ],
              ).createShader(bounds),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  28,
                  4,
                  28,
                  _scrollFadeHeight,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CardFace(
                      card.front,
                      selectable: false,
                      style: TextStyle(
                        fontSize: frontFontSize,
                        letterSpacing: t.tracking(-frontFontSize / 48),
                        height: 1.2,
                        color: t.text,
                      ),
                    ),
                    if (revealed && card.back.isNotEmpty) ...[
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 18),
                        child: DashedDivider(),
                      ),
                      RiseIn(
                        child: CardFace(
                          card.back,
                          selectable: false,
                          style: TextStyle(
                            fontSize: backFontSize,
                            letterSpacing: t.tracking(-backFontSize / 60),
                            height: backFontSize > 24 ? 1.25 : 1.45,
                            color: t.text,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: revealed
                ? RatingButtons(onRate: onRate)
                : AppButton(
                    key: const Key('show-answer'),
                    label: 'Show answer',
                    onPressed: onReveal,
                    height: 52,
                    radius: 12,
                    fontSize: 15,
                    expand: true,
                  ),
          ),
        ],
      ),
    );
  }
}

class _SessionLine extends StatelessWidget {
  const _SessionLine({
    required this.undoneRating,
    required this.onUndo,
    required this.cardsLeft,
  });

  /// Null once the last rating is saved and can no longer be undone.
  final Rating? undoneRating;
  final VoidCallback onUndo;
  final int? cardsLeft;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final undoneRating = this.undoneRating;
    final cardsLeft = this.cardsLeft;
    return SizedBox(
      height: 48,
      child: Padding(
        padding: const EdgeInsets.only(left: 16, right: 28),
        child: Row(
          children: [
            if (undoneRating != null)
              AppButton(
                key: const Key('review-undo'),
                label: 'Undo ${ratingLabel(undoneRating)}',
                icon: AppIcons.undo,
                kind: ButtonKind.text,
                height: 44,
                fontSize: 13,
                onPressed: onUndo,
              ),
            const Spacer(),
            if (cardsLeft != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  '$cardsLeft left',
                  style: TextStyle(fontSize: 13, color: t.muted),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
