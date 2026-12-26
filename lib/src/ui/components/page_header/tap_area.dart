import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// The least a [MSTapTarget] takes a tap in, each way, in logical pixels.
const double _minExtent = 48;

/// Where a [MSTapTarget] and the [MSTapScope] above it find each other.
class _TapLink {
  RenderBox? scope;
  _RenderTapTarget? target;
}

/// Gives the [child] of a control a tap and semantics area of at least 48 x 48
/// without changing its size in the layout.
///
/// The area is centred on the control and moved, never shrunk, to stay inside
/// the [MSTapScope] above: in from its left and top edges, and from its right
/// and bottom edges as far as those allow. Flutter delivers no tap
/// outside a parent's bounds, so the part of the area beside the control needs
/// that scope; without one only the semantics rect grows.
class MSTapTarget extends SingleChildRenderObjectWidget {
  /// Creates a [MSTapTarget].
  const MSTapTarget({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderTapTarget(_TapScope.linkOf(context));

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderTapTarget).link = _TapScope.linkOf(context);
  }
}

/// Delivers a tap to the [MSTapTarget] below it anywhere in that target's area,
/// also where the boxes between them end before it.
///
/// A scope below another one is inert, so the outer one can cover more than
/// the inner one does. A tap another control below the scope takes stays with
/// it: the area only gets what nothing else listens for.
class MSTapScope extends StatefulWidget {
  /// Whether this scope delivers taps; `false` leaves hit testing as it was.
  final bool enabled;

  /// The subtree holding the target.
  final Widget child;

  /// Creates a [MSTapScope].
  const MSTapScope({super.key, this.enabled = true, required this.child});

  @override
  State<MSTapScope> createState() => _MSTapScopeState();
}

class _MSTapScopeState extends State<MSTapScope> {
  final _TapLink _link = _TapLink();

  @override
  Widget build(BuildContext context) {
    if (_TapScope.linkOf(context) != null) return widget.child;

    return _TapScope(
      link: _link,
      child: _TapScopeBox(
        link: _link,
        enabled: widget.enabled,
        child: widget.child,
      ),
    );
  }
}

class _TapScope extends InheritedWidget {
  final _TapLink link;

  const _TapScope({required this.link, required super.child});

  static _TapLink? linkOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_TapScope>()?.link;

  @override
  bool updateShouldNotify(_TapScope oldWidget) => link != oldWidget.link;
}

class _TapScopeBox extends SingleChildRenderObjectWidget {
  final _TapLink link;
  final bool enabled;

  const _TapScopeBox({
    required this.link,
    required this.enabled,
    required Widget super.child,
  });

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderTapScope(link, enabled);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderTapScope).enabled = enabled;
  }
}

class _RenderTapScope extends RenderProxyBox {
  _RenderTapScope(this.link, this.enabled) {
    link.scope = this;
  }

  final _TapLink link;
  bool enabled;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final _RenderTapTarget? target = link.target;
    final bool taken =
        enabled &&
        target != null &&
        target.hasSize &&
        !_isClaimed(position, target) &&
        result.addWithPaintTransform(
          transform: target.getTransformTo(this),
          position: position,
          hitTest: (BoxHitTestResult result, Offset position) =>
              target.hitTest(result, position: position),
        );
    if (!taken) return super.hitTest(result, position: position);

    result.add(BoxHitTestEntry(this, position));

    return true;
  }

  /// Whether another control below listens for a pointer at [position].
  ///
  /// A listener around [target] too, a scroll view's say, is no other control.
  bool _isClaimed(Offset position, RenderObject target) {
    final Set<RenderObject> around = <RenderObject>{
      for (
        RenderObject? node = target.parent;
        node != null && node != this;
        node = node.parent
      )
        node,
    };
    final BoxHitTestResult below = BoxHitTestResult();
    super.hitTest(below, position: position);

    return below.path.any(
      (HitTestEntry entry) =>
          entry.target is RenderPointerListener &&
          !around.contains(entry.target),
    );
  }
}

class _RenderTapTarget extends RenderProxyBox {
  _RenderTapTarget(this._link);

  _TapLink? _link;

  set link(_TapLink? value) {
    if (identical(value, _link)) return;

    _release();
    _link = value;
    if (attached) _link?.target = this;
  }

  /// The area in this box's coordinates.
  Rect get _area {
    // A control a class hides is no control, and must not come back as one.
    if (size.isEmpty) return Offset.zero & size;

    final Rect area = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: math.max(size.width, _minExtent),
      height: math.max(size.height, _minExtent),
    );
    final RenderBox? scope = _link?.scope;
    if (scope == null || !scope.attached) return area;

    // Left of and above the scope is off the header, and at the top of a
    // screen off the screen; below it, a parent may give the tap to a sibling.
    final Rect bounds =
        -localToGlobal(Offset.zero, ancestor: scope) & scope.size;

    final double dx = math.max(
      bounds.left - area.left,
      math.min(0, bounds.right - area.right),
    );
    final double dy = math.max(
      bounds.top - area.top,
      math.min(0, bounds.bottom - area.bottom),
    );

    // Never off the control itself: one scrolled out of the header takes its
    // area with it.
    final double slackX = (area.width - size.width) / 2;
    final double slackY = (area.height - size.height) / 2;

    return area.shift(
      Offset(dx.clamp(-slackX, slackX), dy.clamp(-slackY, slackY)),
    );
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _link?.target = this;
  }

  @override
  void detach() {
    _release();
    super.detach();
  }

  void _release() {
    if (identical(_link?.target, this)) _link?.target = null;
  }

  @override
  Rect get semanticBounds => _area;

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config
      ..isSemanticBoundary = true
      ..isMergingSemanticsOfDescendants = true;
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!_area.contains(position)) return false;
    if (size.contains(position)) {
      return super.hitTest(result, position: position);
    }

    // The control knows its own box only, so a tap beside it arrives at its
    // centre.
    final Offset centre = size.center(Offset.zero);

    return result.addWithRawTransform(
      transform: MatrixUtils.forceToPoint(centre),
      position: position,
      hitTest: (BoxHitTestResult result, Offset _) =>
          child!.hitTest(result, position: centre),
    );
  }
}
