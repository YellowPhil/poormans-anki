import 'package:anki_core/anki_core.dart';
import 'package:fsrs/fsrs.dart' as fsrs;

import '../../state/study_day.dart';

enum CardPhase { fresh, learning, review }

/// Interval label mirrors the scheduler: distance from last review to due.
({CardPhase phase, String label}) cardStatus(Flashcard card) {
  final last = card.scheduling.lastReview;
  if (last == null) return (phase: CardPhase.fresh, label: 'NEW');
  final days = card.due.difference(last).inDays;
  final phase = card.scheduling.state == fsrs.State.review
      ? CardPhase.review
      : CardPhase.learning;
  return (phase: phase, label: days == 1 ? '1 DAY' : '$days DAYS');
}

String dueLabel(Flashcard card, DateTime now) {
  final days = studyDaysBetween(now, card.due);
  if (days <= 0) return 'Due today';
  if (days == 1) return 'Due tomorrow';
  return 'Due in $days days';
}

/// Table form: `Today`, `In 6 min`, `Tomorrow`, `In 3 days`, `Queued` for
/// unseen cards; [short] drops the `In`.
String dueCell(Flashcard card, DateTime now, {bool short = false}) {
  if (card.scheduling.lastReview == null) return 'Queued';
  final prefix = short ? '' : 'In ';
  final days = studyDaysBetween(now, card.due);
  if (days <= 0) {
    final wait = card.due.difference(now);
    if (wait <= Duration.zero || card.scheduling.state == fsrs.State.review) {
      return 'Today';
    }
    final minutes = (wait.inSeconds / 60).ceil();
    if (minutes < 60) return '$prefix$minutes min';
    return '$prefix${(minutes / 60).round()} h';
  }
  if (days == 1) return 'Tomorrow';
  return '$prefix$days days';
}

/// Last review to due date: `1 min`, `5 h`, `12 d`, or `—` when unseen.
String intervalCell(Flashcard card) {
  final last = card.scheduling.lastReview;
  if (last == null) return '—';
  final interval = card.due.difference(last);
  if (interval.inHours < 1) return '${interval.inMinutes} min';
  if (interval.inDays < 1) return '${interval.inHours} h';
  return '${interval.inDays} d';
}

/// Spelled-out form of [intervalCell] for the card facts list.
String intervalLong(Flashcard card) {
  final last = card.scheduling.lastReview;
  if (last == null) return 'Not yet reviewed';
  final interval = card.due.difference(last);
  String unit(int n, String word) => n == 1 ? '1 $word' : '$n ${word}s';
  if (interval.inHours < 1) return unit(interval.inMinutes, 'minute');
  if (interval.inDays < 1) return unit(interval.inHours, 'hour');
  return unit(interval.inDays, 'day');
}
