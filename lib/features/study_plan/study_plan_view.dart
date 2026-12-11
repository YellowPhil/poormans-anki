import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/catch_up.dart';
import '../../state/providers.dart';
import '../../state/study_day.dart';
import '../../state/study_queue.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/chrome.dart';
import '../today/page_layout.dart';
import 'days_off.dart';
import 'plan_days.dart';
import 'plan_fields.dart';

class StudyPlanView extends ConsumerStatefulWidget {
  const StudyPlanView({super.key});

  @override
  ConsumerState<StudyPlanView> createState() => _StudyPlanViewState();
}

class _StudyPlanViewState extends ConsumerState<StudyPlanView> {
  late final StudyPreferences _initial = ref.read(studyPreferencesProvider);
  late final _reviewBudget = TextEditingController(
    text: '${_initial.reviewBudget}',
  );
  late final _newCardsPerDay = TextEditingController(
    text: '${_initial.newCardsPerDay}',
  );

  @override
  void dispose() {
    _reviewBudget.dispose();
    _newCardsPerDay.dispose();
    super.dispose();
  }

  StudyPreferences get _draft => draftPreferences(
    saved: ref.read(studyPreferencesProvider),
    reviewBudgetText: _reviewBudget.text,
    newCardsText: _newCardsPerDay.text,
  );

  Future<void> _savePreferences() async {
    final draft = _draft;
    if (samePreferences(draft, ref.read(studyPreferencesProvider))) return;
    await ref.read(decksProvider.notifier).savePreferences(draft);
  }

  Future<void> _apply(CatchUpPlan plan) async {
    await _savePreferences();
    await ref.read(decksProvider.notifier).postponeCards(plan.dueByCard);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final draft = _draft;
    final now = ref.watch(nowProvider);
    final cards = ref.watch(allCardsProvider);
    final queue = StudyQueue.plan(
      cards: cards,
      reviews: ref.watch(reviewsProvider),
      preferences: draft,
      scheduler: ref.watch(schedulerProvider),
      now: now,
    );
    final plan = queue.backlog.isEmpty
        ? null
        : CatchUpPlan.spread(
            backlog: queue.backlog,
            cards: cards,
            preferences: draft,
            scheduler: ref.watch(schedulerProvider),
            now: now,
          );
    final canApply = plan != null && plan.dueByCard.isNotEmpty;
    final days = planDays(
      cards: cards,
      backlog: queue.backlog,
      preferences: draft,
      now: now,
      count: canApply && plan.days > 7 ? plan.days : 7,
      plan: plan,
    );
    final stored = ref.watch(studyPreferencesProvider);
    final dirty = !samePreferences(draft, stored);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PageHeader(icon: AppIcons.plan, title: 'Study plan'),
        Expanded(
          child: PageColumn(
            children: [
              Headline(
                key: const Key('plan-backlog'),
                title: queue.backlog.isEmpty
                    ? 'On track'
                    : '${plural(queue.backlog.length, 'review')} behind',
                subtitle: _describe(queue, plan, now),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 24),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (canApply)
                      AppButton(
                        key: const Key('plan-spread'),
                        label: 'Apply plan',
                        kind: ButtonKind.fill,
                        onPressed: () => _apply(plan),
                      ),
                    AppButton(
                      key: const Key('plan-save'),
                      label: 'Save budget',
                      kind: canApply ? ButtonKind.outline : ButtonKind.fill,
                      onPressed: dirty ? _savePreferences : null,
                    ),
                  ],
                ),
              ),
              const SectionHeading('DAILY BUDGET', bottom: 4),
              SettingRow(
                label: 'Reviews per day',
                hint: 'Reviews beyond this wait in the backlog.',
                control: PlanNumberField(
                  key: const Key('plan-review-budget'),
                  label: 'Reviews per day',
                  controller: _reviewBudget,
                  onChanged: (_) => setState(() {}),
                ),
              ),
              SettingRow(
                label: 'New cards per day',
                hint:
                    'Slows to ${StudyQueue.throttledNewCardsPerDay} a day '
                    'while the backlog is ${StudyQueue.backlogThrottle} or more.',
                control: PlanNumberField(
                  key: const Key('plan-new-cards'),
                  label: 'New cards per day',
                  controller: _newCardsPerDay,
                  onChanged: (_) => setState(() {}),
                ),
              ),
              SettingRow(
                label: 'Days off every week',
                hint: 'Nothing is scheduled on these days.',
                control: WeekdayToggles(
                  selected: stored.weeklyDaysOff,
                  onToggled: (weekday) => ref
                      .read(decksProvider.notifier)
                      .updatePreferences(
                        (preferences) => preferences.copyWith(
                          weeklyDaysOff: toggleWeekdayOff(
                            preferences.weeklyDaysOff,
                            weekday,
                          ),
                        ),
                      ),
                ),
              ),
              SettingRow(
                label: 'Planned days off',
                hint: plannedSummary(stored, studyDayOf(now)),
                last: true,
                control: AppButton(
                  key: const Key('plan-edit-days-off'),
                  label: 'Edit dates…',
                  onPressed: () => showDaysOffWindow(context),
                ),
              ),
              const SectionHeading('CATCH-UP', bottom: 4),
              PlainTable(
                key: const Key('plan-days'),
                strongColumn: 3,
                columns: const [
                  TableColumn('DAY', flex: 2),
                  TableColumn('SCHEDULED', numeric: true),
                  TableColumn('FROM BACKLOG', numeric: true),
                  TableColumn('TOTAL', numeric: true),
                ],
                rows: [
                  for (final d in days)
                    d.dayOff
                        ? [shortDate(d.date), 'off', '', '']
                        : [
                            shortDate(d.date),
                            '${d.scheduled}',
                            d.fromBacklog == 0 ? '' : '+${d.fromBacklog}',
                            '${d.total}',
                          ],
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Text(
                  'Cards closest to being forgotten are placed first.',
                  style: TextStyle(fontSize: 13, color: t.muted),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static String _describe(StudyQueue queue, CatchUpPlan? plan, DateTime now) {
    if (plan == null) return 'No reviews wait beyond the daily budget.';
    if (plan.dueByCard.isEmpty) {
      return 'No spare room in the next ${CatchUpPlan.horizonDays} days; '
          'raise the daily budget to spread it.';
    }
    final today = studyDayOf(now);
    final clears = DateTime(today.year, today.month, today.day + plan.days);
    final rest = plan.unplaced == 0
        ? ''
        : ' ${plan.unplaced} stay in the backlog.';
    return 'Spread over ${plural(plan.days, 'study day')}, the backlog '
        'clears on ${longDateNoComma(clears)}.$rest';
  }
}
