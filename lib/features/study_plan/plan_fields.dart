import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/design_tokens.dart';
import '../../widgets/soft_keyboard.dart';

class PlanNumberField extends StatelessWidget {
  const PlanNumberField({
    super.key,
    required this.controller,
    required this.label,
    this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String label;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onSubmitted;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SizedBox(
      width: 72,
      height: hasSoftKeyboard ? 40 : 34,
      child: Semantics(
        label: label,
        textField: true,
        child: TextField(
          controller: controller,
          autofocus: autofocus && canAutofocusFields,
          textInputAction: TextInputAction.done,
          onSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          textAlign: TextAlign.right,
          onChanged: onChanged,
          style: t.monoStyle(fontSize: typedFontSize(13), color: t.text),
          decoration: const InputDecoration(
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          ),
        ),
      ),
    );
  }
}

/// Label and hint on the left, control on the right, hairline below.
class SettingRow extends StatelessWidget {
  const SettingRow({
    super.key,
    required this.label,
    required this.hint,
    required this.control,
    this.last = false,
  });

  final String label;
  final String hint;
  final Widget control;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: t.border)),
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        spacing: 16,
        runSpacing: 8,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 240, maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
                Text(hint, style: TextStyle(fontSize: 13, color: t.muted)),
              ],
            ),
          ),
          control,
        ],
      ),
    );
  }
}

/// Positive budgets fall back to [saved] when the field is empty or zero;
/// new cards may be zero.
StudyPreferences draftPreferences({
  required StudyPreferences saved,
  required String reviewBudgetText,
  required String newCardsText,
}) => saved.copyWith(
  reviewBudget: switch (int.tryParse(reviewBudgetText)) {
    final n? when n > 0 => n,
    _ => saved.reviewBudget,
  },
  newCardsPerDay: switch (int.tryParse(newCardsText)) {
    final n? when n >= 0 => n,
    _ => saved.newCardsPerDay,
  },
);

bool samePreferences(StudyPreferences a, StudyPreferences b) =>
    a.toJson().toString() == b.toJson().toString();
