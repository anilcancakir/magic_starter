import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart' show WText;

import '../../../configuration/magic_starter_theme.dart';

/// The header of a sheet with a control at either end: [leading] at the start,
/// [trailing] at the end, the one-line title centred on the full width between
/// them and the description under the row.
///
/// Package-internal; `MSBottomSheetPanel` and the dialog that stands in for a
/// sheet both draw it. The padding around it is the caller's.
class SheetHeaderBar extends StatelessWidget {
  /// The heading, cut to one line.
  final String? title;

  /// The sub-heading under the row.
  final String? description;

  /// The control at the start of the row.
  final Widget? leading;

  /// The control at the end of the row.
  final Widget? trailing;

  /// Supplies the title and description classNames.
  final MagicStarterModalTheme theme;

  /// Creates a [SheetHeaderBar].
  const SheetHeaderBar({
    super.key,
    this.title,
    this.description,
    this.leading,
    this.trailing,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    final String? title = this.title;
    final String? description = this.description;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CentredTitleRow(
          leading: leading,
          title: title == null
              ? null
              : WText(
                  title,
                  // No margin in the row: the theme's `mb-*`, meant for the
                  // gap to the description, would lift the title off the
                  // controls' centre line.
                  className: '${theme.titleClassName} m-0 truncate text-center',
                ),
          trailing: trailing,
        ),
        if (description != null)
          WText(
            description,
            className: '${theme.descriptionClassName} mt-2 text-center',
          ),
      ],
    );
  }
}

enum _Slot { leading, title, trailing }

/// Lays [title] out centred on the full width, whatever the widths of
/// [leading] and [trailing]: it gets what the wider of the two leaves on both
/// sides, so it never overlaps either. `NavigationToolbar` moves a long title
/// off centre instead.
class _CentredTitleRow
    extends SlottedMultiChildRenderObjectWidget<_Slot, RenderBox> {
  const _CentredTitleRow({this.leading, this.title, this.trailing});

  final Widget? leading;
  final Widget? title;
  final Widget? trailing;

  @override
  Iterable<_Slot> get slots => _Slot.values;

  @override
  Widget? childForSlot(_Slot slot) => switch (slot) {
    _Slot.leading => leading,
    _Slot.title => title,
    _Slot.trailing => trailing,
  };

  @override
  _RenderCentredTitleRow createRenderObject(BuildContext context) =>
      _RenderCentredTitleRow(Directionality.of(context));

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderCentredTitleRow renderObject,
  ) => renderObject.textDirection = Directionality.of(context);
}

class _RenderCentredTitleRow extends RenderBox
    with SlottedContainerRenderObjectMixin<_Slot, RenderBox> {
  _RenderCentredTitleRow(this._textDirection);

  /// The least space between the title and a control.
  static const double _gap = 8;

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (value == _textDirection) return;
    _textDirection = value;
    markNeedsLayout();
  }

  @override
  Iterable<RenderBox> get children => [
    ?childForSlot(_Slot.leading),
    ?childForSlot(_Slot.title),
    ?childForSlot(_Slot.trailing),
  ];

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! BoxParentData) child.parentData = BoxParentData();
  }

  /// The size of each slot's child, the absent ones zero.
  Map<_Slot, Size> _measure(BoxConstraints constraints, ChildLayouter layout) {
    final double width = constraints.maxWidth;
    Size of(_Slot slot, double maxWidth) {
      final RenderBox? child = childForSlot(slot);

      return child == null
          ? Size.zero
          : layout(child, BoxConstraints(maxWidth: maxWidth));
    }

    // A control takes at most half, so the two cannot overlap each other.
    final Size leading = of(_Slot.leading, width / 2);
    final Size trailing = of(_Slot.trailing, width / 2);
    final double side = math.max(leading.width, trailing.width);
    final double taken = side == 0 ? 0 : side + _gap;

    return {
      _Slot.leading: leading,
      _Slot.title: of(_Slot.title, math.max(0, width - 2 * taken)),
      _Slot.trailing: trailing,
    };
  }

  Size _sizeFor(BoxConstraints constraints, Map<_Slot, Size> sizes) =>
      constraints.constrain(
        Size(
          constraints.maxWidth,
          sizes.values.map((size) => size.height).reduce(math.max),
        ),
      );

  @override
  Size computeDryLayout(BoxConstraints constraints) => _sizeFor(
    constraints,
    _measure(constraints, ChildLayoutHelper.dryLayoutChild),
  );

  @override
  void performLayout() {
    final Map<_Slot, Size> sizes = _measure(
      constraints,
      ChildLayoutHelper.layoutChild,
    );
    size = _sizeFor(constraints, sizes);

    final bool rtl = _textDirection == TextDirection.rtl;
    for (final _Slot slot in _Slot.values) {
      final RenderBox? child = childForSlot(slot);
      if (child == null) continue;

      final Size own = sizes[slot]!;
      final double start = switch (slot) {
        _Slot.leading => 0,
        _Slot.title => (size.width - own.width) / 2,
        _Slot.trailing => size.width - own.width,
      };
      (child.parentData! as BoxParentData).offset = Offset(
        rtl ? size.width - own.width - start : start,
        (size.height - own.height) / 2,
      );
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final RenderBox child in children) {
      context.paintChild(
        child,
        offset + (child.parentData! as BoxParentData).offset,
      );
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final RenderBox child in children) {
      final bool hit = result.addWithPaintOffset(
        offset: (child.parentData! as BoxParentData).offset,
        position: position,
        hitTest: (result, transformed) =>
            child.hitTest(result, position: transformed),
      );
      if (hit) return true;
    }

    return false;
  }
}
