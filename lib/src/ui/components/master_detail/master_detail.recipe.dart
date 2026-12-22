import 'package:magic/magic.dart';

/// Returns the className of the split row [MSMasterDetail] renders from its
/// breakpoint up.
///
/// By default it is top-aligned, so a short detail does not stretch to the
/// list's height. With [panesScroll] (`scrollPanes` in a bounded height, each
/// column scrolling on its own) it fills that height and stretches both
/// columns to it. The page's section gap sits between the two columns either
/// way.
/// [className] is the caller's override, appended last.
String masterDetailSplitRecipe({bool panesScroll = false, String? className}) {
  return const WindRecipe(
    base: 'w-full flex flex-row',
    variants: {
      'scroll': {
        'page': 'items-start gap-6',
        'panes': 'h-full items-stretch gap-6',
      },
    },
  )(variants: {'scroll': panesScroll ? 'panes' : 'page'}, className: className);
}

/// Returns the className of the list column in the split row.
///
/// A fixed `w-96` (384 px) that never shrinks, so the list keeps its row
/// layout whatever the detail holds. With [panesScroll] the column scrolls
/// itself. [className] is appended last, so a page with longer rows widens it
/// without restating the rest.
String masterDetailMasterColumnRecipe({
  bool panesScroll = false,
  String? className,
}) {
  return const WindRecipe(base: 'w-96 flex-shrink-0', variants: _paneScroll)(
    variants: {'scroll': panesScroll ? 'panes' : 'page'},
    className: className,
  );
}

/// Returns the className of the detail column in the split row.
///
/// Takes the rest of the row, and `min-w-0` lets a long detail title shrink
/// instead of pushing past the page container. With [panesScroll] the column
/// scrolls itself.
String masterDetailDetailColumnRecipe({
  bool panesScroll = false,
  String? className,
}) {
  return const WindRecipe(base: 'flex-1 min-w-0', variants: _paneScroll)(
    variants: {'scroll': panesScroll ? 'panes' : 'page'},
    className: className,
  );
}

/// Returns the className of the one column [MSMasterDetail] shows below its
/// breakpoint with `scrollPanes` in a bounded height: it scrolls that column
/// itself, the one scroll a page would otherwise give it.
String masterDetailStackedRecipe() {
  return const WindRecipe(base: 'w-full h-full overflow-y-auto')();
}

/// The column variant: nothing by default, a scroll of its own when the panes
/// scroll.
const Map<String, Map<String, String>> _paneScroll = {
  'scroll': {'page': '', 'panes': 'overflow-y-auto'},
};
