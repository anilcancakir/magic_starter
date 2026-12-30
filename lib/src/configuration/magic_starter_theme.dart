import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import '../ui/components/button/button.recipe.dart'
    show ButtonIntent, ButtonSize;
import '../ui/components/settings_nav_row/settings_nav_row.recipe.dart'
    show
        kSettingsNavRowIconTileClassName,
        kSettingsNavRowSubtitleClassName,
        kSettingsNavRowValueClassName;
import '../ui/theme/magic_starter_tokens.dart';

// ---------------------------------------------------------------------------
// Navigation theme
// ---------------------------------------------------------------------------

/// Theme configuration for navigation colors and styling.
///
/// Allows consumer apps to override the default Wind UI `text-primary` tokens
/// with custom colors, gradients, or light/dark mode-independent class names.
///
/// All fields are optional; defaults preserve the current behavior with no
/// breaking changes.
///
/// ### Example
/// ```dart
/// MagicStarter.useNavigationTheme(
///   MagicStarterNavigationTheme(
///     activeItemClassName:
///         'active:text-amber-500 active:bg-amber-500/10 dark:active:text-amber-400 dark:active:bg-amber-400/10',
///     brandClassName:
///         'text-lg font-bold text-amber-500 dark:text-amber-400',
///     bottomNavActiveClassName: 'active:text-amber-500 dark:active:text-amber-400',
///     avatarClassName: 'bg-amber-500/10 dark:bg-amber-400/10',
///     avatarTextClassName: 'text-sm font-bold text-amber-600 dark:text-amber-400',
///   ),
/// );
/// ```
class MagicStarterNavigationTheme {
  /// Active sidebar/drawer nav item className tokens.
  ///
  /// Applied to the `WDiv` that has `states: {if (isActive) 'active'}`. Each
  /// token must include the `active:` prefix, which applies it while the item
  /// is selected and, since wind_kit 1.19.0, while a finger or button holds it.
  ///
  /// Defaults to `'active:text-primary active:bg-primary/10 dark:active:bg-primary/10'`.
  final String activeItemClassName;

  /// Hover className for sidebar/drawer nav items.
  ///
  /// Defaults to `'hover:bg-gray-100 dark:hover:bg-gray-800'`.
  final String hoverItemClassName;

  /// Brand/logo text className. Used when [brandBuilder] is `null`.
  ///
  /// Gradient text needs [brandBuilder] (a `ShaderMask` over the label): Wind
  /// has no `bg-clip-text`, so `text-transparent` beside a gradient hides the
  /// label and paints the gradient as a box behind where it was.
  ///
  /// Defaults to `'text-lg font-bold text-primary'`.
  final String brandClassName;

  /// Custom brand/logo widget builder.
  ///
  /// When set, renders this widget instead of the default app name text.
  /// Receives the current [BuildContext] and should return any widget
  /// (image, SVG, styled text, etc.). When `null`, falls back to a [WText]
  /// using [brandClassName].
  ///
  /// ```dart
  /// brandBuilder: (context) => Image.asset('assets/logo.png', height: 28),
  /// ```
  final Widget Function(BuildContext context)? brandBuilder;

  /// Brand builder for the compact, icon-only sidebar.
  ///
  /// The compact rail is [MagicStarterLayoutTheme.sidebarCompactWidth] wide
  /// (80 by default), which a wordmark rarely fits, so a host with a logo glyph
  /// hands it here and keeps its full lockup in [brandBuilder]. When `null`,
  /// the rail shows [brandBuilder], which is what it did before this field
  /// existed; with neither set it shows no brand, since the app name is a
  /// label and the rail drops every label.
  final Widget Function(BuildContext context)? compactBrandBuilder;

  /// Active bottom navigation item className tokens.
  ///
  /// Applied to both the icon and label [WIcon]/[WText] widgets that have
  /// `states: isActive ? {'active'} : {}`. Each token must include the
  /// `active:` prefix.
  ///
  /// Defaults to `'active:text-primary'`.
  final String bottomNavActiveClassName;

  /// Avatar background className for the sidebar user menu.
  ///
  /// Defaults to `'bg-primary/10 dark:bg-primary/10'`.
  final String avatarClassName;

  /// Avatar text/initial color className for the sidebar user menu.
  ///
  /// Defaults to `'text-sm font-bold text-primary'`.
  final String avatarTextClassName;

  /// Profile dropdown trigger avatar background className.
  ///
  /// Used for the default circular avatar rendered in
  /// [MSUserProfileDropdown] when no custom [triggerBuilder] is set.
  ///
  /// Defaults to `'bg-gradient-to-tr from-primary to-gray-200'`.
  final String dropdownAvatarClassName;

  /// Initial and placeholder glyph className for the dropdown trigger avatar.
  ///
  /// The foreground half of [dropdownAvatarClassName]: a host that themes the
  /// background away from the brand needs to move the initial with it.
  ///
  /// Defaults to `'text-sm font-bold text-white'`.
  final String dropdownAvatarTextClassName;

  /// Focus className for sidebar/drawer nav items.
  ///
  /// Each token must carry the `focus:` prefix. The item is already inside a
  /// `WAnchor`, so Wind lights these the moment the item holds primary focus,
  /// which is the only feedback a keyboard or a remote gets: without it a host
  /// driven by arrow keys cannot tell which destination is selected.
  ///
  /// Defaults to `''`, leaving the shipped shell with no ring.
  final String focusItemClassName;

  /// Focus className for a settings row: [MSSettingsNavRow] and a tappable
  /// [MSSettingsRow].
  ///
  /// Each token must carry the `focus:` prefix. Keep the ring inset
  /// (`focus:ring-inset`): [MSSettingsSection] clips its rows, so an outside
  /// ring is cut at the card's edges, and an inset ring also takes no wind_kit
  /// focus lift. An inset ring alone is not enough at the first and last row,
  /// whose square corners fall outside the card's rounded clip: the rows add
  /// `focus:rounded-lg` (the card's radius) themselves, ahead of this className,
  /// so a host keeps the rounded ring and may still set its own `focus:rounded-*`
  /// here. A row without `onTap` gets none of it, because a `focus:` class alone
  /// makes a div a focus stop.
  ///
  /// Defaults to an inset 2 px ring in the colour of `bg-primary` (a
  /// `ring-primary` alias, or the theme's own `ringColor`, overrides it), which
  /// takes a context to resolve: a row draws [settingsRowFocusOf], and this
  /// getter answers the default as a `primary-500` ring (`primary-400` dark).
  String get settingsRowFocusClassName =>
      hostSettingsRowFocusClassName ??
      _settingsRowFocus(MagicStarterTokens.primaryFocusRing);

  /// The [settingsRowFocusClassName] the host set, or null when it set none.
  ///
  /// Null, rather than a comparison with the default, so a host that writes the
  /// default string itself keeps it.
  final String? hostSettingsRowFocusClassName;

  /// The focus className a settings row draws: the host's string as written,
  /// else the default ring in the colour the theme of [context] gives
  /// `bg-primary` ([MagicStarterTokens.focusRing]).
  String settingsRowFocusOf(BuildContext context) =>
      hostSettingsRowFocusClassName ??
      _settingsRowFocus(
        MagicStarterTokens.focusRing(context, fill: 'bg-primary'),
      );

  static String _settingsRowFocus(String ringClassName) =>
      'focus:ring-2 focus:ring-inset $ringClassName';

  /// Extra className for the count badge on a nav item.
  ///
  /// Appended after the neutral `MSBadge` recipe, so Wind's per-family
  /// last-wins lets a host recolour it (`'bg-primary text-on-primary'`) while
  /// the shape and type size stay. A colour token written here carries its own
  /// `dark:` peer, or is a semantic alias that already does.
  ///
  /// Defaults to `''`, leaving the badge on the recipe's neutral tone.
  final String badgeClassName;

  const MagicStarterNavigationTheme({
    this.activeItemClassName =
        'active:text-primary active:bg-primary/10 dark:active:bg-primary/10',
    this.hoverItemClassName = 'hover:bg-gray-100 dark:hover:bg-gray-800',
    this.brandClassName = 'text-lg font-bold text-primary',
    this.brandBuilder,
    this.compactBrandBuilder,
    this.bottomNavActiveClassName = 'active:text-primary',
    this.avatarClassName = 'bg-primary/10 dark:bg-primary/10',
    this.avatarTextClassName = 'text-sm font-bold text-primary',
    this.dropdownAvatarClassName = 'bg-gradient-to-tr from-primary to-gray-200',
    this.dropdownAvatarTextClassName = 'text-sm font-bold text-white',
    this.focusItemClassName = '',
    String? settingsRowFocusClassName,
    this.badgeClassName = '',
  }) : hostSettingsRowFocusClassName = settingsRowFocusClassName;

  /// Returns a copy of this theme with the given fields replaced.
  ///
  /// [MagicStarter.useNavigationTheme] assigns the whole struct, so a new
  /// [MagicStarterNavigationTheme] hands every field it does not repeat back to
  /// its default, the ones [MagicStarter.useWindTheme] derived included. Copy
  /// the active theme to change one field. A builder cannot be cleared back to
  /// `null` through here; build a new theme for that.
  MagicStarterNavigationTheme copyWith({
    String? activeItemClassName,
    String? hoverItemClassName,
    String? brandClassName,
    Widget Function(BuildContext context)? brandBuilder,
    Widget Function(BuildContext context)? compactBrandBuilder,
    String? bottomNavActiveClassName,
    String? avatarClassName,
    String? avatarTextClassName,
    String? dropdownAvatarClassName,
    String? dropdownAvatarTextClassName,
    String? focusItemClassName,
    String? settingsRowFocusClassName,
    String? badgeClassName,
  }) {
    return MagicStarterNavigationTheme(
      activeItemClassName: activeItemClassName ?? this.activeItemClassName,
      hoverItemClassName: hoverItemClassName ?? this.hoverItemClassName,
      brandClassName: brandClassName ?? this.brandClassName,
      brandBuilder: brandBuilder ?? this.brandBuilder,
      compactBrandBuilder: compactBrandBuilder ?? this.compactBrandBuilder,
      bottomNavActiveClassName:
          bottomNavActiveClassName ?? this.bottomNavActiveClassName,
      avatarClassName: avatarClassName ?? this.avatarClassName,
      avatarTextClassName: avatarTextClassName ?? this.avatarTextClassName,
      dropdownAvatarClassName:
          dropdownAvatarClassName ?? this.dropdownAvatarClassName,
      dropdownAvatarTextClassName:
          dropdownAvatarTextClassName ?? this.dropdownAvatarTextClassName,
      focusItemClassName: focusItemClassName ?? this.focusItemClassName,
      settingsRowFocusClassName:
          settingsRowFocusClassName ?? hostSettingsRowFocusClassName,
      badgeClassName: badgeClassName ?? this.badgeClassName,
    );
  }
}

// ---------------------------------------------------------------------------
// Modal theme
// ---------------------------------------------------------------------------

/// How every modal the starter opens is presented.
enum MagicStarterModalPresentation {
  /// A centered dialog at every width, capped at
  /// [MagicStarterModalTheme.maxWidth]. The default.
  dialog,

  /// A bottom sheet at every width, capped by Flutter's Material 3 sheet width
  /// (640 px) on a wide screen. `MSBottomSheet.show(dialogBreakpoint:)` then
  /// never swaps to a dialog.
  sheet,

  /// A bottom sheet below [MagicStarterModalTheme.dialogBreakpoint] and a
  /// centered dialog, capped at [MagicStarterModalTheme.maxWidth], from it: a
  /// phone gets the sheet and a desktop window the dialog from one setting.
  /// The width is read when a modal is opened, so one already open keeps the
  /// form it opened in. `MSBottomSheet.show(dialogBreakpoint:)` is ignored: the
  /// theme's breakpoint governs every modal.
  adaptive,
}

/// Theme configuration for modal/dialog colors, styling and presentation.
///
/// Allows consumer apps to override the default Wind UI class names used for
/// modal containers, headers, bodies, footers, buttons, inputs, and typography,
/// the dialog width ([maxWidth]) and whether the starter's modals open as a
/// dialog or a bottom sheet ([presentation]).
///
/// All fields are optional; defaults preserve a sensible dark-mode-aware style
/// with no breaking changes.
///
/// ### Example
/// ```dart
/// MagicStarter.useModalTheme(
///   MagicStarterModalTheme(
///     containerClassName: 'bg-zinc-900 rounded-2xl border border-zinc-700',
///     primaryButtonClassName:
///         'px-6 py-3 rounded-xl bg-indigo-600 hover:bg-indigo-700 text-white font-semibold',
///     maxWidth: 560.0,
///   ),
/// );
/// ```
class MagicStarterModalTheme {
  /// Container/dialog background and border-radius className.
  ///
  /// Shared by the dialog and the bottom sheet until
  /// [dialogContainerClassName] or [sheetContainerClassName] sets one apart.
  /// Defaults to `'bg-white dark:bg-gray-800 rounded-2xl'`.
  final String containerClassName;

  /// The bottom sheet's box in place of [containerClassName]: background,
  /// corners, border and shadow.
  ///
  /// The panel adds only `w-full overflow-hidden`, so name the top corners here
  /// (`rounded-t-3xl`). A `shadow-*` needs a border and a rounded corner beside
  /// it (`border border-transparent` at the least): without either, Wind clips
  /// an `overflow-hidden` box from the outside, which cuts the shadow off.
  ///
  /// Null, the default, draws [containerClassName] with
  /// `rounded-t-2xl rounded-b-none`.
  final String? sheetContainerClassName;

  /// The dialog's box in place of [containerClassName]: background, corners,
  /// border and shadow.
  ///
  /// The dialog adds only `w-full overflow-hidden`; a `shadow-*` needs a border
  /// and a rounded corner beside it, as on [sheetContainerClassName]. Null, the
  /// default, draws [containerClassName].
  final String? dialogContainerClassName;

  /// The bottom sheet's drag handle: size, colour, corners and margins.
  ///
  /// Defaults to `'w-9 h-1 bg-surface-container-high rounded-full mt-3 mb-1'`.
  final String handleClassName;

  /// Header section className (wraps title + description).
  ///
  /// Defaults to `'px-6 pt-6 pb-4'`.
  final String headerClassName;

  /// Body section className (main content area).
  ///
  /// Defaults to `'px-6 pb-4'`.
  final String bodyClassName;

  /// Padding className around the body of an `MSBottomSheet` drawn as a dialog
  /// (by `MSBottomSheet.show`, or in an overlay route under
  /// [MagicStarterModalPresentation.adaptive]) that has no title and no
  /// description.
  ///
  /// The sheet has a drag handle above such a body; the dialog has none, so a
  /// page's own header would sit flush against the card's top edge. Read only
  /// there: a plain `MSDialog` is unchanged. Defaults to `'pt-6'`, the header's
  /// top padding.
  final String headlessBodyClassName;

  /// Footer section className (action buttons row).
  ///
  /// Defaults to `'px-6 py-4 bg-gray-50 dark:bg-gray-800/50'`.
  final String footerClassName;

  /// Title text className.
  ///
  /// Defaults to `'text-xl font-semibold text-gray-900 dark:text-white mb-2'`.
  final String titleClassName;

  /// Description/subtitle text className.
  ///
  /// Defaults to `'text-sm text-gray-600 dark:text-gray-400'`.
  final String descriptionClassName;

  /// Primary action button className.
  ///
  /// Defaults to
  /// `'px-4 py-2 rounded-lg bg-primary hover:bg-primary/80 text-white text-sm font-medium'`.
  final String primaryButtonClassName;

  /// Secondary/cancel action button className.
  ///
  /// Defaults to
  /// `'px-4 py-2 rounded-lg bg-white dark:bg-gray-800 border border-gray-200 dark:border-gray-700 hover:bg-gray-50 dark:hover:bg-gray-700 text-gray-700 dark:text-gray-200 text-sm font-medium'`.
  final String secondaryButtonClassName;

  /// Destructive/danger action button className.
  ///
  /// Defaults to
  /// `'px-4 py-2 rounded-lg bg-red-500 hover:bg-red-600 text-white text-sm font-medium'`.
  final String dangerButtonClassName;

  /// Warning action button className.
  ///
  /// Defaults to
  /// `'px-4 py-2 rounded-lg bg-amber-500 hover:bg-amber-600 text-white text-sm font-medium'`.
  final String warningButtonClassName;

  /// Inline error message text className.
  ///
  /// Defaults to `'text-sm text-red-600 dark:text-red-400'`.
  final String errorClassName;

  /// Text input field className.
  ///
  /// Defaults to
  /// `'w-full px-3 py-3 rounded-lg bg-white dark:bg-gray-800 border border-gray-200 dark:border-gray-700 text-gray-900 dark:text-white focus:border-primary'`.
  final String inputClassName;

  /// Maximum width of the modal dialog in logical pixels.
  ///
  /// Defaults to `448.0`.
  final double maxWidth;

  /// Whether `MSDialog.show`, `MSConfirmDialog.show` and the starter's own
  /// dialogs (password confirm, step up, two factor) open as a centered dialog
  /// or as the same bottom sheet `MSBottomSheet` draws, at every width.
  ///
  /// Read when a modal is opened. Defaults to
  /// [MagicStarterModalPresentation.dialog].
  final MagicStarterModalPresentation presentation;

  /// The Wind breakpoint, by name, from which
  /// [MagicStarterModalPresentation.adaptive] opens a dialog instead of a
  /// sheet.
  ///
  /// Read when a modal is opened, and only by `adaptive`. A name the Wind theme
  /// does not carry throws a [StateError] naming this field. Defaults to `'lg'`.
  final String dialogBreakpoint;

  const MagicStarterModalTheme({
    this.containerClassName = 'bg-white dark:bg-gray-800 rounded-2xl',
    this.sheetContainerClassName,
    this.dialogContainerClassName,
    this.handleClassName =
        'w-9 h-1 bg-surface-container-high rounded-full mt-3 mb-1',
    this.headerClassName = 'px-6 pt-6 pb-4',
    this.bodyClassName = 'px-6 pb-4',
    this.headlessBodyClassName = 'pt-6',
    this.footerClassName = 'px-6 py-4 bg-gray-50 dark:bg-gray-800/50',
    this.titleClassName =
        'text-xl font-semibold text-gray-900 dark:text-white mb-2',
    this.descriptionClassName = 'text-sm text-gray-600 dark:text-gray-400',
    this.primaryButtonClassName = 'px-4 py-2 rounded-lg bg-primary hover:bg-primary/80 text-white text-sm font-medium',
    this.secondaryButtonClassName = 'px-4 py-2 rounded-lg bg-white dark:bg-gray-800 border border-gray-200 dark:border-gray-700 hover:bg-gray-50 dark:hover:bg-gray-700 text-gray-700 dark:text-gray-200 text-sm font-medium',
    this.dangerButtonClassName = 'px-4 py-2 rounded-lg bg-red-500 hover:bg-red-600 text-white text-sm font-medium',
    this.warningButtonClassName = 'px-4 py-2 rounded-lg bg-amber-500 hover:bg-amber-600 text-white text-sm font-medium',
    this.errorClassName = 'text-sm text-red-600 dark:text-red-400',
    this.inputClassName = 'w-full px-3 py-3 rounded-lg bg-white dark:bg-gray-800 border border-gray-200 dark:border-gray-700 text-gray-900 dark:text-white focus:border-primary',
    this.maxWidth = 448.0,
    this.presentation = MagicStarterModalPresentation.dialog,
    this.dialogBreakpoint = 'lg',
  });

  /// Returns a copy of this theme with the given fields replaced.
  ///
  /// [MagicStarter.useModalTheme] assigns the whole struct, so changing one
  /// string by building a new [MagicStarterModalTheme] hands every field you did
  /// not repeat back to its default, including the ones [MagicStarter.useWindTheme]
  /// derived and any field added later. Copy the active theme instead:
  ///
  /// ```dart
  /// MagicStarter.useModalTheme(
  ///   MagicStarter.modalTheme.copyWith(inputClassName: 'w-full py-[11px] ...'),
  /// );
  /// ```
  MagicStarterModalTheme copyWith({
    String? containerClassName,
    String? sheetContainerClassName,
    String? dialogContainerClassName,
    String? handleClassName,
    String? headerClassName,
    String? bodyClassName,
    String? headlessBodyClassName,
    String? footerClassName,
    String? titleClassName,
    String? descriptionClassName,
    String? primaryButtonClassName,
    String? secondaryButtonClassName,
    String? dangerButtonClassName,
    String? warningButtonClassName,
    String? errorClassName,
    String? inputClassName,
    double? maxWidth,
    MagicStarterModalPresentation? presentation,
    String? dialogBreakpoint,
  }) {
    return MagicStarterModalTheme(
      containerClassName: containerClassName ?? this.containerClassName,
      sheetContainerClassName:
          sheetContainerClassName ?? this.sheetContainerClassName,
      dialogContainerClassName:
          dialogContainerClassName ?? this.dialogContainerClassName,
      handleClassName: handleClassName ?? this.handleClassName,
      headerClassName: headerClassName ?? this.headerClassName,
      bodyClassName: bodyClassName ?? this.bodyClassName,
      headlessBodyClassName:
          headlessBodyClassName ?? this.headlessBodyClassName,
      footerClassName: footerClassName ?? this.footerClassName,
      titleClassName: titleClassName ?? this.titleClassName,
      descriptionClassName: descriptionClassName ?? this.descriptionClassName,
      primaryButtonClassName:
          primaryButtonClassName ?? this.primaryButtonClassName,
      secondaryButtonClassName:
          secondaryButtonClassName ?? this.secondaryButtonClassName,
      dangerButtonClassName:
          dangerButtonClassName ?? this.dangerButtonClassName,
      warningButtonClassName:
          warningButtonClassName ?? this.warningButtonClassName,
      errorClassName: errorClassName ?? this.errorClassName,
      inputClassName: inputClassName ?? this.inputClassName,
      maxWidth: maxWidth ?? this.maxWidth,
      presentation: presentation ?? this.presentation,
      dialogBreakpoint: dialogBreakpoint ?? this.dialogBreakpoint,
    );
  }
}

// ---------------------------------------------------------------------------
// Form theme
// ---------------------------------------------------------------------------

/// Theme configuration for form input styling across all Magic Starter views.
///
/// Controls Wind UI class names for inputs, labels, buttons, links, and error
/// messages used in auth forms, profile forms, and team forms.
///
/// All fields are optional; defaults preserve the current dark-mode-aware style.
///
/// ### Example
/// ```dart
/// MagicStarterFormTheme(
///   inputClassName: 'w-full px-4 py-4 rounded-xl bg-zinc-900 border border-zinc-700 text-white',
///   primaryButtonClassName: 'w-full bg-indigo-600 hover:bg-indigo-700 text-white font-semibold',
/// )
/// ```
class MagicStarterFormTheme {
  /// Text input field className.
  ///
  /// Defaults to
  /// `'w-full px-3 py-3 rounded-lg bg-white dark:bg-gray-800 border border-gray-200 dark:border-gray-700 text-gray-900 dark:text-white focus:border-primary error:border-red-500'`.
  final String inputClassName;

  /// Label text className displayed above form inputs.
  ///
  /// Defaults to `'text-sm font-medium text-gray-700 dark:text-gray-300 mb-1'`.
  final String labelClassName;

  /// Inline validation error text className.
  ///
  /// Defaults to `'text-sm text-red-600 dark:text-red-400'`.
  final String errorClassName;

  /// Placeholder text className inside inputs.
  ///
  /// Defaults to `'text-gray-400 dark:text-gray-500'`.
  final String placeholderClassName;

  /// Primary submit button className (e.g. "Sign In", "Save").
  ///
  /// Handed to an `MSButton` of `ButtonSize.lg`, so the shape, the vertical
  /// padding and the label size come from [MagicStarterButtonTheme] and this
  /// string carries only what is the form's own: the full width, the colours
  /// and the label weight. A host string that names a shape or a size still
  /// wins over the button theme.
  ///
  /// Defaults to
  /// `'w-full bg-primary hover:bg-primary/80 text-white font-semibold'`.
  final String primaryButtonClassName;

  /// Secondary/outline button className (e.g. social login, cancel).
  ///
  /// Handed to a `ButtonIntent.secondary` `MSButton` of `ButtonSize.md`, so the
  /// shape, the padding, the label size and the border come from
  /// [MagicStarterButtonTheme]; the border is left out of this string because a
  /// `border-*` token paints a one pixel border in Wind whatever the theme
  /// says, which a borderless standard cannot undo. What is left is the full
  /// width, the unfilled background, the label and hover colours, and the hover
  /// opacity the button has always had.
  ///
  /// Defaults to
  /// `'w-full bg-transparent text-gray-600 dark:text-gray-400 hover:bg-gray-50 dark:hover:bg-gray-800 hover:opacity-90'`.
  final String secondaryButtonClassName;

  /// Inline link text className (e.g. "Forgot password?").
  ///
  /// Defaults to `'text-sm font-medium text-primary'`.
  final String linkClassName;

  /// Checkbox label text className (e.g. "Remember me").
  ///
  /// Defaults to
  /// `'text-gray-600 dark:text-gray-400 hover:text-gray-900 dark:hover:text-gray-200 ml-1'`.
  final String checkboxLabelClassName;

  /// Focus className for the auth screens' small controls: the password eye,
  /// the box of a checkbox, the theme toggle and every inline text link.
  ///
  /// Each token must carry the `focus:` prefix. The classes sit on a `WDiv`
  /// inside the control's `WAnchor`, so Wind lights them the moment the control
  /// holds primary focus and they add no Tab stop of their own. Without them a
  /// keyboard user cannot see which of these controls is focused. A checkbox
  /// box keeps its own corner radius over a `focus:rounded-*` given here.
  ///
  /// Defaults to a 2 px ring with `rounded-lg` corners in the colour of
  /// `bg-primary` (a `ring-primary` alias, or the theme's own `ringColor`,
  /// overrides it), which takes a context to resolve: a control draws
  /// [focusRingOf], and this getter answers the default as a `primary-500` ring
  /// (`primary-400` dark). `''` leaves the controls with no ring.
  String get focusRingClassName =>
      hostFocusRingClassName ?? _focusRing(MagicStarterTokens.primaryFocusRing);

  /// The [focusRingClassName] the host set, or null when it set none.
  ///
  /// Null, rather than a comparison with the default, so a host that writes the
  /// default string itself keeps it.
  final String? hostFocusRingClassName;

  /// The focus className a small control draws: the host's string as written,
  /// else the default ring in the colour the theme of [context] gives
  /// `bg-primary` ([MagicStarterTokens.focusRing]).
  String focusRingOf(BuildContext context) =>
      hostFocusRingClassName ??
      _focusRing(MagicStarterTokens.focusRing(context, fill: 'bg-primary'));

  static String _focusRing(String ringClassName) =>
      'focus:ring-2 $ringClassName focus:rounded-lg';

  /// Focus className for the text fields of the auth screens (sign in,
  /// register, forgot and reset password, one-time code and two-factor
  /// challenge).
  ///
  /// Appended to [inputClassName] through [authInputClassName], so a host sets
  /// the field's focus ring once, here, instead of repeating it inside the
  /// whole input string. Each token must carry the `focus:` prefix
  /// (`'focus:ring-2 focus:ring-primary-500 dark:focus:ring-primary-400'`).
  /// The profile, settings and team forms read [inputClassName] alone.
  ///
  /// Defaults to `''`: a field keeps the look [inputClassName] gives it.
  final String inputFocusClassName;

  const MagicStarterFormTheme({
    this.inputClassName = 'w-full px-3 py-3 rounded-lg bg-white dark:bg-gray-800 border border-gray-200 dark:border-gray-700 text-gray-900 dark:text-white focus:border-primary error:border-red-500',
    this.labelClassName =
        'text-sm font-medium text-gray-700 dark:text-gray-300 mb-1',
    this.errorClassName = 'text-sm text-red-600 dark:text-red-400',
    this.placeholderClassName = 'text-gray-400 dark:text-gray-500',
    this.primaryButtonClassName =
        'w-full bg-primary hover:bg-primary/80 text-white font-semibold',
    this.secondaryButtonClassName = 'w-full bg-transparent text-gray-600 dark:text-gray-400 hover:bg-gray-50 dark:hover:bg-gray-800 hover:opacity-90',
    this.linkClassName = 'text-sm font-medium text-primary',
    this.checkboxLabelClassName = 'text-gray-600 dark:text-gray-400 hover:text-gray-900 dark:hover:text-gray-200 ml-1',
    String? focusRingClassName,
    this.inputFocusClassName = '',
  }) : hostFocusRingClassName = focusRingClassName;

  /// The className of an auth screen's text field: [inputClassName] with
  /// [inputFocusClassName] after it, so the focus tokens win a clash.
  String get authInputClassName => inputFocusClassName.isEmpty
      ? inputClassName
      : '$inputClassName $inputFocusClassName';

  /// Returns a copy of this theme with the given fields replaced.
  ///
  /// [MagicStarter.useFormTheme] assigns the whole struct, so changing one
  /// string by building a new [MagicStarterFormTheme] hands every field you did
  /// not repeat back to its default, including the ones [MagicStarter.useWindTheme]
  /// derived and any field added later. Copy the active theme instead:
  ///
  /// ```dart
  /// MagicStarter.useFormTheme(
  ///   MagicStarter.formTheme.copyWith(inputClassName: 'w-full py-[11px] ...'),
  /// );
  /// ```
  MagicStarterFormTheme copyWith({
    String? inputClassName,
    String? labelClassName,
    String? errorClassName,
    String? placeholderClassName,
    String? primaryButtonClassName,
    String? secondaryButtonClassName,
    String? linkClassName,
    String? checkboxLabelClassName,
    String? focusRingClassName,
    String? inputFocusClassName,
  }) {
    return MagicStarterFormTheme(
      inputClassName: inputClassName ?? this.inputClassName,
      labelClassName: labelClassName ?? this.labelClassName,
      errorClassName: errorClassName ?? this.errorClassName,
      placeholderClassName: placeholderClassName ?? this.placeholderClassName,
      primaryButtonClassName:
          primaryButtonClassName ?? this.primaryButtonClassName,
      secondaryButtonClassName:
          secondaryButtonClassName ?? this.secondaryButtonClassName,
      linkClassName: linkClassName ?? this.linkClassName,
      checkboxLabelClassName:
          checkboxLabelClassName ?? this.checkboxLabelClassName,
      focusRingClassName: focusRingClassName ?? hostFocusRingClassName,
      inputFocusClassName: inputFocusClassName ?? this.inputFocusClassName,
    );
  }
}

// ---------------------------------------------------------------------------
// Card theme
// ---------------------------------------------------------------------------

/// Theme configuration for [MSCard] widget styling.
///
/// Controls Wind UI class names for card variants (surface, inset, elevated),
/// title text, border radius, and padding.
///
/// All fields are optional; defaults preserve the current dark-mode-aware style.
///
/// ### Example
/// ```dart
/// MagicStarterCardTheme(
///   surfaceClassName: 'bg-zinc-900 border border-zinc-700',
///   borderRadius: 'rounded-xl',
/// )
/// ```
class MagicStarterCardTheme {
  /// Surface variant card className (`CardVariant.surface`).
  ///
  /// Defaults to
  /// `'bg-white dark:bg-gray-800 border border-gray-200 dark:border-gray-700'`.
  final String surfaceClassName;

  /// Inset variant card className (`CardVariant.inset`).
  ///
  /// Defaults to
  /// `'bg-gray-50 dark:bg-gray-900 border border-gray-200 dark:border-gray-700'`.
  final String insetClassName;

  /// Elevated variant card className (`CardVariant.elevated`).
  ///
  /// Defaults to `'bg-white dark:bg-gray-800 shadow-md'`.
  final String elevatedClassName;

  /// Card title text className.
  ///
  /// Defaults to `'text-lg font-semibold text-gray-900 dark:text-white'`.
  final String titleClassName;

  /// Container className for title when the card is in `noPadding` mode.
  ///
  /// Defaults to `'px-6 pt-6 pb-3'`.
  final String titleNoPaddingContainerClassName;

  /// Border radius className applied to the card root.
  ///
  /// Defaults to `'rounded-2xl'`.
  final String borderRadius;

  /// Content padding className for the card body.
  ///
  /// Defaults to `'p-6'`.
  final String paddingClassName;

  const MagicStarterCardTheme({
    this.surfaceClassName =
        'bg-white dark:bg-gray-800 border border-gray-200 dark:border-gray-700',
    this.insetClassName = 'bg-gray-50 dark:bg-gray-900 border border-gray-200 dark:border-gray-700',
    this.elevatedClassName = 'bg-white dark:bg-gray-800 shadow-md',
    this.titleClassName = 'text-lg font-semibold text-gray-900 dark:text-white',
    this.titleNoPaddingContainerClassName = 'px-6 pt-6 pb-3',
    this.borderRadius = 'rounded-2xl',
    this.paddingClassName = 'p-6',
  });

  /// Returns a copy of this theme with the given fields replaced.
  ///
  /// [MagicStarter.useCardTheme] assigns the whole struct, so copy the active
  /// theme to change one field and keep the rest.
  MagicStarterCardTheme copyWith({
    String? surfaceClassName,
    String? insetClassName,
    String? elevatedClassName,
    String? titleClassName,
    String? titleNoPaddingContainerClassName,
    String? borderRadius,
    String? paddingClassName,
  }) {
    return MagicStarterCardTheme(
      surfaceClassName: surfaceClassName ?? this.surfaceClassName,
      insetClassName: insetClassName ?? this.insetClassName,
      elevatedClassName: elevatedClassName ?? this.elevatedClassName,
      titleClassName: titleClassName ?? this.titleClassName,
      titleNoPaddingContainerClassName:
          titleNoPaddingContainerClassName ??
          this.titleNoPaddingContainerClassName,
      borderRadius: borderRadius ?? this.borderRadius,
      paddingClassName: paddingClassName ?? this.paddingClassName,
    );
  }
}

// ---------------------------------------------------------------------------
// Page header theme
// ---------------------------------------------------------------------------

/// Theme configuration for [MSPageHeader] widget styling.
///
/// Controls Wind UI class names for the header container, title, subtitle,
/// and action button row.
///
/// All fields are optional; defaults preserve the current responsive layout.
///
/// ### Example
/// ```dart
/// MagicStarterPageHeaderTheme(
///   titleClassName: 'text-3xl font-black text-white',
/// )
/// ```
class MagicStarterPageHeaderTheme {
  /// Default container className (stacked on mobile, row on desktop).
  ///
  /// Defaults to
  /// `'w-full flex flex-col sm:flex-row items-start sm:items-center sm:justify-between gap-4 p-2 lg:p-4 border-b border-gray-200 dark:border-gray-700'`.
  final String containerClassName;

  /// Container className when `inlineActions` mode is active.
  ///
  /// Defaults to
  /// `'w-full flex flex-row items-center justify-between gap-4 p-2 lg:p-4 border-b border-gray-200 dark:border-gray-700'`.
  final String containerInlineClassName;

  /// Title text className.
  ///
  /// Defaults to `'text-2xl font-bold text-gray-900 dark:text-white line-clamp-2'`.
  /// Uses `line-clamp-2` instead of `truncate` so long titles wrap to a second
  /// line on narrow viewports (e.g. iPhone-width screens) instead of clipping.
  final String titleClassName;

  /// Subtitle text className.
  ///
  /// Defaults to `'text-sm text-gray-600 dark:text-gray-400'`. It carries no
  /// line clamp: beside a wide action on a phone the column is narrow, and a
  /// clamp cut the sentence off.
  final String subtitleClassName;

  /// Action buttons container className.
  ///
  /// Defaults to `'flex flex-row items-center gap-2'`.
  final String actionContainerClassName;

  /// Back affordance control className (chevron + label row rendered as leading).
  ///
  /// Applied to the [WAnchor]/tile that wraps the icon-only `Icons.chevron_left`
  /// back control. It renders as a square in the header's leading slot,
  /// vertically centred against the title + subtitle. Override to adjust size,
  /// color, or hover states.
  ///
  /// A box smaller than 48 x 48 still takes taps, and reports a semantics rect,
  /// of that size without moving anything. A class that makes the control flex
  /// in the title row (`flex-1`, `grow`, `shrink`) keeps its own box as the
  /// tap area, and so does the control of a header whose container flexes, is
  /// `relative` or sets a `z-*`.
  ///
  /// Defaults to
  /// `'flex items-center justify-center size-9 text-2xl text-fg-muted hover:text-fg'`.
  final String backControlClassName;

  /// Whether every [MSPageHeader] lays its title and actions out on ONE row.
  ///
  /// Defaults to `false`, which keeps the responsive behaviour: stacked below
  /// `sm`, a row above it.
  ///
  /// ### Why this is a theme field and not only a widget parameter
  ///
  /// [MSPageHeader.inlineActions] already existed, and it does two things at
  /// once: it swaps [containerClassName] for [containerInlineClassName], and it
  /// gives the title row `flex-1 min-w-0` unconditionally instead of only under
  /// `sm:`. Those are two halves of ONE decision, and until now a consumer could
  /// set the first half and not the second, because the container class is a
  /// theme string while the flex behaviour is a widget argument.
  ///
  /// **That combination silently overflows.** An app that overrides
  /// [containerClassName] to `flex-row` at every width, so a phone header keeps
  /// its action beside the title, leaves the title row without `flex-1` below
  /// `sm`. The title column is `flex-initial`, a loose fit, so the text takes
  /// its intrinsic width, and a title long enough to need the space runs past
  /// the edge: measured at 40 logical pixels on a 390px viewport with a
  /// two-word title and three icon buttons. `line-clamp-2` on the title cannot
  /// save it, for the same reason `truncate` cannot without a constrained box.
  ///
  /// Putting the flag here means the app states the layout intent once, beside
  /// the container class that requires it, instead of remembering to pass an
  /// argument on every screen. [MSPageHeader] and [MSPageScaffold] take the
  /// argument for one screen that differs.
  final bool inlineActions;

  /// Whether every [MSPageHeader] and [MSPageScaffold] uses the large-title
  /// presentation without an argument.
  ///
  /// Defaults to `false`. Like [inlineActions], this is the switch a
  /// scaffold consumer can reach once, so the starter's own pages (settings,
  /// profile, teams) follow the host's choice instead of keeping the regular
  /// title beside the host's large ones.
  final bool largeTitle;

  /// Title className in the large-title presentation.
  ///
  /// Defaults to
  /// `'text-4xl lg:text-3xl font-bold text-gray-900 dark:text-white line-clamp-2'`:
  /// the display size on a phone, one step smaller from `lg`, where the page
  /// sits beside a sidebar and a phone-sized title would crowd it.
  ///
  /// Takes no percentage padding (`p-[10%]`): the title is measured before it
  /// is laid out, which such a padding does not allow. Put it on
  /// [containerClassName], and on [containerInlineClassName] for a header with
  /// inline actions.
  final String largeTitleClassName;

  /// How far the large title follows the reader's text size: the highest text
  /// scale factor it takes. Defaults to `1.5`; `1` keeps it at its own size.
  ///
  /// A large title is already big, so it grows less than the body text, as
  /// the platform's does. It reaches no other text: the subtitle and the
  /// actions scale as the reader set them, and the compact bar title has
  /// [compactTitleMaxScale]. A word still wider than the title's room at that
  /// size shrinks the whole title until it fits, even below the unscaled size,
  /// rather than break inside the word. A title kept on one line (`truncate`,
  /// `line-clamp-1`) is cut at its end instead, and one whose class sets a
  /// width or `selectable` can still break in a word.
  final double largeTitleMaxScale;

  /// How far the compact bar title follows the reader's text size: the highest
  /// text scale factor it takes. Defaults to `1.2`; `1` keeps it at its own
  /// size.
  ///
  /// The bar keeps its 44 pt height and one line, so a title that grew with
  /// the reader's size would lose its end, as the platform's navigation bar
  /// title stays put at the accessibility sizes. It reaches no other text: the
  /// actions beside it scale as the reader set them. A title still too wide at
  /// that size is cut at its end as [compactTitleClassName] says, with an
  /// ellipsis by default, and a screen reader hears it whole. A `large-text:`
  /// class there reads the capped size, so it needs a maximum of at least the
  /// Wind theme's `largeTextScale` (1.3 by default).
  final double compactTitleMaxScale;

  /// The compact title bar's container className, translucent by default.
  ///
  /// The bar is the one a large title collapses into once it has scrolled
  /// away, and it floats over the content, so a translucent fill with
  /// [compactBarBlurSigma] behind it reads as glass. Defaults to
  /// `'px-2 bg-white/80 dark:bg-gray-900/80 border-b border-gray-200 dark:border-gray-700'`.
  final String compactBarClassName;

  /// The compact title bar's container className when the platform asks for
  /// more contrast (`MediaQuery.highContrast`, iOS Increase Contrast).
  ///
  /// Glass belongs to the bar only while it stays legible: under that setting
  /// the bar drops the blur and paints this opaque fill instead. Defaults to
  /// `'px-2 bg-white dark:bg-gray-900 border-b border-gray-200 dark:border-gray-700'`.
  final String compactBarOpaqueClassName;

  /// Title className inside the compact title bar.
  ///
  /// Defaults to `'text-base font-semibold text-gray-900 dark:text-white truncate'`.
  final String compactTitleClassName;

  /// Backdrop blur behind the compact title bar, as a Gaussian sigma in
  /// logical pixels (CSS `backdrop-filter: blur(24px)` is a sigma of 24).
  ///
  /// Defaults to `20`. `0` paints no blur at all, which also skips the
  /// backdrop layer and its cost.
  final double compactBarBlurSigma;

  const MagicStarterPageHeaderTheme({
    this.containerClassName = 'w-full flex flex-col sm:flex-row items-start sm:items-center sm:justify-between gap-4 p-2 lg:p-4 border-b border-gray-200 dark:border-gray-700',
    this.containerInlineClassName = 'w-full flex flex-row items-center justify-between gap-4 p-2 lg:p-4 border-b border-gray-200 dark:border-gray-700',
    this.titleClassName =
        'text-2xl font-bold text-gray-900 dark:text-white line-clamp-2',
    this.subtitleClassName = 'text-sm text-gray-600 dark:text-gray-400',
    this.actionContainerClassName = 'flex flex-row items-center gap-2',
    this.backControlClassName = 'flex items-center justify-center size-9 text-2xl text-fg-muted hover:text-fg',
    this.inlineActions = false,
    this.largeTitle = false,
    this.largeTitleClassName = 'text-4xl lg:text-3xl font-bold text-gray-900 dark:text-white line-clamp-2',
    this.largeTitleMaxScale = 1.5,
    this.compactTitleMaxScale = 1.2,
    this.compactBarClassName = 'px-2 bg-white/80 dark:bg-gray-900/80 border-b border-gray-200 dark:border-gray-700',
    this.compactBarOpaqueClassName = 'px-2 bg-white dark:bg-gray-900 border-b border-gray-200 dark:border-gray-700',
    this.compactTitleClassName =
        'text-base font-semibold text-gray-900 dark:text-white truncate',
    this.compactBarBlurSigma = 20.0,
  }) : assert(
         largeTitleMaxScale >= 1,
         'largeTitleMaxScale caps how far the title grows, so it is 1 or more',
       ),
       assert(
         compactTitleMaxScale >= 1,
         'compactTitleMaxScale caps how far the title grows, so it is 1 or more',
       );

  /// Returns a copy of this theme with the given fields replaced.
  ///
  /// [MagicStarter.usePageHeaderTheme] assigns the whole struct, so copy the
  /// active theme to change one field and keep the rest.
  MagicStarterPageHeaderTheme copyWith({
    String? containerClassName,
    String? containerInlineClassName,
    String? titleClassName,
    String? subtitleClassName,
    String? actionContainerClassName,
    String? backControlClassName,
    bool? inlineActions,
    bool? largeTitle,
    String? largeTitleClassName,
    double? largeTitleMaxScale,
    double? compactTitleMaxScale,
    String? compactBarClassName,
    String? compactBarOpaqueClassName,
    String? compactTitleClassName,
    double? compactBarBlurSigma,
  }) {
    return MagicStarterPageHeaderTheme(
      containerClassName: containerClassName ?? this.containerClassName,
      containerInlineClassName:
          containerInlineClassName ?? this.containerInlineClassName,
      titleClassName: titleClassName ?? this.titleClassName,
      subtitleClassName: subtitleClassName ?? this.subtitleClassName,
      actionContainerClassName:
          actionContainerClassName ?? this.actionContainerClassName,
      backControlClassName: backControlClassName ?? this.backControlClassName,
      inlineActions: inlineActions ?? this.inlineActions,
      largeTitle: largeTitle ?? this.largeTitle,
      largeTitleClassName: largeTitleClassName ?? this.largeTitleClassName,
      largeTitleMaxScale: largeTitleMaxScale ?? this.largeTitleMaxScale,
      compactTitleMaxScale: compactTitleMaxScale ?? this.compactTitleMaxScale,
      compactBarClassName: compactBarClassName ?? this.compactBarClassName,
      compactBarOpaqueClassName:
          compactBarOpaqueClassName ?? this.compactBarOpaqueClassName,
      compactTitleClassName:
          compactTitleClassName ?? this.compactTitleClassName,
      compactBarBlurSigma: compactBarBlurSigma ?? this.compactBarBlurSigma,
    );
  }
}

// ---------------------------------------------------------------------------
// Layout theme
// ---------------------------------------------------------------------------

/// Theme configuration for the app layout shell ([MagicStarterAppLayout]).
///
/// Controls sidebar, header, content background, drawer, brand bar, and bottom
/// navigation styling. Numeric fields control physical dimensions (logical
/// pixels); string fields are Wind UI class names or `wColor()` color keys.
///
/// All fields are optional; defaults preserve the current layout appearance.
///
/// ### Example
/// ```dart
/// MagicStarterLayoutTheme(
///   sidebarWidth: 280,
///   sidebarClassName: 'h-full flex flex-col bg-zinc-900 border-r border-zinc-700',
/// )
/// ```
class MagicStarterLayoutTheme {
  /// Sidebar container className.
  ///
  /// Defaults to
  /// `'h-full flex flex-col bg-white dark:bg-gray-900 border-r border-gray-200 dark:border-gray-700'`.
  final String sidebarClassName;

  /// Sidebar width in logical pixels, in its labelled form.
  ///
  /// Defaults to `256`.
  final double sidebarWidth;

  /// Wind breakpoint name from which the shell shows the persistent sidebar
  /// instead of the drawer plus bottom bar.
  ///
  /// Read through `wScreenIs`, so the value is a key of the Wind theme's
  /// `screens` map rather than a pixel count: `'sm'` puts the sidebar on
  /// screen from 640 px, which is what a host with a rail on a small window
  /// or a television wants.
  ///
  /// Defaults to `'lg'`.
  final String navigationBreakpoint;

  /// Wind breakpoint name from which the sidebar carries labels beside its
  /// icons.
  ///
  /// Between [navigationBreakpoint] and this one the sidebar renders compact:
  /// [sidebarCompactWidth] wide, icons only, and every text label dropped,
  /// since nothing else fits an icon column. Leaving this equal to
  /// [navigationBreakpoint] means the sidebar is never compact.
  ///
  /// Defaults to `'lg'`, which is [navigationBreakpoint]'s own default, so the
  /// compact form is off until a host lowers one of the two.
  final String sidebarExpandedBreakpoint;

  /// Sidebar width in logical pixels while it is compact.
  ///
  /// The floor is the compact team selector rather than the nav icon, and it
  /// is exact: `MSTeamSelector`'s compact trigger is `mx-3 p-2` around a `w-8`
  /// avatar, which is 24 + 16 + 32 = 72 at Wind's 4.0 spacing unit, and
  /// `sidebarClassName`'s own `border-r` takes one more out of this box. 72
  /// was measured overflowing by exactly 1 pixel.
  ///
  /// Defaults to `80`, which clears the border and leaves two spacing units of
  /// slack. A host that lowers it below 73 and enables team features gets a
  /// `RenderFlex` overflow, and one that lowers it at all should check its own
  /// `brandBuilder` and `sidebarFooterBuilder` against the new width.
  final double sidebarCompactWidth;

  /// Whether the viewer can collapse the labelled sidebar to its compact form
  /// and expand it again.
  ///
  /// Adds a toggle above the user menu, on windows at or above
  /// [sidebarExpandedBreakpoint] only: below it the sidebar is compact because
  /// the window cannot spare [sidebarWidth], and a toggle there would promise
  /// an expansion the shell will not make.
  ///
  /// The choice is remembered through Magic's `Cache` when the host binds one,
  /// under `magic_starter.sidebar_collapsed`, and held in memory otherwise.
  ///
  /// Defaults to `false`.
  final bool sidebarCollapsible;

  /// Whether a collapsible sidebar starts compact before the viewer has chosen.
  ///
  /// Ignored unless [sidebarCollapsible] is set: a default the viewer cannot
  /// undo would be a rail they are stuck with, and a host that wants that has
  /// [sidebarExpandedBreakpoint] for it. A remembered choice wins over it.
  ///
  /// Defaults to `false`.
  final bool sidebarCollapsedByDefault;

  /// Top header bar className.
  ///
  /// Defaults to
  /// `'h-16 px-4 bg-white dark:bg-gray-900 border-b border-gray-200 dark:border-gray-700 flex items-center justify-between'`.
  final String headerClassName;

  /// Top header bar height in logical pixels.
  ///
  /// Defaults to `64`.
  final double headerHeight;

  /// Light-mode content area background color key for `wColor()`.
  ///
  /// Defaults to `'gray'`.
  final String contentBackgroundLightColor;

  /// Light-mode content area background shade for `wColor()`.
  ///
  /// Defaults to `50`.
  final int contentBackgroundLightShade;

  /// Dark-mode content area background color key for `wColor()`.
  ///
  /// Defaults to `'gray'`.
  final String contentBackgroundDarkColor;

  /// Dark-mode content area background shade for `wColor()`.
  ///
  /// Defaults to `950`.
  final int contentBackgroundDarkShade;

  /// Light-mode drawer background color key for `wColor()`.
  ///
  /// Defaults to `'white'`.
  final String drawerBackgroundLightColor;

  /// Light-mode drawer background shade for `wColor()`.
  ///
  /// Defaults to `50`. Ignored when the color is `'white'` (non-shade color).
  final int drawerBackgroundLightShade;

  /// Dark-mode drawer background color key for `wColor()`.
  ///
  /// Defaults to `'gray'`.
  final String drawerBackgroundDarkColor;

  /// Dark-mode drawer background shade for `wColor()`.
  ///
  /// Defaults to `900`.
  final int drawerBackgroundDarkShade;

  /// Brand bar container className (top of sidebar).
  ///
  /// Defaults to
  /// `'h-14 px-5 flex items-center justify-between border-b border-gray-100 dark:border-gray-800'`.
  final String brandBarClassName;

  /// Bottom navigation bar className (mobile only).
  ///
  /// Defaults to `''` (empty, no default override).
  final String bottomNavClassName;

  /// Content area className: the box the shell hands the route child.
  ///
  /// Defaults to `'flex-1 min-h-0'`: a box of bounded height that does not
  /// scroll, so each routed page scrolls itself. Every view this package
  /// ships does (through `MSPageScaffold`, or its own `SingleChildScrollView`
  /// for the invitation card), and a fill-shaped screen, an `h-full` column
  /// whose body scrolls inside itself, lays out under it too.
  ///
  /// It used to be `'flex-1 overflow-y-auto'`, and that default was the
  /// defect. In a go_router shell the route child is the nested Navigator, so
  /// scrolling the child scrolled the Navigator and laid its Overlay out
  /// under an unbounded height. The page left under a `.stacked()` route was
  /// then never laid out again, and its second rebuild while hidden (a
  /// controller notify, a resize, a locale switch) failed
  /// `_debugRelayoutBoundaryAlreadyMarkedNeedsLayout` in debug and left the
  /// tree inconsistent from there. See #160 and flutter/flutter#193247.
  ///
  /// A host whose own pages leaned on the shell for scrolling either wraps
  /// them in a vertical scroll (or `MSPageScaffold`), or sets the old value
  /// back, accepting that stacked routes then carry the hazard above.
  final String contentClassName;

  /// Whether the content area attaches to the ambient
  /// `PrimaryScrollController`.
  ///
  /// Defaults to `false`, since the default content box does not scroll: each
  /// page's own scroll belongs to its route, and every route scopes its own
  /// primary controller. Set it true alongside a [contentClassName] that
  /// scrolls, which is the pairing the old default shipped. Two
  /// `primary: true` scrollables in one tree contend for the single
  /// controller, which is the `dropChild` cascade `MSPageScaffold` already
  /// avoids by passing `primary: false`.
  ///
  /// A separate field rather than a value derived from [contentClassName],
  /// for two measured reasons. Wind reads this flag only inside the branch
  /// that builds a scroll view (`w_div.dart`), so beside a non-scrolling
  /// className it claims nothing and is inert. And deriving it would mean
  /// restating Wind's own overflow branch order here, which is a copy that
  /// goes silently wrong the first time Wind reorders it.
  final bool contentScrollPrimary;

  /// Trigger className of the shell's notification bell, or null for the
  /// package's own (`kNotificationDropdownTriggerClassName`).
  ///
  /// The five `notification*` fields reach the `NotificationDropdown` the
  /// sidebar and the mobile header mount, so a host that styles the bell in its
  /// own vocabulary answers once here and the control matches the rest of its
  /// shell at every width. Each one REPLACES its default outright, layout tokens
  /// included, as the widget's own overrides do; null keeps that default.
  final String? notificationTriggerClassName;

  /// Glyph className of the bell, or null for the package's own
  /// (`kNotificationDropdownTriggerIconClassName`).
  final String? notificationTriggerIconClassName;

  /// Feed panel className, or null for the package's own
  /// (`kNotificationDropdownPanelClassName`, whose `dark:bg-gray-800` is a cool
  /// slate beside a warm dark palette).
  final String? notificationPanelClassName;

  /// Unread-count pill className, or null for the package's own
  /// (`kNotificationDropdownBadgeClassName`).
  final String? notificationBadgeClassName;

  /// Unread-count text className, or null for the package's own
  /// (`kNotificationDropdownBadgeTextClassName`).
  final String? notificationBadgeTextClassName;

  const MagicStarterLayoutTheme({
    this.sidebarClassName = 'h-full flex flex-col bg-white dark:bg-gray-900 border-r border-gray-200 dark:border-gray-700',
    this.sidebarWidth = 256,
    this.navigationBreakpoint = 'lg',
    this.sidebarExpandedBreakpoint = 'lg',
    this.sidebarCompactWidth = 80,
    this.sidebarCollapsible = false,
    this.sidebarCollapsedByDefault = false,
    this.headerClassName = 'h-16 px-4 bg-white dark:bg-gray-900 border-b border-gray-200 dark:border-gray-700 flex items-center justify-between',
    this.headerHeight = 64,
    this.contentBackgroundLightColor = 'gray',
    this.contentBackgroundLightShade = 50,
    this.contentBackgroundDarkColor = 'gray',
    this.contentBackgroundDarkShade = 950,
    this.drawerBackgroundLightColor = 'white',
    this.drawerBackgroundLightShade = 50,
    this.drawerBackgroundDarkColor = 'gray',
    this.drawerBackgroundDarkShade = 900,
    this.brandBarClassName = 'h-14 px-5 flex items-center justify-between border-b border-gray-100 dark:border-gray-800',
    this.bottomNavClassName = '',
    this.contentClassName = 'flex-1 min-h-0',
    this.contentScrollPrimary = false,
    this.notificationTriggerClassName,
    this.notificationTriggerIconClassName,
    this.notificationPanelClassName,
    this.notificationBadgeClassName,
    this.notificationBadgeTextClassName,
  });

  /// Returns a copy of this theme with the given fields replaced.
  ///
  /// [MagicStarter.useLayoutTheme] assigns the whole struct, so a new
  /// [MagicStarterLayoutTheme] hands every field it does not repeat back to its
  /// default, the colours [MagicStarter.useWindTheme] derived included. Copy the
  /// active theme to change one field:
  ///
  /// ```dart
  /// MagicStarter.useLayoutTheme(
  ///   MagicStarter.layoutTheme.copyWith(navigationBreakpoint: 'sm'),
  /// );
  /// ```
  ///
  /// A `notification*` field cannot be cleared back to `null` through here;
  /// build a new theme for that.
  MagicStarterLayoutTheme copyWith({
    String? sidebarClassName,
    double? sidebarWidth,
    String? navigationBreakpoint,
    String? sidebarExpandedBreakpoint,
    double? sidebarCompactWidth,
    bool? sidebarCollapsible,
    bool? sidebarCollapsedByDefault,
    String? headerClassName,
    double? headerHeight,
    String? contentBackgroundLightColor,
    int? contentBackgroundLightShade,
    String? contentBackgroundDarkColor,
    int? contentBackgroundDarkShade,
    String? drawerBackgroundLightColor,
    int? drawerBackgroundLightShade,
    String? drawerBackgroundDarkColor,
    int? drawerBackgroundDarkShade,
    String? brandBarClassName,
    String? bottomNavClassName,
    String? contentClassName,
    bool? contentScrollPrimary,
    String? notificationTriggerClassName,
    String? notificationTriggerIconClassName,
    String? notificationPanelClassName,
    String? notificationBadgeClassName,
    String? notificationBadgeTextClassName,
  }) {
    return MagicStarterLayoutTheme(
      sidebarClassName: sidebarClassName ?? this.sidebarClassName,
      sidebarWidth: sidebarWidth ?? this.sidebarWidth,
      navigationBreakpoint: navigationBreakpoint ?? this.navigationBreakpoint,
      sidebarExpandedBreakpoint:
          sidebarExpandedBreakpoint ?? this.sidebarExpandedBreakpoint,
      sidebarCompactWidth: sidebarCompactWidth ?? this.sidebarCompactWidth,
      sidebarCollapsible: sidebarCollapsible ?? this.sidebarCollapsible,
      sidebarCollapsedByDefault:
          sidebarCollapsedByDefault ?? this.sidebarCollapsedByDefault,
      headerClassName: headerClassName ?? this.headerClassName,
      headerHeight: headerHeight ?? this.headerHeight,
      contentBackgroundLightColor:
          contentBackgroundLightColor ?? this.contentBackgroundLightColor,
      contentBackgroundLightShade:
          contentBackgroundLightShade ?? this.contentBackgroundLightShade,
      contentBackgroundDarkColor:
          contentBackgroundDarkColor ?? this.contentBackgroundDarkColor,
      contentBackgroundDarkShade:
          contentBackgroundDarkShade ?? this.contentBackgroundDarkShade,
      drawerBackgroundLightColor:
          drawerBackgroundLightColor ?? this.drawerBackgroundLightColor,
      drawerBackgroundLightShade:
          drawerBackgroundLightShade ?? this.drawerBackgroundLightShade,
      drawerBackgroundDarkColor:
          drawerBackgroundDarkColor ?? this.drawerBackgroundDarkColor,
      drawerBackgroundDarkShade:
          drawerBackgroundDarkShade ?? this.drawerBackgroundDarkShade,
      brandBarClassName: brandBarClassName ?? this.brandBarClassName,
      bottomNavClassName: bottomNavClassName ?? this.bottomNavClassName,
      contentClassName: contentClassName ?? this.contentClassName,
      contentScrollPrimary: contentScrollPrimary ?? this.contentScrollPrimary,
      notificationTriggerClassName:
          notificationTriggerClassName ?? this.notificationTriggerClassName,
      notificationTriggerIconClassName:
          notificationTriggerIconClassName ??
          this.notificationTriggerIconClassName,
      notificationPanelClassName:
          notificationPanelClassName ?? this.notificationPanelClassName,
      notificationBadgeClassName:
          notificationBadgeClassName ?? this.notificationBadgeClassName,
      notificationBadgeTextClassName:
          notificationBadgeTextClassName ?? this.notificationBadgeTextClassName,
    );
  }

  /// The content area background for the brightness of the [context]'s Wind
  /// theme, or `null` when the theme does not carry the colour.
  ///
  /// Reads the `contentBackground*` pair the way the app and guest layouts
  /// paint it. Either half may name a `#hex` colour, which is what
  /// [MagicStarterTheme.fromWind] derives from a hex surface; `wColor` reads a
  /// hex only in its light half.
  Color? contentBackgroundColor(BuildContext context) {
    return _resolveBackground(
      context,
      lightColor: contentBackgroundLightColor,
      lightShade: contentBackgroundLightShade,
      darkColor: contentBackgroundDarkColor,
      darkShade: contentBackgroundDarkShade,
    );
  }

  /// The drawer background for the brightness of the [context]'s Wind theme,
  /// or `null` when the theme does not carry the colour.
  ///
  /// Reads the `drawerBackground*` pair under the same rules as
  /// [contentBackgroundColor].
  Color? drawerBackgroundColor(BuildContext context) {
    return _resolveBackground(
      context,
      lightColor: drawerBackgroundLightColor,
      lightShade: drawerBackgroundLightShade,
      darkColor: drawerBackgroundDarkColor,
      darkShade: drawerBackgroundDarkShade,
    );
  }

  /// Picks the half for the theme's brightness first, so a dark `#hex` goes
  /// through `wColor`'s hex branch instead of its palette-only dark branch.
  static Color? _resolveBackground(
    BuildContext context, {
    required String lightColor,
    required int lightShade,
    required String darkColor,
    required int darkShade,
  }) {
    final bool isDark = WindTheme.dataOf(context).brightness == Brightness.dark;

    return isDark
        ? wColor(context, darkColor, shade: darkShade)
        : wColor(context, lightColor, shade: lightShade);
  }
}

// ---------------------------------------------------------------------------
// Auth theme
// ---------------------------------------------------------------------------

/// Theme configuration for authentication pages (login, register, forgot
/// password, reset password) and their shared widgets.
///
/// Controls Wind UI class names for the auth form card, title, error banner,
/// theme toggle, social divider, guest/registration links, the parts of the
/// register, forgot password and reset password screens a host lays out per
/// device (the field grid, the terms line, the link row, the submit button,
/// the success mark and, with the sign-in form, where the social block sits),
/// and the text, mark, buttons and their layout on the forgot-password sent
/// page.
///
/// All fields are optional; defaults preserve the current dark-mode-aware style.
/// [MagicStarter.useWindTheme] derives none of the per-device screen hooks:
/// they keep their default or the host's value. It derives the sent page's
/// text colours from the foreground roles.
///
/// ### Example
/// ```dart
/// MagicStarterAuthTheme(
///   cardClassName: 'rounded-3xl bg-zinc-900 border border-zinc-700 p-8 flex flex-col items-center',
///   titleClassName: 'text-3xl font-black text-white text-center',
/// )
/// ```
class MagicStarterAuthTheme {
  /// Auth form card container className.
  ///
  /// Defaults to
  /// `'rounded-2xl bg-white dark:bg-gray-800 border border-gray-200 dark:border-gray-700 p-4 lg:p-8 flex flex-col items-center'`.
  final String cardClassName;

  /// Auth page title text className.
  ///
  /// Defaults to `'text-2xl font-bold text-gray-900 dark:text-white text-center'`.
  final String titleClassName;

  /// Auth page subtitle text className.
  ///
  /// Defaults to `'text-sm text-gray-600 dark:text-gray-400 text-center'`.
  final String subtitleClassName;

  /// Error banner className displayed at the top of auth forms.
  ///
  /// Defaults to
  /// `'p-3 rounded-xl bg-red-50 dark:bg-red-900/30 border border-red-200 dark:border-red-800 text-red-700 dark:text-red-300 text-sm text-center'`.
  final String errorBannerClassName;

  /// Theme toggle button className (light/dark mode switcher on auth pages).
  ///
  /// Defaults to
  /// `'p-2 rounded-lg duration-150 bg-transparent hover:bg-gray-100 dark:hover:bg-gray-800 flex items-center justify-center'`.
  final String themeToggleClassName;

  /// Theme toggle icon className.
  ///
  /// Defaults to `'text-2xl text-gray-500 dark:text-gray-400'`.
  final String themeToggleIconClassName;

  /// Social divider container className (the "or" separator row).
  ///
  /// Defaults to `'flex flex-row items-center my-4'`.
  final String socialDividerClassName;

  /// Social divider horizontal line className.
  ///
  /// Defaults to `'flex-1 h-[1px] bg-gray-200 dark:bg-gray-700'`.
  final String socialDividerLineClassName;

  /// Social divider "or" text className.
  ///
  /// Defaults to `'text-sm text-gray-500 dark:text-gray-400'`.
  final String socialDividerTextClassName;

  /// Guest action button className (e.g. "Continue as Guest").
  ///
  /// Handed to a `ButtonIntent.secondary` `MSButton` of `ButtonSize.md`, like
  /// [MagicStarterFormTheme.secondaryButtonClassName]: the shape, the padding,
  /// the label size and the border are [MagicStarterButtonTheme]'s, and a host
  /// string that names one of them still wins.
  ///
  /// Defaults to
  /// `'w-full bg-transparent text-gray-600 dark:text-gray-400 hover:bg-gray-50 dark:hover:bg-gray-800 hover:opacity-90'`.
  final String guestButtonClassName;

  /// Registration link container text className (e.g. "Don't have an account?").
  ///
  /// Both labels sit in a row that hugs them so the focus ring fits the line,
  /// and that row has no width bound: a flex-grow token here (`flex-1`,
  /// `w-full`) cannot lay out.
  ///
  /// Defaults to `'text-sm text-gray-500 dark:text-gray-400'`.
  final String registrationLinkClassName;

  /// Registration link action text className (e.g. "Sign up").
  ///
  /// Shares the hugging row of [registrationLinkClassName], so it takes no
  /// flex-grow token either.
  ///
  /// Defaults to `'text-sm font-semibold text-primary'`.
  final String registrationLinkTextClassName;

  /// The masked address on the forgot-password sent page.
  ///
  /// Defaults to
  /// `'text-base font-semibold text-gray-900 dark:text-white text-center'`.
  final String sentEmailClassName;

  /// The sent page's sentences: where the link went and how long it lasts.
  ///
  /// Defaults to `'text-sm text-gray-600 dark:text-gray-400 text-center'`.
  final String sentNoteClassName;

  /// The sent page's junk-folder hint.
  ///
  /// Defaults to `'text-xs text-gray-500 dark:text-gray-400 text-center'`.
  final String sentHintClassName;

  /// The sent page's "Resend" button, a `ButtonIntent.ghost` `MSButton` of
  /// `ButtonSize.lg`: the fill, the shape and the label size are
  /// [MagicStarterButtonTheme]'s, and a host string that names one still wins.
  ///
  /// Defaults to `'w-full'`.
  final String resendButtonClassName;

  /// The circle around the glyph at the top of the forgot-password sent page.
  /// Its size is the mark's size. The reset password success state has its own,
  /// [successMarkClassName].
  ///
  /// Like [successMarkClassName], the default greens are raw palette pairs.
  ///
  /// Defaults to
  /// `'w-16 h-16 rounded-full bg-green-50 dark:bg-green-900/20 flex items-center justify-center'`.
  final String sentMarkClassName;

  /// The glyph inside [sentMarkClassName]; its text size is the glyph's size.
  ///
  /// Defaults to `'text-[32px] text-green-600 dark:text-green-400'`.
  final String sentMarkIconClassName;

  /// The glyph the sent page draws inside its mark: a host that wants an
  /// envelope passes `Icons.mail_outline`.
  ///
  /// A theme carries an [IconData] here because the glyph is a single value
  /// the screen cannot derive, as `MagicStarterNavItem.icon` is for a nav
  /// item; a className cannot name one.
  ///
  /// Defaults to `Icons.check_circle_outline`.
  final IconData sentMarkIcon;

  /// The sent page's heading.
  ///
  /// Null, the default, draws [titleClassName]. A string replaces it whole, so
  /// a television can size the heading apart from the other auth screens
  /// (`'text-2xl tv:text-[40px] font-bold text-fg text-center'`).
  final String? sentTitleClassName;

  /// The box around the sent page's mark, heading and sentences, laid out as
  /// a column by default.
  ///
  /// Defaults to `'flex flex-col items-center gap-3'`.
  final String sentBodyClassName;

  /// The box around the sent page's two buttons, below the sentences with
  /// 24 px between. Each button sits in a bare box of its own, so this
  /// container's `items-*` sets the buttons' width: `items-stretch` fills the
  /// card, and a `tv:flex-row tv:justify-center tv:items-center tv:gap-4` row
  /// lays them side by side at their own width on a television. Leave `w-full`
  /// out of [sentPrimaryButtonClassName] and [resendButtonClassName] then,
  /// since Wind has no utility to undo it on one device.
  ///
  /// Defaults to `'flex flex-col items-stretch gap-3'`.
  final String sentActionsClassName;

  /// The sent page's "Back to Sign In" button, handed to a `ButtonSize.lg`
  /// primary `MSButton` like [MagicStarterFormTheme.primaryButtonClassName].
  ///
  /// Null, the default, draws [MagicStarterFormTheme.primaryButtonClassName].
  /// A string replaces it whole.
  final String? sentPrimaryButtonClassName;

  /// The row above the title that holds the theme toggle, on every screen
  /// drawn in `MagicStarterAuthFormCard`.
  ///
  /// Wind's `hidden` takes the toggle out of the tree, focus stop included, so
  /// a host that wants it only on some screens writes the variant here:
  /// `'hidden md:flex w-full flex-row justify-end mb-2 tv:hidden'` keeps it on
  /// a wide screen and drops it on a phone and a television.
  ///
  /// Defaults to `'w-full flex flex-row justify-end mb-2'`.
  final String themeToggleRowClassName;

  /// The box around the register screen's name, identity and password
  /// fields, which are its direct children: the email and phone fields are
  /// two cells when both identities are on.
  ///
  /// A `grid` lays the fields out in columns:
  /// `'flex flex-col items-stretch gap-4 tv:grid tv:grid-cols-2 tv:items-start tv:gap-x-8'`
  /// puts two side by side on a television. `items-start` leaves each cell
  /// its own height; under a grid, `items-stretch` makes every cell of a row
  /// as tall as the tallest, so a field showing a validation error also
  /// lengthens the cell beside it.
  ///
  /// Defaults to `'flex flex-col items-stretch gap-4'`.
  final String registerFieldsClassName;

  /// The register screen's terms line: the box holding the lead sentence and
  /// the terms and privacy links. Its children are separate words of the
  /// line, so a `wrap` box flows them over lines and its `justify-*` sets the
  /// alignment (`tv:justify-start` starts it at the form edge on a
  /// television).
  ///
  /// Defaults to `'flex flex-row justify-center gap-1 wrap'`.
  final String legalClassName;

  /// The lead sentence and the "and" of the terms line.
  ///
  /// Defaults to `'text-xs text-fg-muted'`.
  final String legalTextClassName;

  /// The terms and privacy links of the terms line. The focus ring is
  /// [MagicStarterFormTheme.focusRingClassName], drawn around the link.
  ///
  /// Defaults to `'text-xs font-semibold text-primary dark:text-primary/80'`.
  final String legalLinkClassName;

  /// The row of a text link under the form: `auth.already_have_account` and
  /// `auth.sign_in` on the register screen, `auth.back_to_login` on the
  /// forgot password form. The whole row is the tap target.
  ///
  /// The row places its content; a `flex flex-row` row gives it an unbounded
  /// width, in which a [linkRowContentClassName] never wraps, so keep a column
  /// here. `tv:items-start` starts it at the form edge on a television.
  ///
  /// Defaults to `'flex flex-col items-center'`.
  final String linkRowClassName;

  /// The content of the register screen's link row: the two labels, styled
  /// by [registrationLinkClassName] and [registrationLinkTextClassName]. The
  /// focus ring ([MagicStarterFormTheme.focusRingClassName]) is appended, so
  /// it hugs the labels. The action moves to a second line when the sentence
  /// does not fit.
  ///
  /// Defaults to `'wrap justify-center gap-x-1'`.
  final String linkRowContentClassName;

  /// The submit button of the sign-in, register, forgot password and reset
  /// password forms, handed to a `ButtonSize.lg` primary `MSButton` like
  /// [MagicStarterFormTheme.primaryButtonClassName]. The other screens keep
  /// the form theme's button.
  ///
  /// Null, the default, draws [MagicStarterFormTheme.primaryButtonClassName].
  /// A string replaces it whole; [loginSubmitButtonClassName] replaces it on
  /// the sign-in form. The button takes the width
  /// [submitContainerClassName] hands it, so leave `w-full` out: Wind has no
  /// utility to undo it on one device. A minimum width here
  /// (`tv:min-w-[360px]`) sizes the button where the container does not
  /// stretch it.
  final String? submitButtonClassName;

  /// The box around the submit button of the same four forms. Its
  /// `items-*` sets the button's width: `items-stretch` fills the form,
  /// `tv:items-start` lets the button take its own width at the form edge on
  /// a television. [loginSubmitContainerClassName] replaces it on the sign-in
  /// form.
  ///
  /// Defaults to `'flex flex-col items-stretch'`.
  final String submitContainerClassName;

  /// The sign-in form's submit, apart from the other three forms: a design
  /// whose sign-in button differs sets this and leaves
  /// [submitButtonClassName] to the rest.
  ///
  /// Null, the default, draws [submitButtonClassName]. A string replaces it
  /// whole.
  final String? loginSubmitButtonClassName;

  /// The box around the sign-in form's submit, apart from the other three
  /// forms.
  ///
  /// Null, the default, draws [submitContainerClassName]. A string replaces it
  /// whole.
  final String? loginSubmitContainerClassName;

  /// The circle around the check on the reset password success state. Its
  /// size is the mark's size. The forgot-password sent page has its own,
  /// [sentMarkClassName].
  ///
  /// The default greens are raw palette pairs, because the shipped semantic
  /// roles have no success container; a host with one writes it here.
  ///
  /// Defaults to
  /// `'w-16 h-16 rounded-full bg-green-50 dark:bg-green-900/20 flex items-center justify-center'`.
  final String successMarkClassName;

  /// The check icon inside [successMarkClassName]; its text size is the
  /// icon's size.
  ///
  /// Defaults to `'text-[32px] text-green-600 dark:text-green-400'`.
  final String successMarkIconClassName;

  /// The sentence under the success mark of the reset password success state
  /// (`auth.password_reset_success`). The forgot-password sent page styles its
  /// text with [sentNoteClassName], [sentEmailClassName] and
  /// [sentHintClassName].
  ///
  /// Defaults to `'text-sm text-fg-muted text-center'`.
  final String successMessageClassName;

  /// The social sign-in block above the fields of the sign-in and register
  /// forms: the provider buttons, then a divider. It is drawn only when
  /// social login is on and a bridge is set.
  ///
  /// The block exists in two places, here and under the submit
  /// ([socialBelowSubmitClassName]), and Wind's `hidden` takes either one
  /// out of the tree, so the two classes pick the placement per breakpoint:
  /// `'flex flex-col items-stretch md:hidden'` here and
  /// `'hidden md:flex flex-col items-stretch'` below put the buttons over the
  /// form on a phone and under it from `md` up. Hide one wherever the other
  /// shows, or the buttons are drawn twice.
  ///
  /// Defaults to `'hidden'`.
  final String socialAboveFieldsClassName;

  /// The social sign-in block under the submit of the same two forms: a
  /// divider, then the provider buttons. See [socialAboveFieldsClassName].
  ///
  /// Defaults to `'flex flex-col items-stretch'`.
  final String socialBelowSubmitClassName;

  /// The translation key of the divider under the block above the fields,
  /// which separates the providers from the email form ("or with email").
  ///
  /// Defaults to `'auth.or_continue_with'`.
  final String socialAboveFieldsDividerLabelKey;

  /// The translation key of the divider over the block under the submit.
  ///
  /// Defaults to `'auth.or_continue_with'`.
  final String socialBelowSubmitDividerLabelKey;

  const MagicStarterAuthTheme({
    this.cardClassName = 'rounded-2xl bg-white dark:bg-gray-800 border border-gray-200 dark:border-gray-700 p-4 lg:p-8 flex flex-col items-center',
    this.titleClassName =
        'text-2xl font-bold text-gray-900 dark:text-white text-center',
    this.subtitleClassName =
        'text-sm text-gray-600 dark:text-gray-400 text-center',
    this.errorBannerClassName = 'p-3 rounded-xl bg-red-50 dark:bg-red-900/30 border border-red-200 dark:border-red-800 text-red-700 dark:text-red-300 text-sm text-center',
    this.themeToggleClassName = 'p-2 rounded-lg duration-150 bg-transparent hover:bg-gray-100 dark:hover:bg-gray-800 flex items-center justify-center',
    this.themeToggleIconClassName = 'text-2xl text-gray-500 dark:text-gray-400',
    this.socialDividerClassName = 'flex flex-row items-center my-4',
    this.socialDividerLineClassName =
        'flex-1 h-[1px] bg-gray-200 dark:bg-gray-700',
    this.socialDividerTextClassName =
        'text-sm text-gray-500 dark:text-gray-400',
    this.guestButtonClassName = 'w-full bg-transparent text-gray-600 dark:text-gray-400 hover:bg-gray-50 dark:hover:bg-gray-800 hover:opacity-90',
    this.registrationLinkClassName = 'text-sm text-gray-500 dark:text-gray-400',
    this.registrationLinkTextClassName = 'text-sm font-semibold text-primary',
    this.sentEmailClassName =
        'text-base font-semibold text-gray-900 dark:text-white text-center',
    this.sentNoteClassName =
        'text-sm text-gray-600 dark:text-gray-400 text-center',
    this.sentHintClassName =
        'text-xs text-gray-500 dark:text-gray-400 text-center',
    this.resendButtonClassName = 'w-full',
    this.sentMarkClassName =
        'w-16 h-16 rounded-full bg-green-50 dark:bg-green-900/20 '
        'flex items-center justify-center',
    this.sentMarkIconClassName =
        'text-[32px] text-green-600 dark:text-green-400',
    this.sentMarkIcon = Icons.check_circle_outline,
    this.sentTitleClassName,
    this.sentBodyClassName = 'flex flex-col items-center gap-3',
    this.sentActionsClassName = 'flex flex-col items-stretch gap-3',
    this.sentPrimaryButtonClassName,
    this.themeToggleRowClassName = 'w-full flex flex-row justify-end mb-2',
    this.registerFieldsClassName = 'flex flex-col items-stretch gap-4',
    this.legalClassName = 'flex flex-row justify-center gap-1 wrap',
    this.legalTextClassName = 'text-xs text-fg-muted',
    this.legalLinkClassName =
        'text-xs font-semibold text-primary dark:text-primary/80',
    this.linkRowClassName = 'flex flex-col items-center',
    this.linkRowContentClassName = 'wrap justify-center gap-x-1',
    this.submitButtonClassName,
    this.submitContainerClassName = 'flex flex-col items-stretch',
    this.loginSubmitButtonClassName,
    this.loginSubmitContainerClassName,
    this.successMarkClassName =
        'w-16 h-16 rounded-full bg-green-50 dark:bg-green-900/20 '
        'flex items-center justify-center',
    this.successMarkIconClassName =
        'text-[32px] text-green-600 dark:text-green-400',
    this.successMessageClassName = 'text-sm text-fg-muted text-center',
    this.socialAboveFieldsClassName = 'hidden',
    this.socialBelowSubmitClassName = 'flex flex-col items-stretch',
    this.socialAboveFieldsDividerLabelKey = 'auth.or_continue_with',
    this.socialBelowSubmitDividerLabelKey = 'auth.or_continue_with',
  });

  /// Returns a copy of this theme with the given fields replaced.
  ///
  /// [MagicStarter.useAuthTheme] assigns the whole struct, so copy the active
  /// theme to change one field and keep the rest.
  MagicStarterAuthTheme copyWith({
    String? cardClassName,
    String? titleClassName,
    String? subtitleClassName,
    String? errorBannerClassName,
    String? themeToggleClassName,
    String? themeToggleIconClassName,
    String? socialDividerClassName,
    String? socialDividerLineClassName,
    String? socialDividerTextClassName,
    String? guestButtonClassName,
    String? registrationLinkClassName,
    String? registrationLinkTextClassName,
    String? sentEmailClassName,
    String? sentNoteClassName,
    String? sentHintClassName,
    String? resendButtonClassName,
    String? sentMarkClassName,
    String? sentMarkIconClassName,
    IconData? sentMarkIcon,
    String? sentTitleClassName,
    String? sentBodyClassName,
    String? sentActionsClassName,
    String? sentPrimaryButtonClassName,
    String? themeToggleRowClassName,
    String? registerFieldsClassName,
    String? legalClassName,
    String? legalTextClassName,
    String? legalLinkClassName,
    String? linkRowClassName,
    String? linkRowContentClassName,
    String? submitButtonClassName,
    String? submitContainerClassName,
    String? loginSubmitButtonClassName,
    String? loginSubmitContainerClassName,
    String? successMarkClassName,
    String? successMarkIconClassName,
    String? successMessageClassName,
    String? socialAboveFieldsClassName,
    String? socialBelowSubmitClassName,
    String? socialAboveFieldsDividerLabelKey,
    String? socialBelowSubmitDividerLabelKey,
  }) {
    return MagicStarterAuthTheme(
      cardClassName: cardClassName ?? this.cardClassName,
      titleClassName: titleClassName ?? this.titleClassName,
      subtitleClassName: subtitleClassName ?? this.subtitleClassName,
      errorBannerClassName: errorBannerClassName ?? this.errorBannerClassName,
      themeToggleClassName: themeToggleClassName ?? this.themeToggleClassName,
      themeToggleIconClassName:
          themeToggleIconClassName ?? this.themeToggleIconClassName,
      socialDividerClassName:
          socialDividerClassName ?? this.socialDividerClassName,
      socialDividerLineClassName:
          socialDividerLineClassName ?? this.socialDividerLineClassName,
      socialDividerTextClassName:
          socialDividerTextClassName ?? this.socialDividerTextClassName,
      guestButtonClassName: guestButtonClassName ?? this.guestButtonClassName,
      registrationLinkClassName:
          registrationLinkClassName ?? this.registrationLinkClassName,
      registrationLinkTextClassName:
          registrationLinkTextClassName ?? this.registrationLinkTextClassName,
      sentEmailClassName: sentEmailClassName ?? this.sentEmailClassName,
      sentNoteClassName: sentNoteClassName ?? this.sentNoteClassName,
      sentHintClassName: sentHintClassName ?? this.sentHintClassName,
      resendButtonClassName:
          resendButtonClassName ?? this.resendButtonClassName,
      sentMarkClassName: sentMarkClassName ?? this.sentMarkClassName,
      sentMarkIconClassName:
          sentMarkIconClassName ?? this.sentMarkIconClassName,
      sentMarkIcon: sentMarkIcon ?? this.sentMarkIcon,
      sentTitleClassName: sentTitleClassName ?? this.sentTitleClassName,
      sentBodyClassName: sentBodyClassName ?? this.sentBodyClassName,
      sentActionsClassName: sentActionsClassName ?? this.sentActionsClassName,
      sentPrimaryButtonClassName:
          sentPrimaryButtonClassName ?? this.sentPrimaryButtonClassName,
      themeToggleRowClassName:
          themeToggleRowClassName ?? this.themeToggleRowClassName,
      registerFieldsClassName:
          registerFieldsClassName ?? this.registerFieldsClassName,
      legalClassName: legalClassName ?? this.legalClassName,
      legalTextClassName: legalTextClassName ?? this.legalTextClassName,
      legalLinkClassName: legalLinkClassName ?? this.legalLinkClassName,
      linkRowClassName: linkRowClassName ?? this.linkRowClassName,
      linkRowContentClassName:
          linkRowContentClassName ?? this.linkRowContentClassName,
      submitButtonClassName:
          submitButtonClassName ?? this.submitButtonClassName,
      submitContainerClassName:
          submitContainerClassName ?? this.submitContainerClassName,
      loginSubmitButtonClassName:
          loginSubmitButtonClassName ?? this.loginSubmitButtonClassName,
      loginSubmitContainerClassName:
          loginSubmitContainerClassName ?? this.loginSubmitContainerClassName,
      successMarkClassName: successMarkClassName ?? this.successMarkClassName,
      successMarkIconClassName:
          successMarkIconClassName ?? this.successMarkIconClassName,
      successMessageClassName:
          successMessageClassName ?? this.successMessageClassName,
      socialAboveFieldsClassName:
          socialAboveFieldsClassName ?? this.socialAboveFieldsClassName,
      socialBelowSubmitClassName:
          socialBelowSubmitClassName ?? this.socialBelowSubmitClassName,
      socialAboveFieldsDividerLabelKey:
          socialAboveFieldsDividerLabelKey ??
          this.socialAboveFieldsDividerLabelKey,
      socialBelowSubmitDividerLabelKey:
          socialBelowSubmitDividerLabelKey ??
          this.socialBelowSubmitDividerLabelKey,
    );
  }
}

// ---------------------------------------------------------------------------
// Dropdown theme
// ---------------------------------------------------------------------------

/// Theme configuration for the popover panels of [MSTeamSelector] and
/// [MSUserProfileDropdown].
///
/// Colour only. Geometry (width, radius, shadow, the clip that keeps a hovered
/// row inside the rounded corners) stays in the widgets, so a host re-skins the
/// panels without being able to lose the clip.
///
/// This is its own sub-theme rather than more fields on
/// [MagicStarterNavigationTheme] on purpose: a host refines the navigation
/// theme after [MagicStarter.useWindTheme] and replaces it whole, and a field it
/// omitted would fall back to the stock grey instead of keeping the derived
/// value. Nothing refines this one by accident.
///
/// All fields are optional; defaults preserve the current dark-mode-aware grey
/// look. [MagicStarter.useWindTheme] rebuilds every field from the host's
/// semantic roles.
///
/// ### Example
/// ```dart
/// MagicStarter.useDropdownTheme(
///   MagicStarterDropdownTheme(
///     panelClassName: 'bg-surface-container border border-color-border',
///     itemClassName: 'hover:bg-surface-container-high',
///   ),
/// );
/// ```
class MagicStarterDropdownTheme {
  /// Panel fill and edge: the background, the border width and the border
  /// colour.
  ///
  /// A `rounded-*` or `shadow-*` here replaces the panel's own in the team
  /// switcher and the user menu; the support chat panel keeps its own.
  ///
  /// Keep a border, even an invisible one (`border border-transparent`): Wind
  /// clips a bordered box inside the border, while a borderless one gets a
  /// `ClipRRect` around the decorated container, which cuts off the panel's
  /// shadow.
  ///
  /// Defaults to
  /// `'bg-white dark:bg-gray-800 border border-gray-200 dark:border-gray-700'`.
  final String panelClassName;

  /// Border colour of the rules inside the panel.
  ///
  /// Colour only: the widget supplies the side (`border-t`, `border-b`), so a
  /// theme stays valid on either.
  ///
  /// Defaults to `'border-gray-100 dark:border-gray-700'`.
  final String dividerClassName;

  /// Fill of a row under the pointer.
  ///
  /// Must carry the `hover:` prefix on every token; a bare fill would paint
  /// every row at rest.
  ///
  /// Defaults to `'hover:bg-gray-50 dark:hover:bg-gray-700/50'`.
  final String itemClassName;

  /// Fill of the square behind a row's icon or initial.
  ///
  /// The tile sits on the row, so its resting fill must differ from
  /// [itemClassName]'s or it vanishes while the row is hovered. A `hover:` token
  /// here reacts only while the pointer is on the tile itself: a `WDiv` carrying
  /// one is its own hover target.
  ///
  /// Defaults to
  /// `'bg-gray-100 dark:bg-gray-700 hover:bg-gray-200 dark:hover:bg-gray-600'`.
  final String tileClassName;

  /// Colour of a row's label, of the account name and of the team name in the
  /// trigger.
  ///
  /// Defaults to `'text-gray-900 dark:text-white'`.
  final String textClassName;

  /// Colour of secondary text: the email, the section caption, the chevron and
  /// the glyphs inside a tile.
  ///
  /// Defaults to `'text-gray-500 dark:text-gray-400'`.
  final String mutedTextClassName;

  /// Colour of the label and icon of a destructive row (sign out).
  ///
  /// Applied after [textClassName] and [mutedTextClassName] on an element in
  /// the `danger` state, so every token must carry the `danger:` prefix.
  ///
  /// Defaults to `'danger:text-red-600 dark:danger:text-red-500'`.
  final String dangerTextClassName;

  /// Fill of the tile of a destructive row, applied after [tileClassName] and
  /// prefixed with `danger:` for the same reason as [dangerTextClassName].
  ///
  /// Defaults to `'danger:bg-red-50 dark:danger:bg-red-900/20'`.
  final String dangerTileClassName;

  const MagicStarterDropdownTheme({
    this.panelClassName =
        'bg-white dark:bg-gray-800 border border-gray-200 dark:border-gray-700',
    this.dividerClassName = 'border-gray-100 dark:border-gray-700',
    this.itemClassName = 'hover:bg-gray-50 dark:hover:bg-gray-700/50',
    this.tileClassName =
        'bg-gray-100 dark:bg-gray-700 hover:bg-gray-200 dark:hover:bg-gray-600',
    this.textClassName = 'text-gray-900 dark:text-white',
    this.mutedTextClassName = 'text-gray-500 dark:text-gray-400',
    this.dangerTextClassName = 'danger:text-red-600 dark:danger:text-red-500',
    this.dangerTileClassName = 'danger:bg-red-50 dark:danger:bg-red-900/20',
  });

  /// Returns a copy of this theme with the given fields replaced.
  ///
  /// [MagicStarter.useDropdownTheme] assigns the whole struct, so copy the
  /// active theme to change one field and keep the rest.
  MagicStarterDropdownTheme copyWith({
    String? panelClassName,
    String? dividerClassName,
    String? itemClassName,
    String? tileClassName,
    String? textClassName,
    String? mutedTextClassName,
    String? dangerTextClassName,
    String? dangerTileClassName,
  }) {
    return MagicStarterDropdownTheme(
      panelClassName: panelClassName ?? this.panelClassName,
      dividerClassName: dividerClassName ?? this.dividerClassName,
      itemClassName: itemClassName ?? this.itemClassName,
      tileClassName: tileClassName ?? this.tileClassName,
      textClassName: textClassName ?? this.textClassName,
      mutedTextClassName: mutedTextClassName ?? this.mutedTextClassName,
      dangerTextClassName: dangerTextClassName ?? this.dangerTextClassName,
      dangerTileClassName: dangerTileClassName ?? this.dangerTileClassName,
    );
  }
}

// ---------------------------------------------------------------------------
// Button theme
// ---------------------------------------------------------------------------

/// Theme configuration for the shape, size and label type of [MSButton].
///
/// Geometry only. The colours stay in the button recipe, written as the semantic
/// aliases (`bg-primary`, `text-on-primary`, `border-color-border`), so a host
/// re-skins them through its alias map and [MagicStarter.useWindTheme] has
/// nothing to derive here.
///
/// Each size class carries the padding, the minimum height if any, and the label
/// type of that size (`text-*`, `leading-*`, `font-*`), so one string says how a
/// `md` button looks. The recipe puts `font-medium` ahead of them, and Wind's
/// per-family last-wins lets a size class set another weight.
///
/// This is its own sub-theme rather than more fields on another one on purpose:
/// every `use*Theme` setter assigns its whole struct, so a field added to a
/// theme a host refines later would go back to its constructor default.
///
/// All fields are optional; defaults are the classes the recipe wrote before
/// they were configurable, so a host that never sets this theme sees no change
/// on a button of its own; the auth screens' buttons moved slightly, as
/// described under "The auth and form buttons".
///
/// ### One 44 px capsule
///
/// ```dart
/// const standard = 'px-5 py-[11px] text-[17px] leading-[22px] font-semibold';
///
/// MagicStarter.useButtonTheme(
///   MagicStarterButtonTheme(
///     shapeClassName: 'rounded-full',
///     smClassName: standard,
///     mdClassName: standard,
///     lgClassName: standard,
///     secondaryBorderClassName: '',
///   ),
/// );
/// ```
///
/// Reach 44 px with vertical padding around a fixed `leading-*`, as above, or
/// with `min-h-11`: the recipe's `items-center` centres the label in a box
/// taller than it, so either form paints the label in the middle. Drop
/// [secondaryBorderClassName] in a padded design too, since a border adds its
/// width to the box and leaves the secondary button 2 px taller than the rest.
///
/// ### The auth and form buttons
///
/// The submit button of the sign-in, register, forgot and reset password,
/// two-factor challenge, phone code, email verification and team invitation
/// screens is an [MSButton] of `ButtonSize.lg`. The social buttons, the guest
/// button and the step-up provider button are `ButtonIntent.secondary` buttons of
/// `ButtonSize.md`. Their classNames
/// ([MagicStarterFormTheme.primaryButtonClassName],
/// [MagicStarterFormTheme.secondaryButtonClassName] and
/// [MagicStarterAuthTheme.guestButtonClassName]) carry no shape, padding or label
/// size, so those come from this theme; what is left in them is the full width,
/// the colours, the label weight of the primary and, on the secondary ones, the
/// hover opacity. The secondary border is this theme's too: a `border-*` token
/// paints a one pixel border in Wind even without a `border` width, so a string
/// that named a border colour would keep a hairline on a borderless standard.
///
/// With the default theme the submit buttons have the same height, radius and
/// label as before; the side padding moved from `px-4` to `px-5`, which is what
/// `lg` sets where the old string left the default `md`. A family a host's own
/// string does not name now comes from `lg` and the secondary intent, not from
/// the old `md` and primary intent: a string that names only `py-3 rounded-xl`
/// takes its label size and side padding from `lg`, and a secondary string with
/// no `bg-` or `text-` token takes the fill of the secondary intent.
///
/// ### What this theme does not reach
///
/// - A host's own strings. A className handed to an [MSButton] is appended after
///   all of this and wins on any family it names, so a host that sets its OWN
///   [MagicStarterFormTheme] or [MagicStarterAuthTheme] button strings
///   (`useFormTheme`, `useAuthTheme`) keeps whatever shape, padding and label
///   size it wrote in them. Leave those out of the strings to follow this theme,
///   and change one string with [MagicStarterFormTheme.copyWith] on
///   `MagicStarter.formTheme` rather than a new theme, which would hand the other
///   fields back to their defaults.
/// - The dialogs, and the team settings invite button, draw raw `WButton`s on the
///   strings of [MagicStarterModalTheme] and never read this theme.
class MagicStarterButtonTheme {
  /// Corner radius of every intent and size.
  ///
  /// Written where `rounded-lg` sat in the recipe base, so it is a radius token
  /// (`rounded-full` for a capsule).
  ///
  /// Defaults to `'rounded-lg'`.
  final String shapeClassName;

  /// Padding, minimum size and label type of `ButtonSize.sm`.
  ///
  /// Defaults to `'px-3 py-1.5 text-sm'`, 32 px tall.
  final String smClassName;

  /// Padding, minimum size and label type of `ButtonSize.md`, the default size.
  ///
  /// Defaults to `'px-4 py-2 text-sm'`, 36 px tall.
  final String mdClassName;

  /// Padding, minimum size and label type of `ButtonSize.lg`.
  ///
  /// The auth submit buttons are `lg`, and the stock and derived
  /// [MagicStarterFormTheme.primaryButtonClassName] they carry keeps
  /// `font-semibold`, which is appended after this string: a weight set here
  /// reaches every other `lg` button but not the auth submit buttons.
  ///
  /// Defaults to `'px-5 py-3 text-base'`.
  final String lgClassName;

  /// Width and colour of the edge of a `ButtonIntent.secondary` button.
  ///
  /// A colour-bearing field, because the border is the part of an intent that
  /// costs layout: it adds its width to the box. An empty string
  /// leaves the secondary button borderless, which is not the same as
  /// `border-0` (Flutter paints a zero-width border as a hairline).
  /// [buttonDangerOutlineClassName] only recolours this border, so it reads as
  /// plain red text on a borderless secondary button.
  ///
  /// Defaults to `'border border-color-border'`.
  final String secondaryBorderClassName;

  /// Fill, label colour, edge and hover of a `ButtonIntent.ghost` button.
  ///
  /// The whole intent, so a host whose design draws the low-emphasis button
  /// as a tinted surface (a frosted glass fill with a hairline edge) states
  /// it once here instead of handing every ghost button the same className.
  /// A string with a `border` adds its width to the box, so pair it with a
  /// padding one pixel shorter in a fixed-height design.
  ///
  /// Defaults to `'bg-transparent text-fg hover:bg-surface-container-high'`.
  final String ghostClassName;

  /// Classes for one intent at one size, appended after that size's class.
  ///
  /// The size classes are shared by every intent and come after the intent
  /// classes, so neither [ghostClassName] nor [secondaryBorderClassName] can
  /// change the padding or label of a size. A pair named here can, since the
  /// last class of a family wins: a secondary button gives its border width
  /// back in its padding, or a ghost button keeps its own padding and type.
  ///
  /// ```dart
  /// MagicStarter.useButtonTheme(MagicStarter.buttonTheme.copyWith(
  ///   mdClassName: 'px-6 py-[14px] text-[17px] leading-[22px]',
  ///   secondaryBorderClassName: 'border-[1.5px] border-color-border',
  ///   intentSizeClassNames: {
  ///     ButtonIntent.secondary: {ButtonSize.md: 'py-[12.5px]'},
  ///     ButtonIntent.ghost: {
  ///       ButtonSize.md: 'px-4 py-3 text-[15px] leading-5 min-h-11',
  ///     },
  ///   },
  /// ));
  /// ```
  ///
  /// Reach a height with `min-h-*` rather than `h-*`, so a larger text scale
  /// still grows the button. A caller `className` is appended after these and
  /// still wins.
  ///
  /// Defaults to an empty map: every intent takes its size as it is.
  final Map<ButtonIntent, Map<ButtonSize, String>> intentSizeClassNames;

  /// The focus ring of every intent: width, offset and colour.
  ///
  /// Each token carries the `focus:` prefix, and a colour needs a width beside
  /// it (`'focus:ring-2 focus:ring-primary'`). It replaces the whole ring, so an
  /// offset it does not name is gone; `''` draws no ring. A ring class in
  /// [ghostClassName], in a size class or in a caller `className` comes later
  /// and still wins.
  ///
  /// Defaults to `null`: a 2 px ring, 1 px off the button, in the colour of
  /// `bg-primary`, or of `bg-destructive` on a destructive button (a
  /// `ring-primary` or `ring-destructive` alias, or the theme's own `ringColor`,
  /// overrides it).
  final String? focusRingClassName;

  /// The look of a closed button of each intent.
  ///
  /// The classes are written without a `disabled:` prefix and are added only
  /// while the button is `disabled` and not loading, after the size classes and
  /// before a caller `className`. So a saving button (`disabled` and
  /// `isLoading` together) keeps the colours of its intent beside the spinner,
  /// and stays inert.
  ///
  /// Naming an intent here also drops the half-opacity fade of the recipe for
  /// that intent, while loading too. An empty string only drops the fade. An
  /// intent left out keeps the fade. A button that only lacks an `onPressed`
  /// is not closed: it has no fade and takes none of these classes.
  ///
  /// ```dart
  /// MagicStarter.useButtonTheme(MagicStarter.buttonTheme.copyWith(
  ///   disabledClassNames: {
  ///     ButtonIntent.primary: 'bg-surface-container text-fg-disabled',
  ///     ButtonIntent.ghost: 'text-fg-disabled',
  ///   },
  /// ));
  /// ```
  ///
  /// Pair each colour with its `dark:` one, or use an alias that carries both.
  ///
  /// Defaults to an empty map: every closed button fades as before.
  final Map<ButtonIntent, String> disabledClassNames;

  const MagicStarterButtonTheme({
    this.shapeClassName = 'rounded-lg',
    this.smClassName = 'px-3 py-1.5 text-sm',
    this.mdClassName = 'px-4 py-2 text-sm',
    this.lgClassName = 'px-5 py-3 text-base',
    this.secondaryBorderClassName = 'border border-color-border',
    this.ghostClassName =
        'bg-transparent text-fg hover:bg-surface-container-high',
    this.intentSizeClassNames = const {},
    this.focusRingClassName,
    this.disabledClassNames = const {},
  });

  /// Returns a copy of this theme with the given fields replaced.
  ///
  /// [MagicStarter.useButtonTheme] assigns the whole struct, so copy the active
  /// theme to change one field and keep the rest.
  MagicStarterButtonTheme copyWith({
    String? shapeClassName,
    String? smClassName,
    String? mdClassName,
    String? lgClassName,
    String? secondaryBorderClassName,
    String? ghostClassName,
    Map<ButtonIntent, Map<ButtonSize, String>>? intentSizeClassNames,
    String? focusRingClassName,
    Map<ButtonIntent, String>? disabledClassNames,
  }) {
    return MagicStarterButtonTheme(
      shapeClassName: shapeClassName ?? this.shapeClassName,
      smClassName: smClassName ?? this.smClassName,
      mdClassName: mdClassName ?? this.mdClassName,
      lgClassName: lgClassName ?? this.lgClassName,
      secondaryBorderClassName:
          secondaryBorderClassName ?? this.secondaryBorderClassName,
      ghostClassName: ghostClassName ?? this.ghostClassName,
      intentSizeClassNames: intentSizeClassNames ?? this.intentSizeClassNames,
      focusRingClassName: focusRingClassName ?? this.focusRingClassName,
      disabledClassNames: disabledClassNames ?? this.disabledClassNames,
    );
  }
}

// ---------------------------------------------------------------------------
// Field theme
// ---------------------------------------------------------------------------

/// Theme configuration for the height, type and fill of the form controls:
/// [MSInput], [MSSelect], [MSCombobox] and [MSSegmentedControl], and the fill of
/// [MSTextarea].
///
/// The other colours, the border and the corner radius stay in the control
/// recipes, written as semantic aliases, so a host re-skins them through its
/// alias map and [MagicStarter.useWindTheme] has nothing to derive here. The
/// fill is here because its alias, `bg-surface-container-high`, also paints
/// surfaces that have to stay opaque, such as [MSTooltip]: a host that wants
/// translucent fields sets [fillClassName] and leaves the alias alone.
///
/// Each other field is one run of tokens in a recipe: the padding, the minimum
/// height if any, and the type (`text-*`, `leading-*`, `font-*`) of one control.
/// The field REPLACES that run, so a host string states the whole size and a
/// default it does not restate does not survive (the input's `lg:py-2.5` goes
/// when `inputSizeClassName` is set). The side padding, the colours and the
/// border sit outside the run and are kept.
///
/// This is its own sub-theme rather than more fields on another one on purpose:
/// every `use*Theme` setter assigns its whole struct, so a field added to a
/// theme a host refines later would go back to its constructor default.
///
/// All fields are optional; defaults are the classes the recipes wrote before
/// they were configurable, so a host that never sets this theme sees no change.
///
/// ### One 44 px standard, 17 on 22 type
///
/// ```dart
/// MagicStarter.useFieldTheme(
///   MagicStarterFieldTheme(
///     inputSizeClassName: 'py-[11px] text-[17px] leading-[22px]',
///     selectSizeClassName: 'py-2.5 text-[17px] leading-[22px]',
///     segmentedSmClassName: 'py-[7px] text-[17px] leading-[22px]',
///     segmentedMdClassName: 'py-[7px] text-[17px] leading-[22px]',
///     segmentedPaddingClassName: 'px-1 py-0 lg:py-1',
///   ),
/// );
/// ```
///
/// Each control reaches 44 px its own way, because the boxes differ. A text
/// input paints its border inside its padding, so `py-[11px]` around a 22 px
/// line is the whole 44; the select and combobox triggers are Wind boxes whose
/// border adds to the size, so `py-2.5` around the same line plus the two border
/// pixels is 44. A segmented item is a 36 px pill (`py-[7px]` around the line)
/// in a root with 4 px around it, which `px-1 py-0 lg:py-1` keeps: below `lg`
/// the 44 px hit cell around the pill supplies those 4 px, from `lg` up the
/// root does. Padding around a fixed `leading-*` also centres the text, which
/// a bare `min-h-11` does not in every Wind box.
///
/// Call it after [MagicStarter.useTheme], which resets it with the rest of the
/// unified theme. [MagicStarter.useWindTheme] keeps it on either side.
///
/// A className handed to a control (`MSInput.className`, the `classNames` of
/// the others) is appended after all of this and wins on any family it names.
///
/// ### What this theme does not reach
///
/// - The auth, profile and settings forms. They draw `WFormInput`s on
///   [MagicStarterFormTheme.inputClassName], which carries its own `py-3`, and
///   the starter's own `WFormSelect`s (the role select of the team settings
///   page, the language select of the profile settings view and the language
///   preference view) read the same string for their trigger. A host that wants
///   its standard there writes it into that string, with
///   `MagicStarter.formTheme.copyWith(inputClassName: ...)`. One `py-*` cannot
///   make both 44 px, because an input paints its border inside its padding and
///   a select trigger adds it: with 17 on 22 type `py-[11px]` is 44 for the
///   input and 46 for the select, `py-2.5` is 42 and 44, and
///   `py-[10px] min-h-11 text-[17px] leading-[22px]` is 44 for both (the minimum
///   height lifts the input to 44 and it centres its single line in the box).
/// - The size and type of [MSTextarea], and the option rows of the select and
///   combobox menus, which are Wind's own.
class MagicStarterFieldTheme {
  /// Padding and type of the text in [MSInput].
  ///
  /// The placeholder and the typed value both read the type of the field, so
  /// this one string sets both; the placeholder has no field of its own. The
  /// recipe keeps `px-3` ahead of it: Wind drops the input's own side inset as
  /// soon as a className sets any padding, so a string that leaves `px-*` out
  /// keeps the 12 px inset. A text input paints its border inside the padding,
  /// which adds nothing to its height.
  ///
  /// Defaults to `'py-3 lg:py-2.5 text-sm leading-5'`: 44 px tall below `lg`
  /// and 40 px from `lg` up.
  final String inputSizeClassName;

  /// Padding and minimum height of the trigger of [MSSelect], [MSCombobox] and
  /// the timezone select, and the type of the label in it.
  ///
  /// One field for the three because they are the same control: the combobox is
  /// a searchable select, and a host that wants one standard never wants two
  /// triggers of different heights. The border of a trigger adds to its height.
  ///
  /// Defaults to `'py-[9px] min-h-11 lg:min-h-0'`: 44 px tall below `lg` and
  /// 40 px from `lg` up, in the type the surrounding text sets.
  final String selectSizeClassName;

  /// Padding and type of one `SegmentedControlSize.sm` segment (the pill).
  ///
  /// The recipe puts the pill's `px-3 py-1.5 text-sm` ahead of this, so a string
  /// that names no `px-*` keeps `px-3`.
  ///
  /// Defaults to `'px-2 py-1 text-sm'`: a 28 px pill.
  final String segmentedSmClassName;

  /// Padding and type of one `SegmentedControlSize.md` segment (the pill), the
  /// default size.
  ///
  /// Defaults to `'px-3 py-1.5 text-sm'`: a 32 px pill.
  final String segmentedMdClassName;

  /// Padding of the root of [MSSegmentedControl], around the segments.
  ///
  /// Below `lg` every segment sits in a 44 px hit cell, so with the default the
  /// control is 52 px tall on a phone whatever the pill size, and 4 px more than
  /// its pill from `lg` up. A host whose pill is 36 px and wants a 44 px control
  /// at every width sets `'px-1 py-0 lg:py-1'`.
  ///
  /// Defaults to `'p-1'`.
  final String segmentedPaddingClassName;

  /// Background of [MSInput] and [MSTextarea], in the error state too, and of
  /// the trigger of [MSSelect], [MSCombobox] and the timezone select.
  ///
  /// A `bg-*` class with its `dark:` peer, or an alias for the pair. It may be
  /// translucent, and `''` paints no fill. The menu a trigger opens and the track
  /// of [MSSegmentedControl] do not read it.
  ///
  /// Defaults to `'bg-surface-container-high'`.
  final String fillClassName;

  /// Appended to the track of [MSSwitch] while it is off, before the caller's
  /// `className`.
  ///
  /// A `bg-*` class with its `dark:` peer, or an alias for the pair, on the same
  /// terms as [fillClassName]; an `opacity-*` would beat the dimming of a
  /// disabled switch. A switch that is on stays `bg-primary`.
  ///
  /// Defaults to `''`, which keeps `bg-surface-container-high`.
  final String switchTrackClassName;

  /// Appended to the thumb of [MSSwitch], on and off, before the caller's
  /// `thumbClassName`.
  ///
  /// Defaults to `''`, which keeps `bg-surface`: on a dark theme a dark thumb.
  final String switchThumbClassName;

  const MagicStarterFieldTheme({
    this.inputSizeClassName = 'py-3 lg:py-2.5 text-sm leading-5',
    this.selectSizeClassName = 'py-[9px] min-h-11 lg:min-h-0',
    this.segmentedSmClassName = 'px-2 py-1 text-sm',
    this.segmentedMdClassName = 'px-3 py-1.5 text-sm',
    this.segmentedPaddingClassName = 'p-1',
    this.fillClassName = 'bg-surface-container-high',
    this.switchTrackClassName = '',
    this.switchThumbClassName = '',
  });

  /// Returns a copy of this theme with the given fields replaced.
  ///
  /// [MagicStarter.useFieldTheme] assigns the whole struct, so copy the active
  /// theme to change one field and keep the rest.
  MagicStarterFieldTheme copyWith({
    String? inputSizeClassName,
    String? selectSizeClassName,
    String? segmentedSmClassName,
    String? segmentedMdClassName,
    String? segmentedPaddingClassName,
    String? fillClassName,
    String? switchTrackClassName,
    String? switchThumbClassName,
  }) {
    return MagicStarterFieldTheme(
      inputSizeClassName: inputSizeClassName ?? this.inputSizeClassName,
      selectSizeClassName: selectSizeClassName ?? this.selectSizeClassName,
      segmentedSmClassName: segmentedSmClassName ?? this.segmentedSmClassName,
      segmentedMdClassName: segmentedMdClassName ?? this.segmentedMdClassName,
      segmentedPaddingClassName:
          segmentedPaddingClassName ?? this.segmentedPaddingClassName,
      fillClassName: fillClassName ?? this.fillClassName,
      switchTrackClassName: switchTrackClassName ?? this.switchTrackClassName,
      switchThumbClassName: switchThumbClassName ?? this.switchThumbClassName,
    );
  }
}

// ---------------------------------------------------------------------------
// Menu theme
// ---------------------------------------------------------------------------

/// Draws one option row of a select menu, for any value type.
typedef MagicStarterOptionBuilder = Widget Function(
  BuildContext context,
  SelectOption<Object?> option,
  bool isSelected,
  bool isHovered,
);

/// Theme configuration for the lists that open from a control: the panel and
/// rows of [MSDropdownMenu], and the popup and options of [MSSelect],
/// [MSCombobox], the timezone select and the starter's own language and role
/// selects.
///
/// The team switcher and the user menu read [MagicStarterDropdownTheme]
/// instead, and [MSTooltip] reads neither.
///
/// Every field defaults to nothing, which keeps the stock look, so
/// [MagicStarter.useWindTheme] has nothing to derive here.
///
/// ### Example
/// ```dart
/// MagicStarter.useMenuTheme(
///   const MagicStarterMenuTheme(
///     panelClassName: 'bg-white/80 dark:bg-black/80 backdrop-blur-lg rounded-3xl px-1.5 py-1.5',
///     itemClassName: 'min-h-11 rounded-2xl',
///   ),
/// );
/// ```
class MagicStarterMenuTheme {
  /// Appended to the panel of every menu, after the stock classes and before
  /// the caller's, so it wins over the first and loses to the second.
  ///
  /// A select popup takes the fill, border, radius, shadow and backdrop filter
  /// of this string and ignores its padding, which only [MSDropdownMenu] reads.
  /// A `w-*` or `max-h-*` sizes the select popups too, which otherwise are as
  /// wide as their trigger.
  ///
  /// Defaults to `''`.
  final String panelClassName;

  /// Appended to every row of [MSDropdownMenu], a disabled one too, before the
  /// row's own `className`. The options of a select are drawn by
  /// [optionBuilder].
  ///
  /// Defaults to `''`.
  final String itemClassName;

  /// Draws the options of every select popup. An `itemBuilder` on an
  /// [MSCombobox] wins over it.
  ///
  /// The row is already tappable; the builder draws it, the disabled look
  /// included.
  ///
  /// Defaults to `null`, which keeps Wind's own row.
  final MagicStarterOptionBuilder? optionBuilder;

  const MagicStarterMenuTheme({
    this.panelClassName = '',
    this.itemClassName = '',
    this.optionBuilder,
  });

  /// Returns a copy of this theme with the given fields replaced.
  ///
  /// [MagicStarter.useMenuTheme] assigns the whole struct, so copy the active
  /// theme to change one field and keep the rest.
  MagicStarterMenuTheme copyWith({
    String? panelClassName,
    String? itemClassName,
    MagicStarterOptionBuilder? optionBuilder,
  }) {
    return MagicStarterMenuTheme(
      panelClassName: panelClassName ?? this.panelClassName,
      itemClassName: itemClassName ?? this.itemClassName,
      optionBuilder: optionBuilder ?? this.optionBuilder,
    );
  }
}

// ---------------------------------------------------------------------------
// Device sign-in theme
// ---------------------------------------------------------------------------

/// Which side of the code the QR code takes on the device-code screen.
enum MagicStarterDeviceQrSide {
  /// Before the code: left of it beside, above it stacked. The default.
  start,

  /// After the code: right of it beside, below it stacked.
  end,
}

/// How the device-code screen lays out its actions ("Sign in with email",
/// "Get a new code", "Continue as guest").
enum MagicStarterDeviceActionLayout {
  /// One full-width button under another. The default.
  stacked,

  /// One row, each button an equal share of it; with
  /// [MagicStarterDeviceTheme.actionButtonFill] off, each at its own width,
  /// wrapping onto the next line when the card is too narrow.
  row,
}

/// How the device-code screen lays out its waiting line and its countdown.
enum MagicStarterDeviceStatusLayout {
  /// The countdown under the waiting line. The default.
  stacked,

  /// The waiting line and the countdown on one row, the countdown dropping
  /// under the line where the column is too narrow for both.
  row,
}

/// How the approval screen lays out Approve (or the lookup that replaces it)
/// and Deny.
enum MagicStarterDeviceDecisionLayout {
  /// Deny under Approve, both full width. The default.
  stacked,

  /// One row, each button an equal share of it, from
  /// [MagicStarterDeviceTheme.decisionRowBreakpoint] up.
  row,
}

/// A fact the approval screen shows about the device asking to sign in, which
/// [MagicStarterDeviceTheme.factIcons] can put a glyph before.
enum MagicStarterDeviceFact {
  /// What the device reported about itself: its client and the name it gave.
  /// Its glyph sits beside that whole group.
  device,

  /// The country the code was requested from.
  issueCountry,

  /// The country the approval is being given from.
  approverCountry,

  /// How long ago the code was requested.
  issued,
}

/// What [MagicStarterDeviceTheme.codeBuilder] draws, and the room it has.
@immutable
class MagicStarterDeviceCodeParts {
  const MagicStarterDeviceCodeParts({
    required this.userCode,
    required this.verificationUri,
    required this.isBeside,
    required this.isCompact,
  });

  /// The code as the backend shows it, dashes included.
  final String userCode;

  /// The address to open by hand, as the backend sent it, scheme included.
  final String verificationUri;

  /// Whether the QR code sits beside the column, which then aligns to its
  /// start; stacked, the column is centred.
  final bool isBeside;

  /// Whether the window is short and the screen draws its parts smaller.
  final bool isCompact;
}

/// Theme configuration for the two screens of the device-code sign-in: the
/// code screen a television shows (`auth.device_code`) and the approval
/// screen a signed-in phone or desktop opens (`auth.device_approve`).
///
/// Every className field but [actionButtonClassName] (a `String`, `''` by
/// default, appended to each button's own className) is nullable, and null,
/// the default, draws what the screen draws without this theme: the code
/// screen tightens its sizes on a short window, and the foreground roles fall
/// back to the shipped pair under a Wind theme without them, neither of which
/// one constant string can say. A string replaces that className whole, so a
/// host sizes per device with variants
/// (`'text-4xl tv:text-[64px] font-mono font-bold text-fg'`).
///
/// The flags and layout options all default to today's screen, so a host
/// that sets nothing sees no change. [MagicStarter.useWindTheme] derives
/// nothing here and keeps a field the host set.
///
/// This is its own sub-theme rather than more fields on
/// [MagicStarterAuthTheme]: every `use*Theme` setter assigns its whole struct,
/// and a host refines the auth theme on its own.
///
/// ### Example
/// ```dart
/// MagicStarter.useDeviceTheme(
///   const MagicStarterDeviceTheme(
///     codeClassName: 'text-[64px] font-mono font-bold tracking-widest text-fg',
///     qrSide: MagicStarterDeviceQrSide.end,
///     showWaitingLine: true,
///     actionLayout: MagicStarterDeviceActionLayout.row,
///     doneMarkIcon: Icons.check,
///   ),
/// );
/// ```
class MagicStarterDeviceTheme {
  /// The heading of the code screen, and of its signed-in state.
  ///
  /// Null draws [MagicStarterAuthTheme.titleClassName], which every guest
  /// screen shares.
  final String? codeTitleClassName;

  /// The code to type on the approving device.
  ///
  /// Null draws `'text-4xl font-mono font-bold tracking-widest text-fg'`
  /// (`text-3xl` on a short window).
  final String? codeClassName;

  /// The "Or open" line above the verification address.
  ///
  /// Null draws `'text-sm text-fg-muted'`.
  final String? urlLabelClassName;

  /// The verification address.
  ///
  /// Null draws `'text-lg font-medium text-fg'` (`text-base` on a short
  /// window).
  final String? urlClassName;

  /// The line counting down the code's lifetime.
  ///
  /// Null draws `'text-sm text-fg-muted'`.
  final String? countdownClassName;

  /// Whether the code screen says it is waiting for approval
  /// (`magic_starter.device_code.waiting`) above the countdown, with a dot
  /// before it. The line goes once the code is approved, declined or expired.
  ///
  /// Defaults to `false`.
  final bool showWaitingLine;

  /// The waiting line's text.
  ///
  /// Null draws `'text-sm text-fg-muted'`.
  final String? waitingClassName;

  /// The dot before the waiting line: its size, shape and fill.
  ///
  /// Null draws `'w-2 h-2 rounded-full bg-primary'`.
  final String? waitingDotClassName;

  /// The size of the QR code, which is square.
  ///
  /// Null draws `'w-44 h-44'` (`'w-32 h-32'` on a short window).
  final String? qrSizeClassName;

  /// The frame around the QR code: its padding, ground, border and rounding.
  ///
  /// Keep a light ground and padding around the code in both modes: a phone
  /// camera reads neither an inverted code nor one without a quiet zone.
  ///
  /// Null draws `'p-3 bg-white dark:bg-white rounded-xl border
  /// border-gray-200 dark:border-gray-200'` (`p-2` on a short window).
  final String? qrFrameClassName;

  /// Draws the code and the address in the text column, in place of the code,
  /// the "Or open" line and the address, for a host whose short address ends
  /// in the code and is one line to type.
  ///
  /// Both have to be on screen, large enough to read from across a room: a
  /// person whose camera does not read the QR code types them. The heading,
  /// the waiting line and the countdown stay the screen's.
  ///
  /// Null, the default, draws [codeClassName], [urlLabelClassName] and
  /// [urlClassName].
  final Widget Function(
    BuildContext context,
    MagicStarterDeviceCodeParts parts,
  )?
  codeBuilder;

  /// Which side of the code the QR code takes.
  ///
  /// Defaults to [MagicStarterDeviceQrSide.start].
  final MagicStarterDeviceQrSide qrSide;

  /// How the code screen lays out its actions.
  ///
  /// Defaults to [MagicStarterDeviceActionLayout.stacked].
  final MagicStarterDeviceActionLayout actionLayout;

  /// Whether "Get a new code" sits among the actions while a code is still
  /// waiting, not only once it is declined or expired.
  ///
  /// Defaults to `false`.
  final bool showNewCodeWhileWaiting;

  /// Whether the code screen leaves out "Continue as guest" when guest
  /// sign-in is on. The other guest screens keep it.
  ///
  /// Defaults to `false`.
  final bool hideGuestButton;

  /// The account name in the signed-in state, which the config feature
  /// `device_code_signed_in` switches on.
  ///
  /// Null draws `'text-lg font-semibold text-fg text-center'`.
  final String? signedInNameClassName;

  /// The account email in the signed-in state.
  ///
  /// Null draws `'text-sm text-fg-muted text-center'`.
  final String? signedInEmailClassName;

  /// The glyph drawn above the code screen's signed-in state and the approval
  /// screen's approved state.
  ///
  /// Null, the default, draws no mark on either.
  final IconData? doneMarkIcon;

  /// The box around [doneMarkIcon]; its size is the mark's size.
  ///
  /// Null draws [MagicStarterAuthTheme.successMarkClassName].
  final String? doneMarkClassName;

  /// [doneMarkIcon] itself; its text size is the glyph's size.
  ///
  /// Null draws [MagicStarterAuthTheme.successMarkIconClassName].
  final String? doneMarkIconClassName;

  /// The code to compare with the one on the TV, on the approval screen.
  ///
  /// Null draws `'text-4xl font-mono font-bold tracking-widest text-fg'`.
  final String? approveCodeClassName;

  /// The box around what the device reported and what the server read, on
  /// the approval screen: give it a ground and padding to draw it as a tile.
  ///
  /// Null draws `'w-full flex flex-col gap-3'`.
  final String? factsClassName;

  /// The "reported by the device" marker of the facts.
  ///
  /// Null draws `'text-xs font-medium text-fg-muted'`.
  final String? factLabelClassName;

  /// The device the facts are about.
  ///
  /// Null draws `'text-lg font-semibold text-fg'`.
  final String? factValueClassName;

  /// The lines under it: the name the device gave, both countries and how
  /// long ago the code was requested.
  ///
  /// Null draws `'text-sm text-fg-muted'`.
  final String? factDetailClassName;

  /// The intent of the Approve button. The lookup that replaces Approve for a
  /// code not looked up yet stays `ButtonIntent.secondary`; Deny takes
  /// [denyButtonIntent].
  ///
  /// Defaults to `ButtonIntent.secondary`, the intent Deny has, so neither
  /// answer reads as the one to pick.
  final ButtonIntent approveButtonIntent;

  /// The glyph drawn before each warning of the approval screen (another
  /// network, a code from a link), inside [warningBannerClassName].
  ///
  /// Null, the default, draws the warning text alone.
  final IconData? noticeIcon;

  /// [noticeIcon] itself; it takes the banner's text colour unless this
  /// names one.
  ///
  /// Null draws `'text-xl'`.
  final String? noticeIconClassName;

  /// The sentence of the approval screen's approved and denied states.
  ///
  /// Null draws `'text-center text-fg'`.
  final String? approveDoneTextClassName;

  /// Classes appended to the className of every action button of the code
  /// screen (sign in with email, a new code while waiting and after a denied,
  /// expired or failed code, continue as guest, and Continue in the signed-in
  /// state) and of the approval screen (the lookup, Approve, Deny and Close).
  /// A host sizes a label per device here, as `'tv:text-xl'`.
  ///
  /// Each button keeps its own intent, size and base className.
  ///
  /// Defaults to `''`, which appends nothing.
  final String actionButtonClassName;

  /// The glyph drawn over the centre of the QR code, as a brand mark. Setting
  /// it raises the code's error correction from M to H, so a phone still reads
  /// the modules the mark covers; keep the mark under a fifth of the code's
  /// width.
  ///
  /// Null, the default, draws the code alone at level M.
  final IconData? qrCenterIcon;

  /// The box behind [qrCenterIcon]: its ground, padding and rounding. Keep a
  /// light ground, as the QR frame does.
  ///
  /// Null draws `'p-2 rounded-lg bg-white dark:bg-white'`.
  final String? qrCenterClassName;

  /// [qrCenterIcon] itself; its text size is the glyph's size.
  ///
  /// Null draws `'text-2xl text-gray-900 dark:text-gray-900'`, dark on the
  /// white ground in both modes.
  final String? qrCenterIconClassName;

  /// A widget drawn over the centre of the QR code as the brand mark, for a
  /// logo that is an image or a drawing and not a glyph. It sits in the
  /// [qrCenterClassName] box, wins over [qrCenterIcon], and raises the code's
  /// error correction from M to H as the glyph does.
  ///
  /// It takes at most 24/128 of the code's drawn width (24 logical pixels at
  /// 128, 33 at 176, 54 at 288), and less in a smaller box. A larger widget is
  /// scaled down to that. A widget that expands to fill (a `double.infinity`
  /// size, an `Expanded`) has no size to scale from and fails to lay out, so
  /// give it its own size.
  ///
  /// The box is white in dark mode too, while the builder's context says dark:
  /// draw the mark dark. It is decoration: a screen reader does not reach it.
  ///
  /// Null, the default, draws [qrCenterIcon].
  final Widget Function(BuildContext context)? qrCenterBuilder;

  /// How the code screen lays out its waiting line (when [showWaitingLine]) and
  /// its countdown.
  ///
  /// Defaults to [MagicStarterDeviceStatusLayout.stacked].
  final MagicStarterDeviceStatusLayout statusLayout;

  /// The intent of the code screen's actions ("Sign in with email", "Get a new
  /// code", "Continue as guest"). Continue in the signed-in state stays the
  /// primary action. The guest button appends
  /// [MagicStarterAuthTheme.guestButtonClassName] after the intent, so the
  /// ground and text colours that string names win over the intent's: set
  /// them there.
  ///
  /// Defaults to `ButtonIntent.secondary`.
  final ButtonIntent actionButtonIntent;

  /// Whether each action of the code screen, and Continue in its signed-in
  /// state, fills the width it is given: the whole column when stacked, an
  /// equal share of the row in [MagicStarterDeviceActionLayout.row]. False
  /// draws each button at its own width, sized by [actionButtonClassName]; a
  /// row then wraps the ones that do not fit onto the next line, and a stacked
  /// column lines them up at its start. It drops a bare `w-full`
  /// token from the base classNames of Continue
  /// ([MagicStarterFormTheme.primaryButtonClassName]) and of the guest button
  /// ([MagicStarterAuthTheme.guestButtonClassName]) before appending
  /// [actionButtonClassName]; a prefixed or other width token stays.
  ///
  /// Defaults to `true`.
  final bool actionButtonFill;

  /// The gap between the QR code and the text column, beside or stacked.
  ///
  /// Null draws `'gap-6'` (`'gap-4'` on a short window).
  final String? codeRowGapClassName;

  /// The width of the text column (the code, the address and the countdown)
  /// when the QR code sits beside it, as `'w-[420px]'`. Stacked, the column
  /// keeps the card's width.
  ///
  /// Null draws `'flex-1'`, the rest of the row.
  final String? codeColumnClassName;

  /// Whether the heading and subtitle of a waiting code move into the text
  /// column, above the code, so the QR code beside them runs the card's full
  /// height. Stacked, they go above the QR code. The other states keep them at
  /// the top of the card.
  ///
  /// Defaults to `false`, both across the top of the card.
  final bool headingInCodeColumn;

  /// The column of the code screen's signed-in state: its alignment and the
  /// gap between the mark, the heading, the account and Continue.
  ///
  /// Null draws `'w-full flex flex-col items-center gap-4'`.
  final String? signedInClassName;

  /// Whether the signed-in state draws the account's avatar (its photo, or
  /// its initial when it has none) beside its name and email.
  ///
  /// Defaults to `false`.
  final bool showSignedInAvatar;

  /// The avatar of the account in the signed-in state and in the approval
  /// screen's identity block: its size, shape and the ground behind the
  /// initial. Drawn through `MSAvatar`, so the approver's photo fills it.
  ///
  /// Null draws `'w-16 h-16 rounded-full bg-primary'`.
  final String? identityAvatarClassName;

  /// The initial in the avatar when the account has no photo.
  ///
  /// Null draws `'text-2xl font-semibold text-on-primary'`.
  final String? identityAvatarTextClassName;

  /// Whether the approval screen says who is approving: "Signed in as", the
  /// avatar, the name and the email of the signed-in account, above the code
  /// field and the facts. The name and email take [signedInNameClassName] and
  /// [signedInEmailClassName] when set.
  ///
  /// Defaults to `false`.
  final bool showApproverIdentity;

  /// The box of the approver's identity block.
  ///
  /// Null draws `'w-full flex flex-col gap-2'`.
  final String? approverIdentityClassName;

  /// The "Signed in as" label of the approver's identity block.
  ///
  /// Null draws `'text-xs font-medium text-fg-muted'`.
  final String? identityLabelClassName;

  /// The box of each warning of the approval screen (another network, a code
  /// from a link), as an amber banner.
  ///
  /// Null draws [MagicStarterAuthTheme.errorBannerClassName].
  final String? warningBannerClassName;

  /// A glyph before each fact the map names: the device's glyph sits beside
  /// the whole reported group, each other one before its line.
  ///
  /// Defaults to `{}`, no glyph.
  final Map<MagicStarterDeviceFact, IconData> factIcons;

  /// The box around each glyph of [factIcons], as a tile behind the device's.
  ///
  /// Null draws `'shrink-0'`, the glyph alone.
  final String? factIconBoxClassName;

  /// Each glyph of [factIcons]; its text size is the glyph's size.
  ///
  /// Null draws `'text-lg text-fg-muted'`.
  final String? factIconClassName;

  /// A rule between what the device reported and what the server read, as
  /// `'w-full h-px bg-gray-200 dark:bg-gray-700'`.
  ///
  /// Null, the default, draws no rule.
  final String? factDividerClassName;

  /// The intent of the Deny button.
  ///
  /// Defaults to `ButtonIntent.secondary`.
  final ButtonIntent denyButtonIntent;

  /// How the approval screen lays out Approve (or the lookup) and Deny.
  ///
  /// Defaults to [MagicStarterDeviceDecisionLayout.stacked].
  final MagicStarterDeviceDecisionLayout decisionLayout;

  /// The Wind breakpoint (`'md'`, `'lg'`) from which
  /// [MagicStarterDeviceDecisionLayout.row] puts the buttons in a row; below
  /// it they stay stacked. A name the Wind theme does not carry throws.
  ///
  /// Null, the default, draws the row at every width.
  final String? decisionRowBreakpoint;

  /// The field the code is typed into on the approval screen, as a large
  /// centred monospaced code.
  ///
  /// Null draws [MagicStarterFormTheme.inputClassName], which every form
  /// field shares.
  final String? codeFieldClassName;

  /// The Wind breakpoint (`'lg'`) from which the approval screen draws a code
  /// it is asked to approve in two columns: the heading, the subtitle, the
  /// approver's identity, the warnings and [approveAside] at the side, the
  /// facts, the code and the decision in the main column. Widen the card
  /// ([MagicStarterAuthTheme.cardClassName]) for it. A name the Wind theme
  /// does not carry throws.
  ///
  /// Null, the default, draws one column at every width.
  final String? approveColumnsBreakpoint;

  /// Drawn at the end of the side column of the two-column approval screen
  /// ([approveColumnsBreakpoint]), as an illustration or a help line.
  ///
  /// Null, the default, draws nothing there.
  final Widget Function(BuildContext context)? approveAside;

  /// The side column of the two-column approval screen.
  ///
  /// Null draws `'flex-1 flex flex-col gap-4'`.
  final String? approveSideClassName;

  /// The main column of the two-column approval screen.
  ///
  /// Null draws `'flex-1 flex flex-col items-stretch gap-4'`.
  final String? approveMainClassName;

  /// Whether an approval reads as two lines: "Approved."
  /// (`magic_starter.device_approve.approved_title`) in
  /// [approveDoneTextClassName], then "Your TV will sign in shortly."
  /// (`magic_starter.device_approve.approved_detail`) in
  /// [approveDoneDetailClassName].
  ///
  /// Defaults to `false`: one sentence (`magic_starter.device_approve.approved`).
  final bool showApprovedDetail;

  /// The second line of an approval, with [showApprovedDetail].
  ///
  /// Null draws `'text-center text-sm text-fg-muted'`.
  final String? approveDoneDetailClassName;

  /// The "Approve only if this code is on your TV" line above Approve and
  /// Deny on the approval screen.
  ///
  /// Null draws `'text-center font-medium text-fg'`.
  final String? confirmPromptClassName;

  const MagicStarterDeviceTheme({
    this.codeTitleClassName,
    this.codeClassName,
    this.urlLabelClassName,
    this.urlClassName,
    this.countdownClassName,
    this.showWaitingLine = false,
    this.waitingClassName,
    this.waitingDotClassName,
    this.qrSizeClassName,
    this.qrFrameClassName,
    this.qrSide = MagicStarterDeviceQrSide.start,
    this.actionLayout = MagicStarterDeviceActionLayout.stacked,
    this.showNewCodeWhileWaiting = false,
    this.hideGuestButton = false,
    this.signedInNameClassName,
    this.signedInEmailClassName,
    this.doneMarkIcon,
    this.doneMarkClassName,
    this.doneMarkIconClassName,
    this.approveCodeClassName,
    this.factsClassName,
    this.factLabelClassName,
    this.factValueClassName,
    this.factDetailClassName,
    this.approveButtonIntent = ButtonIntent.secondary,
    this.noticeIcon,
    this.noticeIconClassName,
    this.approveDoneTextClassName,
    this.actionButtonClassName = '',
    this.qrCenterIcon,
    this.qrCenterClassName,
    this.qrCenterIconClassName,
    this.qrCenterBuilder,
    this.codeBuilder,
    this.statusLayout = MagicStarterDeviceStatusLayout.stacked,
    this.actionButtonIntent = ButtonIntent.secondary,
    this.actionButtonFill = true,
    this.codeRowGapClassName,
    this.codeColumnClassName,
    this.headingInCodeColumn = false,
    this.signedInClassName,
    this.showSignedInAvatar = false,
    this.identityAvatarClassName,
    this.identityAvatarTextClassName,
    this.showApproverIdentity = false,
    this.approverIdentityClassName,
    this.identityLabelClassName,
    this.warningBannerClassName,
    this.factIcons = const {},
    this.factIconBoxClassName,
    this.factIconClassName,
    this.factDividerClassName,
    this.denyButtonIntent = ButtonIntent.secondary,
    this.decisionLayout = MagicStarterDeviceDecisionLayout.stacked,
    this.decisionRowBreakpoint,
    this.codeFieldClassName,
    this.approveColumnsBreakpoint,
    this.approveAside,
    this.approveSideClassName,
    this.approveMainClassName,
    this.showApprovedDetail = false,
    this.approveDoneDetailClassName,
    this.confirmPromptClassName,
  });

  /// Returns a copy of this theme with the given fields replaced.
  ///
  /// [MagicStarter.useDeviceTheme] assigns the whole struct, so copy the
  /// active theme to change one field and keep the rest. A nullable field
  /// cannot be cleared back to `null` through here; build a new theme for
  /// that.
  MagicStarterDeviceTheme copyWith({
    String? codeTitleClassName,
    String? codeClassName,
    String? urlLabelClassName,
    String? urlClassName,
    String? countdownClassName,
    bool? showWaitingLine,
    String? waitingClassName,
    String? waitingDotClassName,
    String? qrSizeClassName,
    String? qrFrameClassName,
    MagicStarterDeviceQrSide? qrSide,
    MagicStarterDeviceActionLayout? actionLayout,
    bool? showNewCodeWhileWaiting,
    bool? hideGuestButton,
    String? signedInNameClassName,
    String? signedInEmailClassName,
    IconData? doneMarkIcon,
    String? doneMarkClassName,
    String? doneMarkIconClassName,
    String? approveCodeClassName,
    String? factsClassName,
    String? factLabelClassName,
    String? factValueClassName,
    String? factDetailClassName,
    ButtonIntent? approveButtonIntent,
    IconData? noticeIcon,
    String? noticeIconClassName,
    String? approveDoneTextClassName,
    String? actionButtonClassName,
    IconData? qrCenterIcon,
    String? qrCenterClassName,
    String? qrCenterIconClassName,
    Widget Function(BuildContext context)? qrCenterBuilder,
    Widget Function(BuildContext context, MagicStarterDeviceCodeParts parts)?
    codeBuilder,
    MagicStarterDeviceStatusLayout? statusLayout,
    ButtonIntent? actionButtonIntent,
    bool? actionButtonFill,
    String? codeRowGapClassName,
    String? codeColumnClassName,
    bool? headingInCodeColumn,
    String? signedInClassName,
    bool? showSignedInAvatar,
    String? identityAvatarClassName,
    String? identityAvatarTextClassName,
    bool? showApproverIdentity,
    String? approverIdentityClassName,
    String? identityLabelClassName,
    String? warningBannerClassName,
    Map<MagicStarterDeviceFact, IconData>? factIcons,
    String? factIconBoxClassName,
    String? factIconClassName,
    String? factDividerClassName,
    ButtonIntent? denyButtonIntent,
    MagicStarterDeviceDecisionLayout? decisionLayout,
    String? decisionRowBreakpoint,
    String? codeFieldClassName,
    String? approveColumnsBreakpoint,
    Widget Function(BuildContext context)? approveAside,
    String? approveSideClassName,
    String? approveMainClassName,
    bool? showApprovedDetail,
    String? approveDoneDetailClassName,
    String? confirmPromptClassName,
  }) {
    return MagicStarterDeviceTheme(
      codeTitleClassName: codeTitleClassName ?? this.codeTitleClassName,
      codeClassName: codeClassName ?? this.codeClassName,
      urlLabelClassName: urlLabelClassName ?? this.urlLabelClassName,
      urlClassName: urlClassName ?? this.urlClassName,
      countdownClassName: countdownClassName ?? this.countdownClassName,
      showWaitingLine: showWaitingLine ?? this.showWaitingLine,
      waitingClassName: waitingClassName ?? this.waitingClassName,
      waitingDotClassName: waitingDotClassName ?? this.waitingDotClassName,
      qrSizeClassName: qrSizeClassName ?? this.qrSizeClassName,
      qrFrameClassName: qrFrameClassName ?? this.qrFrameClassName,
      qrSide: qrSide ?? this.qrSide,
      actionLayout: actionLayout ?? this.actionLayout,
      showNewCodeWhileWaiting:
          showNewCodeWhileWaiting ?? this.showNewCodeWhileWaiting,
      hideGuestButton: hideGuestButton ?? this.hideGuestButton,
      signedInNameClassName:
          signedInNameClassName ?? this.signedInNameClassName,
      signedInEmailClassName:
          signedInEmailClassName ?? this.signedInEmailClassName,
      doneMarkIcon: doneMarkIcon ?? this.doneMarkIcon,
      doneMarkClassName: doneMarkClassName ?? this.doneMarkClassName,
      doneMarkIconClassName:
          doneMarkIconClassName ?? this.doneMarkIconClassName,
      approveCodeClassName: approveCodeClassName ?? this.approveCodeClassName,
      factsClassName: factsClassName ?? this.factsClassName,
      factLabelClassName: factLabelClassName ?? this.factLabelClassName,
      factValueClassName: factValueClassName ?? this.factValueClassName,
      factDetailClassName: factDetailClassName ?? this.factDetailClassName,
      approveButtonIntent: approveButtonIntent ?? this.approveButtonIntent,
      noticeIcon: noticeIcon ?? this.noticeIcon,
      noticeIconClassName: noticeIconClassName ?? this.noticeIconClassName,
      approveDoneTextClassName:
          approveDoneTextClassName ?? this.approveDoneTextClassName,
      actionButtonClassName:
          actionButtonClassName ?? this.actionButtonClassName,
      qrCenterIcon: qrCenterIcon ?? this.qrCenterIcon,
      qrCenterClassName: qrCenterClassName ?? this.qrCenterClassName,
      qrCenterIconClassName:
          qrCenterIconClassName ?? this.qrCenterIconClassName,
      qrCenterBuilder: qrCenterBuilder ?? this.qrCenterBuilder,
      codeBuilder: codeBuilder ?? this.codeBuilder,
      statusLayout: statusLayout ?? this.statusLayout,
      actionButtonIntent: actionButtonIntent ?? this.actionButtonIntent,
      actionButtonFill: actionButtonFill ?? this.actionButtonFill,
      codeRowGapClassName: codeRowGapClassName ?? this.codeRowGapClassName,
      codeColumnClassName: codeColumnClassName ?? this.codeColumnClassName,
      headingInCodeColumn: headingInCodeColumn ?? this.headingInCodeColumn,
      signedInClassName: signedInClassName ?? this.signedInClassName,
      showSignedInAvatar: showSignedInAvatar ?? this.showSignedInAvatar,
      identityAvatarClassName:
          identityAvatarClassName ?? this.identityAvatarClassName,
      identityAvatarTextClassName:
          identityAvatarTextClassName ?? this.identityAvatarTextClassName,
      showApproverIdentity: showApproverIdentity ?? this.showApproverIdentity,
      approverIdentityClassName:
          approverIdentityClassName ?? this.approverIdentityClassName,
      identityLabelClassName:
          identityLabelClassName ?? this.identityLabelClassName,
      warningBannerClassName:
          warningBannerClassName ?? this.warningBannerClassName,
      factIcons: factIcons ?? this.factIcons,
      factIconBoxClassName: factIconBoxClassName ?? this.factIconBoxClassName,
      factIconClassName: factIconClassName ?? this.factIconClassName,
      factDividerClassName: factDividerClassName ?? this.factDividerClassName,
      denyButtonIntent: denyButtonIntent ?? this.denyButtonIntent,
      decisionLayout: decisionLayout ?? this.decisionLayout,
      decisionRowBreakpoint:
          decisionRowBreakpoint ?? this.decisionRowBreakpoint,
      codeFieldClassName: codeFieldClassName ?? this.codeFieldClassName,
      approveColumnsBreakpoint:
          approveColumnsBreakpoint ?? this.approveColumnsBreakpoint,
      approveAside: approveAside ?? this.approveAside,
      approveSideClassName: approveSideClassName ?? this.approveSideClassName,
      approveMainClassName: approveMainClassName ?? this.approveMainClassName,
      showApprovedDetail: showApprovedDetail ?? this.showApprovedDetail,
      approveDoneDetailClassName:
          approveDoneDetailClassName ?? this.approveDoneDetailClassName,
      confirmPromptClassName:
          confirmPromptClassName ?? this.confirmPromptClassName,
    );
  }
}

// ---------------------------------------------------------------------------
// Settings theme
// ---------------------------------------------------------------------------

/// Theme configuration for the settings list: [MSSettingsSection],
/// [MSSettingsRow] and [MSSettingsNavRow].
///
/// Every field is a className with a default. A string replaces its slot
/// whole, so a host sizes per device with variants
/// (`'min-h-14 px-5 tv:min-h-[68px] tv:px-7'`). [MagicStarter.useWindTheme]
/// derives nothing here and keeps a field the host set.
///
/// The row slots apply to [MSSettingsRow] and [MSSettingsNavRow] alike, so one
/// string themes a list that mixes both. The row's focus ring is not here: it
/// is [MagicStarterNavigationTheme.settingsRowFocusClassName]. That ring
/// rounds on the card's default radius (`focus:rounded-lg`), so a host that
/// changes [sectionRadiusClassName] writes the matching `focus:rounded-*` into
/// that string.
///
/// ### Example
/// ```dart
/// MagicStarter.useSettingsTheme(
///   const MagicStarterSettingsTheme(
///     sectionRadiusClassName: 'rounded-lg tv:rounded-xl',
///     sectionCaptionClassName:
///         'text-xs tv:text-lg font-medium uppercase text-fg-muted px-1',
///     sectionFooterClassName: 'text-xs tv:text-lg text-fg-muted px-1',
///     rowSizeClassName: 'min-h-14 px-5 py-3 tv:min-h-[68px] tv:px-7',
///     rowTitleClassName: 'text-base tv:text-2xl font-medium',
///     rowSelectedClassName: 'bg-primary-container',
///   ),
/// );
/// ```
class MagicStarterSettingsTheme {
  /// The corner radius of the grouped card of [MSSettingsSection].
  ///
  /// Defaults to `'rounded-lg'`.
  final String sectionRadiusClassName;

  /// The header caption of [MSSettingsSection]: type, case, colour and inset.
  ///
  /// Defaults to `'text-xs font-medium uppercase tracking-wide text-fg-muted
  /// px-1'`.
  final String sectionCaptionClassName;

  /// The footer of [MSSettingsSection], a sentence about the rows above it:
  /// type, colour and inset.
  ///
  /// Defaults to `'text-xs text-fg-muted px-1'`.
  final String sectionFooterClassName;

  /// The minimum height and padding of a row: the root of [MSSettingsRow] and
  /// [MSSettingsNavRow].
  ///
  /// Defaults to `'min-h-12 px-5 py-4'`.
  final String rowSizeClassName;

  /// The type of a row's title. The tone's colour follows it on
  /// [MSSettingsRow] (`text-fg`, or the host's `text-destructive`), and
  /// [MSSettingsNavRow] adds `text-fg`.
  ///
  /// Defaults to `'text-base font-medium'`.
  final String rowTitleClassName;

  /// The subtitle under a row's title.
  ///
  /// Defaults to `'text-sm text-fg-muted'`.
  final String rowSubtitleClassName;

  /// Added to a row built with `selected: true`, after all of its other
  /// classes (the focus ring's included), so a background here wins over the
  /// row's own and a `focus:` token here wins over the ring's.
  ///
  /// Defaults to `'bg-primary/10 dark:bg-primary/10'`, the tint the active
  /// navigation item takes.
  final String rowSelectedClassName;

  /// The trailing value of [MSSettingsNavRow] ("On", "3 devices").
  ///
  /// Defaults to `'text-sm text-fg-muted'`.
  final String navRowValueClassName;

  /// The gap of an [MSSettingsSection] between its header, its card and its
  /// footer, as a `gap-*`.
  ///
  /// Defaults to `'gap-1.5'`.
  final String sectionGapClassName;

  /// What the footer of an [MSSettingsSection] keeps above itself beyond
  /// [sectionGapClassName], as a `pt-*`.
  ///
  /// Defaults to `'pt-1.5'`, which doubles the header's distance; `'pt-0'`
  /// makes the two equal.
  final String sectionFooterGapClassName;

  /// The tile behind a row's leading icon: size, corner and fill. The size of
  /// the icon itself stays the row's own.
  ///
  /// Defaults to `'grid place-items-center size-10 rounded-lg
  /// bg-surface-container-high'`.
  final String rowIconTileClassName;

  /// The gap between a row's title and its subtitle, as a `gap-*`.
  ///
  /// Defaults to `'gap-0.5'`.
  final String rowTextGapClassName;

  const MagicStarterSettingsTheme({
    this.sectionRadiusClassName = 'rounded-lg',
    this.sectionCaptionClassName =
        'text-xs font-medium uppercase tracking-wide text-fg-muted px-1',
    this.sectionFooterClassName = 'text-xs text-fg-muted px-1',
    this.rowSizeClassName = 'min-h-12 px-5 py-4',
    this.rowTitleClassName = 'text-base font-medium',
    this.rowSubtitleClassName = kSettingsNavRowSubtitleClassName,
    this.rowSelectedClassName = 'bg-primary/10 dark:bg-primary/10',
    this.navRowValueClassName = kSettingsNavRowValueClassName,
    this.sectionGapClassName = 'gap-1.5',
    this.sectionFooterGapClassName = 'pt-1.5',
    this.rowIconTileClassName = kSettingsNavRowIconTileClassName,
    this.rowTextGapClassName = 'gap-0.5',
  });

  /// Returns a copy of this theme with the given fields replaced.
  ///
  /// [MagicStarter.useSettingsTheme] assigns the whole struct, so copy the
  /// active theme to change one field and keep the rest.
  MagicStarterSettingsTheme copyWith({
    String? sectionRadiusClassName,
    String? sectionCaptionClassName,
    String? sectionFooterClassName,
    String? rowSizeClassName,
    String? rowTitleClassName,
    String? rowSubtitleClassName,
    String? rowSelectedClassName,
    String? navRowValueClassName,
    String? sectionGapClassName,
    String? sectionFooterGapClassName,
    String? rowIconTileClassName,
    String? rowTextGapClassName,
  }) {
    return MagicStarterSettingsTheme(
      sectionRadiusClassName:
          sectionRadiusClassName ?? this.sectionRadiusClassName,
      sectionCaptionClassName:
          sectionCaptionClassName ?? this.sectionCaptionClassName,
      sectionFooterClassName:
          sectionFooterClassName ?? this.sectionFooterClassName,
      rowSizeClassName: rowSizeClassName ?? this.rowSizeClassName,
      rowTitleClassName: rowTitleClassName ?? this.rowTitleClassName,
      rowSubtitleClassName: rowSubtitleClassName ?? this.rowSubtitleClassName,
      rowSelectedClassName: rowSelectedClassName ?? this.rowSelectedClassName,
      navRowValueClassName: navRowValueClassName ?? this.navRowValueClassName,
      sectionGapClassName: sectionGapClassName ?? this.sectionGapClassName,
      sectionFooterGapClassName:
          sectionFooterGapClassName ?? this.sectionFooterGapClassName,
      rowIconTileClassName: rowIconTileClassName ?? this.rowIconTileClassName,
      rowTextGapClassName: rowTextGapClassName ?? this.rowTextGapClassName,
    );
  }
}

// ---------------------------------------------------------------------------
// Unified theme wrapper
// ---------------------------------------------------------------------------

/// Unified theme configuration that aggregates all Magic Starter sub-themes.
///
/// Provides a single entry point to configure navigation, modal, form, card,
/// page header, layout, auth, dropdown, button, field, menu, device sign-in, and
/// settings list styling in one place.
/// Each sub-theme defaults to its standard configuration when omitted.
///
/// Use [copyWith] to create a modified copy with only the sub-themes you want
/// to override.
///
/// ### Example
/// ```dart
/// final theme = MagicStarterTheme(
///   form: MagicStarterFormTheme(
///     primaryButtonClassName: 'w-full bg-indigo-600 hover:bg-indigo-700 text-white font-semibold',
///   ),
///   card: MagicStarterCardTheme(
///     borderRadius: 'rounded-xl',
///   ),
/// );
///
/// final updated = theme.copyWith(
///   auth: MagicStarterAuthTheme(titleClassName: 'text-3xl font-black text-white'),
/// );
/// ```
class MagicStarterTheme {
  /// Navigation/sidebar theme tokens.
  ///
  /// Defaults to `const MagicStarterNavigationTheme()`.
  final MagicStarterNavigationTheme navigation;

  /// Modal/dialog theme tokens.
  ///
  /// Defaults to `const MagicStarterModalTheme()`.
  final MagicStarterModalTheme modal;

  /// Form input and button theme tokens.
  ///
  /// Defaults to `const MagicStarterFormTheme()`.
  final MagicStarterFormTheme form;

  /// Card widget theme tokens.
  ///
  /// Defaults to `const MagicStarterCardTheme()`.
  final MagicStarterCardTheme card;

  /// Page header theme tokens.
  ///
  /// Defaults to `const MagicStarterPageHeaderTheme()`.
  final MagicStarterPageHeaderTheme pageHeader;

  /// Layout shell theme tokens.
  ///
  /// Defaults to `const MagicStarterLayoutTheme()`.
  final MagicStarterLayoutTheme layout;

  /// Auth page theme tokens.
  ///
  /// Defaults to `const MagicStarterAuthTheme()`.
  final MagicStarterAuthTheme auth;

  /// Team switcher and user menu panel theme tokens.
  ///
  /// Defaults to `const MagicStarterDropdownTheme()`.
  final MagicStarterDropdownTheme dropdown;

  /// Button shape, size and label type theme tokens.
  ///
  /// Defaults to `const MagicStarterButtonTheme()`.
  final MagicStarterButtonTheme button;

  /// Form control height, type and fill theme tokens.
  ///
  /// Defaults to `const MagicStarterFieldTheme()`.
  final MagicStarterFieldTheme field;

  /// Dropdown menu and select popup theme tokens.
  ///
  /// Defaults to `const MagicStarterMenuTheme()`.
  final MagicStarterMenuTheme menu;

  /// Device-code sign-in screen theme tokens.
  ///
  /// Defaults to `const MagicStarterDeviceTheme()`.
  final MagicStarterDeviceTheme device;

  /// Settings section and row theme tokens.
  ///
  /// Defaults to `const MagicStarterSettingsTheme()`.
  final MagicStarterSettingsTheme settings;

  const MagicStarterTheme({
    this.navigation = const MagicStarterNavigationTheme(),
    this.modal = const MagicStarterModalTheme(),
    this.form = const MagicStarterFormTheme(),
    this.card = const MagicStarterCardTheme(),
    this.pageHeader = const MagicStarterPageHeaderTheme(),
    this.layout = const MagicStarterLayoutTheme(),
    this.auth = const MagicStarterAuthTheme(),
    this.dropdown = const MagicStarterDropdownTheme(),
    this.button = const MagicStarterButtonTheme(),
    this.field = const MagicStarterFieldTheme(),
    this.menu = const MagicStarterMenuTheme(),
    this.device = const MagicStarterDeviceTheme(),
    this.settings = const MagicStarterSettingsTheme(),
  });

  /// Derives a full [MagicStarterTheme] from a [WindThemeData]'s semantic
  /// alias palette, so a consumer aligns all 8 colour-bearing magic_starter
  /// surfaces to their brand in one call instead of building up to 8 sub-theme
  /// structs by hand. The button and field themes keep their defaults here: their
  /// colours are semantic aliases already.
  ///
  /// Every color-bearing className fragment in the sub-theme defaults is
  /// rebuilt from the 17 semantic roles ([MagicStarterTokens.defaultAliases]):
  /// `bg-surface` / `bg-surface-container` / `bg-surface-container-high` for
  /// backgrounds, `text-fg` / `text-fg-muted` / `text-fg-disabled` for text,
  /// `bg-primary` / `text-on-primary` / `text-primary` for the brand action,
  /// `border-color-border` / `border-color-border-subtle` for dividers, and
  /// `bg-destructive` / `text-on-destructive` / `bg-destructive-container` for
  /// danger surfaces. Because each alias carries its own `dark:` pair, no
  /// manual `dark:` palette utility is emitted; the single token re-skins in
  /// both modes.
  ///
  /// The layout theme's `drawerBackground*` and `contentBackground*` pairs are
  /// `wColor` keys rather than classNames, so they are read out of the
  /// `bg-surface` role, the one the sidebar and header use: its light and
  /// `dark:` utilities become a colour name (or `#hex`) and a shade each.
  ///
  /// A role is only emitted as a token when [theme] actually defines it (as an
  /// alias key, or a backing color key in [WindThemeData.colors]); otherwise
  /// the property keeps the shipped default palette pair for that role so a
  /// partially-configured theme never produces a silent no-op (invisible)
  /// surface. Pair this factory with a full alias map (e.g.
  /// [MagicStarterTokens.defaultAliases] or a `design:sync`-generated map) to
  /// re-skin every surface.
  ///
  /// ### Example
  /// ```dart
  /// MagicStarter.useWindTheme(
  ///   WindThemeData(
  ///     colors: {'primary': myBrandColor},
  ///     aliases: MagicStarterTokens.defaultAliases,
  ///   ),
  /// );
  /// ```
  factory MagicStarterTheme.fromWind(WindThemeData theme) {
    // Resolve each semantic role once so the sub-theme builders below read as a
    // flat mapping from role to token/fallback rather than repeated lookups.
    final surface = MagicStarterTokens.role(theme, 'bg-surface');
    final surfaceContainer = MagicStarterTokens.role(
      theme,
      'bg-surface-container',
    );
    final surfaceContainerHigh = MagicStarterTokens.role(
      theme,
      'bg-surface-container-high',
    );
    final fg = MagicStarterTokens.role(theme, 'text-fg');
    final fgMuted = MagicStarterTokens.role(theme, 'text-fg-muted');
    final fgDisabled = MagicStarterTokens.role(theme, 'text-fg-disabled');
    final bgPrimary = MagicStarterTokens.role(theme, 'bg-primary');
    final textPrimary = MagicStarterTokens.role(theme, 'text-primary');
    final onPrimary = MagicStarterTokens.role(theme, 'text-on-primary');
    final border = MagicStarterTokens.role(theme, 'border-color-border');
    final borderSubtle = MagicStarterTokens.role(
      theme,
      'border-color-border-subtle',
    );
    final bgDestructive = MagicStarterTokens.role(theme, 'bg-destructive');
    final onDestructive = MagicStarterTokens.role(theme, 'text-on-destructive');
    final destructiveContainer = MagicStarterTokens.role(
      theme,
      'bg-destructive-container',
    );
    final textDestructive = MagicStarterTokens.role(theme, 'text-destructive');
    final bgWarning = MagicStarterTokens.role(theme, 'bg-warning');

    // The roles a field hovers to, scoped once. A role the theme does not
    // define is a palette PAIR, and `hover:` written in front of it would reach
    // only the first token, leaving the dark half applied at rest.
    final hoverSurfaceContainer = _withVariant('hover', surfaceContainer);
    final hoverSurfaceContainerHigh = _withVariant(
      'hover',
      surfaceContainerHigh,
    );
    final hoverFg = _withVariant('hover', fg);

    // The drawer and the content area take `wColor` keys rather than a
    // className, so the surface role is read down to a colour name and shade
    // per brightness. Surface, because the sidebar and the header above are,
    // and the drawer is the sidebar's phone form while every page paints
    // `bg-surface` over the content area. A half that does not resolve keeps
    // the shipped key, as an undefined role keeps its shipped pair.
    const stockLayout = MagicStarterLayoutTheme();
    final (light: surfaceLight, dark: surfaceDark) = _surfaceColorKeys(theme);

    return MagicStarterTheme(
      navigation: MagicStarterNavigationTheme(
        activeItemClassName:
            'active:$textPrimary active:bg-primary/10 dark:active:bg-primary/10',
        hoverItemClassName: hoverSurfaceContainerHigh,
        brandClassName: 'text-lg font-bold $textPrimary',
        bottomNavActiveClassName: 'active:$textPrimary',
        avatarClassName: 'bg-primary/10 dark:bg-primary/10',
        avatarTextClassName: 'text-sm font-bold $textPrimary',
        dropdownAvatarClassName: 'bg-gradient-to-tr from-primary to-gray-200',
        dropdownAvatarTextClassName: 'text-sm font-bold $onPrimary',
      ),
      modal: MagicStarterModalTheme(
        containerClassName: '$surfaceContainer rounded-2xl',
        titleClassName: 'text-xl font-semibold $fg mb-2',
        descriptionClassName: 'text-sm $fgMuted',
        footerClassName: 'px-6 py-4 $surfaceContainerHigh',
        primaryButtonClassName:
            'px-4 py-2 rounded-lg $bgPrimary hover:bg-primary/80 $onPrimary text-sm font-medium',
        secondaryButtonClassName:
            'px-4 py-2 rounded-lg $surfaceContainer border $border $hoverSurfaceContainerHigh $fg text-sm font-medium',
        dangerButtonClassName:
            'px-4 py-2 rounded-lg $bgDestructive $onDestructive text-sm font-medium',
        warningButtonClassName:
            'px-4 py-2 rounded-lg $bgWarning text-white text-sm font-medium',
        errorClassName: 'text-sm $textDestructive',
        inputClassName:
            'w-full px-3 py-3 rounded-lg $surfaceContainerHigh border $border $fg focus:border-primary',
      ),
      form: MagicStarterFormTheme(
        inputClassName:
            'w-full px-3 py-3 rounded-lg $surfaceContainerHigh border $border $fg focus:border-primary error:border-red-500',
        labelClassName: 'text-sm font-medium $fg mb-1',
        errorClassName: 'text-sm $textDestructive',
        placeholderClassName: fgDisabled,
        primaryButtonClassName:
            'w-full $bgPrimary hover:bg-primary/80 $onPrimary font-semibold',
        secondaryButtonClassName:
            'w-full bg-transparent $fgMuted $hoverSurfaceContainer hover:opacity-90',
        linkClassName: 'text-sm font-medium $textPrimary',
        checkboxLabelClassName: '$fgMuted $hoverFg ml-1',
      ),
      card: MagicStarterCardTheme(
        surfaceClassName: '$surface border $border',
        insetClassName: '$surfaceContainer border $border',
        elevatedClassName: '$surface shadow-md',
        titleClassName: 'text-lg font-semibold $fg',
      ),
      pageHeader: MagicStarterPageHeaderTheme(
        containerClassName:
            'w-full flex flex-col sm:flex-row items-start sm:items-center sm:justify-between gap-4 p-2 lg:p-4 border-b $border',
        containerInlineClassName:
            'w-full flex flex-row items-center justify-between gap-4 p-2 lg:p-4 border-b $border',
        titleClassName: 'text-2xl font-bold $fg line-clamp-2',
        subtitleClassName: 'text-sm $fgMuted',
        backControlClassName:
            'flex items-center justify-center size-9 text-2xl $fgMuted $hoverFg',
        largeTitleClassName: 'text-4xl lg:text-3xl font-bold $fg line-clamp-2',
        // A semantic token carries no opacity step, so the bar is opaque here;
        // a host after glass themes it with its own translucent fill.
        compactBarClassName: 'px-2 $surfaceContainer border-b $border',
        compactBarOpaqueClassName: 'px-2 $surfaceContainer border-b $border',
        compactTitleClassName: 'text-base font-semibold $fg truncate',
      ),
      layout: MagicStarterLayoutTheme(
        sidebarClassName: 'h-full flex flex-col $surface border-r $border',
        headerClassName:
            'h-16 px-4 $surface border-b $border flex items-center justify-between',
        brandBarClassName:
            'h-14 px-5 flex items-center justify-between border-b $borderSubtle',
        contentBackgroundLightColor:
            surfaceLight?.$1 ?? stockLayout.contentBackgroundLightColor,
        contentBackgroundLightShade:
            surfaceLight?.$2 ?? stockLayout.contentBackgroundLightShade,
        contentBackgroundDarkColor:
            surfaceDark?.$1 ?? stockLayout.contentBackgroundDarkColor,
        contentBackgroundDarkShade:
            surfaceDark?.$2 ?? stockLayout.contentBackgroundDarkShade,
        drawerBackgroundLightColor:
            surfaceLight?.$1 ?? stockLayout.drawerBackgroundLightColor,
        drawerBackgroundLightShade:
            surfaceLight?.$2 ?? stockLayout.drawerBackgroundLightShade,
        drawerBackgroundDarkColor:
            surfaceDark?.$1 ?? stockLayout.drawerBackgroundDarkColor,
        drawerBackgroundDarkShade:
            surfaceDark?.$2 ?? stockLayout.drawerBackgroundDarkShade,
      ),
      auth: MagicStarterAuthTheme(
        cardClassName:
            'rounded-2xl $surfaceContainer border $border p-4 lg:p-8 flex flex-col items-center',
        titleClassName: 'text-2xl font-bold $fg text-center',
        subtitleClassName: 'text-sm $fgMuted text-center',
        errorBannerClassName:
            'p-3 rounded-xl $destructiveContainer border border-red-200 dark:border-red-800 $textDestructive text-sm text-center',
        themeToggleClassName:
            'p-2 rounded-lg duration-150 bg-transparent $hoverSurfaceContainerHigh flex items-center justify-center',
        themeToggleIconClassName: 'text-2xl $fgMuted',
        socialDividerTextClassName: 'text-sm $fgMuted',
        guestButtonClassName:
            'w-full bg-transparent $fgMuted $hoverSurfaceContainer hover:opacity-90',
        registrationLinkClassName: 'text-sm $fgMuted',
        registrationLinkTextClassName: 'text-sm font-semibold $textPrimary',
        sentEmailClassName: 'text-base font-semibold $fg text-center',
        sentNoteClassName: 'text-sm $fgMuted text-center',
        sentHintClassName: 'text-xs $fgMuted text-center',
      ),
      dropdown: MagicStarterDropdownTheme(
        panelClassName: '$surfaceContainer border $border',
        dividerClassName: border,
        itemClassName: hoverSurfaceContainerHigh,
        // The page tone, not `surfaceContainerHigh`: the hovered row is
        // `surfaceContainerHigh`, and a tile with that fill vanishes into it.
        tileClassName: surface,
        textClassName: fg,
        mutedTextClassName: fgMuted,
        dangerTextClassName: _withVariant('danger', textDestructive),
        dangerTileClassName: _withVariant('danger', destructiveContainer),
      ),
    );
  }

  /// A background utility as Wind's background parser reads it: a palette
  /// name with an optional shade, or an arbitrary hex.
  static final RegExp _backgroundToken = RegExp(
    r'^bg-(?:(?<color>[a-zA-Z0-9]+)-?(?<shade>[0-9]{0,3})'
    r'|\[(?<hex>#(?:[0-9a-fA-F]{3}|[0-9a-fA-F]{4}|[0-9a-fA-F]{6}'
    r'|[0-9a-fA-F]{8}))\])$',
  );

  /// The `wColor` key (colour name or `#hex`, and shade) of the `bg-surface`
  /// role in each brightness, or null for a half [theme] cannot resolve.
  ///
  /// Both halves are null unless [theme] defines the role, the same condition
  /// [MagicStarterTokens.role] emits the bare token under. A role without a
  /// `dark:` utility paints its light one in dark mode too, so that half
  /// answers for both.
  static ({(String, int)? light, (String, int)? dark}) _surfaceColorKeys(
    WindThemeData theme,
  ) {
    const role = 'bg-surface';
    if (MagicStarterTokens.role(theme, role) != role) {
      return (light: null, dark: null);
    }

    // A backing colour defines the role without an alias: the bare token is
    // then the utility. Wind paints the last background of a brightness, so
    // the last one is read.
    final tokens = (theme.aliases[role] ?? role).split(RegExp(r'\s+'));
    final String? light = tokens
        .where((token) => token.startsWith('bg-'))
        .lastOrNull;
    final String? dark =
        tokens
            .where((token) => token.startsWith('dark:bg-'))
            .map((token) => token.substring('dark:'.length))
            .lastOrNull ??
        light;

    return (light: _colorKey(theme, light), dark: _colorKey(theme, dark));
  }

  /// The `wColor` key [token] paints, or null when it is not a plain
  /// background utility (an opacity step, a nested alias) or names a colour
  /// [theme] does not carry, either of which `wColor` resolves to nothing.
  static (String, int)? _colorKey(WindThemeData theme, String? token) {
    final RegExpMatch? match = token == null
        ? null
        : _backgroundToken.firstMatch(token);
    if (match == null) return null;

    final String? hex = match.namedGroup('hex');
    if (hex != null) return (hex, 500);

    final String color = match.namedGroup('color')!;
    final String shade = match.namedGroup('shade')!;
    final int shadeValue = shade.isEmpty ? 500 : int.parse(shade);

    return theme.getColor(color, shadeValue) == null
        ? null
        : (color, shadeValue);
  }

  /// Scopes every utility in [role] to [variant].
  ///
  /// A role the theme does not define resolves to a palette PAIR
  /// (`bg-gray-100 dark:bg-gray-800`), and a variant written in front of the
  /// pair reaches only its first token, leaving the dark half applied at rest.
  /// Wind reads prefixes in any order, so `hover:dark:bg-gray-800` is valid.
  static String _withVariant(String variant, String role) {
    return role
        .split(RegExp(r'\s+'))
        .where((token) => token.isNotEmpty)
        .map((token) => '$variant:$token')
        .join(' ');
  }

  /// Returns a copy of this theme with the given sub-themes replaced.
  MagicStarterTheme copyWith({
    MagicStarterNavigationTheme? navigation,
    MagicStarterModalTheme? modal,
    MagicStarterFormTheme? form,
    MagicStarterCardTheme? card,
    MagicStarterPageHeaderTheme? pageHeader,
    MagicStarterLayoutTheme? layout,
    MagicStarterAuthTheme? auth,
    MagicStarterDropdownTheme? dropdown,
    MagicStarterButtonTheme? button,
    MagicStarterFieldTheme? field,
    MagicStarterMenuTheme? menu,
    MagicStarterDeviceTheme? device,
    MagicStarterSettingsTheme? settings,
  }) {
    return MagicStarterTheme(
      navigation: navigation ?? this.navigation,
      modal: modal ?? this.modal,
      form: form ?? this.form,
      card: card ?? this.card,
      pageHeader: pageHeader ?? this.pageHeader,
      layout: layout ?? this.layout,
      auth: auth ?? this.auth,
      dropdown: dropdown ?? this.dropdown,
      button: button ?? this.button,
      field: field ?? this.field,
      menu: menu ?? this.menu,
      device: device ?? this.device,
      settings: settings ?? this.settings,
    );
  }
}
