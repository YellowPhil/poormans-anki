import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';

import '../../theme/design_tokens.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/dashed_divider.dart';
import '../../widgets/soft_keyboard.dart';

/// Owns the front/back controllers and focus of one editor; the host decides
/// what saving means.
class CardDraft {
  CardDraft({String front = '', String back = ''})
    : front = TextEditingController(text: front),
      back = TextEditingController(text: back);

  final TextEditingController front;
  final TextEditingController back;
  final frontFocus = FocusNode();
  final backFocus = FocusNode();

  String get frontText => front.text.trim();
  String get backText => back.text.trim();
  bool get canSave => frontText.isNotEmpty;

  void clear() {
    front.clear();
    back.clear();
    frontFocus.requestFocus();
  }

  void addListener(VoidCallback listener) {
    front.addListener(listener);
    back.addListener(listener);
  }

  void dispose() {
    front.dispose();
    back.dispose();
    frontFocus.dispose();
    backFocus.dispose();
  }
}

/// FRONT and BACK in one surface, split by a dashed line.
class CardFields extends StatelessWidget {
  const CardFields({
    super.key,
    required this.draft,
    this.fontSize = 21,
    this.radius = 10,
    this.expand = false,
    this.autofocus = true,
  });

  final CardDraft draft;
  final double fontSize;
  final double radius;

  /// Fill the available height, splitting it between the two sides.
  final bool expand;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget side(
      String label,
      Key key,
      TextEditingController controller,
      FocusNode focus,
      String hint, {
      bool first = false,
    }) {
      final field = TextField(
        key: key,
        controller: controller,
        focusNode: focus,
        autofocus: first && autofocus && canAutofocusFields,
        textCapitalization: TextCapitalization.sentences,
        maxLines: expand ? null : 4,
        minLines: expand ? null : 2,
        expands: expand,
        textAlignVertical: TextAlignVertical.top,
        style: TextStyle(
          fontSize: fontSize,
          height: 1.35,
          letterSpacing: t.tracking(fontSize > 22 ? -0.3 : -0.2),
          color: t.text,
        ),
        decoration: borderlessInput(
          hintText: hint,
          hintStyle: TextStyle(color: t.muted, fontSize: fontSize),
        ),
      );
      final body = Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionLabel(label),
            const SizedBox(height: 6),
            if (expand) Expanded(child: field) else field,
          ],
        ),
      );
      return expand ? Expanded(child: body) : body;
    }

    return Container(
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: t.corners(radius),
        border: Border.all(color: t.border),
      ),
      child: Column(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          side(
            'Front',
            const Key('card-front-field'),
            draft.front,
            draft.frontFocus,
            'Question',
            first: true,
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: DashedDivider(),
          ),
          side(
            'Back',
            const Key('card-back-field'),
            draft.back,
            draft.backFocus,
            'Type the answer',
          ),
        ],
      ),
    );
  }
}

/// Deck selector: a bordered button showing the deck, opening a menu of
/// decks plus `New deck…`.
class DeckPicker extends StatelessWidget {
  const DeckPicker({
    super.key,
    required this.decks,
    required this.selected,
    required this.onSelected,
    required this.onNewDeck,
    this.height = 30,
    this.expand = false,
  });

  final List<Deck> decks;
  final Deck? selected;
  final ValueChanged<String> onSelected;
  final VoidCallback onNewDeck;
  final double height;
  final bool expand;

  static const _newDeck = '__new_deck__';

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PopupMenuButton<String>(
      key: const Key('deck-chip'),
      tooltip: 'Deck',
      position: PopupMenuPosition.under,
      onSelected: (value) =>
          value == _newDeck ? onNewDeck() : onSelected(value),
      itemBuilder: (_) => [
        for (final d in decks) PopupMenuItem(value: d.id, child: Text(d.name)),
        const PopupMenuDivider(),
        const PopupMenuItem(value: _newDeck, child: Text('New deck…')),
      ],
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: t.corners(expand ? 12 : 8),
          border: Border.all(color: t.border),
        ),
        child: Row(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          children: [
            Icon(AppIcons.deck, size: expand ? 16 : 14, color: t.muted),
            const SizedBox(width: 8),
            Flexible(
              fit: expand ? FlexFit.tight : FlexFit.loose,
              child: Text(
                selected?.name ?? 'No deck',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: expand ? 15 : 13,
                  fontWeight: expand ? FontWeight.w500 : FontWeight.w400,
                  color: t.text,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text('▾', style: TextStyle(color: t.muted)),
          ],
        ),
      ),
    );
  }
}
