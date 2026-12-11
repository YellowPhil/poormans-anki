import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/navigation.dart';
import '../../state/providers.dart';
import '../../state/review_session.dart';
import '../../state/study_day.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_button.dart';
import '../../widgets/chrome.dart';
import '../../widgets/dashed_divider.dart';
import '../../widgets/motion.dart';
import '../statistics/stats.dart';

/// Shown once the queue is empty: the session summary when something was
/// rated, the plain caught-up state otherwise.
class SessionDone extends ConsumerWidget {
  const SessionDone({super.key, required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final session = ref.watch(reviewSessionProvider);
    final queue = ref.watch(studyQueueProvider);
    final now = ref.watch(nowProvider);
    final dueTomorrow = dueForecast(ref.watch(allCardsProvider), now, 2)[1];
    final preferences = ref.watch(studyPreferencesProvider);
    final studyDay = studyDayOf(now);
    final tomorrowOff = preferences.isDayOff(
      DateTime(studyDay.year, studyDay.month, studyDay.day + 1),
    );
    final streak = currentStreak(
      reviewsPerDay(ref.watch(reviewsProvider)),
      dayOf(now),
      isDayOff: preferences.isDayOff,
    );
    final rated = session.reviewedCount > 0;
    final summary = rated
        ? '${_count(session.reviewedCount, 'card')} in '
              '${_count(_minutes(session, now), 'minute')}. '
              '${session.firstTryRemembered} remembered on the first try.'
        : 'Nothing is due right now.';
    final backlog = queue.backlog.length;
    final clearDays = queue.backlogClearDays;
    final backlogText = backlog == 0
        ? 'None'
        : compact || clearDays == null
        ? '$backlog waiting'
        : '$backlog waiting, clears ${_dayLabel(_addDays(studyDayOf(now), clearDays))}';
    void backToToday() =>
        ref.read(destinationProvider.notifier).go(const TodayDestination());
    final facts = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          rated ? 'Done for today' : 'All caught up',
          style: TextStyle(
            fontSize: compact ? 32 : 26,
            fontWeight: FontWeight.w500,
            letterSpacing: t.tracking(compact ? -0.7 : -0.4),
            height: compact ? 1.2 : 1.3,
          ),
        ),
        const SizedBox(height: 10),
        Text(summary, style: TextStyle(color: t.muted, fontSize: 15)),
        const SizedBox(height: 28),
        const DashedDivider(),
        _Fact(
          label: 'Tomorrow',
          value: tomorrowOff
              ? 'Day off'
              : dueTomorrow == 0
              ? 'Nothing due'
              : _count(dueTomorrow, 'card'),
        ),
        _Fact(label: 'Backlog', value: backlogText),
        _Fact(
          label: 'Streak',
          value: streak == 0 ? 'None' : _count(streak, 'day'),
          last: true,
        ),
        const DashedDivider(),
      ],
    );
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: RiseIn(child: facts),
              ),
            ),
          ),
          PinnedAction(
            child: AppButton.cta(
              key: const Key('back-to-today'),
              label: 'Back to Today',
              onPressed: backToToday,
            ),
          ),
        ],
      );
    }
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter): backToToday,
        const SingleActivator(LogicalKeyboardKey.escape): backToToday,
      },
      child: Focus(
        autofocus: true,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 72),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: RiseIn(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    facts,
                    const SizedBox(height: 28),
                    Row(
                      children: [
                        AppButton(
                          key: const Key('back-to-today'),
                          label: 'Back to Today',
                          kind: ButtonKind.fill,
                          keyLabel: '↵',
                          onPressed: backToToday,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static int _minutes(ReviewSession session, DateTime now) {
    final startedAt = session.startedAt;
    if (startedAt == null) return 1;
    final minutes = (now.difference(startedAt).inSeconds / 60).ceil();
    return minutes < 1 ? 1 : minutes;
  }

  static String _count(int n, String noun) => '$n $noun${n == 1 ? '' : 's'}';

  static DateTime _addDays(DateTime day, int days) =>
      DateTime(day.year, day.month, day.day + days);

  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static String _dayLabel(DateTime day) =>
      '${_weekdays[day.weekday - 1]} ${day.day} ${_months[day.month - 1]}';
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value, this.last = false});

  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: t.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: TextStyle(color: t.muted)),
          ),
          Text(value),
        ],
      ),
    );
  }
}
