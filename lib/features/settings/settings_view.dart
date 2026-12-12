import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/providers.dart';
import '../../state/study_day.dart';
import '../../state/study_queue.dart';
import '../../sync/account.dart';
import '../../sync/sync_service.dart';
import '../../theme/appearance.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/pressable.dart';
import '../study_plan/catch_up_sheet.dart';
import '../study_plan/days_off.dart';
import '../study_plan/plan_fields.dart';
import '../sync/sign_out.dart';
import '../sync/sync_settings_dialog.dart';
import 'appearance_picker.dart';

class SettingsView extends ConsumerWidget {
  const SettingsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final preferences = ref.watch(studyPreferencesProvider);
    final backlog = ref.watch(studyQueueProvider).backlog.length;
    final appearance =
        ref.watch(appearanceProvider).value ?? const Appearance();
    final note = darkOnlyNote(appearance.preset);
    final status = ref.watch(syncServiceProvider);
    final syncEnabled = ref.watch(syncSettingsProvider).value?.enabled ?? false;
    final account = ref.watch(accountProvider).value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const MobileHeader(title: 'Settings'),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              _Group(
                label: 'Study plan',
                rows: [
                  _Row(
                    key: const Key('settings-review-budget'),
                    label: 'Reviews per day',
                    value: '${preferences.reviewBudget}',
                    onTap: () => _editNumber(
                      context,
                      ref,
                      title: 'Reviews per day',
                      hint: 'Reviews beyond this wait in the backlog.',
                      initial: preferences.reviewBudget,
                      apply: (n) =>
                          n > 0 ? preferences.copyWith(reviewBudget: n) : null,
                    ),
                  ),
                  _Row(
                    key: const Key('settings-new-cards'),
                    label: 'New cards per day',
                    value: '${preferences.newCardsPerDay}',
                    onTap: () => _editNumber(
                      context,
                      ref,
                      title: 'New cards per day',
                      hint:
                          'Slows to ${StudyQueue.throttledNewCardsPerDay} a '
                          'day while the backlog is '
                          '${StudyQueue.backlogThrottle} or more.',
                      initial: preferences.newCardsPerDay,
                      apply: (n) => preferences.copyWith(newCardsPerDay: n),
                    ),
                  ),
                  _Row(
                    key: const Key('settings-days-off'),
                    label: 'Days off',
                    value: daysOffSummary(
                      preferences,
                      studyDayOf(ref.watch(nowProvider)),
                    ),
                    onTap: () => showDaysOffPage(context),
                  ),
                  _Row(
                    key: const Key('settings-catch-up'),
                    label: 'Catch-up',
                    value: backlog == 0 ? 'On track' : '$backlog behind',
                    onTap: backlog == 0
                        ? null
                        : () => showCatchUpSheet(context, ref),
                  ),
                ],
              ),
              _Group(
                label: 'Appearance',
                rows: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ModeSegments(background: t.canvas),
                        if (note != null)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                            child: Text(
                              note,
                              style: TextStyle(fontSize: 12, color: t.muted),
                            ),
                          ),
                      ],
                    ),
                  ),
                  _Row(
                    key: const Key('settings-theme'),
                    label: 'Theme',
                    value: appearance.preset.label,
                    onTap: () => showAppSheet<void>(
                      context,
                      title: 'Theme',
                      subtitle: 'Saved on this device.',
                      builder: (_) => const SingleChildScrollView(
                        padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: PresetList(compact: true),
                      ),
                    ),
                  ),
                ],
              ),
              _Group(
                label: 'Sync',
                rows: [
                  _Row(
                    key: const Key('settings-sync-now'),
                    label: describeSyncStatus(status),
                    value: syncEnabled ? 'Sync now' : '',
                    chevron: false,
                    onTap: syncEnabled && status.phase != SyncPhase.syncing
                        ? ref.read(syncServiceProvider.notifier).syncNow
                        : null,
                  ),
                  _Row(
                    key: const Key('settings-sync'),
                    label: 'Server',
                    value: syncEnabled ? 'On' : 'Off',
                    onTap: () => showSyncSettings(context),
                  ),
                  if (account?.logoutUrl != null)
                    _Row(
                      key: const Key('settings-sign-out'),
                      label: 'Sign out',
                      value: account!.email,
                      chevron: false,
                      onTap: () => confirmSignOut(context, ref),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  static Future<void> _editNumber(
    BuildContext context,
    WidgetRef ref, {
    required String title,
    required String hint,
    required int initial,
    required StudyPreferences? Function(int value) apply,
  }) => showAppSheet<void>(
    context,
    title: title,
    subtitle: hint,
    builder: (sheetContext) => _NumberSheet(
      label: title,
      initial: initial,
      onSave: (value) async {
        final next = apply(value);
        if (next != null) {
          await ref.read(decksProvider.notifier).savePreferences(next);
        }
        if (sheetContext.mounted) Navigator.of(sheetContext).pop();
      },
    ),
  );
}

class _Group extends StatelessWidget {
  const _Group({required this.label, required this.rows});

  final String label;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(label, padding: const EdgeInsets.fromLTRB(4, 22, 4, 8)),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: t.corners(14),
            border: Border.all(color: t.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, row) in rows.indexed)
                Container(
                  decoration: BoxDecoration(
                    border: i == rows.length - 1
                        ? null
                        : Border(bottom: BorderSide(color: t.border)),
                  ),
                  child: row,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.chevron = true,
  });

  final String label;
  final String value;
  final VoidCallback? onTap;
  final bool chevron;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Pressable(
      onTap: onTap,
      radius: 0,
      ringOffset: -2,
      builder: (context, state) => Container(
        constraints: const BoxConstraints(minHeight: 50),
        padding: const EdgeInsets.fromLTRB(16, 0, 14, 0),
        color: state.hovered ? t.hover : Colors.transparent,
        child: Row(
          children: [
            Text(label, style: const TextStyle(fontSize: 15)),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.end,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, color: t.muted),
              ),
            ),
            if (chevron && onTap != null) ...[
              const SizedBox(width: 10),
              Icon(AppIcons.chevron, size: 16, color: t.muted),
            ],
          ],
        ),
      ),
    );
  }
}

class _NumberSheet extends StatefulWidget {
  const _NumberSheet({
    required this.label,
    required this.initial,
    required this.onSave,
  });

  final String label;
  final int initial;
  final Future<void> Function(int value) onSave;

  @override
  State<_NumberSheet> createState() => _NumberSheetState();
}

class _NumberSheetState extends State<_NumberSheet> {
  late final _value = TextEditingController(text: '${widget.initial}');

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  void _save() {
    final value = int.tryParse(_value.text);
    if (value != null) widget.onSave(value);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      16,
      0,
      16,
      12 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: Row(
      children: [
        PlanNumberField(
          key: const Key('settings-number'),
          controller: _value,
          label: widget.label,
          autofocus: true,
          onSubmitted: _save,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: AppButton(
            key: const Key('settings-number-save'),
            label: 'Save',
            kind: ButtonKind.fill,
            height: 44,
            expand: true,
            onPressed: _save,
          ),
        ),
      ],
    ),
  );
}
