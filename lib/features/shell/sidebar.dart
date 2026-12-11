import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/navigation.dart';
import '../../state/providers.dart';
import '../../sync/account.dart';
import '../../sync/sync_service.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/chrome.dart';
import '../../widgets/key_cap.dart';
import '../../widgets/motion.dart';
import '../../widgets/pressable.dart';
import '../add/new_deck_dialog.dart';
import '../search/search_palette.dart';
import '../settings/appearance_window.dart';
import '../settings/shortcuts_window.dart';
import '../sync/sign_out.dart';
import '../sync/sync_settings_dialog.dart';

class Sidebar extends ConsumerWidget {
  const Sidebar({super.key});

  Future<void> _newDeck(BuildContext context, WidgetRef ref) async {
    final name = await showNewDeckDialog(context);
    if (name == null || name.isEmpty || !context.mounted) return;
    final deck = await ref.read(decksProvider.notifier).createDeck(name);
    ref.read(destinationProvider.notifier).go(DeckDestination(deck.id));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final decks = ref.watch(decksProvider).value ?? const [];
    final dueByDeck = ref.watch(queuedCountByDeckProvider);
    final totalDue = ref.watch(studyQueueProvider).cards.length;
    final current = ref.watch(destinationProvider);
    void go(Destination d) => ref.read(destinationProvider.notifier).go(d);
    return Semantics(
      container: true,
      label: 'Main',
      child: Container(
        decoration: BoxDecoration(
          color: t.sidebar,
          border: Border(right: BorderSide(color: t.border)),
        ),
        padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 14),
              child: Text(
                'Poormans Anki',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  letterSpacing: t.tracking(-0.1),
                ),
              ),
            ),
            _SearchEntry(onTap: () => showSearchPalette(context)),
            const SizedBox(height: 10),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  NavItem(
                    key: const Key('sidebar-today'),
                    icon: AppIcons.today,
                    label: 'Today',
                    count: totalDue,
                    hotCount: true,
                    selected:
                        current is TodayDestination ||
                        current is ReviewDestination && current.deckId == null,
                    onTap: () => go(const TodayDestination()),
                  ),
                  NavItem(
                    key: const Key('sidebar-statistics'),
                    icon: AppIcons.statistics,
                    label: 'Statistics',
                    selected: current is StatisticsDestination,
                    onTap: () => go(const StatisticsDestination()),
                  ),
                  NavItem(
                    key: const Key('sidebar-study-plan'),
                    icon: AppIcons.plan,
                    label: 'Study plan',
                    selected: current is StudyPlanDestination,
                    onTap: () => go(const StudyPlanDestination()),
                  ),
                  const SectionLabel(
                    'Decks',
                    padding: EdgeInsets.fromLTRB(10, 22, 10, 8),
                  ),
                  for (final deck in decks)
                    NavItem(
                      key: ValueKey('nav-deck-${deck.id}'),
                      icon: AppIcons.deck,
                      label: deck.name,
                      count: dueByDeck[deck.id] ?? 0,
                      selected: switch (current) {
                        DeckDestination(:final deckId) => deckId == deck.id,
                        ReviewDestination(:final deckId) => deckId == deck.id,
                        _ => false,
                      },
                      onTap: () => go(DeckDestination(deck.id)),
                    ),
                  NavItem(
                    key: const Key('sidebar-new-deck'),
                    icon: AppIcons.add,
                    label: 'New deck',
                    muted: true,
                    onTap: () => _newDeck(context, ref),
                  ),
                ],
              ),
            ),
            const _Footer(),
          ],
        ),
      ),
    );
  }
}

class NavItem extends StatelessWidget {
  const NavItem({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.count = 0,
    this.hotCount = false,
    this.selected = false,
    this.muted = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final int count;

  /// Draws [count] in the text colour instead of muted.
  final bool hotCount;
  final bool selected;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Semantics(
        selected: selected,
        child: Pressable(
          onTap: onTap,
          builder: (context, state) => AnimatedContainer(
            duration: context.motion(120),
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: selected
                  ? t.raised
                  : state.hovered
                  ? t.hover
                  : Colors.transparent,
              borderRadius: t.corners(8),
            ),
            child: Row(
              children: [
                Icon(icon, size: 16, color: selected ? t.text : t.muted),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                      color: muted ? t.muted : t.text,
                    ),
                  ),
                ),
                if (count > 0)
                  Text(
                    '$count',
                    style: t.monoStyle(color: hotCount ? t.text : t.muted),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchEntry extends StatelessWidget {
  const _SearchEntry({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Pressable(
      key: const Key('sidebar-search'),
      onTap: onTap,
      semanticLabel: 'Search',
      builder: (context, state) => AnimatedContainer(
        duration: context.motion(120),
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: state.hovered ? t.hover : t.surface,
          borderRadius: t.corners(8),
          border: Border.all(color: t.border),
        ),
        child: Row(
          children: [
            Icon(AppIcons.search, size: 15, color: t.muted),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Search', style: TextStyle(color: t.muted)),
            ),
            const KeyCap('⌘K'),
          ],
        ),
      ),
    );
  }
}

class _Footer extends ConsumerWidget {
  const _Footer();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final status = ref.watch(syncServiceProvider);
    final account = ref.watch(accountProvider).value;
    final canSignOut = account != null && account.logoutUrl != null;
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 8, 0, 0),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: t.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Pressable(
                  key: const Key('sidebar-sync'),
                  onTap: () => showSyncSettings(context),
                  semanticLabel: 'Sync settings',
                  builder: (context, state) => SizedBox(
                    height: 28,
                    child: Row(
                      children: [
                        Icon(
                          status.phase == SyncPhase.off ||
                                  status.phase == SyncPhase.error
                              ? AppIcons.cloudOff
                              : AppIcons.cloud,
                          size: 16,
                          color: t.muted,
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            describeSyncStatus(status),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: state.hovered ? t.text : t.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Pressable(
                key: const Key('sidebar-shortcuts'),
                onTap: () => showShortcutsWindow(context),
                tooltip: 'Keyboard shortcuts',
                semanticLabel: 'Keyboard shortcuts',
                radius: 6,
                builder: (context, state) => _FooterTarget(
                  hovered: state.hovered,
                  child: const KeyCap('?'),
                ),
              ),
              Pressable(
                key: const Key('sidebar-appearance'),
                onTap: () => showAppearanceWindow(context),
                tooltip: 'Appearance',
                semanticLabel: 'Appearance',
                radius: 6,
                builder: (context, state) => _FooterTarget(
                  hovered: state.hovered,
                  child: Icon(AppIcons.appearance, size: 16, color: t.muted),
                ),
              ),
            ],
          ),
          if (canSignOut)
            Tooltip(
              message: account.email,
              child: Pressable(
                key: const Key('sidebar-sign-out'),
                onTap: () => confirmSignOut(context, ref),
                builder: (context, state) => Container(
                  height: 28,
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.only(left: 26),
                  child: Text(
                    'Sign out',
                    style: TextStyle(
                      fontSize: 12,
                      color: state.hovered ? t.text : t.muted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FooterTarget extends StatelessWidget {
  const _FooterTarget({required this.hovered, required this.child});

  final bool hovered;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: context.motion(120),
    width: 28,
    height: 28,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: hovered ? context.tokens.hover : Colors.transparent,
      borderRadius: context.tokens.corners(6),
    ),
    child: child,
  );
}
