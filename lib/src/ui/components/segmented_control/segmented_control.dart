import 'dart:math' as math;
import 'dart:ui' as ui show TextDirection;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../../../facades/magic_starter.dart';
import '../../theme/magic_starter_tokens.dart';
import 'segmented_control.recipe.dart';

/// A tab-bar-style segmented control component for Magic Starter.
///
/// Renders a horizontal row of segments where exactly one is active at a time.
/// The active segment activates the `selected:` state prefix in its className
/// so callers can supply `selected:bg-surface selected:text-fg` tokens (the
/// defaults come from the slot recipe).
///
/// ### Behaviour on a narrow surface
///
/// The row adapts instead of overflowing. While every label fits on one line
/// together, each segment keeps its content width. Once they do not, a segment
/// narrower than an equal share of what is left keeps its own width, and the
/// rest of the row is split equally among the wider ones, whose labels wrap
/// onto another line. A short label (`Path`) never holds space a long one
/// (`Custom domain`) needs, which an equal share per segment did. Labels are
/// never shortened from the right, because a segment can carry a localised
/// sentence (`Annual · save ~15%`) and an ellipsis would cut it before its
/// meaning is complete.
///
/// The row never stretches past its content: a segmented control that filled
/// the page width would be a different component. Inside a horizontally
/// unbounded parent (a scrolling row, an intrinsic-width measure) there is no
/// width to share, so every segment keeps its content width.
///
/// A caller that overrides the root slot into a wrapping, vertical, or
/// horizontally scrolling container (`classNames: {'root': 'wrap'}`,
/// `flex-col`, `overflow-x-auto`) keeps the older behaviour: the segments stay
/// at content width and the container places them, since only a horizontal
/// flex over a bounded width can hand a segment a share of it. A root row that
/// places its segments itself (`flex-row-reverse`, `justify-between`,
/// `justify-around`, `justify-evenly`, or an `items-*` other than
/// `items-center`) caps each segment at an equal share of the row instead, so
/// that placing still reaches every segment.
///
/// ### The selected segment in a scroller
///
/// A row wider than a horizontal scroller around it (the `overflow-x-auto` root
/// override, or a `SingleChildScrollView` the host wraps it in) can leave the
/// active segment clipped or out of sight. When the control first mounts, and
/// whenever [selectedIndex] changes, it scrolls that scroller just far enough to
/// show the segment whole, once the frame is laid out and without animation.
/// Nothing moves when the segment is already in view, on a rebuild that keeps
/// the same [selectedIndex] (the user's own scrolling is not undone), without a
/// horizontal scroller above the control, or for an index that names no segment.
///
/// Only one scroller is ever asked: the one nearest to the segment, of either
/// axis, and only when it is horizontal. Under a vertical list or page nothing
/// moves, because the reveal would measure against that vertical viewport. A
/// horizontal scroller moves when it is the root's own `overflow-x-auto`, or
/// when the control is everything it scrolls (its content is as wide as the
/// control: no padding, no sibling beside it). A page view that holds the
/// control, or a strip several controls share, belongs to the host, and the
/// reveal would snap a page mid-drag or drag a whole table along.
/// `Scrollable.ensureVisible` is not used because it walks every scrollable
/// above the segment: it would also put the control at the top edge of the
/// page's vertical scroll view, or pull the page down to a control that sits
/// below the fold.
///
/// ### Example Usage:
///
/// ```dart
/// MSSegmentedControl<String>(
///   options: const ['Monthly', 'Annual'],
///   selectedIndex: _selected,
///   onChanged: (i) => setState(() => _selected = i),
/// )
/// ```
@immutable
class MSSegmentedControl<T> extends StatefulWidget {
  /// The label displayed for each segment, in display order.
  final List<String> options;

  /// The zero-based index of the currently selected segment.
  final int selectedIndex;

  /// Called when the user taps a segment, with its zero-based index.
  final ValueChanged<int>? onChanged;

  /// Visual size variant; defaults to [SegmentedControlSize.md].
  final SegmentedControlSize size;

  /// Per-slot className overrides appended after the recipe output.
  final Map<String, String>? classNames;

  /// Creates a [MSSegmentedControl] widget.
  const MSSegmentedControl({
    super.key,
    required this.options,
    required this.selectedIndex,
    this.onChanged,
    this.size = SegmentedControlSize.md,
    this.classNames,
  });

  @override
  State<MSSegmentedControl<T>> createState() => _MSSegmentedControlState<T>();

  /// Wind display tokens, in the order the parser knows them.
  static const Set<String> _displayTokens = {
    'flex',
    'flex-wrap',
    'wrap',
    'grid',
    'block',
  };

  /// Wind flex-direction tokens.
  static const Set<String> _directionTokens = {
    'flex-row',
    'flex-row-reverse',
    'flex-col',
    'flex-col-reverse',
  };

  /// Wind tokens that make the root's horizontal axis scrollable, and so
  /// unbounded: there is no width to divide inside one.
  static const Set<String> _scrollsHorizontallyTokens = {
    'overflow-auto',
    'overflow-scroll',
    'overflow-x-auto',
    'overflow-x-scroll',
  };

  /// Whether [className] leaves the root a horizontal flex over a bounded
  /// width, the one container that can hand a segment a share of it.
  ///
  /// The recipe's own root is such a row, but a caller may append an override:
  /// wind's `wrap` (and its `flex-wrap` alias) builds a `Wrap`, which runs a
  /// segment onto a second line rather than shrinking it and rejects
  /// [Flexible] outright; `flex-col` builds a `Column`, where a share of the
  /// main axis is a share of the HEIGHT; and `overflow-x-auto` scrolls the row,
  /// which is the same as having no width to share. All three keep their
  /// segments at content width.
  ///
  /// Wind resolves the last unprefixed token of each family, so this reads the
  /// list the same way. A prefixed token (`md:wrap`) is conditional on a
  /// breakpoint that no build pass knows, and is read as leaving the row alone.
  static bool _rootDividesWidth(String className) {
    String display = '';
    String direction = 'flex-row';

    for (final String token in className.split(RegExp(r'\s+'))) {
      if (token.contains(':')) continue;
      if (_scrollsHorizontallyTokens.contains(token)) return false;
      if (_displayTokens.contains(token)) display = token;
      if (_directionTokens.contains(token)) direction = token;
    }

    return display == 'flex' && direction.startsWith('flex-row');
  }

  /// Whether a dividing root leaves the placing of its segments to the shared
  /// row: it runs them in reading order, packs them together and centres them
  /// on the cross axis, which is all [_SegmentRow] does.
  ///
  /// `flex-row-reverse`, a space-distributing `justify-*` and an `items-*`
  /// other than `items-center` are about the root's own children, so a root
  /// carrying one keeps the segments as its children instead.
  static bool _rowSharesByContent(WindStyle root) {
    const Set<MainAxisAlignment> spreading = {
      MainAxisAlignment.spaceBetween,
      MainAxisAlignment.spaceAround,
      MainAxisAlignment.spaceEvenly,
    };

    return !root.flexReverse &&
        !spreading.contains(root.mainAxisAlignment) &&
        (root.crossAxisAlignment == null ||
            root.crossAxisAlignment == CrossAxisAlignment.center);
  }
}

/// State of [MSSegmentedControl]: builds the row and keeps the selected segment
/// in view of a horizontal scroller around it.
class _MSSegmentedControlState<T> extends State<MSSegmentedControl<T>> {
  /// One key per segment, so the selected one can be found once the frame is
  /// laid out. Grown in [build] to the number of options.
  final List<GlobalKey> _segmentKeys = <GlobalKey>[];

  @override
  void initState() {
    super.initState();
    _revealSelectedAfterFrame();
  }

  @override
  void didUpdateWidget(MSSegmentedControl<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex == widget.selectedIndex) return;

    _revealSelectedAfterFrame();
  }

  @override
  Widget build(BuildContext context) {
    // 1. Resolve slot classNames from the recipe for the requested size.
    final slots = segmentedControlRecipe(
      theme: MagicStarter.fieldTheme,
      ringClassName: MagicStarterTokens.focusRing(context, fill: 'bg-primary'),
      variants: {kSegmentedControlSizeAxis: widget.size.name},
      classNames: widget.classNames,
    );

    // 2. Decide whether the segments may shrink: only a flex row with a bounded
    //    width divides a horizontal share among them.
    final String rootClassName = slots['root'] ?? '';
    final bool shrinkSegments = MSSegmentedControl._rootDividesWidth(
      rootClassName,
    );

    // 3. Keep a key per segment for the reveal.
    while (_segmentKeys.length < widget.options.length) {
      _segmentKeys.add(GlobalKey());
    }

    // 4. Build a segment per option.
    final List<Widget> segments = List<Widget>.generate(
      widget.options.length,
      (index) => _buildSegment(index, slots['item'] ?? '', slots['hit'] ?? ''),
    );
    if (!shrinkSegments) {
      return WDiv(className: rootClassName, children: segments);
    }

    // 5. A root that places its segments itself (reversed, spread apart, or
    //    aligned off the centre line) keeps them as its own children, each
    //    capped at an equal share; the shared row below would hide them from it.
    final WindStyle rootStyle = WindParser.parse(rootClassName, context);
    if (!MSSegmentedControl._rowSharesByContent(rootStyle)) {
      return WDiv(
        className: rootClassName,
        children: [
          for (final Widget segment in segments)
            Flexible(fit: FlexFit.loose, child: segment),
        ],
      );
    }

    // 6. Hand the segments to a row that shares the width by content, inside
    //    the root's padding and paint. The row spaces them with the root's own
    //    gap, which the root no longer applies to a single child.
    return WDiv(
      className: rootClassName,
      children: [
        Flexible(
          fit: FlexFit.loose,
          child: _SegmentRow(
            gap: rootStyle.gapX ?? 0,
            textDirection: Directionality.of(context),
            children: segments,
          ),
        ),
      ],
    );
  }

  /// Scrolls the selected segment into view once this frame has been laid out.
  ///
  /// The scroller's extent is only known after layout, so this waits for the
  /// frame that mounted or rebuilt the row.
  void _revealSelectedAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealSelected());
  }

  /// Shows the selected segment whole in the horizontal [Scrollable] around it.
  ///
  /// Does nothing when the scroller nearest to the segment is not a horizontal
  /// one this control may move, when the index names no segment, or when the
  /// segment is already in view.
  void _revealSelected() {
    // 1. The control may be gone, or the index may name no segment (-1 is a
    //    row with nothing selected).
    final int index = widget.selectedIndex;
    if (!mounted || index < 0 || index >= _segmentKeys.length) return;

    final BuildContext? segment = _segmentKeys[index].currentContext;
    if (segment == null) return;

    // 2. Ask the nearest scroller of EITHER axis, and go on only when it is
    //    horizontal. ScrollPosition.ensureVisible measures against the viewport
    //    nearest to the segment, whatever the position's axis: past a vertical
    //    list, `Scrollable.maybeOf(axis: horizontal)` would hand back the strip
    //    beyond it and the list's vertical offset would be jumped onto the
    //    strip.
    final ScrollableState? scroller = Scrollable.maybeOf(segment);
    final RenderObject? target = segment.findRenderObject();
    if (scroller == null || target == null) return;
    if (scroller.position.axis != Axis.horizontal) return;

    // 3. Leave a scroller that is the host's own business alone.
    if (!_mayMove(scroller)) return;

    // 4. Each keep-visible policy moves the strip in one direction only, and
    //    only when the segment lies past that edge, so a segment already in view
    //    stays where it is. Without a duration the jump happens right here, and
    //    the second call sees the position the first one left.
    for (final ScrollPositionAlignmentPolicy policy in const [
      ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    ]) {
      scroller.position.ensureVisible(target, alignmentPolicy: policy);
    }
  }

  /// Whether this control may move [scroller]: it is the control's own, or the
  /// control is all it scrolls.
  ///
  /// A scroller inside the control is the root's `overflow-x-auto`, and moving
  /// it is the point. One outside is the host's, and jumping it would also
  /// snap a page view page mid-drag, or drag a table strip along each time one
  /// of its rows changes its selection. What tells a strip wrapped around the
  /// control from those is its content: the control fills it when its extent
  /// (the scrollable range plus the viewport) is the control's own width, within
  /// a pixel of rounding. A strip that pads the control or holds a sibling has a
  /// larger extent and counts as the host's.
  bool _mayMove(ScrollableState scroller) {
    final bool isOwn =
        context.findAncestorStateOfType<ScrollableState>() != scroller;
    if (isOwn) return true;

    final ScrollPosition position = scroller.position;
    final double content =
        position.maxScrollExtent + position.viewportDimension;

    return (content - context.size!.width).abs() <= 1;
  }

  /// Builds a single segment at [index], activating the `selected:` state for
  /// the currently selected index.
  ///
  /// The pill sits in a [hitClassName] cell that is 44 px tall below `lg`, so
  /// the anchor (and the semantics node a tap target check measures) is the
  /// cell while the painted pill keeps its own height.
  ///
  /// The `selected:` look is painted only, so the segment also says it is
  /// selected: [MergeSemantics] outside, so the flag lands on the anchor's own
  /// button node, whose name is the label.
  Widget _buildSegment(int index, String itemClassName, String hitClassName) {
    final bool isSelected = index == widget.selectedIndex;
    final Set<String> segmentStates = {if (isSelected) 'selected'};

    return MergeSemantics(
      child: Semantics(
        selected: isSelected,
        child: WAnchor(
          key: _segmentKeys[index],
          onTap: () => widget.onChanged?.call(index),
          states: segmentStates,
          child: WDiv(
            className: hitClassName,
            child: WDiv(
              className: itemClassName,
              states: segmentStates,
              child: WText(widget.options[index]),
            ),
          ),
        ),
      ),
    );
  }
}

/// The horizontal run of segments, sharing a bounded width by content.
///
/// See "Behaviour on a narrow surface" on [MSSegmentedControl] for the rule;
/// [_RenderSegmentRow] carries it out.
class _SegmentRow extends MultiChildRenderObjectWidget {
  /// The space between two neighbouring segments, in logical pixels.
  final double gap;

  /// The order the segments run in: the first one starts at the left edge in
  /// [ui.TextDirection.ltr] and at the right edge in [ui.TextDirection.rtl].
  final ui.TextDirection textDirection;

  const _SegmentRow({
    required this.gap,
    required this.textDirection,
    required super.children,
  });

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderSegmentRow(gap, textDirection);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSegmentRow renderObject,
  ) {
    renderObject
      ..gap = gap
      ..textDirection = textDirection;
  }
}

/// Parent data of a segment inside a [_RenderSegmentRow].
class _SegmentRowParentData extends ContainerBoxParentData<RenderBox> {}

/// The widths a [_RenderSegmentRow] hands its segments, in child order.
///
/// A capped segment is laid out at exactly its width, so its wrapped label is
/// centred in the space it was given; any other segment keeps its content
/// width.
typedef _SegmentWidths = ({List<double> widths, List<bool> capped});

/// Lays the segments out in one run, each at its content width while all of
/// them fit, otherwise by water-filling: a segment narrower than an equal share
/// of the width still unassigned keeps its own width, and the wider ones split
/// the rest equally. Segments are centred on the cross axis.
class _RenderSegmentRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _SegmentRowParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _SegmentRowParentData> {
  _RenderSegmentRow(this._gap, this._textDirection);

  double _gap;

  /// The space between two neighbouring segments, in logical pixels.
  double get gap => _gap;
  set gap(double value) {
    if (value == _gap) return;
    _gap = value;
    markNeedsLayout();
  }

  ui.TextDirection _textDirection;

  /// The order the segments run in.
  ui.TextDirection get textDirection => _textDirection;
  set textDirection(ui.TextDirection value) {
    if (value == _textDirection) return;
    _textDirection = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _SegmentRowParentData) {
      child.parentData = _SegmentRowParentData();
    }
  }

  /// The total of the gaps between the segments.
  double get _gaps => childCount > 1 ? _gap * (childCount - 1) : 0;

  List<RenderBox> get _children {
    final List<RenderBox> children = <RenderBox>[];
    RenderBox? child = firstChild;
    while (child != null) {
      children.add(child);
      child = childAfter(child);
    }

    return children;
  }

  /// Shares [maxWidth] among the segments, as the class doc describes.
  _SegmentWidths _widthsFor(double maxWidth) {
    // 1. Every segment's one-line width.
    final List<RenderBox> children = _children;
    final List<double> natural = [
      for (final RenderBox child in children)
        child.getMaxIntrinsicWidth(double.infinity),
    ];
    final List<bool> capped = List<bool>.filled(children.length, false);

    // 2. An unbounded row, or one the segments fit in, keeps them as they are.
    final double available = math.max(0, maxWidth - _gaps);
    final double total = natural.fold(0, (sum, width) => sum + width);
    if (!maxWidth.isFinite || total <= available) {
      return (widths: natural, capped: capped);
    }

    // 3. From the narrowest up, a segment that fits an equal share of what is
    //    left keeps its width; the first one that does not, and every wider
    //    one after it, splits the remainder equally.
    final List<int> order = List<int>.generate(children.length, (i) => i)
      ..sort((a, b) => natural[a].compareTo(natural[b]));
    final List<double> widths = List<double>.of(natural);
    double remaining = available;
    int left = children.length;

    for (final int index in order) {
      final double share = remaining / left;
      if (natural[index] <= share) {
        remaining -= natural[index];
        left--;
        continue;
      }

      for (final int wide in order.skip(children.length - left)) {
        widths[wide] = share;
        capped[wide] = true;
      }
      break;
    }

    return (widths: widths, capped: capped);
  }

  /// The constraints a segment of [width] is laid out with.
  BoxConstraints _childConstraints(
    double width,
    bool capped,
    double maxHeight,
  ) {
    return BoxConstraints(
      minWidth: capped ? width : 0,
      maxWidth: width,
      maxHeight: maxHeight,
    );
  }

  /// Lays the segments out (or measures them dry) and returns the row's size.
  Size _layout(BoxConstraints constraints, {required bool dry}) {
    final List<RenderBox> children = _children;
    if (children.isEmpty) return constraints.smallest;

    // 1. Size every segment from its share of the width.
    final _SegmentWidths shares = _widthsFor(constraints.maxWidth);
    final List<Size> sizes = <Size>[];
    for (int i = 0; i < children.length; i++) {
      final BoxConstraints childConstraints = _childConstraints(
        shares.widths[i],
        shares.capped[i],
        constraints.maxHeight,
      );
      if (dry) {
        sizes.add(children[i].getDryLayout(childConstraints));
      } else {
        children[i].layout(childConstraints, parentUsesSize: true);
        sizes.add(children[i].size);
      }
    }

    // 2. The run is as wide as its segments and as tall as the tallest one.
    final double width =
        sizes.fold<double>(0, (sum, size) => sum + size.width) + _gaps;
    final double height = sizes.fold<double>(
      0,
      (tallest, size) => math.max(tallest, size.height),
    );
    final Size size = constraints.constrain(Size(width, height));
    if (dry) return size;

    // 3. Place the segments in reading order, centred on the cross axis.
    final bool rtl = _textDirection == ui.TextDirection.rtl;
    double x = rtl ? size.width : 0;
    for (int i = 0; i < children.length; i++) {
      final _SegmentRowParentData parentData =
          children[i].parentData! as _SegmentRowParentData;
      if (rtl) x -= sizes[i].width;
      parentData.offset = Offset(x, (size.height - sizes[i].height) / 2);
      x = rtl ? x - _gap : x + sizes[i].width + _gap;
    }

    return size;
  }

  @override
  void performLayout() {
    size = _layout(constraints, dry: false);
  }

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    return _layout(constraints, dry: true);
  }

  @override
  double computeMinIntrinsicWidth(double height) {
    return _children.fold<double>(
          0,
          (sum, child) => sum + child.getMinIntrinsicWidth(height),
        ) +
        _gaps;
  }

  @override
  double computeMaxIntrinsicWidth(double height) {
    return _children.fold<double>(
          0,
          (sum, child) => sum + child.getMaxIntrinsicWidth(height),
        ) +
        _gaps;
  }

  @override
  double computeMinIntrinsicHeight(double width) {
    return _tallest(width, (child, w) => child.getMinIntrinsicHeight(w));
  }

  @override
  double computeMaxIntrinsicHeight(double width) {
    return _tallest(width, (child, w) => child.getMaxIntrinsicHeight(w));
  }

  /// The tallest segment by [measure], each at its share of [width].
  double _tallest(double width, double Function(RenderBox, double) measure) {
    final List<RenderBox> children = _children;
    final _SegmentWidths shares = _widthsFor(width);
    double tallest = 0;
    for (int i = 0; i < children.length; i++) {
      tallest = math.max(tallest, measure(children[i], shares.widths[i]));
    }

    return tallest;
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) {
    return defaultComputeDistanceToHighestActualBaseline(baseline);
  }

  /// The highest segment baseline a layout under [constraints] would give, as
  /// [computeDistanceToActualBaseline] reads it from a real layout.
  @override
  double? computeDryBaseline(
    covariant BoxConstraints constraints,
    TextBaseline baseline,
  ) {
    // 1. Size every segment as `_layout` would, without laying it out.
    final List<RenderBox> children = _children;
    final _SegmentWidths shares = _widthsFor(constraints.maxWidth);
    final List<BoxConstraints> childConstraints = [
      for (int i = 0; i < children.length; i++)
        _childConstraints(
          shares.widths[i],
          shares.capped[i],
          constraints.maxHeight,
        ),
    ];
    final double height = _layout(constraints, dry: true).height;

    // 2. Each segment is centred on the cross axis, so its baseline sits half
    //    the height it leaves below the row's own.
    double? highest;
    for (int i = 0; i < children.length; i++) {
      final double? own = children[i].getDryBaseline(
        childConstraints[i],
        baseline,
      );
      if (own == null) continue;

      final double top =
          (height - children[i].getDryLayout(childConstraints[i]).height) / 2;
      highest = math.min(highest ?? double.infinity, top + own);
    }

    return highest;
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return defaultHitTestChildren(result, position: position);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    defaultPaint(context, offset);
  }
}
