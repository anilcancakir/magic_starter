import 'package:magic/magic.dart';

import '../../../configuration/magic_starter_theme.dart';

/// The row layout axis key for the settings nav row recipe.
const String kSettingsNavRowLayoutAxis = 'layout';

/// Single layout value — nav rows have one fixed layout.
const String kSettingsNavRowLayoutDefault = 'default';

/// The settings nav row [WindRecipe].
///
/// A const recipe — no theme override hook needed here; semantic alias tokens
/// handle light/dark automatically. The row uses the same horizontal inset
/// (`px-5 py-3.5`) and 44-pt minimum height (`min-h-11`) as iOS list rows.
///
/// The focus ring's colour is not here: [MSSettingsNavRow] adds the host's
/// `MagicStarterNavigationTheme.settingsRowFocusClassName`. The radius is,
/// on the focus state only (`focus:rounded-lg`, the section card's radius): the
/// row is square, so the inset ring's corners would otherwise fall outside the
/// card's rounded clip, while a plain `rounded-lg` would round the hover
/// background of a middle row.
///
/// Emission order: `base ++ layout-variant`.
const WindRecipe settingsNavRowRecipe = WindRecipe(
  base:
      'w-full flex flex-row items-center min-h-12 px-5 py-4 '
      'bg-surface-container '
      'hover:bg-surface-container-high '
      'focus:rounded-lg',
  variants: {
    kSettingsNavRowLayoutAxis: {kSettingsNavRowLayoutDefault: ''},
  },
  defaultVariants: {kSettingsNavRowLayoutAxis: kSettingsNavRowLayoutDefault},
);

/// Leading icon tile className (the colored square behind the icon).
const String kSettingsNavRowIconTileClassName =
    'grid place-items-center size-10 rounded-lg '
    'bg-surface-container-high';

/// Leading icon className (the icon inside the tile).
const String kSettingsNavRowIconClassName = 'text-fg-muted text-lg';

/// Title className for the nav row.
const String kSettingsNavRowTitleClassName = 'text-base font-medium text-fg';

/// Subtitle className for the nav row.
const String kSettingsNavRowSubtitleClassName = 'text-sm text-fg-muted';

/// Trailing value className for the nav row.
const String kSettingsNavRowValueClassName = 'text-sm text-fg-muted';

/// Trailing chevron icon className.
const String kSettingsNavRowChevronClassName = 'text-fg-muted';

/// Builds the settings nav row recipe with the minimum height and padding of
/// [theme] ([MagicStarterSettingsTheme.rowSizeClassName]).
///
/// [MSSettingsNavRow] calls this with `MagicStarter.settingsTheme`; on the stock
/// theme the output is byte-identical to [settingsNavRowRecipe]. The focus ring
/// and the selected look are added by the row, after this recipe.
///
/// Emission order: `base ++ layout-variant`.
WindRecipe buildSettingsNavRowRecipe(MagicStarterSettingsTheme theme) {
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
  );
}
