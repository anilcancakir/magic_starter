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

/// Builds the settings row className: the container's size, layout and tone.
///
/// The minimum height and padding come from [theme]
/// ([MagicStarterSettingsTheme.rowSizeClassName]); [MSSettingsRow] passes
/// `MagicStarter.settingsTheme`, and the default is the stock look. A
/// [className] is appended last, which is where the row puts its selected look.
/// The destructive title colour is not here: [MSSettingsRow] resolves it
/// against the active theme at build time.
///
/// Emission order: `size ++ layout ++ tone-variant ++ caller`.
///
/// Tone -> semantic token mapping:
/// - defaultTone: `text-fg`
/// - destructive: no colour token; [MSSettingsRow] adds the resolved role to the
///   title, since the container class cannot read the theme
String settingsRowRecipe({
  MagicStarterSettingsTheme theme = const MagicStarterSettingsTheme(),
  Map<String, String?>? variants,
  String? className,
}) {
  return WindRecipe(
    base: '${theme.rowSizeClassName} flex flex-row items-center gap-3',
    variants: const {
      kSettingsRowToneAxis: {'defaultTone': 'text-fg', 'destructive': ''},
    },
    defaultVariants: const {kSettingsRowToneAxis: 'defaultTone'},
  )(variants: variants, className: className);
}
