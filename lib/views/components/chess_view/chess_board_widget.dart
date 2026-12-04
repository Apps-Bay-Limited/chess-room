import 'package:chess_room/logic/chess_game.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:chess_room/views/components/shared/board_coordinates.dart';
import 'package:flame/game.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';

class ChessBoardWidget extends StatelessWidget {
  final AppModel appModel;
  final bool showCoordinates;

  const ChessBoardWidget(
    this.appModel, {
    super.key,
    this.showCoordinates = false,
  });

  @override
  Widget build(BuildContext context) {
    final game = appModel.game;
    game?.setReducedMotion(MediaQuery.disableAnimationsOf(context));
    // Flame stores its own logical board size at game creation. Scale the whole
    // GameWidget rather than changing that coordinate space on tablets.
    final logicalSize = game?.width ??
        (MediaQuery.sizeOf(context).width - 44).clamp(240.0, 560.0);
    final isRetro = appModel.theme.name == 'Video Chess';
    final frameInset = isRetro ? 0.0 : 15.0;

    return LayoutBuilder(builder: (context, constraints) {
      final available = constraints.maxWidth.clamp(0.0, 600.0);
      final boardSize = (logicalSize + frameInset).clamp(0.0, available);
      return BoardCoordinates(
        visible: showCoordinates,
        flipped: appModel.flip &&
            appModel.playingWithAI &&
            appModel.playerSide == Player.player2,
        child: SizedBox(
          width: boardSize,
          height: boardSize,
          child: FittedBox(
            fit: BoxFit.contain,
            child: Container(
              padding: isRetro ? EdgeInsets.zero : const EdgeInsets.all(6),
              decoration: !isRetro
                  ? BoxDecoration(
                      color: appModel.theme.frameColor ?? AppColors.boardFrame,
                      border: Border.all(
                        color: appModel.theme.border.withValues(alpha: 0.45),
                        width: 1.3,
                      ),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: const [
                        BoxShadow(
                          blurRadius: 24,
                          offset: Offset(0, 10),
                          color: Color(0x70000000),
                        ),
                        BoxShadow(
                          blurRadius: 4,
                          offset: Offset(0, 2),
                          color: Color(0x38000000),
                        ),
                      ],
                    )
                  : const BoxDecoration(),
              child: ClipRRect(
                borderRadius: !isRetro
                    ? BorderRadius.circular(9)
                    : BorderRadius.zero,
                child: SizedBox(
                  width: logicalSize,
                  height: logicalSize,
                  child: game != null
                      ? _BoardInput(key: ObjectKey(game), game: game)
                      : const SizedBox(),
                ),
              ),
            ),
          ),
        ),
      );
    });
  }
}

class _BoardInput extends StatelessWidget {
  final ChessGame game;

  const _BoardInput({super.key, required this.game});

  @override
  Widget build(BuildContext context) {
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        TapGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
              TapGestureRecognizer.new,
              (recognizer) {
                recognizer.onTapUp = (event) =>
                    game.tapSquareAt(event.localPosition);
              },
            ),
        _BoardDragRecognizer:
            GestureRecognizerFactoryWithHandlers<_BoardDragRecognizer>(
              _BoardDragRecognizer.new,
              (recognizer) {
                recognizer.canStart = game.canStartDrag;
                recognizer.onStart = (event) =>
                    game.startDrag(event.localPosition);
                recognizer.onUpdate = (event) =>
                    game.updateDrag(event.localPosition);
                recognizer.onCancel = game.cancelDrag;
                recognizer.onEnd = (_) {
                  final position = recognizer.releasePosition;
                  if (position == null) {
                    game.cancelDrag();
                  } else {
                    game.endDrag(position);
                  }
                };
              },
            ),
      },
      child: GameWidget(key: ValueKey(game), game: game),
    );
  }
}

class _BoardDragRecognizer extends PanGestureRecognizer {
  late bool Function(Offset) canStart;
  Offset? releasePosition;
  int? _pointer;

  _BoardDragRecognizer() {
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
