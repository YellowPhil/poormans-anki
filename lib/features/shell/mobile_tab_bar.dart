import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/navigation.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/motion.dart';
import '../../widgets/pressable.dart';

class MobileTabBar extends ConsumerWidget {
  const MobileTabBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final current = ref.watch(destinationProvider);
    void go(Destination d) => ref.read(destinationProvider.notifier).go(d);
    return Semantics(
      container: true,
      label: 'Sections',
      child: Container(
        decoration: BoxDecoration(
          color: t.sidebar,
          border: Border(top: BorderSide(color: t.border)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 54,
            child: Row(
              children: [
                _Tab(
                  key: const Key('tab-today'),
                  icon: AppIcons.today,
                  label: 'Today',
                  selected: current is TodayDestination,
                  onTap: () => go(const TodayDestination()),
                ),
                _Tab(
                  key: const Key('tab-decks'),
                  icon: AppIcons.deck,
                  label: 'Decks',
                  selected:
                      current is DecksDestination || current is DeckDestination,
                  onTap: () => go(const DecksDestination()),
                ),
                Expanded(
                  child: Pressable(
                    key: const Key('tab-add'),
                    onTap: () => go(AddDestination(deckId: _deckOf(current))),
                    semanticLabel: 'New card',
                    radius: 12,
                    builder: (context, state) => Center(
                      child: AnimatedOpacity(
                        duration: context.motion(120),
                        opacity: state.pressed ? 0.8 : 1,
                        child: Container(
                          width: 48,
                          height: 38,
                          decoration: BoxDecoration(
                            color: t.text,
                            borderRadius: t.corners(12),
                          ),
                          child: Icon(AppIcons.add, size: 20, color: t.canvas),
                        ),
                      ),
                    ),
                  ),
                ),
                _Tab(
                  key: const Key('tab-stats'),
                  icon: AppIcons.statistics,
                  label: 'Stats',
                  selected: current is StatisticsDestination,
                  onTap: () => go(const StatisticsDestination()),
                ),
                _Tab(
                  key: const Key('tab-settings'),
                  icon: AppIcons.settings,
                  label: 'Settings',
                  selected:
                      current is SettingsDestination ||
                      current is StudyPlanDestination,
                  onTap: () => go(const SettingsDestination()),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String? _deckOf(Destination destination) => switch (destination) {
    DeckDestination(:final deckId) => deckId,
    _ => null,
  };
}

class _Tab extends StatelessWidget {
  const _Tab({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final color = selected ? t.text : t.muted;
    return Expanded(
      child: Semantics(
        selected: selected,
        child: Pressable(
          onTap: onTap,
          ringOffset: -2,
          builder: (context, state) => Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(height: 3),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  height: 1.2,
                  fontWeight: FontWeight.w500,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
