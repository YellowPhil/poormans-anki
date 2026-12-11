import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/providers.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_button.dart';
import '../../widgets/chrome.dart';
import '../../widgets/key_cap.dart';
import 'card_editor.dart';

enum CardAction { edit, remove }

/// Resolves true once the card is gone.
Future<bool> removeCardAfterConfirm(
  BuildContext context,
  WidgetRef ref,
  Flashcard card,
) async {
  final confirmed = await confirmDestructive(
    context,
    title: 'Remove card?',
    body:
        '“${card.front}” and its review history are removed on every synced '
        'device.',
    action: 'Remove',
    confirmKey: const Key('confirm-remove'),
  );
  if (!confirmed) return false;
  await ref.read(decksProvider.notifier).deleteCard(card);
  return true;
}

/// Phone sheet with the card's actions; only Edit and Remove exist in the
/// domain, so bury, move and reset are not offered.
Future<void> showCardActionsSheet(
  BuildContext context,
  WidgetRef ref,
  Flashcard card, {
  VoidCallback? onRemoved,
}) {
  final deckName =
      ref
          .read(decksProvider)
          .value
          ?.where((d) => d.id == card.deckId)
          .firstOrNull
          ?.name ??
      '';
  return showAppSheet<void>(
    context,
    title: card.front,
    subtitle: [if (card.back.isNotEmpty) card.back, deckName].join(' · '),
    builder: (sheetContext) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetAction(
          key: const Key('sheet-edit'),
          label: 'Edit',
          onTap: () {
            Navigator.of(sheetContext).pop();
            showCardEditor(context, card);
          },
        ),
        SheetAction(
          key: const Key('sheet-remove'),
          label: 'Remove',
          danger: true,
          last: true,
          onTap: () async {
            Navigator.of(sheetContext).pop();
            if (await removeCardAfterConfirm(context, ref, card)) {
              onRemoved?.call();
            }
          },
        ),
        const SizedBox(height: 8),
      ],
    ),
  );
}

/// `•••` trigger: a menu on desktop, the actions sheet on phones.
class CardMenuButton extends ConsumerWidget {
  const CardMenuButton({
    super.key,
    required this.card,
    this.onRemoved,
    this.color,
    this.size = 20,
  });

  final Flashcard card;
  final VoidCallback? onRemoved;

  /// Defaults to [DesignTokens.muted].
  final Color? color;
  final double size;

  Future<void> _onSelected(
    BuildContext context,
    WidgetRef ref,
    CardAction action,
  ) async {
    switch (action) {
      case CardAction.edit:
        await showCardEditor(context, card);
      case CardAction.remove:
        if (await removeCardAfterConfirm(context, ref, card)) {
          onRemoved?.call();
        }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    if (MediaQuery.sizeOf(context).width < 880) {
      return AppIconButton(
        key: Key('card-menu-${card.id}'),
        icon: Icons.more_horiz_rounded,
        tooltip: 'Card actions',
        size: 44,
        iconSize: size,
        color: color,
        onPressed: () =>
            showCardActionsSheet(context, ref, card, onRemoved: onRemoved),
      );
    }
    return PopupMenuButton<CardAction>(
      key: Key('card-menu-${card.id}'),
      tooltip: 'Card actions',
      padding: EdgeInsets.zero,
      position: PopupMenuPosition.under,
      onSelected: (a) => _onSelected(context, ref, a),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: CardAction.edit,
          height: 34,
          child: Row(
            children: [
              const Expanded(child: Text('Edit')),
              const KeyCap('E'),
            ],
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: CardAction.remove,
          height: 34,
          child: Row(
            children: [
              Expanded(
                child: Text('Remove', style: TextStyle(color: t.danger)),
              ),
              const KeyCap('⌫'),
            ],
          ),
        ),
      ],
      child: SizedBox(
        height: 34,
        width: 40,
        child: Center(child: MoreGlyph(color: color)),
      ),
    );
  }
}
