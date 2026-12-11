import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/navigation.dart';
import '../../state/providers.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_button.dart';
import '../../widgets/chrome.dart';
import '../add/card_fields.dart';
import '../add/new_deck_dialog.dart';

const _phoneWidth = 880.0;

/// Phones open the full-screen Add page instead of a window.
Future<void> showNewCardDialog(
  BuildContext context, {
  String? deckId,
  String front = '',
}) async {
  if (MediaQuery.sizeOf(context).width < _phoneWidth) {
    ProviderScope.containerOf(context)
        .read(destinationProvider.notifier)
        .go(AddDestination(deckId: deckId, front: front));
    return;
  }
  await showWindow<void>(
    context,
    (_) => NewCardWindow(initialDeckId: deckId, initialFront: front),
  );
}

Future<String?> createDeckFromDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  final name = await showNewDeckDialog(context);
  if (name == null) return null;
  final deck = await ref.read(decksProvider.notifier).createDeck(name);
  return deck.id;
}

class NewCardWindow extends ConsumerStatefulWidget {
  const NewCardWindow({super.key, this.initialDeckId, this.initialFront = ''});

  final String? initialDeckId;
  final String initialFront;

  @override
  ConsumerState<NewCardWindow> createState() => _NewCardWindowState();
}

class _NewCardWindowState extends ConsumerState<NewCardWindow> {
  late final _draft = CardDraft(front: widget.initialFront);
  late String? _deckId = widget.initialDeckId;
  bool _keepOpen = true;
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

  Future<void> _save() async {
    final deckId = _deckId;
    if (deckId == null || !_draft.canSave) return;
    await ref
        .read(decksProvider.notifier)
        .addCard(deckId, _draft.frontText, _draft.backText);
    if (!mounted) return;
    if (!_keepOpen) {
      Navigator.of(context).pop();
      return;
    }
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
    final decks = ref.watch(decksProvider).value ?? const <Deck>[];
    if (!decks.any((d) => d.id == _deckId)) {
      _deckId = decks.firstOrNull?.id;
    }
    final selected = decks.where((d) => d.id == _deckId).firstOrNull;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter, meta: true): _save,
        const SingleActivator(LogicalKeyboardKey.enter, control: true): _save,
      },
      child: WindowPanel(
        width: 600,
        title: 'New card',
        titleTrailing: DeckPicker(
          decks: decks,
          selected: selected,
          onSelected: (id) => setState(() => _deckId = id),
          onNewDeck: _newDeck,
        ),
        footer: Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  SizedBox.square(
                    dimension: 18,
                    child: Checkbox(
                      key: const Key('keep-open'),
                      value: _keepOpen,
                      onChanged: (v) => setState(() => _keepOpen = v ?? true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      _added == 0
                          ? 'Keep open to add another'
                          : 'Added $_added to ${selected?.name ?? 'deck'}',
                      key: const Key('editor-status'),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: t.muted),
                    ),
                  ),
                ],
              ),
            ),
            AppButton(
              label: 'Cancel',
              kind: ButtonKind.text,
              keyLabel: 'ESC',
              onPressed: () => Navigator.of(context).pop(),
            ),
            const SizedBox(width: 8),
            AppButton(
              key: const Key('save-button'),
              label: 'Save',
              kind: ButtonKind.fill,
              keyLabel: '⌘↵',
              onPressed: _draft.canSave && selected != null ? _save : null,
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: CardFields(draft: _draft),
        ),
      ),
    );
  }
}
