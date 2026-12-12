import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/providers.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/pressable.dart';
import '../add/card_fields.dart';
import 'card_menu.dart';

/// Phones push a full-screen page; wider layouts open a window.
Future<void> showCardEditor(BuildContext context, Flashcard card) {
  if (MediaQuery.sizeOf(context).width < 880) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => Scaffold(
          body: SafeArea(child: CardEditor(card: card, compact: true)),
        ),
      ),
    );
  }
  return showWindow<void>(context, (_) => CardEditor(card: card));
}

class CardEditor extends ConsumerStatefulWidget {
  const CardEditor({super.key, required this.card, this.compact = false});

  final Flashcard card;
  final bool compact;

  @override
  ConsumerState<CardEditor> createState() => _CardEditorState();
}

class _CardEditorState extends ConsumerState<CardEditor> {
  late final _draft = CardDraft(
    front: widget.card.front,
    back: widget.card.back,
  );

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
    if (!_draft.canSave) return;
    await ref
        .read(decksProvider.notifier)
        .updateCard(widget.card, _draft.frontText, _draft.backText);
    if (mounted) Navigator.of(context).pop();
  }

  void _cancel() => Navigator.of(context).pop();

  Future<void> _remove() async {
    if (!await removeCardAfterConfirm(context, ref, widget.card)) return;
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final deckName =
        ref
            .watch(decksProvider)
            .value
            ?.where((d) => d.id == widget.card.deckId)
            .firstOrNull
            ?.name ??
        '';
    final bindings = {
      const SingleActivator(LogicalKeyboardKey.enter, meta: true): _save,
      const SingleActivator(LogicalKeyboardKey.enter, control: true): _save,
    };
    if (widget.compact) {
      return CallbackShortcuts(
        bindings: bindings,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            EditorHeader(
              title: 'Edit card',
              onCancel: _cancel,
              onSave: _draft.canSave ? _save : null,
              saveKey: const Key('card-editor-save'),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: CardFields(
                  draft: _draft,
                  fontSize: 24,
                  radius: 16,
                  expand: true,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Row(
                children: [
                  Icon(AppIcons.deck, size: 14, color: t.muted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      deckName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: t.muted),
                    ),
                  ),
                  Pressable(
                    key: const Key('card-editor-remove'),
                    onTap: _remove,
                    builder: (_, _) => Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      alignment: Alignment.center,
                      child: Text(
                        'Remove card',
                        style: TextStyle(fontSize: 15, color: t.danger),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return CallbackShortcuts(
      bindings: bindings,
      child: WindowPanel(
        width: 600,
        title: 'Edit card',
        titleTrailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(AppIcons.deck, size: 14, color: t.muted),
            const SizedBox(width: 8),
            Text(deckName, style: TextStyle(fontSize: 13, color: t.muted)),
          ],
        ),
        footer: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            AppButton(
              label: 'Cancel',
              kind: ButtonKind.text,
              keyLabel: 'ESC',
              onPressed: _cancel,
            ),
            const SizedBox(width: 8),
            AppButton(
              key: const Key('card-editor-save'),
              label: 'Save',
              kind: ButtonKind.fill,
              keyLabel: '⌘↵',
              onPressed: _draft.canSave ? _save : null,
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

/// Phone editor header: Cancel left, centred title, bold Save right.
class EditorHeader extends StatelessWidget {
  const EditorHeader({
    super.key,
    required this.title,
    required this.onCancel,
    required this.onSave,
    this.saveKey,
    this.cancelKey,
  });

  final String title;
  final VoidCallback onCancel;
  final VoidCallback? onSave;
  final Key? saveKey;
  final Key? cancelKey;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.border)),
      ),
      child: Row(
        children: [
          _HeaderAction(
            key: cancelKey,
            label: 'Cancel',
            color: t.muted,
            onTap: onCancel,
          ),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                letterSpacing: t.tracking(-0.2),
              ),
            ),
          ),
          _HeaderAction(
            key: saveKey,
            label: 'Save',
            color: onSave == null ? t.muted : t.text,
            weight: FontWeight.w600,
            onTap: onSave,
          ),
        ],
      ),
    );
  }
}

class _HeaderAction extends StatelessWidget {
  const _HeaderAction({
    super.key,
    required this.label,
    required this.color,
    required this.onTap,
    this.weight = FontWeight.w400,
  });

  final String label;
  final Color color;
  final VoidCallback? onTap;
  final FontWeight weight;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    builder: (_, _) => Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      alignment: Alignment.center,
      child: Text(
        label,
        style: TextStyle(fontSize: 16, color: color, fontWeight: weight),
      ),
    ),
  );
}
