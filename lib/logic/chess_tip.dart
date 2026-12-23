import 'dart:math';

import 'package:chess_room/logic/move_calculation/ai_move_calculation.dart';
import 'package:chess_room/logic/move_calculation/move_classes/move.dart';

int tipSearchDepth(int currentDifficulty) {
  return max(3, aiSearchLimits(currentDifficulty).depth + 1);
}

Move? calculateTipMove(Map args) {
  return calculateBestMove(
    args['board'],
    args['player'],
    args['searchDepth'],
    // Return the deepest completed iteration even on slower devices.
    timeBudget: const Duration(milliseconds: 1200),
    history: args['history'] ?? const [],
  );
}
