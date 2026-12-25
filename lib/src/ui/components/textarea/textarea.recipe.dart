import 'package:magic/magic.dart';

import '../../../configuration/magic_starter_theme.dart';
import '../../theme/magic_starter_tokens.dart';

/// The state axis key for the textarea recipe.
const String kTextareaStateAxis = 'state';

/// Visual state variants for [MSTextarea].
///
/// - [normal] — Default resting state.
/// - [error] — Validation-failed state; applies destructive border color.
enum TextareaState {
  /// Default resting state.
  normal,

  /// Validation-failed: applies destructive border and ring.
  error,
}

/// The textarea [WindRecipe], const: the one thing a theme sets is its fill,
/// which [MSTextarea] appends ([MagicStarterFieldTheme.fillClassName]).
///
/// Mirrors [buildInputRecipe] but does not set `maxLines` (the [MSTextarea] widget
/// configures multiline on [WInput] separately). Width-agnostic: full-width
/// is the dedicated [MSTextarea.fullWidth] prop (a `SizedBox` wrapper), not a
/// baked-in `w-full` token, so the default renders at content width.
///
/// The focus ring and the error border name the shipped pair of the state's
/// colour. [MSTextarea] has a context to resolve the host's, so it appends
/// [MagicStarterTokens.focusRing] and [MagicStarterTokens.stateBorder] after the
/// recipe, where they win.
const WindRecipe textareaRecipe = WindRecipe(
  base:
      'rounded-lg border text-fg text-sm '
      'focus:ring-2 '
      'disabled:opacity-50 disabled:cursor-not-allowed',
  variants: {
    kTextareaStateAxis: {
      'normal':
          'bg-surface-container-high border-color-border '
          'focus:border-color-border ${MagicStarterTokens.primaryFocusRing}',
      'error':
          'bg-surface-container-high ${MagicStarterTokens.destructiveBorder} '
          '${MagicStarterTokens.destructiveFocusRing}',
    },
  },
  defaultVariants: {kTextareaStateAxis: 'normal'},
);
