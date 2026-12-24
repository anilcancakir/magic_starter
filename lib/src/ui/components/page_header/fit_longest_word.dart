import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Keeps the words of [child], a paragraph, whole in a narrow place.
///
/// Where the longest word fits the width given, this changes nothing: the
/// child lays out under the same constraints. Where it does not, the child is
/// laid out as wide as that word and drawn scaled down to the width given, so
/// lines still break between words and never inside one.
///
/// That holds for a paragraph that wraps and takes the width it is given. One
/// on a single line reports its whole text as one word, one with a width of
/// its own is measured by that width, and selectable text leaves its caret out
/// of the measure.
///
/// The word is measured by the paragraph itself (its min intrinsic width), in
/// the style it is drawn in: font, weight, letter spacing, bold-text setting,
/// locale and text scale. It answers intrinsic size queries, which a
/// `LayoutBuilder` around the child could not. Package-internal.
///
/// ### Example
/// ```dart
/// FitLongestWord(child: Text('Workspace'))
/// ```
class FitLongestWord extends SingleChildRenderObjectWidget {
  /// Creates a [FitLongestWord].
  const FitLongestWord({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFitLongestWord();
}

class _RenderFitLongestWord extends RenderProxyBox {
  /// The factor the child is drawn at; 1 while its longest word fits.
  double _scale = 1;

  /// The constraints the child is laid out under, and the factor that brings
  /// it back within [constraints].
  (BoxConstraints, double) _fit(BoxConstraints constraints) {
    final double room = constraints.maxWidth;
    final double longest = child!.getMinIntrinsicWidth(double.infinity);
    if (room <= 0 || longest <= room) return (constraints, 1);

    // Whole pixels, and never derived back from the factor: a paragraph laid
    // out a fraction narrower than its longest word breaks it.
    final double width = longest.ceilToDouble();
    final double scale = room / width;

    return (
      BoxConstraints(
        minWidth: math.min(constraints.minWidth / scale, width),
        maxWidth: width,
        minHeight: constraints.minHeight / scale,
        maxHeight: constraints.maxHeight / scale,
      ),
      scale,
    );
  }

  /// The height [measure] reports at [width], at the size it is drawn.
  double _intrinsicHeight(double width, double Function(double) measure) {
    final (BoxConstraints inner, double scale) = _fit(
      BoxConstraints(maxWidth: width),
    );

    return measure(inner.maxWidth) * scale;
  }

  @override
  double computeMinIntrinsicHeight(double width) =>
      _intrinsicHeight(width, child!.getMinIntrinsicHeight);

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _intrinsicHeight(width, child!.getMaxIntrinsicHeight);

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final (BoxConstraints inner, double scale) = _fit(constraints);

    return constraints.constrain(child!.getDryLayout(inner) * scale);
  }

  @override
  double? computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) {
    final (BoxConstraints inner, double scale) = _fit(constraints);
    final double? distance = child!.getDryBaseline(inner, baseline);

    return distance == null ? null : distance * scale;
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) {
    final double? distance = child!.getDistanceToActualBaseline(baseline);

    return distance == null ? null : distance * _scale;
  }

  @override
  void performLayout() {
    final (BoxConstraints inner, double scale) = _fit(constraints);
    _scale = scale;
    child!.layout(inner, parentUsesSize: true);
    size = constraints.constrain(child!.size * scale);
  }

  Matrix4 get _transform => Matrix4.diagonal3Values(_scale, _scale, 1);

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_scale == 1) {
      layer = null;
      super.paint(context, offset);
      return;
    }

    layer = context.pushTransform(
      needsCompositing,
      offset,
      _transform,
      super.paint,
      oldLayer: layer as TransformLayer?,
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.multiply(_transform);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return result.addWithPaintTransform(
      transform: _transform,
      position: position,
      hitTest: (BoxHitTestResult result, Offset position) =>
          super.hitTestChildren(result, position: position),
    );
  }
}
