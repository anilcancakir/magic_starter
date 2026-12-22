import 'package:magic/magic.dart';

import '../../theme/magic_starter_tokens.dart';

/// The radio shell [WindRecipe] (const).
///
/// Returns the className for the [WRadio] outer ring. The `selected:` and
/// `disabled:` state prefixes are driven by [WRadio]'s active-states set.
///
/// We MUST supply explicit token classNames here (including the `selected:`
/// overrides) because [WRadio] ships default tone tokens (`border-gray-300`,
/// `bg-blue-500`) that would bypass semantic aliases. Passing a className
/// entirely overrides the wind primitive defaults.
///
/// The focus ring and the hover border name the shipped primary pair. [MSRadio]
/// has a context to resolve the host's, so it appends
/// [MagicStarterTokens.focusRing] and [MagicStarterTokens.stateBorder] after the
/// recipe, where they win.
const WindRecipe radioShellRecipe = WindRecipe(
  base:
      'w-5 h-5 rounded-full border border-color-border '
      'items-center justify-center '
      'selected:border-color-border '
      'selected:bg-primary-container '
      'disabled:opacity-50 disabled:cursor-not-allowed '
      'hover:border-primary-600 dark:hover:border-primary-500 '
      'focus:ring-2 ${MagicStarterTokens.primaryFocusRing}',
);

/// The radio indicator [WindRecipe] (const).
///
/// Returns the className for the filled center dot shown when selected.
const WindRecipe radioIndicatorRecipe = WindRecipe(
  base: 'w-2.5 h-2.5 rounded-full bg-primary',
);
