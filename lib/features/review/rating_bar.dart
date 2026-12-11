import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';

import '../../state/review_session.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/key_cap.dart';
import '../../widgets/motion.dart';
import '../../widgets/pressable.dart';
import 'review_queue.dart';

Color ratingColor(DesignTokens t, Rating rating) => switch (rating) {
  Rating.again => t.danger,
  Rating.hard => t.caution,
  Rating.good => t.ok,
  Rating.easy => t.cool,
};

/// Four separate outlined buttons for phones, each in its rating's colour,
/// Good widest.
class RatingButtons extends StatelessWidget {
  const RatingButtons({super.key, required this.onRate});

  final ValueChanged<Rating> onRate;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(
      children: [
        for (final (i, rating) in Rating.values.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            flex: rating == Rating.good ? 16 : 10,
            child: Pressable(
              key: Key('rate-${rating.name}'),
              onTap: () => onRate(rating),
              radius: t.radius(12),
              semanticLabel: ratingLabel(rating),
              builder: (context, state) {
                final color = ratingColor(t, rating);
                return AnimatedContainer(
                  duration: context.motion(120),
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: color.withValues(
                      alpha: state.pressed
                          ? 0.18
                          : state.hovered
                          ? 0.08
                          : 0,
                    ),
                    borderRadius: t.corners(12),
                    border: Border.all(color: color.withValues(alpha: 0.38)),
                  ),
                  child: ExcludeSemantics(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        ratingLabel(rating),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: color,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

/// Four targets separated by hairlines for the desktop card; only the label
/// carries the rating's colour.
class RatingBar extends StatelessWidget {
  const RatingBar({super.key, required this.intervals, required this.onRate});

  final Map<Rating, Duration> intervals;
  final ValueChanged<Rating> onRate;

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
              child: _RatingTarget(
                key: Key('rate-${rating.name}'),
                rating: rating,
                keyLabel: '${i + 1}',
                interval: intervals[rating],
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
    required this.onTap,
  });

  final Rating rating;
  final String keyLabel;
  final Duration? interval;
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
        constraints: const BoxConstraints(minHeight: 64),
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
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: ratingColor(t, rating),
                      ),
                    ),
                    const SizedBox(width: 7),
                    KeyCap(keyLabel),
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
