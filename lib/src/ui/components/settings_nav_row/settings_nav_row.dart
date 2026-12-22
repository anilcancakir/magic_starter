import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../../../configuration/magic_starter_theme.dart';
import '../../../facades/magic_starter.dart';

import 'settings_nav_row.recipe.dart';

/// A drill-navigation row for iOS-style grouped settings lists.
///
/// Combines a leading icon tile, a title / optional subtitle column, an
/// optional trailing value label, and a fixed trailing chevron
/// (`Icons.chevron_right`). Tapping the whole row calls `MagicRoute.push(to)`
/// so the back stack is built and the unified header back can pop.
///
/// The size, the type and the selected look are classNames of
/// `MagicStarter.settingsTheme` ([MagicStarterSettingsTheme]), which a host sets
/// once, with `tv:` variants for a television; the defaults are the look the
/// row always had.
///
/// ### Anatomy
/// ```
/// [icon-tile]  Title             value  ›
///              subtitle
/// ```
///
/// ### Usage
/// ```dart
/// MSSettingsNavRow(
///   title: 'Two-Factor',
///   subtitle: 'Secure your account',
///   value: 'On',
///   icon: Icons.lock_outline,
///   to: '/settings/security/two-factor',
/// )
/// ```
///
/// ### Testing
///
/// Pass [onTapOverride] in widget tests to intercept navigation without
/// requiring a live router:
/// ```dart
/// MSSettingsNavRow(
///   title: 'Profile',
///   to: '/settings/profile',
///   onTapOverride: (path) => capturedPath = path,
/// )
/// ```
@immutable
class MSSettingsNavRow extends StatelessWidget {
  /// Required row title text.
  final String title;

  /// Optional subtitle displayed below the title in a muted smaller font.
  final String? subtitle;

  /// Optional trailing value label (e.g. "On", "3 devices").
  final String? value;

  /// Optional leading icon shown inside the icon tile.
  ///
  /// When `null` no leading tile is rendered.
  final IconData? icon;

  /// Route path to push when the row is tapped.
  ///
  /// Navigation is performed via `MagicRoute.push(to)` so the pop stack is
  /// preserved and the unified header back can return to the parent.
  final String to;

  /// Test-only tap interceptor.
  ///
  /// When non-null, this callback is invoked with [to] instead of
  /// `MagicRoute.push`. Widget tests inject this to avoid requiring a live
  /// `MagicRouter` instance.
  final void Function(String path)? onTapOverride;

  /// Whether the row is the selected one of its list (the open page of a
  /// master-detail settings screen).
  ///
  /// A selected row takes [MagicStarterSettingsTheme.rowSelectedClassName] and
  /// tells assistive technology it is selected. Defaults to `false`, which adds
  /// neither.
  final bool selected;

  /// Creates a [MSSettingsNavRow].
  const MSSettingsNavRow({
    super.key,
    required this.title,
    required this.to,
    this.subtitle,
    this.value,
    this.icon,
    this.onTapOverride,
    this.selected = false,
  });

  // Exposed for tree-shaking; Icons referenced in build() must be static
  // fields on Flutter web to avoid runtime exclusion.
  static const IconData _chevronRight = Icons.chevron_right;

  void _handleTap() {
    final override = onTapOverride;
    if (override != null) {
      override(to);
      return;
    }
    // Go (not push): the settings surface uses RouteTransition.none, and the
    // unified header back navigates to the parent route via `MagicRoute.to`.
    // Keeping every settings hop a `go` avoids a push/pop teardown assertion.
    MagicRoute.to(to);
  }

  @override
  Widget build(BuildContext context) {
    final MagicStarterSettingsTheme theme = MagicStarter.settingsTheme;

    final String recipeClassName = buildSettingsNavRowRecipe(theme)(
      variants: {kSettingsNavRowLayoutAxis: kSettingsNavRowLayoutDefault},
    );

    final Widget row = WDiv(
      // The focus ring is the host's to colour; inset, since the section
      // card clips its rows. The selected look comes last, so a `focus:` token
      // in it wins over the ring's.
      className: [
        recipeClassName,
        MagicStarter.navigationTheme.settingsRowFocusOf(context),
        if (selected) theme.rowSelectedClassName,
      ].join(' '),
      children: [
        // 1. Optional leading icon tile.
        if (icon != null) ...[
          WDiv(
            className: kSettingsNavRowIconTileClassName,
            child: WIcon(icon!, className: kSettingsNavRowIconClassName),
          ),
          const WDiv(className: 'w-3'),
        ],

        // 2. Title + subtitle column (takes remaining space).
        WDiv(
          className: 'flex flex-col flex-1 min-w-0 gap-0.5',
          children: [
            WText(title, className: '${theme.rowTitleClassName} text-fg'),
            if (subtitle != null)
              WText(subtitle!, className: theme.rowSubtitleClassName),
          ],
        ),

        // 3. Optional trailing value text.
        if (value != null) ...[
          const WDiv(className: 'w-2'),
          WText(value!, className: theme.navRowValueClassName),
        ],

        // 4. Trailing chevron, always present on a drill row.
        const WDiv(className: 'w-1'),
        const WIcon(_chevronRight, className: kSettingsNavRowChevronClassName),
      ],
    );

    // Announce the selection from inside the anchor, whose merged node would
    // otherwise sit between this one and the row's text; an unselected row adds
    // no node, so a list that never selects keeps its semantics.
    return WAnchor(
      onTap: _handleTap,
      child: selected ? Semantics(selected: true, child: row) : row,
    );
  }
}
