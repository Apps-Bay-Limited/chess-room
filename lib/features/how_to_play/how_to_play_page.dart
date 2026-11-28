import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/shared/app_page.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:flutter/cupertino.dart';

class HowToPlayPage extends StatelessWidget {
  const HowToPlayPage({super.key});

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);

    return AppPage(
      title: strings.How_To_Play_Chess,
      child: AppContent(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          children: [
            Text(strings.How_To_Play_Intro, style: AppTypography.bodyMuted),
            const SizedBox(height: 14),
            _RuleSection(
              title: strings.Chess_Goal_Title,
              children: [_RuleText(strings.Chess_Goal_Body)],
            ),
            const SizedBox(height: 10),
            _RuleSection(
              title: strings.Chess_Setup_Title,
              children: [_RuleText(strings.Chess_Setup_Body)],
            ),
            const SizedBox(height: 10),
            _RuleSection(
              key: const ValueKey('how-to-play-pieces'),
              title: strings.Chess_Pieces_Title,
              children: [
                _PieceRule(symbol: '♔', rule: strings.Chess_King_Rule),
                _PieceRule(symbol: '♕', rule: strings.Chess_Queen_Rule),
                _PieceRule(symbol: '♖', rule: strings.Chess_Rook_Rule),
                _PieceRule(symbol: '♗', rule: strings.Chess_Bishop_Rule),
                _PieceRule(symbol: '♘', rule: strings.Chess_Knight_Rule),
                _PieceRule(
                    symbol: '♙', rule: strings.Chess_Pawn_Rule, isLast: true),
              ],
            ),
            const SizedBox(height: 10),
            _RuleSection(
              key: const ValueKey('how-to-play-special-moves'),
              title: strings.Chess_Special_Moves_Title,
              children: [
                _BulletRule(strings.Chess_Castling_Rule),
                _BulletRule(strings.Chess_En_Passant_Rule),
                _BulletRule(strings.Chess_Promotion_Rule, isLast: true),
              ],
            ),
            const SizedBox(height: 10),
            _RuleSection(
              title: strings.Chess_Check_Title,
              children: [_RuleText(strings.Chess_Check_Body)],
            ),
            const SizedBox(height: 10),
            _RuleSection(
              title: strings.Chess_Draws_Title,
              children: [_RuleText(strings.Chess_Draws_Body)],
            ),
            const SizedBox(height: 10),
            _RuleSection(
              title: strings.Chess_Tips_Title,
              children: [_RuleText(strings.Chess_Tips_Body)],
            ),
          ],
        ),
      ),
    );
  }
}

class _RuleSection extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _RuleSection({
    super.key,
    required this.title,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return GameCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppTypography.heading),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }
}

class _RuleText extends StatelessWidget {
  final String text;

  const _RuleText(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(text, style: AppTypography.bodyMuted);
  }
}

class _PieceRule extends StatelessWidget {
  final String symbol;
  final String rule;
  final bool isLast;

  const _PieceRule({
    required this.symbol,
    required this.rule,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.accentSoft,
              borderRadius: BorderRadius.circular(AppRadius.xs),
              border: Border.all(
                color: AppColors.accentBorder.withValues(alpha: 0.3),
              ),
            ),
            child: Text(
              symbol,
              textScaler: TextScaler.noScaling,
              style: const TextStyle(
                color: AppColors.accentBright,
                fontSize: 21,
                height: 1,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: _RuleText(rule)),
        ],
      ),
    );
  }
}

class _BulletRule extends StatelessWidget {
  final String rule;
  final bool isLast;

  const _BulletRule(this.rule, {this.isLast = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.accent,
                shape: BoxShape.circle,
              ),
              child: SizedBox(width: 6, height: 6),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: _RuleText(rule)),
        ],
      ),
    );
  }
}
