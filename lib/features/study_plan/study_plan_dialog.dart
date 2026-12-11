import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/catch_up.dart';
import '../../state/providers.dart';
import '../../state/study_day.dart';
import '../../state/study_queue.dart';
import '../../theme/app_theme.dart';

class StudyPlanDialog extends ConsumerStatefulWidget {
  const StudyPlanDialog({super.key});

  @override
  ConsumerState<StudyPlanDialog> createState() => _StudyPlanDialogState();
}

class _StudyPlanDialogState extends ConsumerState<StudyPlanDialog> {
  late final StudyPreferences _saved = ref.read(studyPreferencesProvider);
  late final _reviewBudget = TextEditingController(
    text: '${_saved.reviewBudget}',
  );
  late final _newCardsPerDay = TextEditingController(
    text: '${_saved.newCardsPerDay}',
  );
  late Set<String> _daysOff = {..._saved.daysOff};

  @override
  void dispose() {
    _reviewBudget.dispose();
    _newCardsPerDay.dispose();
    super.dispose();
  }

  StudyPreferences get _draft => StudyPreferences(
    reviewBudget: switch (int.tryParse(_reviewBudget.text)) {
      final n? when n > 0 => n,
      _ => _saved.reviewBudget,
    },
    newCardsPerDay: switch (int.tryParse(_newCardsPerDay.text)) {
      final n? when n >= 0 => n,
      _ => _saved.newCardsPerDay,
    },
    daysOff: _daysOff,
  );

  Future<void> _savePreferences() async {
    final draft = _draft;
    if (draft.toJson().toString() != _saved.toJson().toString()) {
      await ref.read(decksProvider.notifier).savePreferences(draft);
    }
  }

  Future<void> _save() async {
    await _savePreferences();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _spread(CatchUpPlan plan) async {
    await _savePreferences();
    await ref.read(decksProvider.notifier).postponeCards(plan.dueByCard);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _addDayOff() async {
    final today = studyDayOf(ref.read(nowProvider));
    final picked = await showDatePicker(
      context: context,
      firstDate: today,
      lastDate: today.add(const Duration(days: 366)),
      helpText: 'Day off',
    );
    if (picked != null) {
      setState(
        () => _daysOff = {..._daysOff, StudyPreferences.dateKey(picked)},
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final queue = ref.watch(studyQueueProvider);
    final draft = _draft;
    final plan = queue.backlog.isEmpty
        ? null
        : CatchUpPlan.spread(
            backlog: queue.backlog,
            cards: ref.watch(allCardsProvider),
            preferences: draft,
            scheduler: ref.watch(schedulerProvider),
            now: ref.watch(nowProvider),
          );
    return AlertDialog(
      title: const Text('Study plan'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('plan-review-budget'),
                controller: _reviewBudget,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Reviews per day',
                  helperText: 'Due cards beyond this wait in the backlog.',
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('plan-new-cards'),
                controller: _newCardsPerDay,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: 'New cards per day',
                  helperText:
                      'At most ${StudyQueue.throttledNewCardsPerDay} '
                      'while ${StudyQueue.backlogThrottle}+ reviews '
                      'are in the backlog.',
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Days off',
                style: TextStyle(fontSize: 13, color: AppColors.textMuted),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final day in [..._daysOff]..sort())
                    InputChip(
                      label: Text(day),
                      onDeleted: () =>
                          setState(() => _daysOff = {..._daysOff}..remove(day)),
                    ),
                  ActionChip(
                    key: const Key('plan-add-day-off'),
                    avatar: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('Add day off'),
                    onPressed: _addDayOff,
                  ),
                ],
              ),
              if (plan != null) ...[
                const SizedBox(height: 24),
                Text(
                  _describeBacklog(
                    queue.backlog.length,
                    queue.backlogClearDays,
                  ),
                  key: const Key('plan-backlog'),
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 4),
                Text(
                  _describePlan(plan),
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        if (plan != null && plan.dueByCard.isNotEmpty)
          TextButton(
            key: const Key('plan-spread'),
            onPressed: () => _spread(plan),
            child: const Text('Spread backlog'),
          ),
        FilledButton(
          key: const Key('plan-save'),
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }

  static String _describeBacklog(int size, int? clearDays) =>
      '$size ${size == 1 ? 'review is' : 'reviews are'} past today\'s budget. '
      '${clearDays == null ? 'At this budget the backlog keeps growing.' : 'At this budget it clears in about $clearDays ${clearDays == 1 ? 'day' : 'days'}.'}';

  static String _describePlan(CatchUpPlan plan) {
    final moved = plan.dueByCard.length;
    if (moved == 0) {
      return 'No spare room in the next ${CatchUpPlan.horizonDays} days; '
          'raise the daily budget to spread it.';
    }
    final rest = plan.unplaced == 0
        ? ''
        : ' ${plan.unplaced} stay in the backlog.';
    return 'Spreading reschedules $moved over the next ${plan.days} '
        '${plan.days == 1 ? 'day' : 'days'}, least likely to be forgotten '
        'last.$rest';
  }
}
