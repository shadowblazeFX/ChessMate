import 'package:material_ui/material_ui.dart';

/// All 11 official Chess.com Game Review move classifications (strict 0/2/5/10/20% EP).
enum MoveClassification {
  brilliant('!!', 'Brilliant', Color(0xFF1BACA6), 'A bold, sound sacrifice that keeps or grows your edge.'),
  great('!', 'Great', Color(0xFF5C8BB0), 'Finds the only critical move that saves or wins the game.'),
  best('★', 'Best', Color(0xFF81B64C), 'Matches the top engine recommendation.'),
  excellent('++', 'Excellent', Color(0xFF96BC4B), 'Nearly as strong as the engine top choice (0–2% EP loss).'),
  good('+', 'Good', Color(0xFFA3B86C), 'Solid, playable move (2–5% EP loss).'),
  book('B', 'Book', Color(0xFFA88764), 'Established opening theory.'),
  forced('→', 'Forced', Color(0xFF96AF8B), 'The only legal move in the position.'),
  inaccuracy('?!', 'Inaccuracy', Color(0xFFF7C045), 'Slightly weakens your position (5–10% EP loss).'),
  mistake('?', 'Mistake', Color(0xFFE58F2A), 'Gives your opponent a clear advantage (10–20% EP loss).'),
  miss('×', 'Miss', Color(0xFFEE6B5B), 'Overlooked a key tactical chance or opponent blunder (<20% EP loss).'),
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
}) {
  if (isBookMove) return MoveClassification.book;
  if (isForcedMove) return MoveClassification.forced;
  final loss = winProbLoss < 0 ? 0.0 : winProbLoss;
  if (isSoundSacrifice && (isBestMove || loss <= 0.02)) return MoveClassification.brilliant;
  if (loss >= 0.20) return MoveClassification.blunder;
  if (opponentBlunderedBefore && loss >= 0.10) return MoveClassification.miss;
  if (loss > 0.10) return MoveClassification.mistake;
  if (loss > 0.05) return MoveClassification.inaccuracy;
  if (isOnlyGoodMove && isBestMove) return MoveClassification.great;
  if (isBestMove) return MoveClassification.best;
  if (loss <= 0.02) return MoveClassification.excellent;
  return MoveClassification.good;
}
