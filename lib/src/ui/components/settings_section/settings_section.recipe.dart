import 'package:magic/magic.dart';

import '../../../configuration/magic_starter_theme.dart';

/// Returns the className for the grouped rounded container.
///
/// iOS inset-grouped appearance: `bg-surface-container` elevation token,
/// the corner radius of [theme] ([MagicStarterSettingsTheme.sectionRadiusClassName],
/// `rounded-lg` by default), a hairline border via `border-color-border-subtle`,
/// and `overflow-hidden` so child rows are clipped to the rounded corners.
///
/// Emission order: base (surface) ++ shape ++ border ++ layout ++ caller.
///
/// A caller [className] is appended after the base so it refines rather than
/// replaces the recipe output (parser last-wins resolves conflicts per family).
String settingsSectionContainerRecipe({
  String? className,
  MagicStarterSettingsTheme theme = const MagicStarterSettingsTheme(),
}) {
  return WindRecipe(
    base:
        'w-full bg-surface-container ${theme.sectionRadiusClassName} border '
        'border-color-border-subtle overflow-hidden flex flex-col',
  )(className: className);
}

/// Returns the className for the section header and footer caption text.
///
/// Mirrors the iOS inset-grouped section header: 13pt-equivalent (`text-xs`),
/// uppercase muted label, with `px-1` horizontal nudge. The whole string comes
/// from [theme] ([MagicStarterSettingsTheme.sectionCaptionClassName]).
///
/// A caller [className] is appended after the theme's string so it refines
/// rather than replaces the recipe output (parser last-wins resolves conflicts
/// per family).
String settingsSectionCaptionRecipe({
  String? className,
  MagicStarterSettingsTheme theme = const MagicStarterSettingsTheme(),
}) {
  return WindRecipe(base: theme.sectionCaptionClassName)(className: className);
}

/// Returns the className for the hairline divider inserted between child rows.
///
/// A 1-logical-pixel horizontal rule using the subtle border token so it
/// blends cleanly in both light and dark surfaces without a raw color.
String settingsSectionDividerRecipe() {
  return const WindRecipe(base: 'w-full border-t border-color-border-subtle')();
}
