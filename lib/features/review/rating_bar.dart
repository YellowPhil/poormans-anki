import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';

import '../../state/review_session.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/key_cap.dart';
import '../../widgets/motion.dart';
import '../../widgets/pressable.dart';
import 'review_queue.dart';

/// Four neutral targets separated by hairlines; colour never encodes the
/// rating. [goodFlex] widens Good on phones.
class RatingBar extends StatelessWidget {
  const RatingBar({
    super.key,
    required this.intervals,
    required this.onRate,
    this.height = 64,
    this.showKeys = true,
    this.goodFlex = 10,
    this.labelSize = 14,
  });

  final Map<Rating, Duration> intervals;
  final ValueChanged<Rating> onRate;
  final double height;
  final bool showKeys;

  /// Relative to 10 for the other three ratings.
  final int goodFlex;
  final double labelSize;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      decoration: BoxDecoration(
        color: t.border,
        border: Border(top: BorderSide(color: t.border)),
      ),
      child: Row(
        children: [
          for (final (i, rating) in Rating.values.indexed) ...[
            if (i > 0) const SizedBox(width: 1),
            Expanded(
              flex: rating == Rating.good ? goodFlex : 10,
              child: _RatingTarget(
                key: Key('rate-${rating.name}'),
                rating: rating,
                keyLabel: showKeys ? '${i + 1}' : null,
                interval: intervals[rating],
                height: height,
                labelSize: labelSize,
                onTap: () => onRate(rating),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RatingTarget extends StatelessWidget {
  const _RatingTarget({
    super.key,
    required this.rating,
    required this.keyLabel,
    required this.interval,
    required this.height,
    required this.labelSize,
    required this.onTap,
  });

  final Rating rating;
  final String? keyLabel;
  final Duration? interval;
  final double height;
  final double labelSize;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final label = ratingLabel(rating);
    return Pressable(
      onTap: onTap,
      radius: 0,
      ringOffset: -2,
      semanticLabel: interval == null
          ? label
          : '$label, returns in ${intervalLabel(interval!)}',
      builder: (context, state) => AnimatedContainer(
        duration: context.motion(120),
        constraints: BoxConstraints(minHeight: height),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        color: state.pressed
            ? t.raised
            : state.hovered
            ? t.hover
            : t.sunk,
        child: ExcludeSemantics(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: labelSize,
                        fontWeight: FontWeight.w600,
                        color: t.text,
                      ),
                    ),
                    if (keyLabel != null) ...[
                      const SizedBox(width: 7),
                      KeyCap(keyLabel!),
                    ],
                  ],
                ),
              ),
              if (interval != null) ...[
                const SizedBox(height: 3),
                Text(intervalLabel(interval!), style: t.monoStyle()),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
