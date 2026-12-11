import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poormans_anki/app.dart';
import 'package:poormans_anki/features/deck/deck_view.dart';
import 'package:poormans_anki/features/decks/decks_view.dart';
import 'package:poormans_anki/features/review/mobile_review.dart';
import 'package:poormans_anki/features/review/review_view.dart';
import 'package:poormans_anki/features/settings/settings_view.dart';
import 'package:poormans_anki/features/shell/mobile_tab_bar.dart';
import 'package:poormans_anki/features/shell/sidebar.dart';
import 'package:poormans_anki/features/statistics/statistics_tab.dart';
import 'package:poormans_anki/features/study_plan/study_plan_view.dart';
import 'package:poormans_anki/features/today/today_view.dart';
import 'package:poormans_anki/state/providers.dart';
import 'package:poormans_anki/storage/memory_file_store.dart';
import 'package:poormans_anki/theme/appearance.dart';
import 'package:poormans_anki/theme/design_tokens.dart';
import 'package:poormans_anki/theme/theme_preset.dart';

void main() {
  Future<ProviderContainer> pumpApp(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [fileStoreProvider.overrideWithValue(MemoryFileStore())],
        child: const App(),
      ),
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(tester.element(find.byType(App)));
  }

  Future<void> pressWith(
    WidgetTester tester,
    LogicalKeyboardKey modifier,
    LogicalKeyboardKey key,
  ) async {
    await tester.sendKeyDownEvent(modifier);
    await tester.sendKeyEvent(key);
    await tester.sendKeyUpEvent(modifier);
    await tester.pumpAndSettle();
  }

  testWidgets('wide layout opens Today and navigates through the sidebar', (
    tester,
  ) async {
    await pumpApp(tester, const Size(1400, 900));

    expect(find.byType(Sidebar), findsOneWidget);
    expect(find.byType(TodayView), findsOneWidget);
    expect(find.byType(MobileTabBar), findsNothing);
    expect(find.widgetWithText(NavItem, 'Spanish basics'), findsOneWidget);

    await tester.tap(find.widgetWithText(NavItem, 'Capitals'));
    await tester.pumpAndSettle();
    expect(find.byType(DeckView), findsOneWidget);

    await tester.tap(find.byKey(const Key('sidebar-statistics')));
    await tester.pumpAndSettle();
    expect(find.byType(StatisticsTab), findsOneWidget);

    await tester.tap(find.byKey(const Key('sidebar-study-plan')));
    await tester.pumpAndSettle();
    expect(find.byType(StudyPlanView), findsOneWidget);

    await tester.tap(find.byKey(const Key('sidebar-today')));
    await tester.pumpAndSettle();
    expect(find.byType(TodayView), findsOneWidget);
  });

  testWidgets('narrow layout uses the five-slot tab bar', (tester) async {
    await pumpApp(tester, const Size(390, 844));

    expect(find.byType(MobileTabBar), findsOneWidget);
    expect(find.byType(Sidebar), findsNothing);
    expect(find.byType(TodayView), findsOneWidget);

    await tester.tap(find.byKey(const Key('tab-decks')));
    await tester.pumpAndSettle();
    expect(find.byType(DecksView), findsOneWidget);

    await tester.tap(find.byKey(const Key('tab-stats')));
    await tester.pumpAndSettle();
    expect(find.byType(StatisticsTab), findsOneWidget);

    await tester.tap(find.byKey(const Key('tab-settings')));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsView), findsOneWidget);

    await tester.tap(find.byKey(const Key('tab-add')));
    await tester.pumpAndSettle();
    expect(find.byType(MobileTabBar), findsNothing);
  });

  testWidgets('narrow Start review opens the phone review without tab bar', (
    tester,
  ) async {
    await pumpApp(tester, const Size(390, 844));

    await tester.tap(find.byKey(const Key('today-start-review')));
    await tester.pumpAndSettle();
    expect(find.byType(MobileReview), findsOneWidget);
    expect(find.byType(MobileTabBar), findsNothing);
  });

  testWidgets('keyboard: Cmd+digit, G chords and R', (tester) async {
    await pumpApp(tester, const Size(1400, 900));

    await pressWith(
      tester,
      LogicalKeyboardKey.metaLeft,
      LogicalKeyboardKey.digit2,
    );
    expect(find.byType(StatisticsTab), findsOneWidget);

    await pressWith(
      tester,
      LogicalKeyboardKey.metaLeft,
      LogicalKeyboardKey.digit3,
    );
    expect(find.byType(DeckView), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
    await tester.pumpAndSettle();
    expect(find.byType(TodayView), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pumpAndSettle();
    expect(find.byType(ReviewView), findsOneWidget);
  });

  testWidgets('selected preset and mode drive the MaterialApp theme', (
    tester,
  ) async {
    final container = await pumpApp(tester, const Size(1400, 900));
    BuildContext shell() => tester.element(find.byType(Sidebar));

    expect(shell().tokens.canvas, ThemePreset.legacy.dark.canvas);

    await container
        .read(appearanceProvider.notifier)
        .selectPreset(ThemePreset.espresso);
    await container
        .read(appearanceProvider.notifier)
        .selectMode(ThemeMode.light);
    await tester.pumpAndSettle();
    expect(shell().tokens.canvas, ThemePreset.espresso.light!.canvas);

    await container
        .read(appearanceProvider.notifier)
        .selectPreset(ThemePreset.terminal);
    await tester.pumpAndSettle();
    expect(shell().tokens.canvas, ThemePreset.terminal.dark.canvas);
    expect(shell().tokens.square, isTrue);
  });
}
