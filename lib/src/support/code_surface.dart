import 'package:flutter/widgets.dart';

import '../facades/magic_starter.dart';

/// [child] inside the wrapper the app set with `MagicStarter.useCodeSurface`,
/// or as it is without one.
Widget codeSurface(Widget child) =>
    MagicStarter.codeSurfaceBuilder?.call(child) ?? child;
