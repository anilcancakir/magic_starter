import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../../../configuration/magic_starter_theme.dart';
import '../../../facades/magic_starter.dart';
import '../../theme/magic_starter_tokens.dart';
import 'settings_row.recipe.dart';

/// A single iOS-style settings list row.
///
/// Provides the standard anatomy shared by all settings rows in an
/// iOS inset-grouped settings layout:
///
/// - Optional leading icon tile (9-unit square, rounded, surface-container-high
///   background) wrapping a [WIcon].
/// - Title text (semantic-token driven; tone-controlled via [tone]).
/// - Optional subtitle text below the title.
/// - A flexible [trailing] slot for any widget: `Switch`, `Badge`, value text,
///   or a `Button`. The caller owns the trailing control; [MSSettingsRow] never
///   hardcodes it.
/// - Minimum 48pt-equivalent height and `px-5 py-4` padding by default.
/// - Optional [onTap] to make the whole row tappable via [WAnchor].
/// - Optional [selected] state, painted and announced.
///
/// The size, the title and subtitle type and the selected look are classNames
/// of `MagicStarter.settingsTheme` ([MagicStarterSettingsTheme]), which a host
/// sets once, with `tv:` variants for a television; the defaults are the look
/// the row always had.
///
/// The row intentionally has **no internal divider** — the parent
/// [MSSettingsSection] owns dividers between rows.
///
/// ### Default row (no icon, value trailing):
/// ```dart
/// MSSettingsRow(
///   title: 'Language',
///   trailing: WText('English', className: 'text-sm text-fg-muted'),
/// )
/// ```
///
/// ### Destructive row (Delete / Sign-out):
/// ```dart
/// MSSettingsRow(
///   title: 'Delete Account',
///   tone: SettingsRowTone.destructive,
///   onTap: _openDeleteDialog,
/// )
/// ```
///
/// ### Row with leading icon:
/// ```dart
/// MSSettingsRow(
///   title: 'Notifications',
///   icon: Icons.notifications_none_outlined,
///   trailing: const MSSwitch(value: true, onChanged: null),
/// )
/// ```
@immutable
class MSSettingsRow extends StatelessWidget {
  // Static icon constants extracted for Flutter web tree-shaking.
  // (No default icon; caller supplies any IconData from Icons.*)

  /// The main label text for the row.
  final String title;

  /// Optional secondary line of text shown below [title].
  final String? subtitle;

  /// Optional [IconData] rendered inside the leading icon tile.
  ///
  /// When `null` the icon tile is omitted entirely.
  final IconData? icon;

  /// Flexible trailing widget slot.
  ///
  /// Pass a `Switch`, `Badge`, value `WText`, or any widget. The slot is not
  /// constrained; the caller is responsible for appropriate sizing.
  final Widget? trailing;

  /// Called when the row is tapped.
  ///
  /// When `null` the row renders as a plain [WDiv] without a [WAnchor] wrapper.
  final VoidCallback? onTap;

  /// Visual tone controlling the title color.
  ///
  /// Defaults to [SettingsRowTone.defaultTone] (`text-fg`).
  /// Use [SettingsRowTone.destructive] for Delete / Sign-out rows.
  final SettingsRowTone tone;

  /// Whether the row is the selected one of its list (the open page of a
  /// master-detail settings screen).
  ///
  /// A selected row takes [MagicStarterSettingsTheme.rowSelectedClassName] and
  /// tells assistive technology it is selected. Defaults to `false`, which adds
  /// neither.
  final bool selected;

  /// Creates a [MSSettingsRow].
  const MSSettingsRow({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.trailing,
    this.onTap,
    this.tone = SettingsRowTone.defaultTone,
    this.selected = false,
  });

  /// Resolves the title className for the active [tone].
  ///
  /// The destructive colour is read from the active theme at build time because
  /// `text-destructive` is a host-defined role, not a key in the shipped alias
  /// map: a bare token would render neutral in a host that omits it.
  String _resolveTitleClassName(BuildContext context) {
    final toneClass = switch (tone) {
      SettingsRowTone.defaultTone => 'text-fg',
      SettingsRowTone.destructive => MagicStarterTokens.role(
        WindTheme.maybeDataOf(context),
        'text-destructive',
      ),
    };
    return '${MagicStarter.settingsTheme.rowTitleClassName} $toneClass';
  }

  /// Resolves the root container className from the recipe, with the host's
  /// settings row focus ring only on a tappable row (a `focus:` class alone
  /// makes a div a focus stop) and the themed selected look last when
  /// [selected], so a `focus:` token in it wins over the ring's.
  ///
  /// `focus:rounded-lg` is the section card's radius: the row is square, so
  /// without it the inset ring's corners fall outside the card's rounded clip.
  /// It precedes the host's classes so a host can still pick its own radius.
  String _resolveContainerClassName(BuildContext context) {
    final MagicStarterSettingsTheme theme = MagicStarter.settingsTheme;
    final String base = buildSettingsRowRecipe(theme)(
      variants: {kSettingsRowToneAxis: tone.name},
    );

    return [
      base,
      if (onTap != null) ...[
        'focus:rounded-lg',
        MagicStarter.navigationTheme.settingsRowFocusOf(context),
      ],
      if (selected) theme.rowSelectedClassName,
    ].join(' ');
  }

  @override
  Widget build(BuildContext context) {
    // 1. Assemble row content.
    final rowContent = WDiv(
      className: _resolveContainerClassName(context),
      children: [
        // 1a. Optional leading icon tile.
        if (icon != null)
          WDiv(
            className:
                '${MagicStarter.settingsTheme.rowIconTileClassName} '
                'text-fg-muted flex-shrink-0',
            child: WIcon(icon!, className: 'text-fg-muted text-lg'),
          ),
        // 1b. Title + optional subtitle column.
        WDiv(
          className:
              'flex flex-col ${MagicStarter.settingsTheme.rowTextGapClassName} '
              'flex-1 min-w-0',
          children: [
            WText(title, className: _resolveTitleClassName(context)),
            if (subtitle != null)
              WText(
                subtitle!,
                className: MagicStarter.settingsTheme.rowSubtitleClassName,
              ),
          ],
        ),
        // 1c. Optional trailing slot.
        if (trailing != null)
          WDiv(className: 'flex-shrink-0', child: trailing!),
      ],
    );

    // 2. Announce the selection from inside the anchor, whose merged node
    //    would otherwise sit between this one and the row's text; an unselected
    //    row adds no node, so a list that never selects keeps its semantics.
    final Widget row = selected
        ? Semantics(selected: true, child: rowContent)
        : rowContent;

    // 3. Wrap in WAnchor only when the row is tappable.
    if (onTap != null) {
      return WAnchor(onTap: onTap, child: row);
    }

    return row;
  }
}
