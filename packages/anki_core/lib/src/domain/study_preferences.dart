/// Synced through `PreferencesChanged`, so every device plans the same day.
/// [daysOff] holds local calendar dates as `yyyy-MM-dd`.
class StudyPreferences {
  const StudyPreferences({
    this.reviewBudget = defaultReviewBudget,
    this.newCardsPerDay = defaultNewCardsPerDay,
    this.daysOff = const {},
  });

  factory StudyPreferences.fromJson(Map<String, dynamic> json) =>
      StudyPreferences(
        reviewBudget: _positive(json['reviewBudget'], defaultReviewBudget),
        newCardsPerDay: _positive(
          json['newCardsPerDay'],
          defaultNewCardsPerDay,
          allowZero: true,
        ),
        daysOff: {
          for (final day in (json['daysOff'] as List<dynamic>?) ?? const [])
            if (day is String && _isDate(day)) day,
        },
      );

  static const defaultReviewBudget = 50;
  static const defaultNewCardsPerDay = 10;

  final int reviewBudget;
  final int newCardsPerDay;
  final Set<String> daysOff;

  bool isDayOff(DateTime localDate) => daysOff.contains(dateKey(localDate));

  StudyPreferences copyWith({
    int? reviewBudget,
    int? newCardsPerDay,
    Set<String>? daysOff,
  }) => StudyPreferences(
    reviewBudget: reviewBudget ?? this.reviewBudget,
    newCardsPerDay: newCardsPerDay ?? this.newCardsPerDay,
    daysOff: daysOff ?? this.daysOff,
  );

  /// Sorted, so equal preferences serialize identically.
  Map<String, dynamic> toJson() => {
    'reviewBudget': reviewBudget,
    'newCardsPerDay': newCardsPerDay,
    'daysOff': [...daysOff]..sort(),
  };

  static String dateKey(DateTime localDate) =>
      '${localDate.year.toString().padLeft(4, '0')}-'
      '${localDate.month.toString().padLeft(2, '0')}-'
      '${localDate.day.toString().padLeft(2, '0')}';

  static bool _isDate(String day) =>
      RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day) &&
      DateTime.tryParse(day) != null;

  static int _positive(Object? value, int fallback, {bool allowZero = false}) =>
      value is int && (value > 0 || (allowZero && value == 0))
      ? value
      : fallback;
}
