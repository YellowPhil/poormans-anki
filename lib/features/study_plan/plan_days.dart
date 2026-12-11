import 'package:anki_core/anki_core.dart';

import '../../state/catch_up.dart';
import '../../state/study_day.dart';

class PlanDay {
  const PlanDay({
    required this.date,
    required this.dayOff,
    required this.scheduled,
    required this.fromBacklog,
  });

  /// Local calendar date the study day starts on.
  final DateTime date;
  final bool dayOff;

  /// Cards outside the backlog already due that study day.
  final int scheduled;
  final int fromBacklog;

  int get total => scheduled + fromBacklog;
}

/// Days 1..[count] after today; cards due on a day off count on the next
/// study day, and [plan] adds the backlog it would move.
List<PlanDay> planDays({
  required Iterable<Flashcard> cards,
  required List<Flashcard> backlog,
  required StudyPreferences preferences,
  required DateTime now,
  required int count,
  CatchUpPlan? plan,
}) {
  final waiting = {for (final c in backlog) c.id};
  final scheduled = <int, int>{};
  final today = studyDayOf(now);
  int askedOffset(DateTime due) {
    final offset = studyDaysBetween(now, due);
    if (offset < 1) return offset;
    final day = preferences.studyDayFrom(
      DateTime(today.year, today.month, today.day + offset),
    );
    return DateTime.utc(
      day.year,
      day.month,
      day.day,
    ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  }

  for (final c in cards) {
    if (waiting.contains(c.id) || c.scheduling.lastReview == null) continue;
    final offset = askedOffset(c.due);
    if (offset >= 1 && offset <= count) {
      scheduled.update(offset, (n) => n + 1, ifAbsent: () => 1);
    }
  }
  final moved = <int, int>{};
  for (final due in plan?.dueByCard.values ?? const <DateTime>[]) {
    final offset = studyDaysBetween(now, due);
    if (offset >= 1 && offset <= count) {
      moved.update(offset, (n) => n + 1, ifAbsent: () => 1);
    }
  }
  PlanDay dayAt(int offset) {
    final date = DateTime(today.year, today.month, today.day + offset);
    return PlanDay(
      date: date,
      dayOff: preferences.isDayOff(date),
      scheduled: scheduled[offset] ?? 0,
      fromBacklog: moved[offset] ?? 0,
    );
  }

  return [for (var offset = 1; offset <= count; offset++) dayAt(offset)];
}

const weekdayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const monthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];
const _weekdayLongNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const _monthLongNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// `Sat 12 Dec`.
String shortDate(DateTime date) =>
    '${weekdayNames[date.weekday - 1]} ${date.day} ${monthNames[date.month - 1]}';

/// `Friday, 11 December`.
String longDate(DateTime date) =>
    '${_weekdayLongNames[date.weekday - 1]}, ${date.day} '
    '${_monthLongNames[date.month - 1]}';

/// `Friday 18 December`.
String longDateNoComma(DateTime date) =>
    '${_weekdayLongNames[date.weekday - 1]} ${date.day} '
    '${_monthLongNames[date.month - 1]}';

String plural(int n, String noun, [String? nouns]) =>
    '$n ${n == 1 ? noun : nouns ?? '${noun}s'}';
