import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';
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

/// Phone review: the lower half of the card reveals the answer, ratings sit
/// at the card's bottom edge with Good widest. [deckId] null reviews every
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
    final now = ref.watch(nowProvider);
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
              : Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
                  child: _CardSheet(
                    key: ValueKey(card.id),
                    card: card,
                    revealed: _isRevealed(card),
                    intervals: nextIntervals(card, now),
                    onReveal: () => setState(() => _revealedCardId = card.id),
                    onRate: (rating) => _rate(card, rating),
                    onActions: () =>
                        _showActions(card, deckNames[card.deckId] ?? ''),
                  ),
                ),
        ),
        if (card != null || pending != null)
          _Footer(
            status: pending == null
                ? '${queue.due.length} left'
                : pendingMessage(pending, now),
            onUndo: pending == null ? null : _undo,
            onEdit: card == null ? null : () => showCardEditor(context, card),
          ),
      ],
    );
  }
}

class _CardSheet extends StatelessWidget {
  const _CardSheet({
    super.key,
    required this.card,
    required this.revealed,
    required this.intervals,
    required this.onReveal,
    required this.onRate,
    required this.onActions,
  });

  final Flashcard card;
  final bool revealed;
  final Map<Rating, Duration> intervals;
  final VoidCallback onReveal;
  final ValueChanged<Rating> onRate;
  final VoidCallback onActions;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: t.corners(16),
        border: Border.all(color: t.border),
      ),
      child: Column(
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
          Expanded(
            child: GestureDetector(
              key: const Key('review-card'),
              behavior: HitTestBehavior.opaque,
              onTap: onReveal,
              child: _Side(
                markdown: card.front,
                padding: const EdgeInsets.fromLTRB(28, 0, 28, 16),
                style: TextStyle(
                  fontSize: 38,
                  letterSpacing: t.tracking(-0.8),
                  height: 1.2,
                  color: t.text,
                ),
              ),
            ),
          ),
          if (card.back.isNotEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: DashedDivider(),
            ),
          if (!revealed)
            Expanded(
              child: Pressable(
                key: const Key('show-answer'),
                onTap: onReveal,
                radius: 0,
                ringOffset: -2,
                builder: (context, state) => Container(
                  color: state.pressed ? t.hover : t.sunk,
                  alignment: Alignment.center,
                  child: Text(
                    'Tap to reveal',
                    style: TextStyle(fontSize: 15, color: t.muted),
                  ),
                ),
              ),
            )
          else ...[
            if (card.back.isNotEmpty)
              Expanded(
                child: RiseIn(
                  child: _Side(
                    markdown: card.back,
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    style: TextStyle(
                      fontSize: 30,
                      letterSpacing: t.tracking(-0.5),
                      height: 1.25,
                      color: t.text,
                    ),
                  ),
                ),
              ),
            RatingBar(
              intervals: intervals,
              onRate: onRate,
              height: 76,
              showKeys: false,
              goodFlex: 16,
              labelSize: 16,
            ),
          ],
        ],
      ),
    );
  }
}

/// Vertically centred card side that scrolls when the text outgrows it.
class _Side extends StatelessWidget {
  const _Side({
    required this.markdown,
    required this.padding,
    required this.style,
  });

  final String markdown;
  final EdgeInsets padding;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      padding: padding,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: (constraints.maxHeight - padding.vertical).clamp(
            0,
            double.infinity,
          ),
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: CardFace(markdown, style: style, selectable: false),
        ),
      ),
    ),
  );
}

class _Footer extends StatelessWidget {
  const _Footer({
    required this.status,
    required this.onUndo,
    required this.onEdit,
  });

  final String status;
  final VoidCallback? onUndo;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SizedBox(
      height: 48,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            SizedBox(
              width: 96,
              child: Align(
                alignment: Alignment.centerLeft,
                child: AppButton(
                  key: const Key('review-undo'),
                  label: 'Undo',
                  icon: AppIcons.undo,
                  kind: ButtonKind.text,
                  height: 44,
                  fontSize: 13,
                  onPressed: onUndo,
                ),
              ),
            ),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  status,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: t.muted),
                ),
              ),
            ),
            SizedBox(
              width: 96,
              child: Align(
                alignment: Alignment.centerRight,
                child: AppButton(
                  label: 'Edit',
                  kind: ButtonKind.text,
                  height: 44,
                  fontSize: 13,
                  onPressed: onEdit,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
