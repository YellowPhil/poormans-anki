import 'package:flutter_riverpod/flutter_riverpod.dart';

sealed class Destination {
  const Destination();
}

class TodayDestination extends Destination {
  const TodayDestination();

  @override
  bool operator ==(Object other) => other is TodayDestination;

  @override
  int get hashCode => 1;
}

/// [deckId] null reviews every deck.
class ReviewDestination extends Destination {
  const ReviewDestination({this.deckId});

  final String? deckId;

  @override
  bool operator ==(Object other) =>
      other is ReviewDestination && other.deckId == deckId;

  @override
  int get hashCode => Object.hash(2, deckId);
}

class DeckDestination extends Destination {
  const DeckDestination(this.deckId);

  final String deckId;

  @override
  bool operator ==(Object other) =>
      other is DeckDestination && other.deckId == deckId;

  @override
  int get hashCode => Object.hash(3, deckId);
}

/// Phones only; desktop searches in a window over the current page.
class SearchDestination extends Destination {
  const SearchDestination();

  @override
  bool operator ==(Object other) => other is SearchDestination;

  @override
  int get hashCode => 4;
}

/// Phones only; desktop opens the same editor in a window.
class AddDestination extends Destination {
  const AddDestination({this.deckId, this.front = ''});

  final String? deckId;

  /// Prefill, e.g. the query a search found nothing for.
  final String front;

  @override
  bool operator ==(Object other) =>
      other is AddDestination && other.deckId == deckId && other.front == front;

  @override
  int get hashCode => Object.hash(5, deckId, front);
}

class StatisticsDestination extends Destination {
  const StatisticsDestination();

  @override
  bool operator ==(Object other) => other is StatisticsDestination;

  @override
  int get hashCode => 6;
}

/// Desktop page; phones edit the plan under Settings.
class StudyPlanDestination extends Destination {
  const StudyPlanDestination();

  @override
  bool operator ==(Object other) => other is StudyPlanDestination;

  @override
  int get hashCode => 7;
}

/// Phones only; desktop lists decks in the sidebar.
class DecksDestination extends Destination {
  const DecksDestination();

  @override
  bool operator ==(Object other) => other is DecksDestination;

  @override
  int get hashCode => 8;
}

/// Phones only.
class SettingsDestination extends Destination {
  const SettingsDestination();

  @override
  bool operator ==(Object other) => other is SettingsDestination;

  @override
  int get hashCode => 9;
}

class DestinationNotifier extends Notifier<Destination> {
  @override
  Destination build() => const TodayDestination();

  void go(Destination destination) => state = destination;
}

final destinationProvider = NotifierProvider<DestinationNotifier, Destination>(
  DestinationNotifier.new,
);
