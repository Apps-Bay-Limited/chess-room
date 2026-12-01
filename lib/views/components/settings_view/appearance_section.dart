import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/model/app_themes.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/util/premium.dart';
import 'package:chess_room/views/components/premium/premium_paywall.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:chess_room/views/components/shared/position_board.dart';
import 'package:chess_room/views/components/shared/ui_sound.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

/// Board and piece-set pickers. Premium entries stay visible with a lock, so a
/// free player can see what the upgrade adds instead of a shorter list.
class AppearanceSection extends StatelessWidget {
  final AppModel appModel;

  const AppearanceSection({super.key, required this.appModel});

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final access = appModel.premiumAccess;
    final themes = themeList;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ThemeRow(
          key: const ValueKey('board-theme-picker'),
          label: strings.Board_Theme,
          options: [
            for (var index = 0; index < themes.length; index++)
              _ThemeOption(
                id: themes[index].name,
                label: themes[index].name,
                selected: themes[index].name == appModel.themeName,
                unlocked: access.isBoardThemeUnlocked(themes[index].name),
                leading: _BoardSwatch(
                  lightTile: themes[index].lightTile,
                  darkTile: themes[index].darkTile,
                  lightTileTexture: themes[index].lightTileTexture,
                  darkTileTexture: themes[index].darkTileTexture,
                ),
                onSelected: () => appModel.setTheme(index),
              ),
          ],
          feature: PremiumFeature.boardTheme,
        ),
        const SizedBox(height: 14),
        _ThemeRow(
          key: const ValueKey('piece-set-picker'),
          label: strings.Piece_Set,
          options: [
            for (var index = 0; index < appModel.pieceThemes.length; index++)
              _ThemeOption(
                id: appModel.pieceThemes[index],
                label: appModel.pieceThemes[index],
                selected: appModel.pieceThemes[index] == appModel.pieceTheme,
                unlocked:
                    access.isPieceThemeUnlocked(appModel.pieceThemes[index]),
                leading: _PieceSwatch(pieceTheme: appModel.pieceThemes[index]),
                onSelected: () => appModel.setPieceTheme(index),
              ),
          ],
          feature: PremiumFeature.pieceTheme,
        ),
        const SizedBox(height: 14),
        Center(
          child: Column(
            children: [
              SizedBox(
                key: const ValueKey('appearance-preview'),
                width: 170,
                // Shows the current board colors and piece set together, so a
                // selection can be judged without leaving Settings.
                child: PositionBoard(
                  board: ChessBoard(),
                  pieceTheme: appModel.pieceTheme,
                ),
              ),
              const SizedBox(height: 8),
              StatusPill(
                label: '${appModel.themeName} · ${appModel.pieceTheme}',
                dense: true,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BoardSwatch extends StatelessWidget {
  final Color lightTile;
  final Color darkTile;
  final String? lightTileTexture;
  final String? darkTileTexture;

  const _BoardSwatch({
    required this.lightTile,
    required this.darkTile,
    this.lightTileTexture,
    this.darkTileTexture,
  });

  Widget _tile(Color color, String? texture) {
    if (texture == null) return ColoredBox(color: color);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        image: DecorationImage(
          image: AssetImage('assets/images/$texture'),
          fit: BoxFit.cover,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.divider, width: 0.8),
        borderRadius: BorderRadius.circular(4),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(3.2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _tile(lightTile, lightTileTexture)),
                  Expanded(child: _tile(darkTile, darkTileTexture)),
                ],
              ),
            ),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _tile(darkTile, darkTileTexture)),
                  Expanded(child: _tile(lightTile, lightTileTexture)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PieceSwatch extends StatelessWidget {
  final String pieceTheme;

  const _PieceSwatch({required this.pieceTheme});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 18,
      height: 18,
      child: Image.asset(
        'assets/images/pieces/${formatPieceTheme(pieceTheme)}/knight_white.png',
        fit: BoxFit.contain,
        excludeFromSemantics: true,
        errorBuilder: (_, __, ___) => Container(
          decoration: const BoxDecoration(
            color: AppColors.accent,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}

class _ThemeOption {
  final String id;
  final String label;
  final bool selected;
  final bool unlocked;
  final Widget leading;
  final VoidCallback onSelected;

  const _ThemeOption({
    required this.id,
    required this.label,
    required this.selected,
    required this.unlocked,
    required this.leading,
    required this.onSelected,
  });
}

class _ThemeRow extends StatelessWidget {
  final String label;
  final List<_ThemeOption> options;
  final PremiumFeature feature;

  const _ThemeRow({
    super.key,
    required this.label,
    required this.options,
    required this.feature,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Text(
            label,
            style: AppTypography.cardTitle.copyWith(fontSize: 14.5),
          ),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              for (final option in options) ...[
                _ThemeChip(option: option, feature: feature),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ThemeChip extends StatelessWidget {
  final _ThemeOption option;
  final PremiumFeature feature;

  const _ThemeChip({required this.option, required this.feature});

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      selected: option.selected,
      button: true,
      child: TactilePress(
        child: CupertinoButton(
          key: ValueKey('theme-option-${option.id}'),
          padding: EdgeInsets.zero,
          minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
          onPressed: () {
            HapticFeedback.selectionClick();
            if (option.unlocked) {
              if (!option.selected) {
                playUiSound(context, sound: UiSound.selection);
              }
              option.onSelected();
            } else {
              playUiSound(context);
              showPremiumPaywall(context, feature: feature);
            }
          },
          child: AnimatedContainer(
            duration: reduceMotion ? Duration.zero : AppDurations.fast,
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            decoration: BoxDecoration(
              color: option.selected
                  ? AppColors.accentSoft
                  : AppColors.surfaceDeep.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(
                color: option.selected
                    ? AppColors.accent
                    : AppColors.dividerSoft,
                width: option.selected ? 1.4 : 0.85,
              ),
            ),
            child: Row(
              children: [
                option.leading,
                const SizedBox(width: 7),
                Text(
                  option.label,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    color: option.selected
                        ? AppColors.accentBright
                        : option.unlocked
                            ? AppColors.textPrimary
                            : AppColors.textSecondary,
                    fontSize: 13.5,
                    fontWeight:
                        option.selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
                if (!option.unlocked) ...[
                  const SizedBox(width: 5),
                  const Icon(
                    CupertinoIcons.lock_fill,
                    size: 12,
                    color: AppColors.accent,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
