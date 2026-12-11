import 'package:anki_core/anki_core.dart';
import 'package:uuid/uuid.dart';

import '../sync_store.dart';

/// A tool call the model can correct: reported as an `isError` result rather
/// than a JSON-RPC error, so the model sees the message.
class ToolFailure implements Exception {
  const ToolFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Writes go through [SyncStore.sync] as ordinary ops, so every app replica
/// picks them up on its next pull. Preconditions are checked against a
/// snapshot first because the reducer silently drops ops on missing targets.
class FlashcardTools {
  FlashcardTools(
    this._store, {
    String Function()? newId,
    DateTime Function()? clock,
  }) : _newId = newId ?? const Uuid().v4,
       _clock = clock ?? DateTime.now;

  static const clientId = 'mcp';
  static const maxCardsPerCall = 100;
  static const _maxPageSize = 200;
  static const _maxNameLength = 200;
  static const _maxFaceLength = 20000;

  final SyncStore _store;
  final String Function() _newId;
  final DateTime Function() _clock;
  final _scheduler = CardScheduler();

  static const _deckId = {
    'type': 'string',
    'description': 'Deck id from list_decks.',
  };
  static const _cardId = {
    'type': 'string',
    'description': 'Card id from list_cards.',
  };
  static const _markdownHint =
      'Markdown. Code blocks, lists and emphasis render.';

  List<Map<String, Object?>> get definitions => [
    _tool(
      'list_decks',
      'List every deck with its card count and how many cards are due now.',
      {},
      readOnly: true,
    ),
    _tool(
      'list_cards',
      'List or search cards, optionally within one deck. Paginated; '
          'returns `total` so you can page with offset.',
      {
        'deck_id': _deckId,
        'query': {
          'type': 'string',
          'description': 'Case-insensitive text to match in front or back.',
        },
        'due_only': {
          'type': 'boolean',
          'description': 'Only cards due now, soonest first.',
        },
        'limit': {'type': 'integer', 'minimum': 1, 'maximum': _maxPageSize},
        'offset': {'type': 'integer', 'minimum': 0},
      },
      readOnly: true,
    ),
    _tool(
      'get_card',
      'Get one card with its full review history.',
      {'card_id': _cardId},
      required: ['card_id'],
      readOnly: true,
    ),
    _tool(
      'get_study_overview',
      'Totals across all decks: cards, cards due now, and review counts '
          'with rating mix for the last 7 and 30 days.',
      {},
      readOnly: true,
    ),
    _tool(
      'create_deck',
      'Create a deck. If a deck with the same name (ignoring case) exists, '
          'returns it with `existing: true` instead of creating a duplicate.',
      {
        'name': {'type': 'string', 'maxLength': _maxNameLength},
      },
      required: ['name'],
      idempotent: true,
    ),
    _tool(
      'rename_deck',
      'Rename a deck.',
      {
        'deck_id': _deckId,
        'name': {'type': 'string', 'maxLength': _maxNameLength},
      },
      required: ['deck_id', 'name'],
      idempotent: true,
    ),
    _tool(
      'add_cards',
      'Append up to $maxCardsPerCall cards to a deck. Cards whose front '
          'already exists in the deck (ignoring case and surrounding '
          'whitespace) are skipped unless skip_duplicates is false.',
      {
        'deck_id': _deckId,
        'cards': {
          'type': 'array',
          'minItems': 1,
          'maxItems': maxCardsPerCall,
          'items': {
            'type': 'object',
            'properties': {
              'front': {
                'type': 'string',
                'description': 'Prompt side. $_markdownHint',
              },
              'back': {
                'type': 'string',
                'description': 'Answer side. $_markdownHint',
              },
            },
            'required': ['front', 'back'],
          },
        },
        'skip_duplicates': {'type': 'boolean', 'default': true},
      },
      required: ['deck_id', 'cards'],
    ),
    _tool(
      'edit_card',
      'Replace the front and/or back of a card. Its review history and '
          'schedule are kept.',
      {
        'card_id': _cardId,
        'front': {'type': 'string', 'description': _markdownHint},
        'back': {'type': 'string', 'description': _markdownHint},
      },
      required: ['card_id'],
      idempotent: true,
    ),
    _tool(
      'remove_card',
      'Permanently remove a card. Cannot be undone.',
      {'card_id': _cardId},
      required: ['card_id'],
      destructive: true,
    ),
    _tool(
      'delete_deck',
      'Permanently delete a deck and every card in it. Cannot be undone.',
      {'deck_id': _deckId},
      required: ['deck_id'],
      destructive: true,
    ),
  ];

  /// Throws [ToolFailure] for unknown tools and invalid arguments.
  Future<Map<String, Object?>> call(
    String user,
    String tool,
    Map<String, dynamic> arguments,
  ) => switch (tool) {
    'list_decks' => _listDecks(user),
    'list_cards' => _listCards(user, arguments),
    'get_card' => _getCard(user, arguments),
    'get_study_overview' => _studyOverview(user),
    'create_deck' => _createDeck(user, arguments),
    'rename_deck' => _renameDeck(user, arguments),
    'add_cards' => _addCards(user, arguments),
    'edit_card' => _editCard(user, arguments),
    'remove_card' => _removeCard(user, arguments),
    'delete_deck' => _deleteDeck(user, arguments),
    _ => throw ToolFailure('unknown tool: $tool'),
  };

  Future<Map<String, Object?>> _listDecks(String user) async {
    final (:collection, seq: _) = await _snapshot(user);
    final now = _clock();
    return {
      'decks': [
        for (final deck in collection.decks)
          {
            ..._deckJson(deck),
            'card_count': deck.cards.length,
            'due_count': deck.cards.where((c) => !c.due.isAfter(now)).length,
          },
      ],
    };
  }

  Future<Map<String, Object?>> _listCards(
    String user,
    Map<String, dynamic> arguments,
  ) async {
    final deckId = _optionalString(arguments, 'deck_id');
    final query = _optionalString(arguments, 'query')?.toLowerCase();
    final dueOnly = _optionalBool(arguments, 'due_only') ?? false;
    final limit = (_optionalInt(arguments, 'limit') ?? 50).clamp(
      1,
      _maxPageSize,
    );
    final offset = (_optionalInt(arguments, 'offset') ?? 0).clamp(0, 1 << 31);
    final (:collection, seq: _) = await _snapshot(user);
    final decks = collection.decks;
    if (deckId != null && !decks.any((d) => d.id == deckId)) {
      throw ToolFailure('no deck with id $deckId');
    }
    final now = _clock();
    final deckNameById = {for (final d in decks) d.id: d.name};
    final matches = [
      for (final deck in decks)
        if (deckId == null || deck.id == deckId)
          for (final card in deck.cards)
            if ((!dueOnly || !card.due.isAfter(now)) &&
                (query == null ||
                    card.front.toLowerCase().contains(query) ||
                    card.back.toLowerCase().contains(query)))
              card,
    ];
    if (dueOnly) matches.sort((a, b) => a.due.compareTo(b.due));
    return {
      'total': matches.length,
      'offset': offset,
      'cards': [
        for (final card in matches.skip(offset).take(limit))
          {..._cardJson(card), 'deck_name': deckNameById[card.deckId]},
      ],
    };
  }

  Future<Map<String, Object?>> _getCard(
    String user,
    Map<String, dynamic> arguments,
  ) async {
    final cardId = _requiredString(arguments, 'card_id');
    final (:collection, seq: _) = await _snapshot(user);
    final card = _liveCard(collection, cardId);
    return {
      ..._cardJson(card),
      'deck_name': collection.deckRow(card.deckId)?.name,
      'reviews': [
        for (final review in collection.reviewsOf(cardId))
          {
            'rating': review.rating.name,
            'reviewed_at': review.reviewedAt.toIso8601String(),
          },
      ],
    };
  }

  Future<Map<String, Object?>> _studyOverview(String user) async {
    final (:collection, seq: _) = await _snapshot(user);
    final now = _clock();
    final decks = collection.decks;
    final liveCardIds = {
      for (final d in decks)
        for (final c in d.cards) c.id,
    };
    Map<String, Object?> reviewsSince(Duration window) {
      final since = now.subtract(window);
      final recent = collection.reviews.where(
        (r) => liveCardIds.contains(r.cardId) && r.reviewedAt.isAfter(since),
      );
      return {
        'reviews': recent.length,
        'by_rating': {
          for (final rating in Rating.values)
            rating.name: recent.where((r) => r.rating == rating).length,
        },
      };
    }

    return {
      'decks': decks.length,
      'cards': liveCardIds.length,
      'due_now': [
        for (final d in decks)
          for (final c in d.cards)
            if (!c.due.isAfter(now)) c,
      ].length,
      'last_7_days': reviewsSince(const Duration(days: 7)),
      'last_30_days': reviewsSince(const Duration(days: 30)),
    };
  }

  Future<Map<String, Object?>> _createDeck(
    String user,
    Map<String, dynamic> arguments,
  ) async {
    final name = _name(arguments);
    final (:collection, :seq) = await _snapshot(user);
    for (final deck in collection.decks) {
      if (deck.name.toLowerCase() == name.toLowerCase()) {
        return {..._deckJson(deck), 'existing': true};
      }
    }
    final deckId = _newId();
    final issuedAt = _clock().toUtc();
    await _commit(user, seq, [
      DeckCreated(id: _newId(), issuedAt: issuedAt, deckId: deckId, name: name),
    ]);
    return {
      'id': deckId,
      'name': name,
      'created_at': issuedAt.toIso8601String(),
      'existing': false,
    };
  }

  Future<Map<String, Object?>> _renameDeck(
    String user,
    Map<String, dynamic> arguments,
  ) async {
    final deckId = _requiredString(arguments, 'deck_id');
    final name = _name(arguments);
    final (:collection, :seq) = await _snapshot(user);
    _liveDeck(collection, deckId);
    await _commit(user, seq, [
      DeckRenamed(
        id: _newId(),
        issuedAt: _clock().toUtc(),
        deckId: deckId,
        name: name,
      ),
    ]);
    return {'id': deckId, 'name': name};
  }

  Future<Map<String, Object?>> _addCards(
    String user,
    Map<String, dynamic> arguments,
  ) async {
    final deckId = _requiredString(arguments, 'deck_id');
    final skipDuplicates = _optionalBool(arguments, 'skip_duplicates') ?? true;
    final cardsJson = arguments['cards'];
    if (cardsJson is! List || cardsJson.isEmpty) {
      throw const ToolFailure('cards must be a non-empty array');
    }
    if (cardsJson.length > maxCardsPerCall) {
      throw const ToolFailure(
        'at most $maxCardsPerCall cards per call; split the batch',
      );
    }
    final faces = [
      for (final (index, cardJson) in cardsJson.indexed)
        if (cardJson is Map<String, dynamic>)
          (
            front: _cardFace(
              cardJson,
              'front',
              'cards[$index]',
              allowEmpty: false,
            ),
            back: _cardFace(cardJson, 'back', 'cards[$index]'),
          )
        else
          throw ToolFailure('cards[$index] must be an object'),
    ];
    final (:collection, :seq) = await _snapshot(user);
    final deck = _liveDeck(collection, deckId);
    final cardIdByFront = {
      for (final c in deck.cards) _duplicateKey(c.front): c.id,
    };
    final issuedAt = _clock().toUtc();
    final added = <Map<String, Object?>>[];
    final skipped = <Map<String, Object?>>[];
    final ops = <Op>[];
    for (final face in faces) {
      final key = _duplicateKey(face.front);
      final existingId = cardIdByFront[key];
      if (skipDuplicates && existingId != null) {
        skipped.add({'front': face.front, 'existing_card_id': existingId});
        continue;
      }
      final cardId = _newId();
      cardIdByFront[key] = cardId;
      ops.add(
        CardAdded(
          id: _newId(),
          issuedAt: issuedAt,
          cardId: cardId,
          deckId: deckId,
          front: face.front,
          back: face.back,
        ),
      );
      added.add({'id': cardId, 'front': face.front});
    }
    if (ops.isNotEmpty) await _commit(user, seq, ops);
    return {'deck_id': deckId, 'added': added, 'skipped': skipped};
  }

  Future<Map<String, Object?>> _editCard(
    String user,
    Map<String, dynamic> arguments,
  ) async {
    final cardId = _requiredString(arguments, 'card_id');
    if (!arguments.containsKey('front') && !arguments.containsKey('back')) {
      throw const ToolFailure('pass front, back or both');
    }
    final (:collection, :seq) = await _snapshot(user);
    final card = _liveCard(collection, cardId);
    final front = arguments.containsKey('front')
        ? _cardFace(arguments, 'front', 'arguments', allowEmpty: false)
        : card.front;
    final back = arguments.containsKey('back')
        ? _cardFace(arguments, 'back', 'arguments')
        : card.back;
    await _commit(user, seq, [
      CardEdited(
        id: _newId(),
        issuedAt: _clock().toUtc(),
        cardId: cardId,
        front: front,
        back: back,
      ),
    ]);
    return {'id': cardId, 'deck_id': card.deckId, 'front': front, 'back': back};
  }

  Future<Map<String, Object?>> _removeCard(
    String user,
    Map<String, dynamic> arguments,
  ) async {
    final cardId = _requiredString(arguments, 'card_id');
    final (:collection, :seq) = await _snapshot(user);
    final card = _liveCard(collection, cardId);
    await _commit(user, seq, [
      CardRemoved(id: _newId(), issuedAt: _clock().toUtc(), cardId: cardId),
    ]);
    return {'removed': cardId, 'front': card.front};
  }

  Future<Map<String, Object?>> _deleteDeck(
    String user,
    Map<String, dynamic> arguments,
  ) async {
    final deckId = _requiredString(arguments, 'deck_id');
    final (:collection, :seq) = await _snapshot(user);
    final deck = _liveDeck(collection, deckId);
    await _commit(user, seq, [
      DeckDeleted(id: _newId(), issuedAt: _clock().toUtc(), deckId: deckId),
    ]);
    return {
      'deleted': deckId,
      'name': deck.name,
      'removed_cards': deck.cards.length,
    };
  }

  Future<({Collection collection, int seq})> _snapshot(String user) async {
    final snapshot = await _store.collection(user);
    return (
      collection: snapshot.collection.rescheduled(_scheduler),
      seq: snapshot.seq,
    );
  }

  Future<void> _commit(String user, int seq, List<Op> ops) =>
      _store.sync(user, SyncPush(clientId: clientId, since: seq, ops: ops));

  static Deck _liveDeck(Collection collection, String deckId) =>
      collection.decks.where((d) => d.id == deckId).firstOrNull ??
      (throw ToolFailure('no deck with id $deckId'));

  static Flashcard _liveCard(Collection collection, String cardId) =>
      collection.card(cardId) ?? (throw ToolFailure('no card with id $cardId'));

  static String _duplicateKey(String front) => front.trim().toLowerCase();

  static Map<String, Object?> _deckJson(Deck deck) => {
    'id': deck.id,
    'name': deck.name,
    'created_at': deck.createdAt.toIso8601String(),
  };

  static Map<String, Object?> _cardJson(Flashcard card) => {
    'id': card.id,
    'deck_id': card.deckId,
    'front': card.front,
    'back': card.back,
    'due': card.due.toUtc().toIso8601String(),
    'state': card.scheduling.lastReview == null
        ? 'new'
        : card.scheduling.state.name,
    'created_at': card.createdAt.toIso8601String(),
  };

  static String _name(Map<String, dynamic> arguments) {
    final name = _requiredString(arguments, 'name').trim();
    if (name.isEmpty || name.length > _maxNameLength) {
      throw const ToolFailure('name must be 1–$_maxNameLength characters');
    }
    return name;
  }

  static String _cardFace(
    Map<String, dynamic> json,
    String key,
    String location, {
    bool allowEmpty = true,
  }) {
    final face = json[key];
    if (face is! String) throw ToolFailure('$location.$key must be a string');
    if (!allowEmpty && face.trim().isEmpty) {
      throw ToolFailure('$location.$key must not be empty');
    }
    if (face.length > _maxFaceLength) {
      throw ToolFailure('$location.$key exceeds $_maxFaceLength characters');
    }
    return face;
  }

  static String _requiredString(Map<String, dynamic> arguments, String key) =>
      _optionalString(arguments, key) ??
      (throw ToolFailure('$key is required'));

  static String? _optionalString(Map<String, dynamic> arguments, String key) =>
      switch (arguments[key]) {
        null => null,
        final String text when text.isNotEmpty => text,
        _ => throw ToolFailure('$key must be a non-empty string'),
      };

  static int? _optionalInt(Map<String, dynamic> arguments, String key) =>
      switch (arguments[key]) {
        null => null,
        final int number => number,
        final double number when number == number.roundToDouble() =>
          number.toInt(),
        _ => throw ToolFailure('$key must be an integer'),
      };

  static bool? _optionalBool(Map<String, dynamic> arguments, String key) =>
      switch (arguments[key]) {
        null => null,
        final bool flag => flag,
        _ => throw ToolFailure('$key must be a boolean'),
      };

  static Map<String, Object?> _tool(
    String name,
    String description,
    Map<String, Object?> properties, {
    List<String> required = const [],
    bool readOnly = false,
    bool destructive = false,
    bool idempotent = false,
  }) => {
    'name': name,
    'description': description,
    'inputSchema': {
      'type': 'object',
      'properties': properties,
      if (required.isNotEmpty) 'required': required,
      'additionalProperties': false,
    },
    'annotations': {
      'readOnlyHint': readOnly,
      'destructiveHint': destructive,
      'idempotentHint': readOnly || idempotent,
      'openWorldHint': false,
    },
  };
}
