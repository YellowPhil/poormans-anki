import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/catch_up.dart';
import '../../state/providers.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_button.dart';
import '../../widgets/chrome.dart';
import 'plan_days.dart';

final catchUpPlanProvider = Provider<CatchUpPlan?>((ref) {
  final queue = ref.watch(studyQueueProvider);
  if (queue.backlog.isEmpty) return null;
  return CatchUpPlan.spread(
    backlog: queue.backlog,
    cards: ref.watch(allCardsProvider),
    preferences: ref.watch(studyPreferencesProvider),
    scheduler: ref.watch(schedulerProvider),
    now: ref.watch(nowProvider),
  );
});

Future<void> showCatchUpSheet(BuildContext context, WidgetRef ref) {
  final backlog = ref.read(studyQueueProvider).backlog.length;
  return showAppSheet<void>(
    context,
    title: 'Catch up on ${plural(backlog, 'review')}',
    subtitle: 'Extra reviews per day, and each day’s total.',
    builder: (_) => const CatchUpSheet(),
  );
}

class CatchUpSheet extends ConsumerWidget {
  const CatchUpSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final plan = ref.watch(catchUpPlanProvider);
    final queue = ref.watch(studyQueueProvider);
    final days = plan == null
        ? const <PlanDay>[]
        : planDays(
            cards: ref.watch(allCardsProvider),
            backlog: queue.backlog,
            preferences: ref.watch(studyPreferencesProvider),
            now: ref.watch(nowProvider),
            count: plan.days,
            plan: plan,
          ).where((d) => d.fromBacklog > 0).toList();
    final mono = t.monoStyle(fontSize: 13);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            children: [
              for (final (i, day) in days.indexed)
                Container(
                  key: Key('catch-up-day-$i'),
                  height: 40,
                  decoration: BoxDecoration(
                    border: i == days.length - 1
                        ? null
                        : Border(bottom: BorderSide(color: t.border)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${weekdayNames[day.date.weekday - 1]} ${day.date.day}',
                          style: const TextStyle(fontSize: 14),
                        ),
                      ),
                      Text('+${day.fromBacklog}', style: mono),
                      SizedBox(
                        width: 56,
                        child: Text(
                          '${day.total}',
                          textAlign: TextAlign.right,
                          style: mono.copyWith(color: t.text),
                        ),
                      ),
                    ],
                  ),
                ),
              if (plan != null && plan.dueByCard.isEmpty)
                Text(
                  'No spare room in the next ${CatchUpPlan.horizonDays} days. '
                  'Raise the daily budget to spread it.',
                  style: TextStyle(fontSize: 13, color: t.muted),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: AppButton.cta(
            key: const Key('plan-spread'),
            label: plan == null || plan.dueByCard.isEmpty
                ? 'Close'
                : 'Spread over ${plural(plan.days, 'day')}',
            onPressed: () async {
              if (plan != null && plan.dueByCard.isNotEmpty) {
                await ref
                    .read(decksProvider.notifier)
                    .postponeCards(plan.dueByCard);
              }
              if (context.mounted) Navigator.of(context).pop();
            },
          ),
        ),
      ],
    );
  }
}
