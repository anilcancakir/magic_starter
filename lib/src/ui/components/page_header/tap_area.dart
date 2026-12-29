import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

/// The least a [MSTapTarget] takes a tap in, each way, in logical pixels.
const double _minExtent = 48;

/// Where a [MSTapTarget] and the [MSTapScope]s above it find each other.
class _TapLink {
  _TapLink? parent;
  RenderBox? scope;

  /// Every target below.
  final Set<_RenderTapTarget> targets = <_RenderTapTarget>{};
}

/// Gives the [child] of a control a tap and semantics area of at least 48 x 48
/// without changing its size in the layout.
///
/// The area is centred on the control and moved, never shrunk, to stay inside
/// the nearest [MSTapScope] above: in from its left and top edges, and from its
/// right and bottom edges as far as those allow. Only a scope delivers the taps
/// beside the control, so without one only the semantics rect grows.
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

/// [control] with a tap and semantics area of 48 x 48 on Android, around the
/// size it has; on every other platform [control] itself.
///
/// The part of the area beside the control takes taps inside a [MSTapScope].
/// A function and not a widget: a Wind parent lays a child out by its type, so
/// nothing may stand between the two where no area is added.
Widget magicStarterTouchTarget(Widget control) =>
    defaultTargetPlatform == TargetPlatform.android
    ? WDiv(child: MSTapTarget(child: control))
    : control;

/// Delivers a tap to a [MSTapTarget] below it anywhere in that target's area,
/// also where the boxes between them end before it.
///
/// Scopes nest: each delivers to the targets below it, and the nearest bounds
/// the area of a target. A tap another control takes stays with it: the area
/// only gets what nothing else listens for, and between two areas the nearer
/// control wins. A listener covering a control whole from behind, a route's
/// barrier or a card under it, counts as its background and not as another
/// control. A control a tap at its centre would not reach (off stage, ignoring
/// pointers, covered) gets none beside it either.
///
/// A tap on the control's own box travels as it always did. One beside it
/// reaches the control first, then whatever listens at that point, so a drag
/// that starts there still scrolls.
class MSTapScope extends StatefulWidget {
  /// Whether this scope delivers taps; `false` leaves hit testing as it was.
  final bool enabled;

  /// The subtree holding the targets.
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
    _link.parent = _TapScope.linkOf(context);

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
    final _RenderTapTarget? target = _targetAt(position);
    if (target == null) return super.hitTest(result, position: position);

    result.addWithPaintTransform(
      transform: target.getTransformTo(this),
      position: position,
      hitTest: (BoxHitTestResult result, Offset position) {
        target.hitArea(result, position);

        return true;
      },
    );
    // What the position itself reaches, a scroll view say, hears it too.
    if (!super.hitTest(result, position: position)) {
      result.add(BoxHitTestEntry(this, position));
    }

    return true;
  }

  /// The target a tap at [position], beside its control, belongs to, if any.
  _RenderTapTarget? _targetAt(Offset position) {
    if (!enabled) return null;

    // 1. The targets whose area holds the position beside their own box, by
    //    distance to the control.
    final List<(double, _RenderTapTarget)> near =
        <(double, _RenderTapTarget)>[];
    for (final _RenderTapTarget target in link.targets) {
      if (!target.hasSize) continue;

      final Matrix4? toTarget = Matrix4.tryInvert(target.getTransformTo(this));
      if (toTarget == null) continue;

      final Offset local = MatrixUtils.transformPoint(toTarget, position);
      if (!target.area.contains(local) ||
          (Offset.zero & target.size).contains(local)) {
        continue;
      }

      final Offset nearest = Offset(
        local.dx.clamp(0, target.size.width),
        local.dy.clamp(0, target.size.height),
      );
      near.add(((local - nearest).distanceSquared, target));
    }
    if (near.isEmpty) return null;

    near.sort((a, b) => a.$1.compareTo(b.$1));

    // 2. None where the position reaches a control as it is, its own box or
    //    through a scope below. Else the nearest one no other control has the
    //    position from.
    final BoxHitTestResult below = BoxHitTestResult();
    super.hitTest(below, position: position);
    if (near.any((candidate) => _reaches(below, candidate.$2))) return null;

    for (final (_, _RenderTapTarget target) in near) {
      if (!_isClaimed(below, target) && _isReachable(target)) return target;
    }

    return null;
  }

  /// Whether another control listens for the pointer [below] was tested at.
  ///
  /// A listener around [target] too, a scroll view's say, is no other control,
  /// and neither is one behind it covering it whole, a route's barrier say.
  bool _isClaimed(BoxHitTestResult below, _RenderTapTarget target) {
    final Set<RenderObject> around = <RenderObject>{
      for (
        RenderObject? node = target.parent;
        node != null && node != this;
        node = node.parent
      )
        node,
    };
    final Rect own = _rectOf(target).deflate(0.5);

    return below.path.any((HitTestEntry entry) {
      final Object listener = entry.target;
      if (listener is TextSpan) return listener.recognizer != null;
      if (listener is! RenderPointerListener || around.contains(listener)) {
        return false;
      }
      final Rect other = _rectOf(listener);

      return other.expandToInclude(own) != other;
    });
  }

  /// Whether a tap at the centre of [target] arrives at it. A hit test calls
  /// past what a tap would not pass: an off stage page, a barrier, a clip.
  bool _isReachable(_RenderTapTarget target) {
    final BoxHitTestResult probe = BoxHitTestResult();
    super.hitTest(probe, position: _rectOf(target).center);

    return _reaches(probe, target);
  }

  /// Whether [result] arrived at [target] or something in it.
  bool _reaches(BoxHitTestResult result, _RenderTapTarget target) {
    return result.path.any((HitTestEntry entry) {
      final Object hit = entry.target;
      for (
        RenderObject? node = hit is RenderObject ? hit : null;
        node != null;
        node = node.parent
      ) {
        if (node == target) return true;
      }

      return false;
    });
  }

  Rect _rectOf(RenderBox box) => MatrixUtils.transformRect(
    box.getTransformTo(this),
    Offset.zero & box.size,
  );
}

class _RenderTapTarget extends RenderProxyBox {
  _RenderTapTarget(this._link);

  _TapLink? _link;

  set link(_TapLink? value) {
    if (identical(value, _link)) return;

    _release();
    _link = value;
    if (attached) _register();
  }

  /// Where [_register] put this box, so it leaves the same sets.
  final List<Set<_RenderTapTarget>> _registeredIn = <Set<_RenderTapTarget>>[];

  void _register() {
    for (_TapLink? link = _link; link != null; link = link.parent) {
      _registeredIn.add(link.targets..add(this));
    }
  }

  /// The area in this box's coordinates.
  Rect get area {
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
    _register();
  }

  @override
  void detach() {
    _release();
    super.detach();
  }

  void _release() {
    for (final Set<_RenderTapTarget> targets in _registeredIn) {
      targets.remove(this);
    }
    _registeredIn.clear();
  }

  @override
  Rect get semanticBounds => area;

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config
      ..isSemanticBoundary = true
      ..isMergingSemanticsOfDescendants = true;
  }

  /// Delivers a tap at [position], inside [area], to the control: where it
  /// landed on the control's own box, at its centre beside it, since the
  /// control knows that box only.
  void hitArea(BoxHitTestResult result, Offset position) {
    if (size.contains(position)) {
      super.hitTest(result, position: position);
      return;
    }

    final Offset centre = size.center(Offset.zero);
    result.addWithRawTransform(
      transform: MatrixUtils.forceToPoint(centre),
      position: position,
      hitTest: (BoxHitTestResult result, Offset _) =>
          child!.hitTest(result, position: centre),
    );
  }
}
