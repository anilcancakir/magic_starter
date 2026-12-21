import 'package:magic/magic.dart';

import '../../../configuration/magic_starter_theme.dart';

/// The row layout axis key for the settings nav row recipe.
const String kSettingsNavRowLayoutAxis = 'layout';

/// Single layout value — nav rows have one fixed layout.
const String kSettingsNavRowLayoutDefault = 'default';

/// Builds the settings nav row className.
///
/// The minimum height and padding come from [theme]
/// ([MagicStarterSettingsTheme.rowSizeClassName]); [MSSettingsNavRow] passes
/// `MagicStarter.settingsTheme`, and the default is the stock look
/// (`min-h-12 px-5 py-4`, the iOS list row). Semantic alias tokens handle
/// light/dark automatically. A [className] is appended last, which is where the
/// row puts its selected look.
///
/// The focus ring's colour is not here: [MSSettingsNavRow] adds the host's
/// `MagicStarterNavigationTheme.settingsRowFocusClassName`. The radius is,
/// on the focus state only (`focus:rounded-lg`, the section card's radius): the
/// row is square, so the inset ring's corners would otherwise fall outside the
/// card's rounded clip, while a plain `rounded-lg` would round the hover
/// background of a middle row.
///
/// Emission order: `base ++ layout-variant ++ caller`.
String settingsNavRowRecipe({
  MagicStarterSettingsTheme theme = const MagicStarterSettingsTheme(),
  Map<String, String?>? variants,
  String? className,
}) {
  return WindRecipe(
    base:
        'w-full flex flex-row items-center ${theme.rowSizeClassName} '
        'bg-surface-container '
        'hover:bg-surface-container-high '
        'focus:rounded-lg',
    variants: const {
      kSettingsNavRowLayoutAxis: {kSettingsNavRowLayoutDefault: ''},
    },
    defaultVariants: const {
      kSettingsNavRowLayoutAxis: kSettingsNavRowLayoutDefault,
    },
  )(variants: variants, className: className);
}

/// Leading icon tile className (the colored square behind the icon).
const String kSettingsNavRowIconTileClassName =
    'grid place-items-center size-10 rounded-lg '
    'bg-surface-container-high';

/// Leading icon className (the icon inside the tile).
const String kSettingsNavRowIconClassName = 'text-fg-muted text-lg';

/// Trailing chevron icon className.
const String kSettingsNavRowChevronClassName = 'text-fg-muted';
