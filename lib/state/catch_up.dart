import 'dart:math' as math;

import 'package:anki_core/anki_core.dart';
import 'package:fsrs/fsrs.dart' as fsrs;

import 'study_day.dart';

/// Spreads a backlog over the coming study days, in the order each card's
/// predicted recall would fall below [recallFloor], so the cards that can
/// wait longest take the latest days.
class CatchUpPlan {
  const CatchUpPlan({
    required this.dueByCard,
    required this.unplaced,
    required this.days,
  });

  /// Fills each day's spare budget (budget minus reviews already due that
  /// day; none on days off) earliest deadline first.
  factory CatchUpPlan.spread({
    required List<Flashcard> backlog,
    required Iterable<Flashcard> cards,
    required StudyPreferences preferences,
    required CardScheduler scheduler,
    required DateTime now,
  }) {
    final today = studyDayOf(now);
    DateTime dayAt(int offset) =>
        DateTime(today.year, today.month, today.day + offset);
    final waiting = {for (final c in backlog) c.id};
    final scheduled = <int, int>{};
    for (final c in cards) {
      if (waiting.contains(c.id) || c.scheduling.state != fsrs.State.review) {
        continue;
      }
      final dueOffset = studyDaysBetween(now, c.due);
      if (dueOffset < 1) continue;
      final asked = preferences.studyDayFrom(dayAt(dueOffset));
      final offset = DateTime.utc(
        asked.year,
        asked.month,
        asked.day,
      ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
      if (offset >= 1 && offset <= horizonDays) {
        scheduled.update(offset, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    final spare = [
      0,
      for (var offset = 1; offset <= horizonDays; offset++)
        preferences.isDayOff(dayAt(offset))
            ? 0
            : math.max(0, preferences.reviewBudget - (scheduled[offset] ?? 0)),
    ];

    final lastDay = {
      for (final c in backlog)
        c.id: switch (scheduler.recallDeadline(c.scheduling, recallFloor)) {
          final deadline? => studyDaysBetween(
            now,
            deadline,
          ).clamp(1, horizonDays),
          null => 1,
        },
    };
    final recall = {
      for (final c in backlog)
        c.id: scheduler.retrievability(c.scheduling, now),
    };
    final ordered = [...backlog]
      ..sort((a, b) {
        final byDeadline = lastDay[a.id]!.compareTo(lastDay[b.id]!);
        if (byDeadline != 0) return byDeadline;
        final byRecall = recall[b.id]!.compareTo(recall[a.id]!);
        return byRecall != 0 ? byRecall : a.id.compareTo(b.id);
      });

    final dueByCard = <String, DateTime>{};
    var open = 1;
    for (final c in ordered) {
      while (open <= horizonDays && spare[open] == 0) {
        open++;
      }
      if (open > horizonDays) break;
      spare[open]--;
      final day = dayAt(open);
      dueByCard[c.id] = DateTime(
        day.year,
        day.month,
        day.day,
        dayRolloverHour,
      ).toUtc();
    }
    return CatchUpPlan(
      dueByCard: dueByCard,
      unplaced: backlog.length - dueByCard.length,
      days: dueByCard.isEmpty ? 0 : math.min(open, horizonDays),
    );
  }

  static const recallFloor = 0.7;
  static const horizonDays = 60;

  final Map<String, DateTime> dueByCard;

  /// Backlog cards that found no spare day within [horizonDays].
  final int unplaced;

  /// Study days from tomorrow that the plan reaches.
  final int days;
}
