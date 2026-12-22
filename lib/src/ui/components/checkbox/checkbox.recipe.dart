import 'package:magic/magic.dart';

import '../../theme/magic_starter_tokens.dart';

/// The checkbox [WindRecipe] (const).
///
/// Returns the className for the [WCheckbox] outer box. The `checked:` state
/// prefix is driven by [WCheckbox]'s own active-states set; this recipe only
/// needs to supply the base box styling and the semantic token overrides.
///
/// The focus ring and the checked border name the shipped primary pair.
/// [MSCheckbox] has a context to resolve the host's, so it appends
/// [MagicStarterTokens.focusRing] and [MagicStarterTokens.stateBorder] after the
/// recipe, where they win.
const WindRecipe checkboxRecipe = WindRecipe(
  base:
      'w-5 h-5 rounded border border-color-border '
      'checked:bg-primary '
      'checked:border-primary-600 dark:checked:border-primary-500 '
      'disabled:opacity-50 disabled:cursor-not-allowed '
      'focus:ring-2 ${MagicStarterTokens.primaryFocusRing}',
);
