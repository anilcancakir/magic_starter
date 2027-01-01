import 'package:magic/magic.dart';

import '../../theme/magic_starter_tokens.dart';

/// Builds the [WindRecipe] for the [MSHeaderAction] component's icon-only
/// form.
///
/// Only the icon-only form has a recipe. At `lg` and up the component
/// renders [MSButton], which owns its own styling; there is nothing here to
/// duplicate.
///
/// The box is a 44pt tap target, the accepted floor for a touch control. The
/// `intent` axis carries the only difference that matters at this size: a
/// primary action is the brand colour, a secondary one is muted. The brand is
/// resolved against [theme] (see [MagicStarterTokens.role]); without one it is
/// the bare `text-primary`.
WindRecipe headerActionRecipe({WindThemeData? theme}) {
  return WindRecipe(
    base:
        'w-11 h-11 shrink-0 rounded-md flex items-center justify-center '
        'hover:bg-surface-container',
    variants: {
      'intent': {
        'primary': MagicStarterTokens.role(theme, 'text-primary'),
        'secondary': 'text-fg-muted hover:text-fg',
        'disabled': 'text-fg-disabled',
      },
    },
    defaultVariants: {'intent': 'primary'},
  );
}
