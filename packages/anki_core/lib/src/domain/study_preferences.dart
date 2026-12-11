/// Local calendar dates [from] through [to], both included.
class DayOffSpan {
  DayOffSpan(DateTime from, [DateTime? to])
    : from = _date(from),
      to = _date(to ?? from) {
    if (this.to.isBefore(this.from)) {
      throw ArgumentError.value(to, 'to', 'is before from');
    }
  }

  static DayOffSpan? fromJson(Object? json) {
    if (json is! Map) return null;
    final from = _parseKey(json['from']);
    final to = json['to'] == null ? from : _parseKey(json['to']);
    if (from == null || to == null || to.isBefore(from)) return null;
    return DayOffSpan(from, to);
  }

  final DateTime from;
  final DateTime to;

  int get dayCount =>
      DateTime.utc(
        to.year,
        to.month,
        to.day,
      ).difference(DateTime.utc(from.year, from.month, from.day)).inDays +
      1;

  Iterable<DateTime> get days sync* {
    for (var i = 0; i < dayCount; i++) {
      yield DateTime(from.year, from.month, from.day + i);
    }
  }

  bool contains(DateTime localDate) {
    final day = _date(localDate);
    return !day.isBefore(from) && !day.isAfter(to);
  }

  Map<String, dynamic> toJson() => {
    'from': StudyPreferences.dateKey(from),
    'to': StudyPreferences.dateKey(to),
  };

  @override
  bool operator ==(Object other) =>
      other is DayOffSpan && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);

  @override
  String toString() => 'DayOffSpan(${toJson()})';

  static DateTime _date(DateTime t) => DateTime(t.year, t.month, t.day);

  static DateTime? _parseKey(Object? key) =>
      key is String && StudyPreferences._isDate(key)
      ? DateTime.parse(key)
      : null;
}

/// - **Sync**: travels whole in `PreferencesChanged`, so every device plans
///   the same days.
/// - **Days off**: [weeklyDaysOff] holds `DateTime.weekday` numbers;
///   [plannedDaysOff] is kept sorted with overlapping or adjacent spans merged.
/// - **Compatibility**: `daysOff` in JSON lists every planned date for clients
///   that predate spans; it is read only when `plannedDaysOff` is absent.
class StudyPreferences {
  /// Pass days off through [copyWith] or [fromJson] to have them validated
  /// and merged; this constructor stays `const` and stores them as given.
  const StudyPreferences({
    this.reviewBudget = defaultReviewBudget,
    this.newCardsPerDay = defaultNewCardsPerDay,
    this.weeklyDaysOff = const {},
    this.plannedDaysOff = const [],
  });

  factory StudyPreferences.fromJson(Map<String, dynamic> json) {
    final spans = json['plannedDaysOff'];
    return const StudyPreferences().copyWith(
      reviewBudget: _positive(json['reviewBudget'], defaultReviewBudget),
      newCardsPerDay: _positive(
        json['newCardsPerDay'],
        defaultNewCardsPerDay,
        allowZero: true,
      ),
      weeklyDaysOff: {
        for (final day in (json['weeklyDaysOff'] as List<dynamic>?) ?? const [])
          if (day is int) day,
      },
      plannedDaysOff: spans is List
          ? [for (final s in spans) ?DayOffSpan.fromJson(s)]
          : [
              for (final day in (json['daysOff'] as List<dynamic>?) ?? const [])
                if (day is String && _isDate(day))
                  DayOffSpan(DateTime.parse(day)),
            ],
    );
  }

  static const defaultReviewBudget = 50;
  static const defaultNewCardsPerDay = 10;

  final int reviewBudget;
  final int newCardsPerDay;
  final Set<int> weeklyDaysOff;
  final List<DayOffSpan> plannedDaysOff;

  bool isDayOff(DateTime localDate) =>
      weeklyDaysOff.contains(localDate.weekday) ||
      plannedDaysOff.any((s) => s.contains(localDate));

  /// [localDate] itself unless it is a day off, else the first study day
  /// after it: where a card due on a day off is asked.
  DateTime studyDayFrom(DateTime localDate) {
    var day = DateTime(localDate.year, localDate.month, localDate.day);
    for (var i = 0; i < maxDayOffRun && isDayOff(day); i++) {
      day = DateTime(day.year, day.month, day.day + 1);
    }
    return day;
  }

  /// Guards [studyDayFrom] against a run of days off with no end in sight.
  static const maxDayOffRun = 3660;

  StudyPreferences copyWith({
    int? reviewBudget,
    int? newCardsPerDay,
    Set<int>? weeklyDaysOff,
    Iterable<DayOffSpan>? plannedDaysOff,
  }) => StudyPreferences(
    reviewBudget: reviewBudget ?? this.reviewBudget,
    newCardsPerDay: newCardsPerDay ?? this.newCardsPerDay,
    weeklyDaysOff: _validWeekly(weeklyDaysOff ?? this.weeklyDaysOff),
    plannedDaysOff: mergeSpans(plannedDaysOff ?? this.plannedDaysOff),
  );

  /// Sorted, so equal preferences serialize identically.
  Map<String, dynamic> toJson() => {
    'reviewBudget': reviewBudget,
    'newCardsPerDay': newCardsPerDay,
    'weeklyDaysOff': [..._validWeekly(weeklyDaysOff)]..sort(),
    'plannedDaysOff': [for (final s in mergeSpans(plannedDaysOff)) s.toJson()],
    'daysOff': [
      for (final s in mergeSpans(plannedDaysOff))
        for (final day in s.days) dateKey(day),
    ],
  };

  static String dateKey(DateTime localDate) =>
      '${localDate.year.toString().padLeft(4, '0')}-'
      '${localDate.month.toString().padLeft(2, '0')}-'
      '${localDate.day.toString().padLeft(2, '0')}';

  /// Sorted by start; overlapping or touching spans become one.
  static List<DayOffSpan> mergeSpans(Iterable<DayOffSpan> spans) {
    final sorted = [...spans]..sort((a, b) => a.from.compareTo(b.from));
    final merged = <DayOffSpan>[];
    for (final span in sorted) {
      final last = merged.lastOrNull;
      final touches =
          last != null &&
          !span.from.isAfter(
            DateTime(last.to.year, last.to.month, last.to.day + 1),
          );
      if (!touches) {
        merged.add(span);
      } else if (span.to.isAfter(last.to)) {
        merged[merged.length - 1] = DayOffSpan(last.from, span.to);
      }
    }
    return List.unmodifiable(merged);
  }

  /// A week of only days off would schedule nothing, so it is dropped.
  static Set<int> _validWeekly(Set<int> days) {
    final valid = {
      for (final d in days)
        if (d >= DateTime.monday && d <= DateTime.sunday) d,
    };
    return Set.unmodifiable(valid.length == 7 ? <int>{} : valid);
  }

  static bool _isDate(String day) =>
      RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day) &&
      DateTime.tryParse(day) != null;

  static int _positive(Object? value, int fallback, {bool allowZero = false}) =>
      value is int && (value > 0 || (allowZero && value == 0))
      ? value
      : fallback;
}
