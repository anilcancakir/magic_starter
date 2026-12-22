import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../../theme/magic_starter_breakpoints.dart';
import 'master_detail.recipe.dart';

/// **A list and its selected item, side by side from a breakpoint up.**
///
/// From [breakpoint] (`lg`, 1024 px, by default) the [master] list sits in a
/// fixed column with the [detail] beside it. Below it there is room for one
/// of them, so the widget renders [detail] when there is one and [master]
/// otherwise, which is push navigation when the selection lives in the route:
///
/// | Route | From `lg` | Below `lg` |
/// |---|---|---|
/// | `/stock` | list, [placeholder] | list |
/// | `/stock/42` | list, item 42 | item 42, back returns to `/stock` |
///
/// So a list row navigates (`MagicRoute.to('/stock/42')`) at every width and
/// the page builds this widget with the item it was routed to. Selection,
/// highlighting and loading stay with the page; this widget only lays out.
///
/// It owns no page geometry: it goes inside the page container, as a child of
/// `MSPageScaffold` (or `MSPageContainer`). A page that changes more than the
/// body between the two layouts (the title, a back control the split view
/// does not need) asks [isSplit] with the same breakpoint.
///
/// ### Scroll
///
/// By default it adds no scroll: inside a page scroll (the scaffold's default)
/// both columns scroll with the page, and a pane may be a scroll view itself
/// (a `ListView` list) where the height is bounded.
///
/// With [scrollPanes] each column scrolls on its own and fills the height it
/// is given, as `MSPageScaffold(scrollable: false)` bounds it for its last
/// section: a list row brought into focus scrolls the list, not the detail.
/// Below the breakpoint the one column shown scrolls itself there, and
/// switching between the list and the detail starts at the top, as a pushed
/// page would.
///
/// Side by side, the list then keeps its offset when the selection changes and
/// the detail opens at its top, as Mail and the macOS Settings do. The widget
/// tells one item from the next by the [detail]'s own `key`, so key the detail
/// per item (`ProductDetail(key: ValueKey(productId), ...)`). A detail that
/// carries no key is one item to it, so it keeps its offset while it only
/// rebuilds.
///
/// ### Example: both columns scroll with the page
/// ```dart
/// MSPageScaffold(
///   title: 'Stock',
///   children: [
///     MSMasterDetail(
///       master: StockList(selectedId: productId),
///       detail: productId == null ? null : ProductDetail(id: productId),
///       placeholder: const MSEmptyState(title: 'Pick a product'),
///     ),
///   ],
/// )
/// ```
///
/// ### Example: each column scrolls on its own beside the other
/// ```dart
/// MSPageScaffold(
///   title: 'Stock',
///   // One page scroll on a phone, as above.
///   scrollable: !MSMasterDetail.isSplit(context),
///   children: [
///     MSMasterDetail(
///       scrollPanes: true,
///       master: StockList(selectedId: productId),
///       detail: productId == null
///           ? null
///           : ProductDetail(key: ValueKey(productId), id: productId),
///     ),
///   ],
/// )
/// ```
@immutable
class MSMasterDetail extends StatelessWidget {
  /// The list. Rendered in the list column from [breakpoint] up, and alone
  /// below it while there is no [detail].
  final Widget master;

  /// The selected item, or null when nothing is selected.
  ///
  /// Below [breakpoint] a non-null detail replaces the list.
  ///
  /// With [scrollPanes], side by side, the detail's `key` names the item: a
  /// new key opens the detail column at its top, the same key keeps its
  /// offset, and no key counts as one item.
  final Widget? detail;

  /// What the detail column shows from [breakpoint] up while [detail] is null.
  ///
  /// Null leaves the column empty. Never shown below the breakpoint, where the
  /// list is on screen instead.
  final Widget? placeholder;

  /// The Wind breakpoint name from which both columns show. Defaults to `'lg'`,
  /// the shell's own `navigationBreakpoint` default, so the split starts where
  /// the sidebar does.
  final String breakpoint;

  /// Whether each pane gets its own scroll when the height is bounded.
  ///
  /// False, the default, adds no scroll, so a pane may bring its own. True
  /// needs panes that are not scroll views themselves: one inside the pane's
  /// scroll has no bounded height and throws. In an unbounded height, a page
  /// scroll, true adds no scroll either. True measures the height with a
  /// [LayoutBuilder], which cannot sit under an `IntrinsicHeight`.
  final bool scrollPanes;

  /// Extra className for the split row, appended after the recipe.
  final String? className;

  /// Extra className for the list column, appended after the recipe's `w-96`
  /// (a `w-80` here makes the column narrower).
  final String? masterClassName;

  /// Extra className for the detail column, appended after the recipe.
  final String? detailClassName;

  /// Creates a [MSMasterDetail].
  const MSMasterDetail({
    super.key,
    required this.master,
    this.detail,
    this.placeholder,
    this.breakpoint = 'lg',
    this.scrollPanes = false,
    this.className,
    this.masterClassName,
    this.detailClassName,
  });

  /// Whether the screen is wide enough for both columns at [breakpoint].
  ///
  /// The same answer the widget acts on, for a page that also changes its
  /// header between the two layouts.
  ///
  /// Throws a [StateError] when the Wind theme carries no [breakpoint], since
  /// an unknown name would otherwise collapse the layout at every width.
  static bool isSplit(BuildContext context, {String breakpoint = 'lg'}) {
    return MagicStarterBreakpoints.isAtLeast(
      context,
      breakpoint,
      setting: 'MSMasterDetail.breakpoint',
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool split = isSplit(context, breakpoint: breakpoint);
    // The app's own policy (a television's, say) stays in charge of each group.
    final FocusTraversalPolicy policy =
        FocusTraversalGroup.maybeOf(context) ?? ReadingOrderTraversalPolicy();

    // 1. No scroll asked for: no LayoutBuilder either, which would throw under
    //    a parent that measures intrinsic sizes.
    if (!scrollPanes) return split ? _split(false, policy) : _stacked(false);

    // 2. The height decides who scrolls: unbounded means a page scroll above
    //    holds both columns, bounded means nothing above scrolls and each
    //    column has to.
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool panesScroll = constraints.hasBoundedHeight;

        return split ? _split(panesScroll, policy) : _stacked(panesScroll);
      },
    );
  }

  /// One column of room: the selected item when there is one, as a pushed page
  /// would show it, otherwise the list, scrolled here when nothing above does.
  Widget _stacked(bool panesScroll) {
    final Widget shown = detail ?? master;

    if (!panesScroll) return shown;

    // Keyed by which side shows, so the detail opens at its top and not at
    // the list's offset, as a pushed page would.
    return WDiv(
      key: ValueKey<bool>(detail != null),
      className: masterDetailStackedRecipe(),
      child: shown,
    );
  }

  /// Both columns: the list at a fixed width, the detail (or what stands in
  /// for it) taking the rest.
  ///
  /// Each column sits at the same place in the tree whatever is selected, so
  /// the list that scrolls itself keeps its offset across selections. With
  /// [scrollPanes] a keyed [detail] sits in a [_DetailPane] keyed by that key,
  /// so a new item gets a new scroll owner, cut off from any outer page
  /// storage, and opens at its top.
  ///
  /// Each column is a traversal group under [policy], so Tab walks the whole
  /// list and then the detail; in one group it would jump between the rows
  /// that share a height.
  Widget _split(bool panesScroll, FocusTraversalPolicy policy) {
    final Key? detailKey = scrollPanes ? detail?.key : null;

    final Widget detailColumn = WDiv(
      className: masterDetailDetailColumnRecipe(
        panesScroll: panesScroll,
        className: detailClassName,
      ),
      child: FocusTraversalGroup(
        policy: policy,
        child: detail ?? placeholder ?? const SizedBox.shrink(),
      ),
    );

    return WDiv(
      className: masterDetailSplitRecipe(
        panesScroll: panesScroll,
        className: className,
      ),
      children: [
        WDiv(
          className: masterDetailMasterColumnRecipe(
            panesScroll: panesScroll,
            className: masterClassName,
          ),
          child: FocusTraversalGroup(policy: policy, child: master),
        ),
        // Wrapped in a `ValueKey`, so a `GlobalKey` on the detail is not
        // claimed twice.
        if (detailKey == null)
          detailColumn
        else
          _DetailPane(key: ValueKey<Key>(detailKey), child: detailColumn),
      ],
    );
  }
}

/// The scope of one keyed detail in the split view.
///
/// A scroll view restores its offset from the nearest [PageStorage] under the
/// [PageStorageKey]s above it, so with one above the [MSMasterDetail] every
/// item's detail would read the offset the previous one stored. This holds a
/// bucket of its own, which the key walk stops at, and a new item (a new key)
/// brings a new one, so its scroll starts at the top.
class _DetailPane extends StatefulWidget {
  /// The detail column.
  final Widget child;

  const _DetailPane({super.key, required this.child});

  @override
  State<_DetailPane> createState() => _DetailPaneState();
}

class _DetailPaneState extends State<_DetailPane> {
  final PageStorageBucket _bucket = PageStorageBucket();

  @override
  Widget build(BuildContext context) {
    return PageStorage(bucket: _bucket, child: widget.child);
  }
}
