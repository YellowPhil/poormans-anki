import 'package:anki_core/anki_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/navigation.dart';
import '../../state/providers.dart';
import '../../state/review_session.dart';
import '../../widgets/motion.dart';
import '../add/add_tab.dart';
import '../deck/deck_view.dart';
import '../deck/new_card_dialog.dart';
import '../decks/decks_view.dart';
import '../review/mobile_review.dart';
import '../review/review_view.dart';
import '../search/search_palette.dart';
import '../search/search_view.dart';
import '../settings/settings_view.dart';
import '../settings/shortcuts_window.dart';
import '../statistics/statistics_tab.dart';
import '../study_plan/study_plan_view.dart';
import '../today/today_view.dart';
import 'mobile_tab_bar.dart';
import 'sidebar.dart';

const sidebarBreakpoint = 880.0;

class AppShell extends ConsumerWidget {
  const AppShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wide = MediaQuery.sizeOf(context).width >= sidebarBreakpoint;
    if (!wide) {
      final destination = ref.watch(destinationProvider);
      final fullScreen = switch (destination) {
        ReviewDestination() || SearchDestination() || AddDestination() => true,
        _ => false,
      };
      return Scaffold(
        body: SafeArea(
          bottom: fullScreen,
          child: Column(
            children: [
              const Expanded(child: _Pane(compact: true)),
              if (!fullScreen) const MobileTabBar(),
            ],
          ),
        ),
      );
    }
    return const KeyboardShortcuts(
      child: Scaffold(
        body: Row(
          children: [
            SizedBox(width: 248, child: Sidebar()),
            Expanded(child: _Pane(compact: false)),
          ],
        ),
      ),
    );
  }
}

/// App-wide keys, listened to on [HardwareKeyboard] so they work regardless
/// of focus. Ignored while a text field has focus or a window covers the
/// shell, so typing never triggers navigation.
/// - Cmd/Ctrl+K search, N new card, R review, ? shortcut list.
/// - G then T / S goes to Today / Statistics.
/// - Cmd/Ctrl+1 Today, +2 Statistics, +3.. decks in sidebar order.
class KeyboardShortcuts extends ConsumerStatefulWidget {
  const KeyboardShortcuts({super.key, required this.child});

  static const chordWindow = Duration(milliseconds: 1200);

  final Widget child;

  @override
  ConsumerState<KeyboardShortcuts> createState() => _KeyboardShortcutsState();
}

class _KeyboardShortcutsState extends ConsumerState<KeyboardShortcuts> {
  static const _digits = [
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.digit4,
    LogicalKeyboardKey.digit5,
    LogicalKeyboardKey.digit6,
    LogicalKeyboardKey.digit7,
    LogicalKeyboardKey.digit8,
    LogicalKeyboardKey.digit9,
  ];

  DateTime? _goPressedAt;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  void _go(Destination destination) =>
      ref.read(destinationProvider.notifier).go(destination);

  Future<void> _startReview(String? deckId) async {
    await ref.read(reviewSessionProvider.notifier).restart();
    _go(ReviewDestination(deckId: deckId));
  }

  bool get _typing =>
      FocusManager.instance.primaryFocus?.context?.widget is EditableText;

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return false;
    final keyboard = HardwareKeyboard.instance;
    final key = event.logicalKey;
    if (keyboard.isMetaPressed || keyboard.isControlPressed) {
      if (key == LogicalKeyboardKey.keyK) {
        showSearchPalette(context);
        return true;
      }
      final index = _digits.indexOf(key);
      if (index < 0) return false;
      final target = switch (index) {
        0 => const TodayDestination(),
        1 => const StatisticsDestination(),
        _ => switch (ref
            .read(decksProvider)
            .value
            ?.elementAtOrNull(index - 2)) {
          null => null,
          final deck => DeckDestination(deck.id),
        },
      };
      if (target == null) return false;
      _go(target);
      return true;
    }
    if (_typing || keyboard.isAltPressed) return false;
    final chord = _goPressedAt;
    _goPressedAt = null;
    if (chord != null &&
        DateTime.now().difference(chord) < KeyboardShortcuts.chordWindow) {
      if (key == LogicalKeyboardKey.keyT) {
        _go(const TodayDestination());
        return true;
      }
      if (key == LogicalKeyboardKey.keyS) {
        _go(const StatisticsDestination());
        return true;
      }
    }
    if (key == LogicalKeyboardKey.keyG) {
      _goPressedAt = DateTime.now();
      return true;
    }
    if (event.character == '?') {
      showShortcutsWindow(context);
      return true;
    }
    if (key == LogicalKeyboardKey.keyN && !keyboard.isShiftPressed) {
      final destination = ref.read(destinationProvider);
      showNewCardDialog(
        context,
        deckId: destination is DeckDestination ? destination.deckId : null,
      );
      return true;
    }
    if (key == LogicalKeyboardKey.keyR && !keyboard.isShiftPressed) {
      final destination = ref.read(destinationProvider);
      if (destination is ReviewDestination) return false;
      _startReview(destination is DeckDestination ? destination.deckId : null);
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _Pane extends ConsumerWidget {
  const _Pane({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final decks = ref.watch(decksProvider);
    if (decks.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (decks.hasError) {
      return Center(child: Text('Failed to load decks: ${decks.error}'));
    }
    final destination = ref.watch(destinationProvider);
    final child = _viewFor(destination, decks.value ?? const []);
    return AnimatedSwitcher(
      duration: context.motion(180),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (current, previous) =>
          Stack(fit: StackFit.expand, children: [...previous, ?current]),
      transitionBuilder: (child, t) => FadeTransition(opacity: t, child: child),
      child: KeyedSubtree(key: ValueKey(destination), child: child),
    );
  }

  Widget _viewFor(Destination destination, List<Deck> all) =>
      switch (destination) {
        TodayDestination() => TodayView(compact: compact),
        ReviewDestination(:final deckId) when compact => MobileReview(
          deckId: deckId,
        ),
        ReviewDestination(:final deckId) => ReviewView(deckId: deckId),
        DeckDestination(:final deckId) => DeckView(deckId: deckId),
        StatisticsDestination() => StatisticsTab(compact: compact),
        StudyPlanDestination() when compact => const SettingsView(),
        StudyPlanDestination() => const StudyPlanView(),
        DecksDestination() when compact => const DecksView(),
        DecksDestination() => TodayView(compact: compact),
        SearchDestination() => const SearchView(),
        AddDestination(:final deckId, :final front) => AddTab(
          initialDeckId: deckId,
          initialFront: front,
        ),
        SettingsDestination() => const SettingsView(),
      };
}
