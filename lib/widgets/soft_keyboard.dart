import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// True on phones and tablets, in their browsers too.
bool get hasSoftKeyboard =>
    defaultTargetPlatform == TargetPlatform.iOS ||
    defaultTargetPlatform == TargetPlatform.android;

/// Mobile browsers open the keyboard only from a tap: a field focused by code
/// there looks focused, shows no keyboard and then swallows the first tap.
bool get canAutofocusFields => !(kIsWeb && hasSoftKeyboard);

/// iOS Safari zooms the page into any field typed below 16px and stays
/// zoomed.
double typedFontSize(double designed) =>
    hasSoftKeyboard && designed < 16 ? 16 : designed;

/// [InputDecoration.collapsed] alone still picks up the theme's enabled and
/// focused outlines.
InputDecoration borderlessInput({String? hintText, TextStyle? hintStyle}) =>
    InputDecoration.collapsed(
      hintText: hintText,
      hintStyle: hintStyle,
    ).copyWith(
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
    );
