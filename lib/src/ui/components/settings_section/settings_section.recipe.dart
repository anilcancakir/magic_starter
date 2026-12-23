import 'package:magic/magic.dart';

import '../../../configuration/magic_starter_theme.dart';

/// Returns the className for the grouped rounded container.
///
/// iOS inset-grouped appearance: `bg-surface-container` elevation token,
/// `rounded-lg` corner radius, a hairline border via `border-color-border-subtle`,
/// and `overflow-hidden` so child rows are clipped to the rounded corners.
///
/// Emission order: base (surface + layout) ++ border ++ shape ++ caller.
///
/// A caller [className] is appended after the base so it refines rather than
/// replaces the recipe output (parser last-wins resolves conflicts per family).
String settingsSectionContainerRecipe({String? className}) {
  return const WindRecipe(
    base: 'w-full bg-surface-container rounded-lg border border-color-border-subtle overflow-hidden flex flex-col',
  )(className: className);
}

/// Returns the className for the section header caption text.
///
/// Mirrors the iOS inset-grouped section header: 13pt-equivalent (`text-xs`),
/// uppercase muted label, with `px-1` horizontal nudge.
///
/// Emission order: base (size + weight + case + spacing + color + padding)
/// ++ caller.
///
/// A caller [className] is appended after the base so it refines rather than
/// replaces the recipe output (parser last-wins resolves conflicts per family).
String settingsSectionCaptionRecipe({String? className}) {
  return const WindRecipe(
    base: 'text-xs font-medium uppercase tracking-wide text-fg-muted px-1',
  )(className: className);
}

/// Returns the className for the hairline divider inserted between child rows.
///
/// A 1-logical-pixel horizontal rule using the subtle border token so it
/// blends cleanly in both light and dark surfaces without a raw color.
String settingsSectionDividerRecipe() {
  return const WindRecipe(base: 'w-full border-t border-color-border-subtle')();
}

/// Builds the grouped container recipe with the corner radius of [theme]
/// ([MagicStarterSettingsTheme.sectionRadiusClassName]).
///
/// [MSSettingsSection] calls this with `MagicStarter.settingsTheme`; on the
/// stock theme the output is byte-identical to [settingsSectionContainerRecipe].
/// A caller className appended through the recipe still refines it.
WindRecipe buildSettingsSectionContainerRecipe(
  MagicStarterSettingsTheme theme,
) {
  return WindRecipe(
    base:
        'w-full bg-surface-container ${theme.sectionRadiusClassName} border '
        'border-color-border-subtle overflow-hidden flex flex-col',
  );
}

/// Builds the header caption recipe from [theme]
/// ([MagicStarterSettingsTheme.sectionCaptionClassName]).
///
/// [MSSettingsSection] calls this with `MagicStarter.settingsTheme`; on the
/// stock theme the output is byte-identical to [settingsSectionCaptionRecipe].
WindRecipe buildSettingsSectionCaptionRecipe(MagicStarterSettingsTheme theme) {
  return WindRecipe(base: theme.sectionCaptionClassName);
}

/// Builds the footer recipe from [theme]
/// ([MagicStarterSettingsTheme.sectionFooterClassName]).
WindRecipe buildSettingsSectionFooterRecipe(MagicStarterSettingsTheme theme) {
  return WindRecipe(base: theme.sectionFooterClassName);
}
