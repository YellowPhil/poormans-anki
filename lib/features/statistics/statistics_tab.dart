import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fsrs/fsrs.dart' as fsrs;

import '../../state/providers.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/motion.dart';
import '../../widgets/pressable.dart';
import '../deck/card_status.dart';
import '../study_plan/plan_days.dart';
import '../today/page_layout.dart';
import 'budget_bars.dart';
import 'stats.dart';

enum StatsRange {
  month('30 days', 30),
  quarter('90 days', 90),
  year('Year', 365);

  const StatsRange(this.label, this.days);

  final String label;
  final int days;
}

class StatsRangeNotifier extends Notifier<StatsRange> {
  @override
  StatsRange build() => StatsRange.month;

  void select(StatsRange range) => state = range;
}

final statsRangeProvider = NotifierProvider<StatsRangeNotifier, StatsRange>(
  StatsRangeNotifier.new,
);

class StatisticsTab extends ConsumerWidget {
  const StatisticsTab({super.key, required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final range = ref.watch(statsRangeProvider);
    final reviews = ref.watch(reviewsProvider);
    final cards = ref.watch(allCardsProvider);
    final decks = ref.watch(decksProvider).value ?? const <Deck>[];
    final budget = ref.watch(studyPreferencesProvider).reviewBudget;
    final today = dayOf(ref.watch(nowProvider));
    final firstDay = addDays(today, 1 - range.days);
    final inRange = [
      for (final r in reviews)
        if (!dayOf(r.reviewedAt).isBefore(firstDay)) r,
    ];
    final perDay = reviewsPerDay(reviews);
    final recall = retention(inRange);
    final streak = currentStreak(
      perDay,
      today,
      isDayOff: ref.watch(studyPreferencesProvider).isDayOff,
    );
    final phases = phaseCounts(cards);
    final rangeText = range == StatsRange.year
        ? 'in the last year'
        : 'in the last ${range.days} days';

    final body = <Widget>[
      Headline(
        key: const Key('stat-retention'),
        compact: compact,
        title: recall == null
            ? 'No reviews yet'
            : '${(recall * 100).round()}% retained',
        subtitle: [
          '${plural(inRange.length, 'review')} ${compact ? '' : rangeText}'
              .trim(),
          '$streak-day streak',
          if (!compact) '${perDay[today] ?? 0} today',
        ].join(' · '),
      ),
      SectionHeading(
        'REVIEWS PER DAY',
        top: compact ? 28 : 40,
        bottom: compact ? 10 : 12,
        caption: compact ? null : BudgetLegend(budget: budget),
      ),
      _ReviewBars(
        perDay: perDay,
        firstDay: firstDay,
        today: today,
        range: range,
        budget: budget,
        height: compact ? 80 : 96,
      ),
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '${firstDay.day} ${monthNames[firstDay.month - 1]}',
                style: TextStyle(fontSize: 12, color: t.muted),
              ),
            ),
            Text('Today', style: TextStyle(fontSize: 12, color: t.muted)),
          ],
        ),
      ),
      SectionHeading(
        'CARDS',
        top: compact ? 28 : 40,
        bottom: compact ? 10 : 12,
      ),
      _PhaseSegments(key: const Key('stat-cards'), phases: phases),
      SectionHeading(
        compact ? 'RETAINED BY DECK' : 'BY DECK',
        top: compact ? 28 : 40,
        bottom: compact ? 0 : 4,
      ),
      _DeckTable(
        decks: decks,
        reviews: inRange,
        compact: compact,
        dueByDeck: ref.watch(queuedCountByDeckProvider),
      ),
    ];

    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MobileHeader(
            title: 'Statistics',
            trailing: [_RangeButton(range: range)],
          ),
          Expanded(child: PageColumn(compact: true, children: body)),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          icon: AppIcons.statistics,
          title: 'Statistics',
          actions: [for (final r in StatsRange.values) _RangeTab(range: r)],
        ),
        Expanded(child: PageColumn(children: body)),
      ],
    );
  }
}

class _RangeTab extends ConsumerWidget {
  const _RangeTab({required this.range});

  final StatsRange range;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final selected = ref.watch(statsRangeProvider) == range;
    return Padding(
      padding: const EdgeInsets.only(left: 10),
      child: Pressable(
        key: Key('stats-range-${range.name}'),
        onTap: () => ref.read(statsRangeProvider.notifier).select(range),
        radius: 4,
        builder: (context, state) => Semantics(
          selected: selected,
          child: AnimatedContainer(
            duration: context.motion(120),
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: selected ? t.text : Colors.transparent,
                  width: 2,
                ),
              ),
            ),
            child: Text(
              range.label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected || state.hovered ? t.text : t.muted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RangeButton extends ConsumerWidget {
  const _RangeButton({required this.range});

  final StatsRange range;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Pressable(
        key: const Key('stats-range'),
        onTap: () => showAppSheet<void>(
          context,
          title: 'Range',
          builder: (sheetContext) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (i, r) in StatsRange.values.indexed)
                SheetAction(
                  key: Key('stats-range-${r.name}'),
                  label: r == range ? '${r.label}  ✓' : r.label,
                  last: i == StatsRange.values.length - 1,
                  onTap: () {
                    ref.read(statsRangeProvider.notifier).select(r);
                    Navigator.of(sheetContext).pop();
                  },
                ),
              const SizedBox(height: 12),
            ],
          ),
        ),
        radius: 10,
        builder: (context, state) => Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: state.hovered ? t.hover : t.surface,
            borderRadius: t.corners(10),
            border: Border.all(color: t.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(range.label, style: const TextStyle(fontSize: 13)),
              const SizedBox(width: 6),
              Text('▾', style: TextStyle(color: t.muted)),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReviewBars extends StatelessWidget {
  const _ReviewBars({
    required this.perDay,
    required this.firstDay,
    required this.today,
    required this.range,
    required this.budget,
    required this.height,
  });

  final Map<DateTime, int> perDay;
  final DateTime firstDay;
  final DateTime today;
  final StatsRange range;
  final int budget;
  final double height;

  @override
  Widget build(BuildContext context) {
    final weekly = range == StatsRange.year;
    final span = weekly ? 7 : 1;
    final counts = <int>[];
    for (var offset = 0; offset < range.days; offset += span) {
      var count = 0;
      for (var d = offset; d < offset + span && d < range.days; d++) {
        count += perDay[addDays(firstDay, d)] ?? 0;
      }
      counts.add(count);
    }
    final peak = counts.fold(0, (a, b) => a > b ? a : b);
    return BudgetBars(
      key: const Key('stat-reviews-per-day'),
      height: height,
      gap: range == StatsRange.month ? 4 : 1,
      budget: budget * span,
      semanticLabel:
          'Reviews per ${weekly ? 'week' : 'day'} for the last '
          '${range.days} days, up to $peak',
      bars: [for (final c in counts) BudgetBar(count: c)],
    );
  }
}

class _PhaseSegments extends StatelessWidget {
  const _PhaseSegments({super.key, required this.phases});

  final Map<CardPhase, int> phases;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final parts = [
      ('Review', phases[CardPhase.review]!, t.text),
      ('Learning', phases[CardPhase.learning]!, t.muted),
      ('New', phases[CardPhase.fresh]!, t.borderStrong),
    ];
    final visible = [
      for (final p in parts)
        if (p.$2 > 0) p,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: ClipRRect(
            borderRadius: t.corners(2),
            child: SizedBox(
              height: 8,
              child: visible.isEmpty
                  ? ColoredBox(color: t.sunk)
                  : Row(
                      children: [
                        for (final (i, p) in visible.indexed) ...[
                          if (i > 0) const SizedBox(width: 2),
                          Expanded(
                            flex: p.$2,
                            child: ColoredBox(color: p.$3),
                          ),
                        ],
                      ],
                    ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 24,
          runSpacing: 6,
          children: [
            for (final (label, count, colour) in parts)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: colour,
                      borderRadius: t.corners(2),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(label, style: TextStyle(fontSize: 13, color: t.muted)),
                  const SizedBox(width: 6),
                  Text('$count', style: t.monoStyle(color: t.text)),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

class _DeckTable extends StatelessWidget {
  const _DeckTable({
    required this.decks,
    required this.reviews,
    required this.compact,
    required this.dueByDeck,
  });

  final List<Deck> decks;
  final List<ReviewEntry> reviews;
  final bool compact;
  final Map<String, int> dueByDeck;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final reviewsByDeck = <String, List<ReviewEntry>>{};
    for (final r in reviews) {
      reviewsByDeck.putIfAbsent(r.deckId, () => []).add(r);
    }
    String retained(Deck deck) =>
        switch (retention(reviewsByDeck[deck.id] ?? const [])) {
          final share? => '${(share * 100).round()}%',
          null => '—',
        };
    if (decks.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Text('No decks yet.', style: TextStyle(color: t.muted)),
      );
    }
    if (compact) {
      return Column(
        children: [
          for (final (i, deck) in decks.indexed)
            Container(
              key: Key('stat-deck-${deck.id}'),
              constraints: const BoxConstraints(minHeight: 46),
              decoration: BoxDecoration(
                border: i == decks.length - 1
                    ? null
                    : Border(bottom: BorderSide(color: t.border)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      deck.name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w500),
                    ),
                  ),
                  Text(
                    plural(deck.cards.length, 'card'),
                    style: TextStyle(fontSize: 13, color: t.muted),
                  ),
                  SizedBox(
                    width: 56,
                    child: Text(
                      retained(deck),
                      textAlign: TextAlign.right,
                      style: t.monoStyle(fontSize: 13, color: t.text),
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    }
    return PlainTable(
      key: const Key('stat-decks'),
      minWidth: 480,
      strongColumn: 2,
      columns: const [
        TableColumn('DECK', flex: 36),
        TableColumn('CARDS', flex: 14, numeric: true),
        TableColumn('RETAINED', flex: 18, numeric: true),
        TableColumn('AVG INTERVAL', flex: 18, numeric: true),
        TableColumn('DUE', flex: 14, numeric: true),
      ],
      rows: [
        for (final deck in decks)
          [
            deck.name,
            '${deck.cards.length}',
            retained(deck),
            _averageInterval(deck),
            '${dueByDeck[deck.id] ?? 0}',
          ],
      ],
    );
  }

  static String _averageInterval(Deck deck) {
    var total = 0;
    var count = 0;
    for (final c in deck.cards) {
      final last = c.scheduling.lastReview;
      if (last == null || c.scheduling.state != fsrs.State.review) continue;
      total += c.due.difference(last).inDays;
      count++;
    }
    return count == 0 ? '—' : '${(total / count).round()} d';
  }
}
