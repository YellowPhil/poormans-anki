import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/providers.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_button.dart';
import '../../widgets/card_face.dart';
import '../../widgets/chrome.dart';
import '../../widgets/dashed_divider.dart';
import '../../widgets/motion.dart';
import '../../widgets/pressable.dart';
import 'card_editor.dart';
import 'card_menu.dart';
import 'card_status.dart';
import 'status_glyph.dart';

Future<void> showCardDetail(
  BuildContext context, {
  required Flashcard card,
  required String deckName,
}) => showWindow<void>(
  context,
  (_) => WindowPanel(
    width: 520,
    background: context.tokens.surface,
    child: CardDetail(cardId: card.id, fallback: card, deckName: deckName),
  ),
);

/// Front, back, facts and actions of one card. Re-reads the card by id so
/// an edit made from its own Edit button shows at once.
class CardDetail extends ConsumerWidget {
  const CardDetail({
    super.key,
    required this.cardId,
    required this.fallback,
    required this.deckName,
    this.onRemoved,
    this.inWindow = true,
  });

  final String cardId;
  final Flashcard fallback;
  final String deckName;
  final VoidCallback? onRemoved;

  /// Inside a window, Remove also closes it.
  final bool inWindow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final card =
        ref.watch(allCardsProvider).where((c) => c.id == cardId).firstOrNull ??
        fallback;
    final now = ref.watch(nowProvider);
    final phase = cardStatus(card).phase;
    final face = TextStyle(
      fontSize: 21,
      height: 1.4,
      letterSpacing: t.tracking(-0.2),
      color: t.text,
    );
    Future<void> remove() async {
      if (!await removeCardAfterConfirm(context, ref, card)) return;
      onRemoved?.call();
      if (inWindow && context.mounted) Navigator.of(context).pop();
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyE): () =>
            showCardEditor(context, card),
      },
      child: Focus(
        autofocus: inWindow,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 24, 24, 22),
                      child: CardFace(card.front, style: face),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 24),
                      child: DashedDivider(),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 22, 24, 26),
                      child: card.back.isEmpty
                          ? Text(
                              'No back side',
                              style: face.copyWith(color: t.muted),
                            )
                          : CardFace(card.back, style: face),
                    ),
                  ],
                ),
              ),
            ),
            _Fact(
              label: 'Status',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  StatusGlyph(phase),
                  const SizedBox(width: 8),
                  Text(switch (phase) {
                    CardPhase.fresh => 'NEW',
                    CardPhase.learning => 'LEARNING',
                    CardPhase.review => 'REVIEW',
                  }, style: t.label.copyWith(color: t.text)),
                ],
              ),
            ),
            _Fact(label: 'Deck', child: Text(deckName)),
            _Fact(label: 'Due', child: Text(dueCell(card, now))),
            _Fact(label: 'Interval', child: Text(intervalLong(card))),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: t.sunk,
                border: Border(top: BorderSide(color: t.border)),
              ),
              child: Row(
                children: [
                  AppButton(
                    key: const Key('card-detail-edit'),
                    label: 'Edit',
                    keyLabel: 'E',
                    onPressed: () => showCardEditor(context, card),
                  ),
                  const Spacer(),
                  Pressable(
                    key: const Key('card-detail-remove'),
                    onTap: remove,
                    builder: (context, state) => AnimatedContainer(
                      duration: context.motion(120),
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: state.hovered ? t.hover : Colors.transparent,
                        borderRadius: t.corners(8),
                      ),
                      child: Text(
                        'Remove',
                        style: TextStyle(
                          color: t.danger,
                          fontWeight: FontWeight.w500,
                        ),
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

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      constraints: const BoxConstraints(minHeight: 36),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: t.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: TextStyle(fontSize: 13, color: t.muted)),
          ),
          DefaultTextStyle.merge(
            style: TextStyle(fontSize: 13, color: t.text),
            child: child,
          ),
        ],
      ),
    );
  }
}
