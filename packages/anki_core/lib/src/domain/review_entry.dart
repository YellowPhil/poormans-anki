import 'rating.dart';

/// [id] is the `CardReviewed` op id; reviews imported from v1 sync, which had
/// no ids, use [legacyId] so every replica derives the same identity.
class ReviewEntry {
  const ReviewEntry({
    required this.id,
    required this.cardId,
    required this.deckId,
    required this.rating,
    required this.reviewedAt,
    this.due,
  });

  factory ReviewEntry.fromJson(Map<String, dynamic> json) {
    final cardId = json['cardId'] as String;
    final reviewedAt = DateTime.parse(json['reviewedAt'] as String).toUtc();
    return ReviewEntry(
      id: json['id'] as String? ?? legacyId(cardId, reviewedAt),
      cardId: cardId,
      deckId: json['deckId'] as String,
      rating: Rating.fromValue(json['rating'] as int),
      reviewedAt: reviewedAt,
      due: json['due'] == null
          ? null
          : DateTime.parse(json['due'] as String).toUtc(),
    );
  }

  final String id;
  final String cardId;
  final String deckId;
  final Rating rating;
  final DateTime reviewedAt;

  /// Load-balanced due date chosen at review time; null keeps FSRS fuzz.
  final DateTime? due;

  static String legacyId(String cardId, DateTime reviewedAt) =>
      'v1:$cardId@${reviewedAt.toUtc().toIso8601String()}';

  Map<String, dynamic> toJson() => {
    'id': id,
    'cardId': cardId,
    'deckId': deckId,
    'rating': rating.value,
    'reviewedAt': reviewedAt.toUtc().toIso8601String(),
    if (due case final due?) 'due': due.toUtc().toIso8601String(),
  };
}
