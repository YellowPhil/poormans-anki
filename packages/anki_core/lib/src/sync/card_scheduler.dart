// ignore_for_file: invalid_use_of_visible_for_testing_member

import 'dart:math' as math;

import 'package:fsrs/fsrs.dart' as fsrs;

import '../domain/review_entry.dart';

/// Scheduling is a pure function of a card's reviews, so FSRS fuzz is seeded
/// from the review id instead of an unseeded `Random()`: every replica that
/// folds the same reviews derives the same due dates.
class CardScheduler {
  CardScheduler({this.fuzz = true});

  final bool fuzz;

  fsrs.Card initial(DateTime createdAt) =>
      fsrs.Card(cardId: createdAt.millisecondsSinceEpoch, due: createdAt);

  fsrs.Card review(fsrs.Card card, ReviewEntry entry) {
    final next = _review(card, entry, fuzz: fuzz);
    final due = entry.due;
    return due != null &&
            next.state == fsrs.State.review &&
            due.isAfter(entry.reviewedAt)
        ? next.copyWith(due: due)
        : next;
  }

  fsrs.Card fold(DateTime createdAt, Iterable<ReviewEntry> ordered) =>
      ordered.fold(initial(createdAt), review);

  /// Due date inside the FSRS fuzz window of [entry] that minimizes
  /// [loadOf], ties broken by the review id. Null without [fuzz] or when the
  /// result is not a review interval of at least [minBalancedDays]; a window
  /// of only infinite load (days off) extends by up to [maxDayOffShift] days.
  DateTime? balancedDue(
    fsrs.Card card,
    ReviewEntry entry, {
    required double Function(DateTime due) loadOf,
  }) {
    if (!fuzz) return null;
    final planned = _review(card, entry, fuzz: false);
    if (planned.state != fsrs.State.review) return null;
    final interval = planned.due.difference(entry.reviewedAt).inDays;
    if (interval < minBalancedDays) return null;
    final (shortest, longest) = fuzzRange(interval);
    DateTime dueAfter(int days) => entry.reviewedAt.add(Duration(days: days));
    var candidates = [
      for (var days = shortest; days <= longest; days++)
        (due: dueAfter(days), load: loadOf(dueAfter(days))),
    ];
    if (candidates.every((c) => c.load.isInfinite)) {
      candidates = [
        for (var days = longest + 1; days <= longest + maxDayOffShift; days++)
          (due: dueAfter(days), load: loadOf(dueAfter(days))),
      ].where((c) => c.load.isFinite).take(1).toList();
      if (candidates.isEmpty) return null;
    }
    final lightest = candidates.map((c) => c.load).reduce(math.min);
    final ties = [
      for (final c in candidates)
        if (c.load == lightest) c.due,
    ];
    return ties[SeededRandom(fnv1a(entry.id)).nextInt(ties.length)];
  }

  static const minBalancedDays = 3;
  static const maxDayOffShift = 14;

  /// Mirrors the private window of `fsrs` 2.x so balancing never leaves the
  /// range FSRS itself would have drawn from.
  static (int, int) fuzzRange(int intervalDays) {
    var delta = 1.0;
    for (final range in fsrs.fuzzRanges) {
      delta +=
          range['factor']! *
          math.max(
            math.min(intervalDays.toDouble(), range['end']!) - range['start']!,
            0.0,
          );
    }
    final longest = math.min(
      (intervalDays + delta).round(),
      _fsrs.maximumInterval,
    );
    final shortest = math.min(
      math.max(2, (intervalDays - delta).round()),
      longest,
    );
    return (shortest, longest);
  }

  /// Probability of recall at [at]; 0 for a card never reviewed.
  double retrievability(fsrs.Card card, DateTime at) =>
      _fsrs.getCardRetrievability(card, currentDateTime: at.toUtc());

  /// Last moment [card]'s retrievability is still at least [floor].
  DateTime? recallDeadline(fsrs.Card card, double floor) {
    final lastReview = card.lastReview;
    final stability = card.stability;
    if (lastReview == null || stability == null) return null;
    final decay = -_fsrs.parameters[20];
    final factor = math.pow(0.9, 1 / decay) - 1;
    final days = stability / factor * (math.pow(floor, 1 / decay) - 1);
    return lastReview.add(Duration(days: days.floor()));
  }

  fsrs.Card _review(fsrs.Card card, ReviewEntry entry, {required bool fuzz}) =>
      fsrs.Scheduler.customRandom(
            SeededRandom(fnv1a(entry.id)),
            enableFuzzing: fuzz,
          )
          .reviewCard(
            card,
            fsrs.Rating.fromValue(entry.rating.value),
            reviewDateTime: entry.reviewedAt.toUtc(),
          )
          .card;

  static final _fsrs = fsrs.Scheduler();

  /// 32-bit FNV-1a over UTF-16 code units; `String.hashCode` differs between
  /// the VM and the web.
  static int fnv1a(String input) {
    var hash = 0x811c9dc5;
    for (final unit in input.codeUnits) {
      hash = _mul32(hash ^ unit, 0x01000193);
    }
    return hash;
  }
}

/// Mulberry32 restricted to arithmetic that stays below 2^53, so the VM and
/// dart2js produce the same sequence; `math.Random(seed)` promises neither.
class SeededRandom implements math.Random {
  SeededRandom(int seed) : _state = seed & _mask;

  int _state;

  int _next() {
    _state = (_state + 0x6d2b79f5) & _mask;
    var t = _mul32(_state ^ (_state >>> 15), _state | 1);
    t = (t ^ ((t + _mul32(t ^ (t >>> 7), t | 61)) & _mask)) & _mask;
    return (t ^ (t >>> 14)) & _mask;
  }

  @override
  double nextDouble() => _next() / 4294967296;

  @override
  int nextInt(int max) => (nextDouble() * max).floor();

  @override
  bool nextBool() => _next() & 1 == 1;
}

const _mask = 0xffffffff;

int _mul32(int a, int b) =>
    (((a & 0xffff) * b) + ((((a >>> 16) * b) & 0xffff) * 65536)) & _mask;
