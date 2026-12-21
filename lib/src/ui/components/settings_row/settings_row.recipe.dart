import 'package:magic/magic.dart';

import '../../../configuration/magic_starter_theme.dart';

/// The tone axis key for the settings row recipe (`SettingsRowTone.<value>.name`).
const String kSettingsRowToneAxis = 'tone';

/// Tone variants for [MSSettingsRow].
///
/// - [defaultTone]: standard row, title uses the default foreground token.
/// - [destructive]: danger row (Delete / Sign-out), title uses the host's
///   destructive text role, resolved by [MSSettingsRow] at build time.
enum SettingsRowTone {
  /// Standard row: title rendered in `text-fg`.
  defaultTone,

  /// Danger row: title rendered in the resolved destructive text role.
  destructive,
}

/// The settings row [WindRecipe].
///
/// Drives the row container's className for each [SettingsRowTone]. The
/// destructive title colour is not here: [MSSettingsRow] resolves it against
/// the active theme at build time. This const is the stock recipe;
/// [MSSettingsRow] builds its own through [buildSettingsRowRecipe], which
/// reads `MagicStarterSettingsTheme`.
///
/// Emission order: `base ++ tone-variant`.
///
/// Tone -> semantic token mapping:
/// - defaultTone: `text-fg` (the title's type is the theme's
///   `rowTitleClassName`)
/// - destructive: no colour token; [MSSettingsRow] adds the resolved role to the
///   title, since the container class cannot read the theme
const WindRecipe settingsRowRecipe = WindRecipe(
  base: 'min-h-12 px-5 py-4 flex flex-row items-center gap-3',
  variants: {
    kSettingsRowToneAxis: {'defaultTone': 'text-fg', 'destructive': ''},
  },
  defaultVariants: {kSettingsRowToneAxis: 'defaultTone'},
);

/// Builds the settings row recipe with the minimum height and padding of
/// [theme] ([MagicStarterSettingsTheme.rowSizeClassName]).
///
/// [MSSettingsRow] calls this with `MagicStarter.settingsTheme`; on the stock
/// theme the output is byte-identical to [settingsRowRecipe]. The tone colours
/// and the destructive title role work as they do there.
///
/// Emission order: `size ++ layout ++ tone-variant`.
WindRecipe buildSettingsRowRecipe(MagicStarterSettingsTheme theme) {
  return WindRecipe(
    base: '${theme.rowSizeClassName} flex flex-row items-center gap-3',
    variants: const {
      kSettingsRowToneAxis: {'defaultTone': 'text-fg', 'destructive': ''},
    },
    defaultVariants: const {kSettingsRowToneAxis: 'defaultTone'},
  );
}
