import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/design_tokens.dart';
import '../../widgets/dashed_divider.dart';

/// One day of a budget chart; [dayOff] draws a dashed `off` stub instead
/// of a bar.
class BudgetBar {
  const BudgetBar({required this.count, this.label, this.dayOff = false});

  final int count;
  final String? label;
  final bool dayOff;
}

/// Bars at or over [budget] use [DesignTokens.bar], the rest its 48% tint;
/// zero days draw a 3px muted stub. With [showCounts] each bar carries its
/// count and the day labels run below the baseline.
class BudgetBars extends StatelessWidget {
  const BudgetBars({
    super.key,
    required this.bars,
    required this.budget,
    this.height = 96,
    this.gap = 4,
    this.showCounts = false,
    this.semanticLabel,
  });

  final List<BudgetBar> bars;
  final int budget;
  final double height;
  final double gap;
  final bool showCounts;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final peak = math.max(
      budget,
      bars.fold(0, (peak, b) => math.max(peak, b.count)),
    );
    final countStyle = t.monoStyle(fontSize: 11);
    final reserved = showCounts ? 22.0 : 0.0;
    Widget column(BudgetBar bar) {
      final Widget shape;
      if (bar.dayOff) {
        shape = SizedBox(
          height: 22,
          child: DashedBorder(
            color: t.muted,
            radius: 3,
            child: Container(
              decoration: BoxDecoration(
                color: t.sunk,
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(t.radius(3)),
                ),
              ),
            ),
          ),
        );
      } else if (bar.count == 0) {
        shape = Container(height: 3, color: t.muted);
      } else {
        shape = Container(
          height: math.max(2, (height - reserved) * bar.count / peak),
          decoration: BoxDecoration(
            color: bar.count >= budget ? t.bar : t.barUnderBudget,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(t.radius(showCounts ? 3 : 2)),
            ),
          ),
        );
      }
      return Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showCounts) ...[
              Text(
                bar.dayOff ? 'off' : '${bar.count}',
                textAlign: TextAlign.center,
                style: countStyle,
              ),
              const SizedBox(height: 6),
            ],
            shape,
          ],
        ),
      );
    }

    final labelled = bars.any((b) => b.label != null);
    return Semantics(
      label: semanticLabel,
      excludeSemantics: semanticLabel != null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: height,
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: t.borderStrong)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (i, bar) in bars.indexed) ...[
                  if (i > 0) SizedBox(width: gap),
                  column(bar),
                ],
              ],
            ),
          ),
          if (labelled)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  for (final (i, bar) in bars.indexed) ...[
                    if (i > 0) SizedBox(width: gap),
                    Expanded(
                      child: Text(
                        bar.label ?? '',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: t.muted),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}
