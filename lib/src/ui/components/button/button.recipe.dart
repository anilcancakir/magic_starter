import 'package:flutter/widgets.dart' show BuildContext;
import 'package:magic/magic.dart';

import '../../../configuration/magic_starter_theme.dart';
import '../../theme/magic_starter_tokens.dart';

/// The intent axis key for the button recipe.
const String kButtonIntentAxis = 'intent';

/// The size axis key for the button recipe.
const String kButtonSizeAxis = 'size';

/// The smallest hit area, in logical pixels, every [MSButton] gets below `lg`:
/// the iOS minimum tap target.
///
/// By default `sm` paints 32 px and `md` about 36 px tall, so this is a hit area
/// around the button and not a bigger button; see [MSButton] for how it is laid
/// out. A [MagicStarterButtonTheme] that makes a size 44 px or taller leaves the
/// area exactly the size of the button.
const double kButtonMinTapExtent = 44;

/// Caller className that turns a [ButtonIntent.secondary] button into an
/// outlined danger action (remove, disable, revoke, disconnect).
///
/// The label colour is the host's `text-destructive` role when its theme defines
/// one and the red text pair otherwise (see [MagicStarterTokens.role]); a bare
/// `text-destructive` would render neutral where the host omits it, since wind
/// drops an unknown alias silently. The border is a raw red pair on purpose: the
/// alias contract ships no destructive BORDER role. Needs a [context] under the
/// `WindTheme`, so call it at build time. Appended after the intent, so
/// last-wins replaces the secondary text and border colours.
String buttonDangerOutlineClassName(BuildContext context) {
  final textRole = MagicStarterTokens.role(
    WindTheme.maybeDataOf(context),
    'text-destructive',
  );

  return '$textRole border-red-200 dark:border-red-700';
}

/// Visual intent variants for [MSButton].
///
/// - [primary] — Brand-colored filled button for the main call-to-action.
/// - [secondary] — Neutral surface button for secondary actions.
/// - [ghost] — Transparent button for low-emphasis actions.
/// - [destructive] — Red filled button for dangerous or irreversible actions.
enum ButtonIntent {
  /// Main call-to-action: brand-primary background.
  primary,

  /// Secondary action: neutral surface background.
  secondary,

  /// Low-emphasis action: transparent background.
  ghost,

  /// Dangerous action: destructive red background.
  destructive,
}

/// Size variants for [MSButton].
///
/// - [sm] — Compact button for toolbars and dense layouts.
/// - [md] — Default button size for most contexts.
/// - [lg] — Larger button for prominent hero actions.
enum ButtonSize {
  /// Compact button: smaller padding and text.
  sm,

  /// Default button: standard padding and text.
  md,

  /// Large button: generous padding and larger text.
  lg,
}

/// Builds the button [WindRecipe] from a [MagicStarterButtonTheme].
///
/// The recipe is theme-driven (not a top-level const) because the shape, the
/// three size classes, the secondary border, the ghost intent, the classes
/// of one intent at one size, the closed look of each intent and the focus ring
/// are overridable through `MagicStarter.useButtonTheme()`. The other colour
/// classes stay in here, written as semantic aliases, so a `DESIGN.md` alias
/// map re-skins every button without the theme.
///
/// [closed] adds [MagicStarterButtonTheme.disabledClassNames] of the selected
/// intent; pass it for a button that is disabled and not loading. The intents
/// that map names lose the base fade whatever [closed] says.
///
/// [ringClassName] is the ring colour of the button being built, which takes a
/// context to resolve ([MagicStarterTokens.focusRing]). Without it each intent
/// names the shipped pair of its own colour, and the destructive one then comes
/// after the theme's shape classes: pass it wherever there is a context. The
/// ring opens the recipe, width and offset included, so a ring in any class
/// string of the theme comes later and wins.
/// [MagicStarterButtonTheme.focusRingClassName] replaces it, width and offset
/// included.
///
/// Emission order: `base ++ intent-classes ++ size-classes ++ compound`, the
/// intent and size pairs of the theme before the closed look.
///
/// There is no `justify-center` in the base: in Wind that maps to WButton's
/// Container alignment, which forces the button to expand and fill its
/// constraints (full-width). A default Button shrinks to its content (the
/// `inline-flex` intent); the single-child label is centred by the shrink-wrapped
/// padding box. A caller `className` APPENDS after this recipe (parser last-wins
/// resolves conflicts per family), so it refines the recipe rather than replacing
/// it; full-width is the dedicated `fullWidth` prop (a SizedBox wrapper), not a
/// className token.
WindRecipe buildButtonRecipe(
  MagicStarterButtonTheme theme, {
  String? ringClassName,
  bool closed = false,
}) {
  final String? hostRing = theme.focusRingClassName;
  // An empty part is dropped, not blanked in place, so an empty theme field
  // leaves no doubled space between the other tokens.
  String join(List<String> parts) =>
      parts.where((part) => part.isNotEmpty).join(' ');
  // Wind has no way to take a base token back, so an intent with its own closed
  // look cancels the base fade. It opens the intent's classes, so an opacity
  // stated in any later string still wins.
  String intentClasses(ButtonIntent intent, List<String> parts) => join([
    if (theme.disabledClassNames.containsKey(intent)) 'disabled:opacity-100',
    ...parts,
  ]);

  return WindRecipe(
    base: join([
      if (hostRing == null)
        'focus:ring-2 focus:ring-offset-1 '
            '${ringClassName ?? MagicStarterTokens.primaryFocusRing}',
      'inline-flex items-center font-medium',
      theme.shapeClassName,
      'transition-colors disabled:opacity-50 disabled:cursor-not-allowed '
          'focus:outline-none',
      ?hostRing,
    ]),
    variants: {
      kButtonIntentAxis: {
        'primary': intentClasses(ButtonIntent.primary, [
          'bg-primary text-on-primary hover:opacity-90',
        ]),
        'secondary': intentClasses(ButtonIntent.secondary, [
          'bg-surface-container-high text-fg',
          theme.secondaryBorderClassName,
          'hover:bg-surface-container-high hover:opacity-80',
        ]),
        'ghost': intentClasses(ButtonIntent.ghost, [theme.ghostClassName]),
        'destructive': intentClasses(ButtonIntent.destructive, [
          'bg-destructive text-on-destructive hover:opacity-90',
          if (hostRing == null && ringClassName == null)
            MagicStarterTokens.destructiveFocusRing,
        ]),
      },
      kButtonSizeAxis: {
        'sm': theme.smClassName,
        'md': theme.mdClassName,
        'lg': theme.lgClassName,
      },
    },
    // Compounds come after the size classes, so an intent and size pair wins
    // over the size every intent shares.
    compoundVariants: [
      for (final MapEntry(key: intent, value: sizes)
          in theme.intentSizeClassNames.entries)
        for (final MapEntry(key: size, value: className) in sizes.entries)
          WindCompoundVariant(
            conditions: {
              kButtonIntentAxis: intent.name,
              kButtonSizeAxis: size.name,
            },
            className: className,
          ),
      if (closed)
        for (final MapEntry(key: intent, value: className)
            in theme.disabledClassNames.entries)
          WindCompoundVariant(
            conditions: {kButtonIntentAxis: intent.name},
            className: className,
          ),
    ],
    defaultVariants: {kButtonIntentAxis: 'primary', kButtonSizeAxis: 'md'},
  );
}
