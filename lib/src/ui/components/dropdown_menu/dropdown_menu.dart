import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../../../facades/magic_starter.dart';
import '../../theme/magic_starter_tokens.dart';
import 'dropdown_menu.recipe.dart';

/// A single item entry for [MSDropdownMenu].
@immutable
class MSDropdownMenuItem {
  /// The display label for this menu item.
  final String label;

  /// Optional callback invoked when the item is tapped.
  final VoidCallback? onTap;

  /// When `true`, the item is rendered in a muted style and cannot be tapped.
  final bool disabled;

  /// Optional leading icon or widget rendered before the label.
  ///
  /// A panel without a `w-*` or `max-w-*` class measures its rows, and a
  /// [LayoutBuilder] cannot be measured: a leading built on one, or on a Wind
  /// `grid`, needs a fixed width and height around it.
  final Widget? leading;

  /// Optional caller className appended after the item recipe output.
  ///
  /// A percentage padding (`p-[5%]`) needs a panel with a `w-*` class.
  final String? className;

  /// Creates a [MSDropdownMenuItem].
  const MSDropdownMenuItem({
    required this.label,
    this.onTap,
    this.disabled = false,
    this.leading,
    this.className,
  });
}

/// A reusable dropdown-menu component that composes on [WPopover].
///
/// The trigger [child] opens a popover panel containing the provided [items].
/// Each item can carry an [onTap] callback, a disabled flag, and an optional
/// leading widget.
///
/// **WPopover dismiss race note**: the `_suppressNextTapOutside` guard in
/// [WPopover] handles the real-click dismiss race (wind/w_popover.dart
/// lines 231-240). The menu uses `enableTriggerOnTap: true` (WPopover's
/// default) so tapping the trigger reliably toggles the panel; the same-frame
/// outside-tap dismiss is suppressed internally by WPopover and does not need
/// any workaround here.
///
/// ### Example
/// ```dart
/// MSDropdownMenu(
///   child: const WText('Options'),
///   items: [
///     MSDropdownMenuItem(label: 'Edit', onTap: controller.edit),
///     MSDropdownMenuItem(label: 'Delete', onTap: controller.delete),
///   ],
/// )
/// ```
@immutable
class MSDropdownMenu extends StatelessWidget {
  /// The trigger widget that opens/closes the menu.
  final Widget child;

  /// The menu items to display in the popover panel.
  final List<MSDropdownMenuItem> items;

  /// Optional caller className appended after the panel recipe output.
  ///
  /// Set a width with `w-*`: Wind drops `min-w-*` on a box that clips its
  /// overflow, as the panel does.
  final String? className;

  /// Popover alignment relative to the trigger.
  /// Defaults to [PopoverAlignment.bottomLeft].
  final PopoverAlignment alignment;

  /// Creates a [MSDropdownMenu].
  const MSDropdownMenu({
    super.key,
    required this.child,
    required this.items,
    this.className,
    this.alignment = PopoverAlignment.bottomLeft,
  });

  @override
  Widget build(BuildContext context) {
    // 1. Resolve panel className from the recipe; the host's menu theme and
    //    then the caller className append, so each refines what comes before it.
    final panelClassName = dropdownMenuPanelRecipe(
      className: <String>[
        MagicStarter.menuTheme.panelClassName,
        ?className,
      ].join(' '),
    );

    // 2. Build WPopover with the trigger and item list as content.
    return WPopover(
      alignment: alignment,
      className: panelClassName,
      enableTriggerOnTap: true,
      triggerBuilder: (_, _, _) => child,
      contentBuilder: _buildItems,
    );
  }

  Widget _buildItems(BuildContext context, VoidCallback close) {
    final ringClassName = MagicStarterTokens.focusRing(
      context,
      fill: 'bg-primary',
    );

    // A column stretches its rows to the width it is offered, which in an
    // unpinned panel is the whole window. Wind has no shrink-to-fit class, so
    // the native widget offers the widest row instead. The minimum sits here
    // because Wind drops `min-w-*` on the panel, which clips its overflow.
    return IntrinsicWidth(
      child: WDiv(
        className: 'flex flex-col min-w-40',
        children: [
          for (final item in items) _buildItem(item, close, ringClassName),
        ],
      ),
    );
  }

  Widget _buildItem(
    MSDropdownMenuItem item,
    VoidCallback close,
    String ringClassName,
  ) {
    // 3. Disabled items: muted style, no tap handler.
    if (item.disabled) {
      return WDiv(
        className: dropdownMenuItemDisabledRecipe(
          className: <String>[
            MagicStarter.menuTheme.itemClassName,
            ?item.className,
          ].join(' '),
        ),
        children: _itemChildren(item),
      );
    }

    // 4. Active items: WAnchor for interactivity.
    return WAnchor(
      onTap: () {
        item.onTap?.call();
        close();
      },
      child: WDiv(
        // Ahead of the item's className, so a ring named there still wins.
        className: dropdownMenuItemRecipe(
          className: <String>[
            ringClassName,
            MagicStarter.menuTheme.itemClassName,
            ?item.className,
          ].join(' '),
        ),
        children: _itemChildren(item),
      ),
    );
  }

  /// The leading widget and the label of one row.
  ///
  /// The label is `flex-initial` (a loose `Flexible`): in a panel with a
  /// pinned width it wraps instead of overflowing the row, and in an unpinned
  /// panel the row still sizes to its content.
  List<Widget> _itemChildren(MSDropdownMenuItem item) {
    return [
      if (item.leading != null) item.leading!,
      WText(item.label, className: 'flex-initial'),
    ];
  }
}
