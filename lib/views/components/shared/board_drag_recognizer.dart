import 'package:flutter/gestures.dart';

/// Picks a piece up from a board that itself sits in a scrolling page.
class BoardDragRecognizer extends PanGestureRecognizer {
  /// Whether a drag may start at a position. Elsewhere the page scrolls.
  late bool Function(Offset) canStart;

  /// Where the finger was lifted, or null if the gesture was cancelled.
  Offset? releasePosition;
  int? _pointer;

  BoardDragRecognizer() {
    dragStartBehavior = DragStartBehavior.down;
    onlyAcceptDragOnThreshold = true;
  }

  @override
  bool isPointerAllowed(PointerEvent event) =>
      _pointer == null &&
      super.isPointerAllowed(event) &&
      canStart(event.localPosition);

  @override
  void handleNonAllowedPointer(PointerDownEvent event) {
    // A second touch should not reject the existing drag's arena entry.
  }

  @override
  bool isPointerPanZoomAllowed(PointerPanZoomStartEvent event) => false;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _pointer = event.pointer;
    super.addAllowedPointer(event);
  }

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind kind,
    double? deviceTouchSlop,
  ) {
    // Use the scroll view's threshold so vertical piece drags can win too.
    return globalDistanceMoved.abs() > computeHitSlop(kind, gestureSettings);
  }

  @override
  void handleEvent(PointerEvent event) {
    // PanGestureRecognizer can report onEnd for a cancelled pointer.
    if (event is PointerUpEvent) releasePosition = event.localPosition;
    super.handleEvent(event);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    super.didStopTrackingLastPointer(pointer);
    _pointer = null;
    releasePosition = null;
  }
}
