import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart' show WDiv;

import '../../../configuration/magic_starter_theme.dart';
import '../../../facades/magic_starter.dart';
import '../../theme/magic_starter_breakpoints.dart';
import '../dialog/dialog.dart';
import '../dialog/modal_presenter.dart';
import 'bottom_sheet_panel.dart';
import 'expandable_sheet.dart';
import 'sheet_header_bar.dart';

/// A reusable bottom-sheet component with Wind UI chrome driven by
/// `MagicStarter.manager.modalTheme` tokens.
///
/// Provides an optional header (title + description), a body (scrolled by the
/// sheet unless [scrollable] is false), and an optional sticky footer. The
/// bottom sheet slides up from the screen edge with a rounded top radius.
///
/// All classNames are read from the modal theme at build time; override via
/// `MagicStarter.useModalTheme()` before the first bottom sheet is shown.
///
/// ### Adaptive presentation
///
/// A sheet rises from the bottom edge of a phone; on a desktop window that
/// edge is a long way from the pointer. Pass `dialogBreakpoint` to [show] and,
/// from that Wind breakpoint up, the same call presents an [MSDialog] with the
/// same title, description, body, footer and [scrollable] contract instead.
/// With `MagicStarterModalTheme.presentation` set to
/// [MagicStarterModalPresentation.sheet] the argument is ignored: the app has
/// chosen a sheet at every width. With
/// [MagicStarterModalPresentation.adaptive] it is ignored too, and every call
/// swaps to the dialog from `MagicStarterModalTheme.dialogBreakpoint`, so one
/// theme setting serves the starter's own modals and the app's sheets alike.
///
/// ### Example
/// ```dart
/// await MSBottomSheet.show(
///   context,
///   title: 'Select action',
///   body: Column(children: [...]),
///   dialogBreakpoint: 'lg', // a dialog from 1024 px, a sheet below
/// );
/// ```
@immutable
class MSBottomSheet extends StatelessWidget {
  /// Optional heading rendered at the top of the sheet.
  final String? title;

  /// Optional sub-heading rendered below [title].
  final String? description;

  /// A control at the start of the header, such as a round close button.
  ///
  /// With it or [trailing] the header is a row: the [title] on one line,
  /// centred on the sheet's full width whatever the controls' widths, and the
  /// [description] centred under it. Each control takes its own size, up to
  /// half the row. The sheet sits on the root navigator, so one that pops it
  /// takes its context from a `Builder`, not from the opener.
  final Widget? leading;

  /// A control at the end of the header, such as a round or text button; see
  /// [leading].
  final Widget? trailing;

  /// Content widget rendered in the body area.
  final Widget body;

  /// Whether the sheet scrolls [body] for it (the default).
  ///
  /// Pass `false` for a body that owns its scrolling, such as a fixed summary
  /// above a paged list: the body then gets the sheet's bounded height to lay
  /// out in (an `Expanded` list fills what is left), and the sheet adds no
  /// scroll view of its own, so there is one scrollbar rather than one inside
  /// another. Such a body must fit, or scroll, within that height itself.
  final bool scrollable;

  /// Optional builder for the sticky footer; receives the sheet's own
  /// [BuildContext].
  final Widget Function(BuildContext sheetContext)? footerBuilder;

  /// Whether [show] presents this sheet at two heights. Private: the frame
  /// needs the route [show] pushes, so an inline sheet or an overlay route's
  /// cannot ask for it.
  final bool _expandable;

  /// The guard an expandable sheet reads for its own drag.
  final ValueListenable<bool>? _canDismiss;

  /// Creates a [MSBottomSheet].
  const MSBottomSheet({
    super.key,
    this.title,
    this.description,
    this.leading,
    this.trailing,
    required this.body,
    this.footerBuilder,
    this.scrollable = true,
  }) : _expandable = false,
       _canDismiss = null;

  const MSBottomSheet._presented({
    required this.title,
    required this.description,
    required this.leading,
    required this.trailing,
    required this.body,
    required this.footerBuilder,
    required this.scrollable,
    required this._expandable,
    required this._canDismiss,
  });

  /// The controller of the expandable sheet around [context], for a body shown
  /// with `scrollable: false` whose own vertical scroll view should share the
  /// sheet's drag: up grows the sheet before the view scrolls, and a pull down
  /// at its top shrinks it.
  ///
  /// Null outside such a sheet, in a sheet that is not expandable or draws its
  /// own scroll view, and in the dialog that stands in for a sheet, so the
  /// result can be passed straight to a scroll view's `controller`. [context]
  /// has to be below the sheet: the opener's is not, so ask from a widget of
  /// the body, such as a `Builder`:
  ///
  /// ```dart
  /// body: Builder(
  ///   builder: (context) => SingleChildScrollView(
  ///     controller: MSBottomSheet.scrollControllerOf(context),
  ///     child: filters,
  ///   ),
  /// ),
  /// ```
  ///
  /// The view given it always accepts a drag, whatever its `physics`: to lock
  /// the view, leave the controller out.
  ///
  /// Give it to one scroll view at a time. The sheet owns it, so do not dispose
  /// it. A horizontal view given it keeps its own drags, and so does a
  /// `reverse: true` one (a chat, a log): it scrolls on its own and the handle
  /// still drags the sheet. A sheet with room for one height only (a phone in
  /// landscape) still answers it: there a pull down at the top closes the
  /// sheet, unless `canDismiss` refuses.
  static ScrollController? scrollControllerOf(BuildContext context) =>
      ExpandableSheet.scrollControllerOf(context);

  /// Opens the bottom sheet and resolves when it is dismissed.
  ///
  /// With [dialogBreakpoint] set (a Wind breakpoint name such as `'lg'`), a
  /// screen at least that wide gets an [MSDialog] instead, built from the same
  /// arguments; [footerBuilder] then receives the dialog's context, so a
  /// `Navigator.pop` in it closes whichever was shown. The width is read once,
  /// when the call is made. Null (the default) always presents a sheet, and so
  /// does a modal theme whose `presentation` is
  /// [MagicStarterModalPresentation.sheet], which ignores [dialogBreakpoint].
  /// A theme whose `presentation` is [MagicStarterModalPresentation.adaptive]
  /// ignores it as well and swaps at its own `dialogBreakpoint`.
  ///
  /// [canDismiss] holds the sheet open for a body with unsaved input: while
  /// its value is false a drag down is off (the handle stays drawn), and a
  /// scrim tap or its semantics dismiss, Back and Escape leave the sheet open
  /// and call [onDismissBlocked], where the caller can ask the person whether
  /// to discard (the sheet draws no such question). The value is read when
  /// the gesture lands, so a field that turns dirty after the sheet opened
  /// holds the next gesture. The dialog [dialogBreakpoint] presents is held
  /// the same way, barrier tap included.
  ///
  /// [onDismissBlocked] receives the sheet's own context. The sheet sits on
  /// the root navigator, so close it with `Navigator.of(sheetContext).pop()`
  /// once the person confirms the discard: a `pop` skips the guard, so it
  /// need not be flipped first, while a `maybePop` stays refused. The opener's
  /// context would pop the wrong navigator. A `Navigator.pop` from
  /// [footerBuilder] closes either too. Null [canDismiss] (the default) lets
  /// every gesture close it.
  ///
  /// [expandable] opens the sheet at half of the usable height (the screen
  /// less the top safe area, less the larger of the keyboard and the bottom
  /// safe area) whatever its content's height, and lets a drag up on the
  /// handle, the header or the body take it to all of it. It rests at those
  /// two heights only: a release settles on the nearer one and a fling goes
  /// the way it was thrown. A drag down from full stops at half; from half it
  /// closes the sheet as on any other, unless [canDismiss] refuses, which
  /// still lets a drag move it between the two. A [scrollable] body grows the
  /// sheet before it scrolls and shrinks it when pulled down at its top. A
  /// body that owns its scrolling keeps its own drags and is laid out in the
  /// current height, so what it does not scroll has to fit half of a small
  /// phone. A vertical scroll view in it shares the sheet's drag the way a
  /// [scrollable] body does when it is given [scrollControllerOf]. The handle
  /// is a button that toggles the heights, named by
  /// `magic_starter.sheet.handle`.
  /// When the keyboard opens for a field in the sheet, the sheet grows to full
  /// so the field stays in view, and stays there. The snap is immediate under
  /// the platform's reduced motion setting. A call presented as a dialog
  /// ignores [expandable].
  ///
  /// Throws a [StateError] when [dialogBreakpoint] names a breakpoint the Wind
  /// theme does not carry, rather than silently never presenting a dialog.
  static Future<T?> show<T>(
    BuildContext context, {
    String? title,
    String? description,
    Widget? leading,
    Widget? trailing,
    required Widget body,
    Widget Function(BuildContext sheetContext)? footerBuilder,
    bool scrollable = true,
    bool expandable = false,
    String? dialogBreakpoint,
    ValueListenable<bool>? canDismiss,
    void Function(BuildContext sheetContext)? onDismissBlocked,
  }) {
    // 1. A `dialog` theme leaves the swap to the argument; `sheet` and
    //    `adaptive` have chosen for the whole app, so the argument is ignored.
    final String? breakpoint = dialogBreakpoint;
    final bool asDialog =
        MagicStarter.manager.modalTheme.presentation ==
            MagicStarterModalPresentation.dialog
        ? breakpoint != null &&
              MagicStarterBreakpoints.isAtLeast(
                context,
                breakpoint,
                setting: 'MSBottomSheet.show(dialogBreakpoint:)',
              )
        : ModalPresenter.presentsDialog(context);

    if (asDialog) {
      // 2. What `MSDialog.show` does, with the guard it does not take; the
      //    presenter reaches the same answer, so it shows a dialog.
      return ModalPresenter.show<T>(
        context,
        canDismiss: canDismiss,
        onDismissBlocked: onDismissBlocked,
        builder: (_) => _asDialog(
          title: title,
          description: description,
          leading: leading,
          trailing: trailing,
          body: body,
          footerBuilder: footerBuilder,
          scrollable: scrollable,
        ),
      );
    }

    return ModalPresenter.showSheet<T>(
      context,
      expandable: expandable,
      canDismiss: canDismiss,
      onDismissBlocked: onDismissBlocked,
      builder: (_) => MSBottomSheet._presented(
        title: title,
        description: description,
        leading: leading,
        trailing: trailing,
        body: body,
        footerBuilder: footerBuilder,
        scrollable: scrollable,
        expandable: expandable,
        canDismiss: canDismiss,
      ),
    );
  }

  /// The same content as a dialog.
  ///
  /// With no title or description the body is the top of the card, where the
  /// sheet had its drag handle: a page's own header would sit flush against the
  /// edge, so it takes the theme's headless padding. `MSDialog` has no slot for
  /// [leading] and [trailing], so with either the header row is drawn at the
  /// top of the body, where it scrolls with a [scrollable] one.
  static MSDialog _asDialog({
    required String? title,
    required String? description,
    required Widget? leading,
    required Widget? trailing,
    required Widget body,
    required Widget Function(BuildContext dialogContext)? footerBuilder,
    required bool scrollable,
  }) {
    final MagicStarterModalTheme theme = MagicStarter.manager.modalTheme;
    final bool hasControls = leading != null || trailing != null;
    Widget content = body;

    if (hasControls) {
      content = WDiv(
        className: theme.headlessBodyClassName,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            WDiv(
              className: 'pb-4',
              child: SheetHeaderBar(
                title: title,
                description: description,
                leading: leading,
                trailing: trailing,
                theme: theme,
              ),
            ),
            if (scrollable) body else Flexible(child: body),
          ],
        ),
      );
    } else if (title == null && description == null) {
      content = WDiv(className: theme.headlessBodyClassName, child: body);
    }

    return MSDialog(
      title: hasControls ? null : title,
      description: hasControls ? null : description,
      body: content,
      footerBuilder: footerBuilder,
      scrollable: scrollable,
    );
  }

  @override
  Widget build(BuildContext context) {
    // An overlay route builds its page's sheet itself, so the route decides
    // how it is framed: in a dialog route the same title, body and footer
    // draw as the dialog shell (what `MSDialog` does in a sheet route, the
    // other way round). Anywhere else, the sheet panel.
    if (ModalRoute.of(context) is RawDialogRoute) {
      return _asDialog(
        title: title,
        description: description,
        leading: leading,
        trailing: trailing,
        body: body,
        footerBuilder: footerBuilder,
        scrollable: scrollable,
      );
    }

    const Key footerKey = Key('bottom_sheet_footer');

    if (_expandable) {
      return ExpandableSheet(
        title: title,
        description: description,
        leading: leading,
        trailing: trailing,
        body: body,
        footerBuilder: footerBuilder,
        scrollable: scrollable,
        footerKey: footerKey,
        canDismiss: _canDismiss,
      );
    }

    return MSBottomSheetPanel(
      title: title,
      description: description,
      leading: leading,
      trailing: trailing,
      body: body,
      footerBuilder: footerBuilder,
      scrollable: scrollable,
      footerKey: footerKey,
    );
  }
}
