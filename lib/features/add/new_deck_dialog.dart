import 'package:flutter/material.dart';

import '../../theme/design_tokens.dart';
import '../../widgets/app_button.dart';
import '../../widgets/chrome.dart';
import '../../widgets/soft_keyboard.dart';

Future<String?> showNewDeckDialog(BuildContext context) =>
    _showDeckName(context, const NewDeckDialog());

Future<String?> showRenameDeckDialog(BuildContext context, String name) =>
    _showDeckName(
      context,
      NewDeckDialog(title: 'Rename deck', action: 'Rename', initialName: name),
    );

Future<String?> _showDeckName(
  BuildContext context,
  NewDeckDialog dialog,
) async {
  final name = await showWindow<String>(context, (_) => dialog);
  final trimmed = name?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

/// Pops with the typed name; callers trim and reject blanks.
class NewDeckDialog extends StatefulWidget {
  const NewDeckDialog({
    super.key,
    this.title = 'New deck',
    this.action = 'Create',
    this.initialName = '',
  });

  final String title;
  final String action;
  final String initialName;

  @override
  State<NewDeckDialog> createState() => _NewDeckDialogState();
}

class _NewDeckDialogState extends State<NewDeckDialog> {
  late final _name = TextEditingController(text: widget.initialName)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initialName.length,
    );

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    if (_name.text.trim().isEmpty) return;
    Navigator.of(context).pop(_name.text);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return WindowPanel(
      width: 400,
      title: widget.title,
      footer: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          AppButton(
            label: 'Cancel',
            kind: ButtonKind.text,
            keyLabel: 'ESC',
            onPressed: () => Navigator.of(context).pop(),
          ),
          const SizedBox(width: 8),
          AppButton(
            key: const Key('deck-name-submit'),
            label: widget.action,
            kind: ButtonKind.fill,
            keyLabel: '↵',
            onPressed: _name.text.trim().isEmpty ? null : _submit,
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionLabel('Name'),
            const SizedBox(height: 8),
            TextField(
              key: const Key('deck-name-field'),
              controller: _name,
              autofocus: canAutofocusFields,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              style: TextStyle(fontSize: typedFontSize(15), color: t.text),
              decoration: const InputDecoration(isDense: true),
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
    );
  }
}
