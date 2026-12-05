import 'dart:math' as math;
import 'dart:ui' show Size;
import 'package:flutter/foundation.dart';

/// The width from which a landscape screen is laid out in two panes.
const kWideWidth = 720.0;

/// The widest the app grows in the two-pane layout; a wider window shows its
/// background on both sides.
const maxWideAppWidth = 1180.0;

/// The longest side from which a phone may be turned to landscape; smaller
/// phones have no room for two panes and stay in portrait.
const kLandscapeLongestSide = 850.0;

/// Whether a window of [size] is laid out in two panes: wide, and wider
/// than it is tall.
bool isWideLayout(Size size) => size.width >= kWideWidth && size.width > size.height;

/// Whether a screen of [size] is big enough to be turned to landscape.
bool canTurnToLandscape(Size size) => size.longestSide >= kLandscapeLongestSide;

/// How much to enlarge the whole app on a screen far bigger than the layouts
/// are designed for. 1 on phones and ordinary tablets.
double bigScreenScale(Size size) {
  final fit = isWideLayout(size)
      ? math.min(size.width / maxWideAppWidth, size.height / 780)
      : math.min(size.width / _portraitDesignWidth, size.height / _portraitDesignHeight);
  return fit.clamp(1.0, 2.2);
}

/// The phone-sized layout is designed for about this window.
const _portraitDesignWidth = 560.0;
const _portraitDesignHeight = 960.0;

/// Whether the app runs as a native iOS app, whose screens have round corners.
bool get isIosApp => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

/// Whether the app runs as a native phone or tablet app, where the entry panel
/// of a phone on its side gets the roomier form.
bool get isMobileApp => isIosApp || (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);
