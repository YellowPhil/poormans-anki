import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/navigation.dart';
import '../../state/providers.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_button.dart';
import '../deck/card_editor.dart';
import '../deck/new_card_dialog.dart';
import 'card_fields.dart';

/// Phone page for new cards; Save leaves, "Save and add another" stays.
class AddTab extends ConsumerStatefulWidget {
  const AddTab({
    super.key,
    this.initialDeckId,
    this.initialFront = '',
    this.onClose,
  });

  final String? initialDeckId;
  final String initialFront;

  /// Replaces the default exit: the deck it came from, else Today.
  final VoidCallback? onClose;

  @override
  ConsumerState<AddTab> createState() => _AddTabState();
}

class _AddTabState extends ConsumerState<AddTab> {
  late final _draft = CardDraft(front: widget.initialFront);
  late String? _deckId = widget.initialDeckId;
  int _added = 0;

  @override
  void initState() {
    super.initState();
    _draft.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  bool get _canSave => _deckId != null && _draft.canSave;

  void _close() {
    if (widget.onClose != null) {
      widget.onClose!();
      return;
    }
    final deckId = widget.initialDeckId;
    ref
        .read(destinationProvider.notifier)
        .go(
          deckId == null ? const TodayDestination() : DeckDestination(deckId),
        );
  }

  Future<bool> _add() async {
    if (!_canSave) return false;
    await ref
        .read(decksProvider.notifier)
        .addCard(_deckId!, _draft.frontText, _draft.backText);
    return true;
  }

  Future<void> _saveAndClose() async {
    if (await _add() && mounted) _close();
  }

  Future<void> _saveAndContinue() async {
    if (!await _add() || !mounted) return;
    setState(() => _added++);
    _draft.clear();
  }

  Future<void> _newDeck() async {
    final id = await createDeckFromDialog(context, ref);
    if (id != null && mounted) setState(() => _deckId = id);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final decks = ref.watch(decksProvider).value;
    if (decks == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (!decks.any((d) => d.id == _deckId)) {
      _deckId = decks.firstOrNull?.id;
    }
    final Deck? selected = decks.where((d) => d.id == _deckId).firstOrNull;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter, meta: true):
            _saveAndContinue,
        const SingleActivator(LogicalKeyboardKey.enter, control: true):
            _saveAndContinue,
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EditorHeader(
            title: 'New card',
            cancelKey: const Key('close-button'),
            saveKey: const Key('save-button'),
            onCancel: _close,
            onSave: _canSave ? _saveAndClose : null,
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DeckPicker(
                    decks: decks,
                    selected: selected,
                    height: 44,
                    expand: true,
                    onSelected: (id) => setState(() => _deckId = id),
                    onNewDeck: _newDeck,
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: CardFields(
                      draft: _draft,
                      fontSize: 24,
                      radius: 16,
                      expand: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: t.sidebar,
              border: Border(top: BorderSide(color: t.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _added == 0
                        ? ''
                        : _added == 1
                        ? 'Added 1 card'
                        : 'Added $_added cards',
                    key: const Key('editor-status'),
                    style: TextStyle(fontSize: 13, color: t.muted),
                  ),
                ),
                AppButton(
                  key: const Key('save-another-button'),
                  label: 'Save and add another',
                  height: 36,
                  radius: 10,
                  onPressed: _canSave ? _saveAndContinue : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
