import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../../../support/control_name.dart';
import '../../../support/reduce_motion.dart';
import '../../theme/magic_starter_tokens.dart';
import 'bottom_sheet_panel.dart';

/// The two shares of the usable height an expandable sheet rests at.
const double _halfShare = 0.5;
const double _full = 1;

/// The least height half may have above the safe area. Below it a handle, a
/// one-line header and a footer do not fit, so the sheet rests at full only: a
/// phone in landscape, or a small one with the keyboard up.
const double _minHalfHeight = 200;

/// The release speed, in logical pixels a second, from which a drag is a
/// fling, and the share of the half-height sheet that must still show for a
/// slower release to keep it open. Both are what Flutter's bottom sheet uses,
/// so an expandable sheet closes on the same gesture as any other.
const double _flingVelocity = 700;
const double _closeThreshold = 0.5;

const Duration _snapDuration = Duration(milliseconds: 250);

/// The frame of `MSBottomSheet.show(expandable: true)`: an
/// [MSBottomSheetPanel] that rests at half of the usable height or at all of
/// it, and slides off the bottom edge when it is dragged closed.
///
/// Package-internal, and only for a sheet route whose own drag is off and that
/// keeps the sheet below the top safe area (`ModalPresenter.showSheet` with
/// `expandable`): the usable height is the room the route gives, less the
/// larger of the keyboard and the bottom safe area.
///
/// Flutter's `DraggableScrollableSheet` is not used: it resizes rather than
/// slides below its smallest height, treats any release above 50 pixels a
/// second as a fling, and leaves a drag outside its one scroll view (the
/// handle, a body that owns its scrolling) to the caller.
class ExpandableSheet extends StatefulWidget {
  /// See `MSBottomSheet.title`.
  final String? title;

  /// See `MSBottomSheet.description`.
  final String? description;

  /// See `MSBottomSheet.leading`.
  final Widget? leading;

  /// See `MSBottomSheet.trailing`.
  final Widget? trailing;

  /// See `MSBottomSheet.body`.
  final Widget body;

  /// See `MSBottomSheet.scrollable`.
  final bool scrollable;

  /// See `MSBottomSheet.footerBuilder`.
  final Widget Function(BuildContext sheetContext)? footerBuilder;

  /// The key on the footer's wrapper.
  final Key footerKey;

  /// While its value is false no drag closes the sheet; null always lets one.
  final ValueListenable<bool>? canDismiss;

  /// Creates an [ExpandableSheet].
  const ExpandableSheet({
    super.key,
    this.title,
    this.description,
    this.leading,
    this.trailing,
    required this.body,
    required this.scrollable,
    this.footerBuilder,
    required this.footerKey,
    this.canDismiss,
  });

  /// See `MSBottomSheet.scrollControllerOf`.
  static ScrollController? scrollControllerOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SheetScroll>()?.controller;

  @override
  State<ExpandableSheet> createState() => _ExpandableSheetState();
}

class _ExpandableSheetState extends State<ExpandableSheet>
    with SingleTickerProviderStateMixin {
  /// The share of [_usable] the sheet shows; below [_half] the panel keeps its
  /// half height and slides down instead of shrinking.
  late final AnimationController _share = AnimationController(
    vsync: this,
    value: _halfShare,
  );

  late final _SheetScrollController _scroll = _SheetScrollController(this);

  /// The usable height in logical pixels, as of the last layout.
  double _usable = 0;

  /// Whether half is too short to rest at, as of the last layout.
  bool _onlyFull = false;

  /// The height the sheet rests at or is on its way to.
  bool _expanded = false;

  /// Whether the drag in progress began above half, and so stops there.
  bool _dragFromAboveHalf = false;

  /// The strip at the bottom of the screen the usable height leaves out.
  double _inset = 0;

  bool _keyboardUp = false;
  bool _hasFocus = false;
  bool _typing = false;

  /// The lower of the two heights: full where half has no room.
  double get _half => _onlyFull ? _full : _halfShare;

  /// The lowest share a drag may reach now. Read on every move, so a guard
  /// that turns false holds the sheet even in the middle of a drag.
  double get _floor =>
      _dragFromAboveHalf || !(widget.canDismiss?.value ?? true) ? _half : 0;

  bool get _atRest => _share.value == _half || _share.value == _full;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final double keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final double inset = math.max(
      keyboard,
      MediaQuery.viewPaddingOf(context).bottom,
    );
    final double taken = inset - _inset;
    _inset = inset;
    _keyboardUp = keyboard > 0;
    _makeRoomForTyping(taken: taken);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _share.dispose();
    super.dispose();
  }

  /// Grows the sheet when the keyboard comes up for something inside it: half
  /// of what a keyboard leaves on a small phone is handle and footer, with no
  /// room to show the field. Only the moment it starts counts, so a person can
  /// still drag the sheet back to half while typing.
  ///
  /// [taken] is the usable height the keyboard took in this very step. The
  /// growth starts from the height the sheet had before it: half of the new
  /// room can be too short for the header and the footer alone.
  void _makeRoomForTyping({double taken = 0}) {
    final bool typing = _keyboardUp && _hasFocus;
    if (typing && !_typing) {
      final double share = _share.value;
      _share.value = clampDouble(
        share * _usable / (_usable - taken),
        share,
        _full,
      );
      unawaited(_growToFocus());
    }
    _typing = typing;
  }

  /// A field scrolls itself into view as the keyboard rises, in the viewport
  /// of that moment. The taller sheet can pin the header the short one
  /// scrolled away, over that very field, so it is shown again at the end.
  Future<void> _growToFocus() async {
    await _moveTo(_full);
    await WidgetsBinding.instance.endOfFrame;

    if (mounted) {
      FocusManager.instance.primaryFocus?.context
          ?.findRenderObject()
          ?.showOnScreen();
    }
  }

  void _onFocusChange(bool hasFocus) {
    _hasFocus = hasFocus;
    _makeRoomForTyping();
  }

  void _toggle() => unawaited(_moveTo(_expanded ? _half : _full));

  /// Takes the sheet to [share], at once under Reduce Motion. Completes when
  /// it is there, and never when a drag or another move takes over.
  Future<void> _moveTo(double share) async {
    final bool expanded = share == _full;
    if (expanded != _expanded) {
      setState(() => _expanded = expanded);
    }

    if (magicStarterReducesMotion(context)) {
      _share.value = share;

      return;
    }

    await _share.animateTo(
      share,
      duration: _snapDuration,
      curve: Curves.easeOutCubic,
    );
  }

  void _startDrag() {
    _share.stop();
    _dragFromAboveHalf = _share.value > _half;
  }

  /// Moves the sheet with a finger that travelled [dy] pixels (down is
  /// positive) and returns what the sheet could not take.
  double _dragBy(double dy) {
    final double share = _share.value;
    final double taken = clampDouble(
      dy,
      (share - _full) * _usable,
      (share - _floor) * _usable,
    );
    if (taken != 0) {
      _share.value = share - taken / _usable;
    }

    return dy - taken;
  }

  /// Settles a released sheet; [velocity] is in pixels a second, down
  /// positive.
  void _endDrag(double velocity) {
    final double share = _share.value;

    // 1. A fling goes to the next height the way it was thrown, a slower
    //    release to the nearer one.
    final double target;
    if (velocity >= _flingVelocity) {
      target = share > _half ? _half : _floor;
    } else if (velocity <= -_flingVelocity) {
      target = share < _half ? _half : _full;
    } else if (share < _half * _closeThreshold) {
      target = _floor;
    } else {
      target = share < (_half + _full) / 2 ? _half : _full;
    }

    // 2. Zero is not a height to rest at: the route's own exit takes the sheet
    //    down from where it was let go.
    if (target == 0) {
      unawaited(_close());

      return;
    }

    unawaited(_moveTo(target));
  }

  /// Closes the route, or brings the sheet back to half when a `PopScope` in
  /// the body refuses or another route is on top of it. A sheet the app closed
  /// under the finger is no longer the current route, and a pop would take the
  /// page below it.
  Future<void> _close() async {
    final ModalRoute<Object?> route = ModalRoute.of(context)!;
    if (route.isCurrent) {
      await Navigator.of(context).maybePop();
    }

    if (mounted && route.isActive) {
      unawaited(_moveTo(_half));
    }
  }

  /// Takes in the height the route gives. A sheet at half that has no room for
  /// it any more goes to full after this frame, since a layout may not move it.
  void _measure(double height, {required double safeArea}) {
    _usable = math.max(0, height - _inset);
    final bool onlyFull = _usable * _halfShare < _minHalfHeight + safeArea;
    if (onlyFull == _onlyFull) return;
    _onlyFull = onlyFull;

    if (onlyFull && !_expanded) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_onlyFull || _expanded) return;
        _share.value = _full;
        setState(() => _expanded = true);
      });
    }
  }

  /// The part of the panel that shows. The panel spends the [keyboard]'s share
  /// as its own padding, so that strip is no part of what slides away.
  double _shownPart(double keyboard) {
    final double half = _half * _usable + keyboard;

    return half <= 0
        ? 1
        : math.min(1, (_share.value * _usable + keyboard) / half);
  }

  @override
  Widget build(BuildContext context) {
    final double keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final double safeArea = math.max(
      0,
      MediaQuery.viewPaddingOf(context).bottom - keyboard,
    );

    // The semantics actions of this detector would scroll-drag the sheet; a
    // person who cannot drag has the handle instead.
    return GestureDetector(
      excludeFromSemantics: true,
      onVerticalDragStart: (_) => _startDrag(),
      onVerticalDragUpdate: (details) => _dragBy(details.primaryDelta!),
      onVerticalDragEnd: (details) => _endDrag(details.primaryVelocity!),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        onFocusChange: _onFocusChange,
        child: LayoutBuilder(
          builder: (context, constraints) {
            _measure(constraints.maxHeight, safeArea: safeArea);

            return AnimatedBuilder(
              animation: _share,
              builder: (context, panel) => Align(
                alignment: Alignment.topCenter,
                heightFactor: _shownPart(keyboard),
                child: SizedBox(
                  height: math.max(_share.value, _half) * _usable + keyboard,
                  child: panel,
                ),
              ),
              child: MSBottomSheetPanel(
                title: widget.title,
                description: widget.description,
                leading: widget.leading,
                trailing: widget.trailing,
                body: widget.scrollable
                    ? widget.body
                    : SheetScroll(controller: _scroll, child: widget.body),
                scrollable: widget.scrollable,
                footerBuilder: widget.footerBuilder,
                footerKey: widget.footerKey,
                fill: true,
                scrollController: _scroll,
                handleBuilder: _buildHandle,
              ),
            );
          },
        ),
      ),
    );
  }

  /// The handle as a control: the way to both heights for a person who cannot
  /// drag. With one height to rest at it is a mark only.
  Widget _buildHandle(Widget bar) {
    if (_onlyFull) {
      return SizedBox(height: 44, child: Center(child: bar));
    }

    // Android's 48 dp target. The handle grows itself rather than taking
    // `magicStarterTouchTarget`: below it the scroll view takes the tap.
    final String height = defaultTargetPlatform == TargetPlatform.android
        ? 'h-12'
        : 'h-11';

    return MergeSemantics(
      child: Semantics(
        expanded: _expanded,
        // Not the button's own `semanticLabel`, which would drop the focusable
        // state from the node.
        label: magicStarterControlName(
          'magic_starter.sheet.handle',
          'Sheet handle',
        ),
        child: WButton(
          onTap: _toggle,
          className:
              'w-24 $height flex items-center justify-center rounded-lg '
              'focus:ring-2 focus:ring-inset '
              '${MagicStarterTokens.focusRing(context, fill: 'bg-primary')}',
          child: bar,
        ),
      ),
    );
  }
}

/// The controller of the scroll view the sheet draws around a scrollable body,
/// or of the one a body that scrolls itself asks for.
class _SheetScrollController extends ScrollController {
  final _ExpandableSheetState sheet;

  _SheetScrollController(this.sheet);

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) {
    return _SheetScrollPosition(
      sheet: sheet,
      // A body that fits still has to hand its drag to the sheet, and one that
      // starts to fit as the sheet grows must not lose the drag growing it.
      physics: const AlwaysScrollableScrollPhysics().applyTo(physics),
      context: context,
      oldPosition: oldPosition,
    );
  }
}

/// Shares one finger between the body's scroll and the sheet's height: up
/// grows the sheet before it scrolls, down scrolls to the top before it
/// shrinks the sheet.
class _SheetScrollPosition extends ScrollPositionWithSingleContext {
  final _ExpandableSheetState sheet;

  /// Whether the drag in progress may move the sheet.
  bool _movesSheet = false;

  _SheetScrollPosition({
    required this.sheet,
    required super.physics,
    required super.context,
    super.oldPosition,
  });

  /// New physics in mid-drag make a new position that takes the drag over, and
  /// what that drag may do comes with it.
  @override
  void absorb(ScrollPosition other) {
    super.absorb(other);
    if (other is _SheetScrollPosition) {
      _movesSheet = other._movesSheet;
      other._movesSheet = false;
    }
  }

  @override
  Drag drag(DragStartDetails details, VoidCallback dragCancelCallback) {
    // A screen reader's scroll action arrives as a drag with no pointer kind.
    // It asks for the next page of the body: taken as a drag it would nudge the
    // sheet, which then settles back with nothing scrolled.
    // A horizontal or reversed view given the controller has this position
    // too. The first says nothing about the sheet's height, and Flutter negates
    // the second's deltas, which would move the sheet against the finger.
    _movesSheet = details.kind != null && axisDirection == AxisDirection.down;
    if (_movesSheet) {
      sheet._startDrag();
    }

    return super.drag(details, dragCancelCallback);
  }

  @override
  void applyUserOffset(double delta) {
    // The view was reversed in mid-drag: the rest of the drag is its own.
    if (_movesSheet && axisDirection != AxisDirection.down) {
      _movesSheet = false;
      sheet._endDrag(0);
    }

    // A body pulled past its top springs back before anything else moves.
    if (!_movesSheet || pixels < minScrollExtent) {
      super.applyUserOffset(delta);

      return;
    }

    // 1. Down, the body takes what brings it to its top.
    final double scrolled = delta > 0
        ? math.min(delta, pixels - minScrollExtent)
        : 0;
    if (scrolled > 0) {
      super.applyUserOffset(scrolled);
    }

    // 2. The sheet takes the rest, and what it cannot take is the body's
    //    again: its scroll on the way up, its overscroll on the way down.
    final double left = sheet._dragBy(delta - scrolled);
    if (left != 0) {
      super.applyUserOffset(left);
    }
  }

  /// Something else took the scroll over mid-drag (the caret brought into
  /// view, a `jumpTo`), so no release will settle the sheet.
  @override
  void beginActivity(ScrollActivity? newActivity) {
    final bool interrupted = _movesSheet && activity is DragScrollActivity;
    super.beginActivity(newActivity);

    if (interrupted) {
      _movesSheet = false;
      sheet._endDrag(0);
    }
  }

  /// A view taken out in mid-drag (a list swapped for a spinner) is released by
  /// nothing, and one that gives the controller back takes the drag, and so
  /// this position's activity, to a position of its own. The sheet is settled
  /// here for both, after the frame: a move calls `setState`. The sheet itself
  /// may be what is leaving.
  @override
  void dispose() {
    if (_movesSheet && (activity == null || activity is DragScrollActivity)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (sheet.mounted) sheet._endDrag(0);
      });
      // A replaced position is disposed in a microtask after its frame.
      WidgetsBinding.instance.ensureVisualUpdate();
    }
    super.dispose();
  }

  /// Scroll velocities point the other way from a finger's: a positive one is
  /// a finger thrown up.
  @override
  void goBallistic(double velocity) {
    // Also called whenever the viewport resizes, which the sheet's own
    // settling does every frame; only the end of a drag may settle the sheet.
    if (!_movesSheet || activity is! DragScrollActivity) {
      super.goBallistic(velocity);

      return;
    }
    _movesSheet = false;

    final bool bodyTakesFling = velocity > 0
        ? sheet._share.value == _full
        : pixels > minScrollExtent;
    if (sheet._atRest && (velocity == 0 || bodyTakesFling)) {
      super.goBallistic(velocity);

      return;
    }

    sheet._endDrag(-velocity);
    super.goBallistic(0);
  }
}
