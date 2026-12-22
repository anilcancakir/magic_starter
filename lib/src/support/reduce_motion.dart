import 'package:flutter/widgets.dart';

/// Whether the person asked the platform for less motion, so an animation
/// should apply its end state at once.
///
/// Two flags answer it. `MediaQueryData.disableAnimations` is Android's
/// "Remove animations"; iOS reports Reduce Motion as
/// `AccessibilityFeatures.reduceMotion`, which Flutter does not copy into it.
/// The second one is read from the view's platform dispatcher because
/// `MediaQueryData.reduceMotion` needs Flutter 3.50, above this package's
/// floor. That read registers no dependency: a change of the iOS setting alone
/// rebuilds nothing, so ask when the animation starts.
bool magicStarterReducesMotion(BuildContext context) {
  return MediaQuery.disableAnimationsOf(context) ||
      View.of(context).platformDispatcher.accessibilityFeatures.reduceMotion;
}
