import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import 'design_tokens.dart';

ThemeData buildAppTheme(DesignTokens tokens) {
  final t = tokens;
  final radius8 = t.corners(8);
  final scheme = ColorScheme(
    brightness: t.brightness,
    surface: t.canvas,
    onSurface: t.text,
    surfaceContainerLowest: t.sunk,
    surfaceContainerLow: t.surface,
    surfaceContainer: t.surface,
    surfaceContainerHigh: t.raised,
    surfaceContainerHighest: t.hover,
    onSurfaceVariant: t.muted,
    primary: t.text,
    onPrimary: t.canvas,
    secondary: t.muted,
    onSecondary: t.canvas,
    error: t.danger,
    onError: t.canvas,
    outline: t.borderStrong,
    outlineVariant: t.border,
    inverseSurface: t.text,
    onInverseSurface: t.canvas,
  );
  final base = ThemeData(
    brightness: t.brightness,
    colorScheme: scheme,
    useMaterial3: true,
    fontFamily: t.fontFamily,
    fontFamilyFallback: t.fontFamily == null ? null : t.monoFallback,
  );
  TextStyle style(
    double size, {
    FontWeight weight = FontWeight.w400,
    double tracking = 0,
    double height = 1.5,
    Color? color,
  }) => TextStyle(
    fontFamily: t.fontFamily,
    fontFamilyFallback: t.fontFamily == null ? null : t.monoFallback,
    color: color ?? t.text,
    fontSize: size,
    fontWeight: weight,
    letterSpacing: t.tracking(tracking),
    height: height,
  );
  final text = base.textTheme
      .apply(
        bodyColor: t.text,
        displayColor: t.text,
        fontFamily: t.fontFamily,
        fontFamilyFallback: t.fontFamily == null ? null : t.monoFallback,
      )
      .copyWith(
        headlineLarge: style(
          32,
          weight: FontWeight.w500,
          tracking: -0.7,
          height: 1.2,
        ),
        headlineMedium: style(
          26,
          weight: FontWeight.w500,
          tracking: -0.4,
          height: 1.3,
        ),
        headlineSmall: style(21, tracking: -0.2, height: 1.4),
        titleLarge: style(17, weight: FontWeight.w600, tracking: -0.2),
        titleMedium: style(16, weight: FontWeight.w500, tracking: -0.1),
        titleSmall: style(14, weight: FontWeight.w600),
        bodyLarge: style(15),
        bodyMedium: style(14),
        bodySmall: style(13, color: t.muted),
        labelLarge: style(14, weight: FontWeight.w500),
        labelMedium: style(12, color: t.muted),
        labelSmall: t.label,
      );
  final strongSide = BorderSide(color: t.borderStrong);
  return base.copyWith(
    extensions: [t],
    scaffoldBackgroundColor: t.canvas,
    canvasColor: t.canvas,
    dividerColor: t.border,
    splashFactory: NoSplash.splashFactory,
    hoverColor: t.hover,
    focusColor: t.hover,
    highlightColor: Colors.transparent,
    textTheme: text,
    textSelectionTheme: TextSelectionThemeData(
      selectionColor: t.warm.withValues(alpha: 0.3),
      selectionHandleColor: t.warm,
      cursorColor: t.text,
    ),
    iconTheme: IconThemeData(color: t.muted, size: 18),
    cardTheme: CardThemeData(
      color: t.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: t.corners(10),
        side: BorderSide(color: t.border),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: t.raised,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shadowColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.5),
      titleTextStyle: style(16, weight: FontWeight.w500, tracking: -0.1),
      contentTextStyle: style(14, color: t.muted),
      shape: RoundedRectangleBorder(
        borderRadius: t.corners(12),
        side: strongSide,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: t.raised,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: t.raised,
      elevation: 0,
      modalElevation: 0,
      modalBarrierColor: Colors.black.withValues(alpha: 0.5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(t.radius(20))),
        side: strongSide,
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: t.raised,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shadowColor: Colors.transparent,
      menuPadding: const EdgeInsets.all(4),
      shape: RoundedRectangleBorder(
        borderRadius: t.corners(10),
        side: strongSide,
      ),
      textStyle: style(14),
      labelTextStyle: WidgetStatePropertyAll(style(14)),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(t.raised),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(0),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: t.corners(10), side: strongSide),
        ),
      ),
    ),
    dividerTheme: DividerThemeData(color: t.border, thickness: 1, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      hintStyle: TextStyle(color: t.muted),
      labelStyle: TextStyle(color: t.muted),
      helperStyle: TextStyle(color: t.muted, fontSize: 12),
      filled: true,
      fillColor: t.surface,
      border: OutlineInputBorder(borderRadius: radius8, borderSide: strongSide),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius8,
        borderSide: strongSide,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius8,
        borderSide: BorderSide(color: t.text),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: t.text,
        foregroundColor: t.canvas,
        disabledBackgroundColor: t.raised,
        disabledForegroundColor: t.muted,
        elevation: 0,
        minimumSize: const Size(0, 34),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: RoundedRectangleBorder(borderRadius: radius8),
        textStyle: style(14, weight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: t.surface,
        foregroundColor: t.text,
        side: strongSide,
        minimumSize: const Size(0, 34),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: RoundedRectangleBorder(borderRadius: radius8),
        textStyle: style(14, weight: FontWeight.w500),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: t.muted,
        minimumSize: const Size(0, 34),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: RoundedRectangleBorder(borderRadius: radius8),
        textStyle: style(14, weight: FontWeight.w500),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: t.muted,
        shape: RoundedRectangleBorder(borderRadius: radius8),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? t.text : Colors.transparent,
      ),
      checkColor: WidgetStatePropertyAll(t.canvas),
      side: BorderSide(color: t.borderStrong, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: t.corners(3)),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: t.raised,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: t.corners(12),
        side: strongSide,
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: t.raised,
        borderRadius: t.corners(6),
        border: Border.all(color: t.borderStrong),
      ),
      textStyle: style(12),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: t.raised,
      contentTextStyle: style(13),
      elevation: 0,
      behavior: SnackBarBehavior.floating,
      width: 360,
      shape: RoundedRectangleBorder(
        borderRadius: t.corners(10),
        side: strongSide,
      ),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(t.borderStrong),
      radius: Radius.circular(t.radius(4)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: t.muted),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
      },
    ),
  );
}
