import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/providers.dart';
import '../../state/study_day.dart';
import '../../sync/account.dart';
import '../../sync/sync_service.dart';
import '../../theme/appearance.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/pressable.dart';
import '../../widgets/soft_keyboard.dart';
import '../study_plan/catch_up_sheet.dart';
import '../study_plan/days_off.dart';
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
                  _StepperRow(
                    key: const Key('settings-review-budget'),
                    label: 'Reviews per day',
                    count: preferences.reviewBudget,
                    step: 10,
                    least: 1,
                    onChanged: (n) => ref
                        .read(decksProvider.notifier)
                        .savePreferences(preferences.copyWith(reviewBudget: n)),
                  ),
                  _StepperRow(
                    key: const Key('settings-new-cards'),
                    label: 'New cards per day',
                    count: preferences.newCardsPerDay,
                    step: 1,
                    least: 0,
                    onChanged: (n) => ref
                        .read(decksProvider.notifier)
                        .savePreferences(
                          preferences.copyWith(newCardsPerDay: n),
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

/// Saves on every step and every valid keystroke, so the row needs no
/// confirm button; the number is a real field, so one tap on it opens the keypad.
class _StepperRow extends StatefulWidget {
  const _StepperRow({
    super.key,
    required this.label,
    required this.count,
    required this.step,
    required this.least,
    required this.onChanged,
  });

  final String label;
  final int count;
  final int step;
  final int least;
  final ValueChanged<int> onChanged;

  @override
  State<_StepperRow> createState() => _StepperRowState();
}

class _StepperRowState extends State<_StepperRow> {
  late final _typed = TextEditingController(text: '${widget.count}');
  late final _focus = FocusNode()..addListener(_restoreWhenBlurred);

  @override
  void didUpdateWidget(_StepperRow old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus) _typed.text = '${widget.count}';
  }

  @override
  void dispose() {
    _typed.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _restoreWhenBlurred() {
    if (!_focus.hasFocus) _typed.text = '${widget.count}';
  }

  void _stepBy(int delta) {
    final stepped = widget.count + delta;
    final count = stepped < widget.least ? widget.least : stepped;
    _typed.text = '$count';
    if (count != widget.count) widget.onChanged(count);
  }

  void _saveTyped(String text) {
    final count = int.tryParse(text);
    if (count != null && count >= widget.least && count != widget.count) {
      widget.onChanged(count);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      constraints: const BoxConstraints(minHeight: 50),
      padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(widget.label, style: const TextStyle(fontSize: 15)),
          ),
          _StepButton(
            icon: AppIcons.subtract,
            label: 'Fewer',
            onTap: widget.count > widget.least
                ? () => _stepBy(-widget.step)
                : null,
          ),
          SizedBox(
            width: 52,
            child: Semantics(
              label: widget.label,
              textField: true,
              child: TextField(
                controller: _typed,
                focusNode: _focus,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                textAlign: TextAlign.center,
                onChanged: _saveTyped,
                onTap: () => _typed.selection = TextSelection(
                  baseOffset: 0,
                  extentOffset: _typed.text.length,
                ),
                style: t.monoStyle(fontSize: 16, color: t.text),
                decoration: borderlessInput(),
              ),
            ),
          ),
          _StepButton(
            icon: AppIcons.add,
            label: 'More',
            onTap: () => _stepBy(widget.step),
          ),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      label: label,
      button: true,
      child: Pressable(
        onTap: onTap,
        radius: 10,
        builder: (context, state) => Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: state.hovered ? t.hover : t.canvas,
            borderRadius: t.corners(10),
            border: Border.all(color: t.border),
          ),
          child: Icon(
            icon,
            size: 18,
            color: onTap == null ? t.muted.withValues(alpha: 0.4) : t.text,
          ),
        ),
      ),
    );
  }
}
