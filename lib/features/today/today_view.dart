import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fsrs/fsrs.dart' as fsrs;

import '../../state/navigation.dart';
import '../../state/providers.dart';
import '../../state/review_session.dart';
import '../../state/study_day.dart';
import '../../state/study_queue.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/dashed_divider.dart';
import '../../widgets/pressable.dart';
import '../deck/new_card_dialog.dart';
import '../statistics/budget_bars.dart';
import '../study_plan/catch_up_sheet.dart';
import '../study_plan/plan_days.dart';
import 'page_layout.dart';

class TodayView extends ConsumerWidget {
  const TodayView({super.key, required this.compact});

  final bool compact;

  static Future<void> startReview(WidgetRef ref) async {
    await ref.read(reviewSessionProvider.notifier).restart();
    ref.read(destinationProvider.notifier).go(const ReviewDestination());
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(studyQueueProvider);
    final now = ref.watch(nowProvider);
    final today = studyDayOf(now);
    final summary = _QueueSummary.of(queue);
    final preferences = ref.watch(studyPreferencesProvider);
    final body = [
      if (queue.isDayOff) ...[
        Headline(
          compact: compact,
          title: 'Day off',
          subtitle:
              'Nothing is asked today. Cards due now wait for '
              '${shortDate(preferences.studyDayFrom(DateTime(today.year, today.month, today.day + 1)))}.',
        ),
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: AppButton(
              key: const Key('today-study-anyway'),
              label: 'Study anyway',
              kind: ButtonKind.text,
              onPressed: () =>
                  ref.read(studyAnywayProvider.notifier).studyToday(),
            ),
          ),
        ),
      ] else
        Headline(
          compact: compact,
          title: summary.total == 0
              ? 'Nothing due today'
              : '${plural(summary.total, 'card')} today',
          subtitle: summary.total == 0
              ? 'New reviews arrive as cards come due.'
              : summary.breakdown,
        ),
      if (!compact && summary.total > 0)
        Padding(
          padding: const EdgeInsets.only(top: 24),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              AppButton(
                key: const Key('today-start-review'),
                label: 'Start review',
                kind: ButtonKind.fill,
                keyLabel: 'R',
                onPressed: () => startReview(ref),
              ),
              AppButton(
                key: const Key('today-add-card'),
                label: 'Add card',
                keyLabel: 'N',
                onPressed: () => showNewCardDialog(context),
              ),
            ],
          ),
        ),
      if (queue.backlog.isNotEmpty && !queue.isDayOff)
        _BacklogNotice(compact: compact, queue: queue),
      SectionHeading('DECKS', top: compact ? 22 : 40, bottom: compact ? 0 : 4),
      _DeckList(compact: compact),
      if (!compact) ...[
        SectionHeading(
          'NEXT 7 DAYS',
          caption: BudgetLegend(budget: preferences.reviewBudget),
        ),
        const _WeekAhead(),
      ],
    ];
    if (!compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            icon: AppIcons.today,
            title: 'Today',
            actions: [
              Text(
                longDate(today),
                style: TextStyle(fontSize: 13, color: context.tokens.muted),
              ),
            ],
          ),
          Expanded(child: PageColumn(children: body)),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MobileHeader(
          title: 'Today',
          trailing: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Text(
                shortDate(today),
                style: TextStyle(fontSize: 13, color: context.tokens.muted),
              ),
            ),
          ],
        ),
        Expanded(child: PageColumn(compact: true, children: body)),
        if (summary.total > 0)
          PinnedAction(
            child: AppButton.cta(
              key: const Key('today-start-review'),
              label: 'Start review',
              onPressed: () => startReview(ref),
            ),
          ),
      ],
    );
  }
}

class _QueueSummary {
  const _QueueSummary(this.learning, this.review, this.fresh);

  factory _QueueSummary.of(StudyQueue queue) {
    var learning = 0;
    var review = 0;
    var fresh = 0;
    for (final c in queue.cards) {
      if (c.scheduling.lastReview == null) {
        fresh++;
      } else if (c.scheduling.state == fsrs.State.review) {
        review++;
      } else {
        learning++;
      }
    }
    return _QueueSummary(learning, review, fresh);
  }

  final int learning;
  final int review;
  final int fresh;

  int get total => learning + review + fresh;

  String get breakdown => [
    if (learning > 0) '$learning learning',
    if (review > 0) '$review review',
    if (fresh > 0) '$fresh new',
  ].join(' · ');
}

class _BacklogNotice extends ConsumerWidget {
  const _BacklogNotice({required this.compact, required this.queue});

  final bool compact;
  final StudyQueue queue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final budget = ref.watch(studyPreferencesProvider).reviewBudget;
    final plan = ref.watch(catchUpPlanProvider);
    final waiting = TextSpan(
      text: plural(queue.backlog.length, 'review'),
      style: TextStyle(color: t.warm),
    );
    final clear = queue.backlogClearDays;
    final pace = clear == null
        ? 'At this budget the backlog keeps growing.'
        : 'They clear in ${plural(clear, 'day')} at this pace.';
    final spreadDays = plan == null || plan.dueByCard.isEmpty
        ? null
        : plan.days;
    final Widget content;
    if (compact) {
      content = Pressable(
        key: const Key('today-backlog'),
        onTap: () => showCatchUpSheet(context, ref),
        radius: 4,
        builder: (_, state) => Container(
          constraints: const BoxConstraints(minHeight: 60),
          color: state.hovered ? t.sunk : Colors.transparent,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          waiting,
                          const TextSpan(text: ' wait beyond today’s budget'),
                        ],
                      ),
                    ),
                    Text(
                      spreadDays == null
                          ? pace
                          : 'Catch up over ${plural(spreadDays, 'day')}',
                      style: TextStyle(fontSize: 13, color: t.muted),
                    ),
                  ],
                ),
              ),
              Icon(AppIcons.chevron, size: 16, color: t.muted),
            ],
          ),
        ),
      );
    } else {
      content = Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 8,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        waiting,
                        TextSpan(
                          text:
                              ' ${queue.backlog.length == 1 ? 'is' : 'are'} '
                              'waiting beyond today’s budget of $budget.',
                        ),
                      ],
                    ),
                  ),
                  Text(pace, style: TextStyle(fontSize: 13, color: t.muted)),
                ],
              ),
            ),
            AppButton(
              key: const Key('today-backlog'),
              label: spreadDays == null
                  ? 'Open study plan'
                  : 'Spread over ${plural(spreadDays, 'day')}',
              onPressed: () => ref
                  .read(destinationProvider.notifier)
                  .go(const StudyPlanDestination()),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.only(top: compact ? 22 : 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [const DashedDivider(), content, const DashedDivider()],
      ),
    );
  }
}

class _DeckList extends ConsumerWidget {
  const _DeckList({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final decks = ref.watch(decksProvider).value ?? const <Deck>[];
    final dueByDeck = ref.watch(queuedCountByDeckProvider);
    final resting = ref.watch(studyQueueProvider).isDayOff;
    if (decks.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Text(
          'No decks yet.',
          style: TextStyle(color: context.tokens.muted),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, deck) in decks.indexed)
          _DeckRow(
            key: Key('today-deck-${deck.id}'),
            deck: deck,
            due: dueByDeck[deck.id] ?? 0,
            last: i == decks.length - 1,
            compact: compact,
            resting: resting,
          ),
      ],
    );
  }
}

class _DeckRow extends ConsumerWidget {
  const _DeckRow({
    super.key,
    required this.deck,
    required this.due,
    required this.last,
    required this.compact,
    required this.resting,
  });

  final Deck deck;
  final int due;
  final bool last;
  final bool compact;
  final bool resting;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final size = plural(deck.cards.length, 'card');
    final Widget trailing;
    if (compact) {
      trailing = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            resting
                ? 'day off'
                : due == 0
                ? 'done'
                : '$due due',
            style: TextStyle(fontSize: 14, color: t.muted),
          ),
          const SizedBox(width: 12),
          Icon(AppIcons.chevron, size: 16, color: t.muted),
        ],
      );
    } else if (resting || due == 0) {
      trailing = Text(
        resting ? 'day off' : 'done for today',
        style: TextStyle(fontSize: 12, color: t.muted),
      );
    } else {
      trailing = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$due', style: t.monoStyle(fontSize: 13, color: t.text)),
          SizedBox(
            width: 32,
            child: Text(' due', style: TextStyle(fontSize: 12, color: t.muted)),
          ),
        ],
      );
    }
    return ListRow(
      minHeight: compact ? 58 : 52,
      last: last,
      onTap: () =>
          ref.read(destinationProvider.notifier).go(DeckDestination(deck.id)),
      child: Row(
        children: [
          Icon(AppIcons.deck, size: compact ? 18 : 16, color: t.muted),
          const SizedBox(width: 12),
          if (compact)
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    deck.name,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                  Text(size, style: TextStyle(fontSize: 13, color: t.muted)),
                ],
              ),
            )
          else ...[
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Text(
                deck.name,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(size, style: TextStyle(fontSize: 13, color: t.muted)),
            ),
          ],
          const SizedBox(width: 12),
          trailing,
        ],
      ),
    );
  }
}

class _WeekAhead extends ConsumerWidget {
  const _WeekAhead();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preferences = ref.watch(studyPreferencesProvider);
    final days = planDays(
      cards: ref.watch(allCardsProvider),
      backlog: const [],
      preferences: preferences,
      now: ref.watch(nowProvider),
      count: 7,
    );
    return BudgetBars(
      key: const Key('today-week'),
      budget: preferences.reviewBudget,
      gap: 14,
      showCounts: true,
      semanticLabel: [
        for (final d in days)
          '${weekdayNames[d.date.weekday - 1]} ${d.dayOff ? 'off' : d.total}',
      ].join(', '),
      bars: [
        for (final d in days)
          BudgetBar(
            count: d.total,
            dayOff: d.dayOff,
            label: weekdayNames[d.date.weekday - 1],
          ),
      ],
    );
  }
}
