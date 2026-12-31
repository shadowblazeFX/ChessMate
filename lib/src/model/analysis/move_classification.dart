import 'package:lichess_mobile/src/model/analysis/chess_review_classifier.dart';
import 'package:material_ui/material_ui.dart';

/// Unified ChessMate move classifications (backed by ChessReviewClassifier).
enum MoveClassification {
  brilliant('!!', 'Brilliant', Color(0xFF1BACA6), 'Best/excellent piece sacrifice that stays equal or better without already winning.'),
  great('!', 'Great', Color(0xFF5C8BB0), 'Finds the only critical move that saves or wins the game.'),
  best('★', 'Best', Color(0xFF95BB4A), 'Matches the top engine recommendation.'),
  excellent('👍', 'Excellent', Color(0xFF81B64C), 'Nearly as strong as the engine top choice (0–2% EP loss).'),
  good('✓', 'Good', Color(0xFF8FA86A), 'Solid, playable move (2–5% EP loss).'),
  book('B', 'Book', Color(0xFFA88865), 'Established opening theory.'),
  forced('→', 'Forced', Color(0xFF96AF8B), 'The only legal move in the position.'),
  tricky('!?', 'Tricky', Color(0xFF7B67F7), 'An OK move posing a practical threat that is hard to answer.'),
  inaccuracy('?!', 'Inaccuracy', Color(0xFFF7C045), 'Slightly weakens your position (5–10% EP loss).'),
  mistake('?', 'Mistake', Color(0xFFE58F2A), 'Gives your opponent a clear advantage (10–20% EP loss).'),
  miss('✕', 'Miss', Color(0xFFEE6C4D), 'Failed to punish an opponent error or missed a winning tactic.'),
  blunder('??', 'Blunder', Color(0xFFCA3431), 'Serious error losing 20%+ expected points.');

  const MoveClassification(this.glyph, this.label, this.color, this.description);

  final String glyph;
  final String label;
  final Color color;
  final String description;
}

MoveClassification classifyMove({
  required double winProbLoss,
  bool isBookMove = false,
  bool isForcedMove = false,
  bool isBestMove = false,
  bool isOnlyGoodMove = false,
  bool isSoundSacrifice = false,
  bool opponentBlunderedBefore = false,
  double playedWpAfter = 55.0,
  double bestWp = 55.0,
  int playerElo = 1500,
}) {
  final lossPct = (winProbLoss < 0 ? 0.0 : winProbLoss) * 100.0;
  final cls = ChessReviewClassifier.classifyMoveV2(
    loss: lossPct,
    isBest: isBestMove,
    playedWpAfter: playedWpAfter,
    bestWp: bestWp,
    secondWp: isOnlyGoodMove ? (bestWp - 14.0).clamp(0.0, 100.0) : null,
    sacrifice: isSoundSacrifice,
    oppPrevWp: opponentBlunderedBefore ? (bestWp - 14.0).clamp(0.0, 100.0) : bestWp,
    playerElo: playerElo,
    underpromoBrilliant: false,
    isBook: isBookMove,
    isForced: isForcedMove,
    cpAfter: null,
    bestCp: null,
    secondCp: null,
    isRecapture: false,
    isCheckmate: false,
    matDiffBefore: 0,
    strictChessCom: false,
  );
  return switch (cls) {
    ChessMoveClass.brilliant => MoveClassification.brilliant,
    ChessMoveClass.great => MoveClassification.great,
    ChessMoveClass.best => MoveClassification.best,
    ChessMoveClass.excellent => MoveClassification.excellent,
    ChessMoveClass.good => MoveClassification.good,
    ChessMoveClass.book => MoveClassification.book,
    ChessMoveClass.forced => MoveClassification.forced,
    ChessMoveClass.tricky => MoveClassification.tricky,
    ChessMoveClass.inaccuracy => MoveClassification.inaccuracy,
    ChessMoveClass.mistake => MoveClassification.mistake,
    ChessMoveClass.miss => MoveClassification.miss,
    ChessMoveClass.blunder => MoveClassification.blunder,
  };
}
