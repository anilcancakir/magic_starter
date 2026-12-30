import 'package:magic/magic.dart';

/// Returns the className for the outermost page-surface wrapper.
///
/// Wraps the scroll view and fills at least the full content viewport
/// (`w-full min-h-full`) so the `bg-surface` page token paints the ENTIRE area,
/// not just the content height — otherwise everything below the last section
/// shows the layout's grey content background.
///
/// Uses `min-h-full` (not `h-full`): a host whose content box still scrolls
/// (the pre-#160 default, available as an opt-in) hands the scaffold an
/// unbounded height, where a hard `h-full` does not resolve and Wind rejects
/// it. `min-h-full` fills the viewport as a floor under either shape.
///
/// `bg-canvas` is the host's alias for a page ground of its own. A host whose
/// layout paints a backdrop (a gradient) defines it as `bg-transparent`, so
/// the pages do not cover it while `bg-surface` still fills everything else.
/// Undefined, Wind skips it and `bg-surface` stands.
///
/// Emission order: base (width + min-height + surface token + canvas token).
String pageScaffoldSurfaceRecipe() {
  return const WindRecipe(base: 'w-full min-h-full bg-surface bg-canvas')();
}

/// Returns the className of the area around the docked footer: the full page
/// width, then the caller's [className].
String pageScaffoldFooterRecipe({String? className}) {
  return const WindRecipe(base: 'w-full')(className: className);
}

/// Returns the className for the children area (the page sections column).
///
/// `mt-6` separates the children from the header. `flex flex-col gap-6`
/// spaces the sections evenly — each section sits in its own gap row.
///
/// With [fill] (`MSPageScaffold(scrollable: false)`) the column also takes the
/// height the header leaves (`flex-1 min-h-0`).
///
/// Emission order: base (margin + flex + direction + gap), then the fill, then
/// the host's [hostClassName] for every page, then the caller's [className].
String pageScaffoldChildrenAreaRecipe({
  bool fill = false,
  String hostClassName = '',
  String? className,
}) {
  return const WindRecipe(
    base: 'mt-6 flex flex-col gap-6',
    variants: {
      'fill': {'off': '', 'on': 'flex-1 min-h-0'},
    },
  )(
    variants: {'fill': fill ? 'on' : 'off'},
    className: [
      if (hostClassName.isNotEmpty) hostClassName,
      ?className,
    ].join(' '),
  );
}

/// Returns the className appended to the page container when the scaffold
/// does not scroll: it fills the bounded height and stacks the header over
/// the sections column.
String pageScaffoldFillContainerRecipe() {
  return const WindRecipe(base: 'h-full flex flex-col')();
}

/// Returns the className of the box around the last section when the
/// scaffold does not scroll: it takes the height the other sections leave,
/// a bounded height the section scrolls within itself.
String pageScaffoldFillSectionRecipe() {
  return const WindRecipe(base: 'flex-1 min-h-0')();
}
