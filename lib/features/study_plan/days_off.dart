import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/providers.dart';
import '../../state/study_day.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_button.dart';
import '../../widgets/chrome.dart';
import '../../widgets/dashed_divider.dart';
import '../../widgets/motion.dart';
import '../../widgets/pressable.dart';
import 'plan_days.dart';
import '../../widgets/soft_keyboard.dart';

const daysOffEffect =
    'Cards due on a day off move to the next study day. '
    'The daily budget stays the same.';

const _weekdayLongNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const _monthPrefixes = [
  'jan',
  'feb',
  'mar',
  'apr',
  'may',
  'jun',
  'jul',
  'aug',
  'sep',
  'oct',
  'nov',
  'dec',
];

/// Accepts `2027-02-14`, `14 Feb 2027`, `14 february`, `14.02.2027` and
/// `14/02/2027`; a date without a year is the next one on or after [today].
DateTime? parseTypedDate(String text, DateTime today) {
  final typed = text.trim().toLowerCase();
  if (typed.isEmpty) return null;
  final iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(typed);
  if (iso != null) {
    return _validDate(
      int.parse(iso[1]!),
      int.parse(iso[2]!),
      int.parse(iso[3]!),
    );
  }
  final numeric = RegExp(r'^(\d{1,2})[./](\d{1,2})(?:[./](\d{4}))?$')
      .firstMatch(typed);
  final named = RegExp(r'^(\d{1,2})\s+([a-z]{3,})\.?(?:,?\s+(\d{4}))?$')
      .firstMatch(typed);
  final (int day, int? month, String? year) = switch ((numeric, named)) {
    (final m?, _) => (int.parse(m[1]!), int.parse(m[2]!), m[3]),
    (_, final m?) => (
      int.parse(m[1]!),
      switch (_monthPrefixes.indexWhere((p) => m[2]!.startsWith(p))) {
        -1 => null,
        final index => index + 1,
      },
      m[3],
    ),
    _ => (0, null, null),
  };
  if (month == null) return null;
  if (year != null) return _validDate(int.parse(year), month, day);
  final thisYear = _validDate(today.year, month, day);
  if (thisYear == null || !thisYear.isBefore(today)) return thisYear;
  return _validDate(today.year + 1, month, day);
}

DateTime? _validDate(int year, int month, int day) {
  final date = DateTime(year, month, day);
  return date.year == year && date.month == month && date.day == day
      ? date
      : null;
}

/// `24 Dec – 2 Jan`, or `24 Dec` for a single day.
String spanLabel(DayOffSpan span) {
  String day(DateTime d) => '${d.day} ${monthNames[d.month - 1]}';
  return span.dayCount == 1
      ? day(span.from)
      : '${day(span.from)} – ${day(span.to)}';
}

/// `Thu to Sat · 6 of them are already days off`.
String spanNote(DayOffSpan span, Set<int> weeklyDaysOff) {
  final weekdays = span.dayCount == 1
      ? weekdayNames[span.from.weekday - 1]
      : '${weekdayNames[span.from.weekday - 1]} to '
            '${weekdayNames[span.to.weekday - 1]}';
  final overlap = span.days
      .where((d) => weeklyDaysOff.contains(d.weekday))
      .length;
  return switch (overlap) {
    0 => weekdays,
    1 when span.dayCount == 1 => '$weekdays · already a day off',
    1 => '$weekdays · 1 of them is already a day off',
    _ => '$weekdays · $overlap of them are already days off',
  };
}

/// `Sat, Sun · 1 planned`, `None`.
String daysOffSummary(StudyPreferences preferences, DateTime today) {
  final weekly = [
    for (var d = DateTime.monday; d <= DateTime.sunday; d++)
      if (preferences.weeklyDaysOff.contains(d)) weekdayNames[d - 1],
  ];
  final planned = preferences.plannedDaysOff
      .where((s) => !s.to.isBefore(today))
      .length;
  return [
    if (weekly.isNotEmpty) weekly.join(', '),
    if (planned > 0) '$planned planned',
  ].join(' · ').ifEmpty('None');
}

/// `No reviews on Saturday and Sunday.`
String weeklySentence(Set<int> weeklyDaysOff) {
  final names = [
    for (var d = DateTime.monday; d <= DateTime.sunday; d++)
      if (weeklyDaysOff.contains(d)) _weekdayLongNames[d - 1],
  ];
  if (names.isEmpty) return 'Every day is a study day.';
  final joined = names.length == 1
      ? names.single
      : '${names.take(names.length - 1).join(', ')} and ${names.last}';
  return 'No reviews on $joined.';
}

/// `Next day off: tomorrow, Sat 12 Dec`; null without one in the coming year.
String? nextDayOffLabel(StudyPreferences preferences, DateTime today) {
  for (var offset = 0; offset <= 366; offset++) {
    final day = DateTime(today.year, today.month, today.day + offset);
    if (!preferences.isDayOff(day)) continue;
    final relative = switch (offset) {
      0 => 'today, ',
      1 => 'tomorrow, ',
      _ => '',
    };
    return 'Next day off: $relative${shortDate(day)}';
  }
  return null;
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}

/// A week with no study day left is refused: [weeklyDaysOff] comes back as is.
Set<int> toggleWeekdayOff(Set<int> weeklyDaysOff, int weekday) {
  final toggled = weeklyDaysOff.contains(weekday)
      ? ({...weeklyDaysOff}..remove(weekday))
      : {...weeklyDaysOff, weekday};
  return toggled.length >= 7 ? weeklyDaysOff : toggled;
}

/// Seven pressed/unpressed squares, Monday first. The seventh day cannot be
/// turned off: a week without study days would schedule nothing.
class WeekdayToggles extends StatelessWidget {
  const WeekdayToggles({
    super.key,
    required this.selected,
    required this.onToggled,
    this.size = 34,
    this.grow = false,
  });

  final Set<int> selected;
  final ValueChanged<int> onToggled;
  final double size;
  final bool grow;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final toggles = [
      for (var weekday = DateTime.monday; weekday <= DateTime.sunday; weekday++)
        _toggle(context, t, weekday),
    ];
    return Semantics(
      container: true,
      label: 'Days off every week',
      child: Row(
        mainAxisSize: grow ? MainAxisSize.max : MainAxisSize.min,
        children: [
          for (final (i, toggle) in toggles.indexed) ...[
            if (i > 0) SizedBox(width: grow ? 6 : 4),
            grow ? Expanded(child: toggle) : toggle,
          ],
        ],
      ),
    );
  }

  Widget _toggle(BuildContext context, DesignTokens t, int weekday) {
    final on = selected.contains(weekday);
    final lastStudyDay = !on && selected.length == 6;
    return Semantics(
      toggled: on,
      label: _weekdayLongNames[weekday - 1],
      child: Pressable(
        key: Key('weekday-off-$weekday'),
        onTap: lastStudyDay ? null : () => onToggled(weekday),
        tooltip: lastStudyDay ? 'Keep at least one study day' : null,
        builder: (context, state) => AnimatedContainer(
          duration: context.motion(120),
          width: grow ? null : size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on
                ? t.text
                : state.hovered
                ? t.hover
                : t.surface,
            borderRadius: t.corners(8),
            border: Border.all(color: on ? t.text : t.borderStrong),
          ),
          child: Text(
            _weekdayLongNames[weekday - 1].substring(0, 2),
            style: TextStyle(
              fontSize: 13,
              fontWeight: on ? FontWeight.w600 : FontWeight.w500,
              color: on ? t.canvas : t.muted,
            ),
          ),
        ),
      ),
    );
  }
}

/// Weekly toggles and planned spans, saving each change straight to the
/// synced preferences. Phones pick a span in a calendar; desktop types it.
class DaysOffEditor extends ConsumerStatefulWidget {
  const DaysOffEditor({super.key, required this.compact});

  final bool compact;

  @override
  ConsumerState<DaysOffEditor> createState() => _DaysOffEditorState();
}

class _DaysOffEditorState extends ConsumerState<DaysOffEditor> {
  final _from = TextEditingController();
  final _to = TextEditingController();
  final _fromFocus = FocusNode();
  String? _error;

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    _fromFocus.dispose();
    super.dispose();
  }

  Future<void> _update(
    StudyPreferences Function(StudyPreferences stored) change,
  ) => ref.read(decksProvider.notifier).updatePreferences(change);

  Future<void> _add(DateTime today) async {
    final from = parseTypedDate(_from.text, today);
    final to = _to.text.trim().isEmpty
        ? from
        : parseTypedDate(_to.text, from ?? today);
    final error = switch ((from, to)) {
      (null, _) => 'Type the first day, e.g. 14 Feb 2027.',
      (_, null) => 'Type the last day, or leave “To” empty.',
      (final f?, final l?) when l.isBefore(f) => '“To” is before “From”.',
      _ => null,
    };
    setState(() => _error = error);
    if (error != null) return;
    final span = DayOffSpan(from!, to);
    await _update(
      (stored) =>
          stored.copyWith(plannedDaysOff: [...stored.plannedDaysOff, span]),
    );
    _from.clear();
    _to.clear();
    if (canAutofocusFields) _fromFocus.requestFocus();
  }

  Future<void> _pickSpan(DateTime today) async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: today,
      lastDate: DateTime(today.year + 3, 12, 31),
      helpText: 'Days off',
      saveText: 'Add',
    );
    if (picked == null) return;
    final span = DayOffSpan(picked.start, picked.end);
    await _update(
      (stored) =>
          stored.copyWith(plannedDaysOff: [...stored.plannedDaysOff, span]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final compact = widget.compact;
    final preferences = ref.watch(studyPreferencesProvider);
    final today = studyDayOf(ref.watch(nowProvider));
    final planned = preferences.plannedDaysOff
        .where((s) => !s.to.isBefore(today))
        .toList();
    final next = nextDayOffLabel(preferences, today);
    final muted = TextStyle(fontSize: 13, color: t.muted);
    final fields = [
      _DateField(
        key: const Key('day-off-from'),
        label: 'From',
        hint: '14 Feb 2027',
        controller: _from,
        focusNode: _fromFocus,
        onSubmitted: () => _add(today),
      ),
      _DateField(
        key: const Key('day-off-to'),
        label: 'To',
        hint: 'same day',
        controller: _to,
        onSubmitted: () => _add(today),
      ),
    ];
    final addButton = AppButton(
      key: const Key('day-off-add'),
      label: 'Add',
      keyLabel: '↵',
      height: 38,
      onPressed: () => _add(today),
    );
    final plannedRows = [
      for (final (i, span) in planned.indexed)
        Container(
          constraints: const BoxConstraints(minHeight: 52),
          decoration: BoxDecoration(
            border: i == planned.length - 1
                ? null
                : Border(bottom: BorderSide(color: t.border)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      spanLabel(span),
                      style: const TextStyle(
                        fontWeight: FontWeight.w500,
                        height: 1.35,
                      ),
                    ),
                    Text(
                      spanNote(span, preferences.weeklyDaysOff),
                      style: muted.copyWith(height: 1.35),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(plural(span.dayCount, 'day'), style: muted),
              const SizedBox(width: 4),
              AppIconButton(
                key: Key('day-off-remove-${span.toJson()['from']}'),
                icon: Icons.close_rounded,
                size: 32,
                tooltip: 'Remove ${spanLabel(span)}',
                onPressed: () => _update(
                  (stored) => stored.copyWith(
                    plannedDaysOff: [
                      for (final s in stored.plannedDaysOff)
                        if (s != span) s,
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SectionLabel(
          'Every week',
          padding: EdgeInsets.fromLTRB(compact ? 4 : 0, 0, 0, 10),
        ),
        WeekdayToggles(
          selected: preferences.weeklyDaysOff,
          size: compact ? 46 : 40,
          grow: true,
          onToggled: (weekday) => _update(
            (stored) => stored.copyWith(
              weeklyDaysOff: toggleWeekdayOff(stored.weeklyDaysOff, weekday),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(compact ? 4 : 0, 10, 0, 0),
          child: Text(
            '${weeklySentence(preferences.weeklyDaysOff)} $daysOffEffect',
            style: muted,
          ),
        ),
        SectionLabel(
          'Planned',
          padding: EdgeInsets.fromLTRB(compact ? 4 : 0, 28, 0, compact ? 8 : 2),
        ),
        if (plannedRows.isNotEmpty)
          compact
              ? Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: t.surface,
                    borderRadius: t.corners(14),
                    border: Border.all(color: t.border),
                  ),
                  child: Column(children: plannedRows),
                )
              : Column(children: plannedRows),
        SizedBox(height: compact ? 10 : 6),
        if (compact)
          DashedTile(
            key: const Key('day-off-pick'),
            label: 'Add dates',
            radius: 14,
            onTap: () => _pickSpan(today),
          )
        else
          DashedBorder(
            radius: 10,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(child: fields[0]),
                      const SizedBox(width: 10),
                      Expanded(child: fields[1]),
                      const SizedBox(width: 10),
                      addButton,
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _error ?? 'Type a date. Leave “To” empty for a single day.',
                    key: const Key('day-off-message'),
                    style: muted.copyWith(
                      color: _error == null ? null : t.danger,
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (compact && next != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 18, 0, 0),
            child: Text(next, style: muted),
          ),
      ],
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({
    super.key,
    required this.label,
    required this.hint,
    required this.controller,
    required this.onSubmitted,
    this.focusNode,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final VoidCallback onSubmitted;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      SectionLabel(label, padding: const EdgeInsets.only(bottom: 6)),
      SizedBox(
        height: hasSoftKeyboard ? 42 : 38,
        child: TextField(
          controller: controller,
          focusNode: focusNode,
          autocorrect: false,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => onSubmitted(),
          style: TextStyle(fontSize: typedFontSize(14)),
          decoration: InputDecoration(
            hintText: hint,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
          ),
          inputFormatters: [LengthLimitingTextInputFormatter(24)],
        ),
      ),
    ],
  );
}

/// Desktop window (CDaysOff).
Future<void> showDaysOffWindow(BuildContext context) => showWindow<void>(
  context,
  (dialogContext) => Consumer(
    builder: (context, ref, _) {
      final next = nextDayOffLabel(
        ref.watch(studyPreferencesProvider),
        studyDayOf(ref.watch(nowProvider)),
      );
      return WindowPanel(
        title: 'Days off',
        width: 760,
        footer: Row(
          children: [
            Expanded(
              child: Text(
                next ?? 'No days off planned.',
                style: TextStyle(fontSize: 13, color: context.tokens.muted),
              ),
            ),
            AppButton(
              key: const Key('days-off-done'),
              label: 'Done',
              kind: ButtonKind.fill,
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
          ],
        ),
        child: const SingleChildScrollView(
          padding: EdgeInsets.all(20),
          child: DaysOffEditor(compact: false),
        ),
      );
    },
  ),
);

/// Phone screen pushed from Settings (CMobileDaysOff).
Future<void> showDaysOffPage(BuildContext context) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (pageContext) => Scaffold(
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MobileHeader(
                  title: 'Days off',
                  backLabel: 'Settings',
                  onBack: () => Navigator.of(pageContext).pop(),
                ),
                const Expanded(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(16, 22, 16, 24),
                    child: DaysOffEditor(compact: true),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

/// Shorter label for the plan page row, e.g. `24 Dec – 2 Jan · 10 days`.
String plannedSummary(StudyPreferences preferences, DateTime today) {
  final upcoming = preferences.plannedDaysOff
      .where((s) => !s.to.isBefore(today))
      .toList();
  return switch (upcoming) {
    [] => 'None planned',
    [final span] => '${spanLabel(span)} · ${plural(span.dayCount, 'day')}',
    _ => '${upcoming.length} planned · next ${spanLabel(upcoming.first)}',
  };
}
