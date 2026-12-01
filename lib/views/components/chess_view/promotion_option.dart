import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_piece.dart';
import 'package:chess_room/logic/chess_piece_labels.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:chess_room/views/components/shared/ui_sound.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

class PromotionOption extends StatelessWidget {
  final AppModel appModel;
  final ChessPieceType promotionType;
  final VoidCallback? onSelected;

  const PromotionOption(
    this.appModel,
    this.promotionType, {
    super.key,
    this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: chessPieceLabel(S.of(context), promotionType, appModel.turn),
      button: true,
      child: CupertinoButton(
        minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
        padding: const EdgeInsets.all(6),
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: AppColors.surfaceRaised,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(
              color: AppColors.accentBorder.withValues(alpha: 0.5),
              width: 0.9,
            ),
          ),
          child: Image(
            width: 38,
            height: 38,
            fit: BoxFit.contain,
            excludeFromSemantics: true,
            image: AssetImage(
              'assets/images/pieces/${formatPieceTheme(appModel.pieceTheme)}'
              '/${pieceTypeToString(promotionType)}_${_playerColor()}.png',
            ),
          ),
        ),
        onPressed: onSelected ??
            () {
              HapticFeedback.mediumImpact();
              playUiSound(context, sound: UiSound.selection);
              appModel.game?.promote(promotionType);
              appModel.update();
              Navigator.pop(context);
            },
      ),
    );
  }

  String _playerColor() {
    return appModel.turn == Player.player1 ? 'white' : 'black';
  }
}
