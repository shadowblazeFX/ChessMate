import 'package:material_ui/material_ui.dart';

/// All 10 Chess.com-style move classifications layered onto Lichess analysis.
enum MoveClassification {
  brilliant('!!', 'Brilliant', Color(0xFF1BACA6), 'A bold, sound sacrifice that keeps or grows your edge.'),
  great('!', 'Great', Color(0xFF5C8BB0), 'Finds the only strong continuation in a critical moment.'),
  best('★', 'Best', Color(0xFF81B64C), 'Matches the top engine recommendation.'),
  excellent('✓', 'Excellent', Color(0xFF96BC4B), 'Nearly as strong as the engine top choice.'),
  good('○', 'Good', Color(0xFFA3B86C), 'Solid, playable move that maintains position.'),
  book('B', 'Book', Color(0xFFA88764), 'Established opening theory.'),
  inaccuracy('?!', 'Inaccuracy', Color(0xFFF7C045), 'Slightly weakens your position.'),
  mistake('?', 'Mistake', Color(0xFFE58F2A), 'Gives your opponent a clear advantage.'),
  miss('×', 'Miss', Color(0xFFEE6B5B), 'Overlooked a tactical chance or punishment.'),
  blunder('??', 'Blunder', Color(0xFFCA3431), 'Serious error that swings the evaluation decisively.');

  const MoveClassification(this.glyph, this.label, this.color, this.description);

  final String glyph;
  final String label;
  final Color color;
  final String description;
}

MoveClassification classifyMove({
  required double winProbLoss,
  bool isBookMove = false,
  bool isBestMove = false,
  bool isOnlyGoodMove = false,
  bool isSoundSacrifice = false,
  bool opponentBlunderedBefore = false,
}) {
  if (isBookMove) return MoveClassification.book;
  if (isSoundSacrifice && winProbLoss <= 0.04) return MoveClassification.brilliant;
  if (isOnlyGoodMove && isBestMove) return MoveClassification.great;
  if (isBestMove || winProbLoss <= 0.01) return MoveClassification.best;
  if (winProbLoss <= 0.03) return MoveClassification.excellent;
  if (winProbLoss <= 0.06) return MoveClassification.good;
  if (opponentBlunderedBefore && winProbLoss > 0.14) return MoveClassification.miss;
  if (winProbLoss <= 0.11) return MoveClassification.inaccuracy;
  if (winProbLoss <= 0.20) return MoveClassification.mistake;
  return MoveClassification.blunder;
}
