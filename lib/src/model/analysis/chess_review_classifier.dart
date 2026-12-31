import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:lichess_mobile/src/utils/chessboard.dart';

int _fileOf(Square sq) => sq.value & 7;
int _rankOf(Square sq) => sq.value >> 3;

/// All 12 Chess.com Support-aligned Game Review move classifications (11 classic + Tricky !?).
enum ChessMoveClass {
  brilliant('Brilliant', '!!'),
  great('Great', '!'),
  best('Best', '★'),
  excellent('Excellent', '👍'),
  good('Good', '✓'),
  book('Book', 'B'),
  forced('Forced', '→'),
  inaccuracy('Inaccuracy', '?!'),
  mistake('Mistake', '?'),
  miss('Miss', '✕'),
  blunder('Blunder', '??'),
  tricky('Tricky', '!?');

  const ChessMoveClass(this.label, this.symbol);
  final String label;
  final String symbol;
}

class SacrificeResult {
  const SacrificeResult({required this.isSacrifice, this.targetSquare});
  final bool isSacrifice;
  final Square? targetSquare;
}

class GameRatingResult {
  const GameRatingResult({
    required this.rating,
    required this.hasRealElo,
    required this.hasKnownResult,
  });
  final int rating;
  final bool hasRealElo;
  final bool hasKnownResult;
}

/// Shared Chess.com Support-aligned Classification V2, Expected Points, CAPS2,
/// sacrifice detection, and castling-safe move comparison helpers.
class ChessReviewClassifier {
  ChessReviewClassifier._();

  /// Material value for board-balance checks (King = 0).
  static int materialValue(Role r) => switch (r) {
        Role.pawn => 100,
        Role.knight => 320,
        Role.bishop => 335,
        Role.rook => 500,
        Role.queen => 900,
        Role.king => 0,
      };

  /// Attacker-cost value for SEE/sacrifice comparisons (King = 10000 so King
  /// can NEVER be treated as a "0-value" cheaper attacker than a piece!).
  static int attackerValue(Role r) => r == Role.king ? 10000 : materialValue(r);

  static String roleName(Role r) => switch (r) {
        Role.pawn => 'pawn',
        Role.knight => 'knight',
        Role.bishop => 'bishop',
        Role.rook => 'rook',
        Role.queen => 'queen',
        Role.king => 'king',
      };

  static Square visualMoveDestSquare(Position before, NormalMove move) {
    final piece = before.board.pieceAt(move.from);
    if (piece != null && piece.role == Role.king) {
      final target = before.board.pieceAt(move.to);
      final fromFile = move.from.value & 7;
      final fromRank = move.from.value >> 3;
      final toFile = move.to.value & 7;
      final isRookCastle = target != null && target.color == piece.color && target.role == Role.rook;
      if (isRookCastle || (toFile - fromFile).abs() >= 2) {
        final kingDestFile = toFile > fromFile ? 6 : 2;
        return Square.fromCoords(File.values[kingDestFile], Rank.values[fromRank]);
      }
    }
    return move.to;
  }

  static int materialDiff(Position pos, Side side) {
    int diff = 0;
    for (final sq in pos.board.occupied.squares) {
      final p = pos.board.pieceAt(sq);
      if (p == null) continue;
      final v = materialValue(p.role);
      diff += p.color == side ? v : -v;
    }
    return diff;
  }

  /// Castling-safe equality (handles `e1h1` vs `e1g1` encoding in dartchess).
  static bool sameMove(Position pos, NormalMove a, NormalMove b) {
    if (a.from == b.from && a.to == b.to && a.promotion == b.promotion) return true;
    final normA = pos.normalizeMove(a);
    final normB = pos.normalizeMove(b);
    return normA is NormalMove &&
        normB is NormalMove &&
        normA.from == normB.from &&
        normA.to == normB.to &&
        normA.promotion == normB.promotion;
  }

  /// Standard PGN result normalization (`Win`/`Loss`/`Draw` -> `1-0`/`0-1`/`1/2-1/2`).
  static String normalizePgnResult(String raw, {required Side userSide}) {
    final r = raw.trim().toLowerCase();
    if (r == '1-0' || r == '0-1' || r == '1/2-1/2' || r == '*') return r;
    if (r == '½-½' || r == 'draw') return '1/2-1/2';
    if (r == 'win') return userSide == Side.white ? '1-0' : '0-1';
    if (r == 'loss') return userSide == Side.white ? '0-1' : '1-0';
    return '*';
  }

  /// Expected Points (0..100%) anchored on Lichess/Chess.com logistic slope
  /// (`k = 0.00368208` at 1600 Elo), with gentle rating-aware slope adjustment,
  /// mild endgame draw-sensitivity, and **mate-distance differentiation** so
  /// delaying mate (e.g. M1 -> M10) loses Expected Points instead of scoring 100%.
  static double expectedPointsPct(
    int cp, {
    int? mate,
    int elo = 1800,
    bool isEndgame = false,
  }) {
    if (mate != null) {
      if (mate == 0) return cp >= 0 ? 100.0 : 0.0;
      final dist = mate.abs().clamp(1, 30);
      // M1 = 99.95%, M5 = 99.3%, M10 = 98.1%, M15 = 96.6%, M20 = 94.8%
      final mateEdge = (0.05 + (dist - 1) * 0.22).clamp(0.05, 8.0);
      return mate > 0 ? (100.0 - mateEdge) : mateEdge;
    }
    if (cp.abs() >= 9000) {
      final dist = ((10000 - cp.abs()) / 10.0).round().clamp(1, 30);
      final mateEdge = (0.05 + (dist - 1) * 0.22).clamp(0.05, 8.0);
      return cp > 0 ? (100.0 - mateEdge) : mateEdge;
    }
    // Rating-aware logistic slope around 1600 Elo (400≈0.00280, 1600=0.00368, 2600+≈0.00460)
    // so an extra pawn matters more for stronger players, matching Chess.com Expected Points.
    final k = (0.00368208 + ((elo - 1600) / 1000.0) * 0.00088).clamp(0.00280, 0.00460);
    // Slight draw-sensitivity for near-equal endgames so tiny slips aren't overstated.
    final effCp = (isEndgame && cp.abs() <= 160) ? (cp * 0.88) : cp.toDouble();
    final z = (k * effCp).clamp(-40.0, 40.0);
    return 100.0 / (1.0 + math.exp(-z));
  }

  /// True when the position is in the endgame (<= 6 non-pawn/king pieces, or queenless <= 8).
  static bool isEndgamePosition(Position pos) {
    int nonPawnPieces = 0;
    int queenCount = 0;
    for (final sq in pos.board.occupied.squares) {
      final pc = pos.board.pieceAt(sq);
      if (pc == null || pc.role == Role.pawn || pc.role == Role.king) continue;
      nonPawnPieces++;
      if (pc.role == Role.queen) queenCount++;
    }
    return nonPawnPieces <= 6 || (queenCount == 0 && nonPawnPieces <= 8);
  }

  /// Exponential CAPS2-style move accuracy (0..100%) with NO artificial 68% winning floor.
  static double rawMoveAccuracy(double lossPct, {bool isBookOrForced = false}) {
    if (isBookOrForced) return 100.0;
    final loss = lossPct.clamp(0.0, 100.0);
    return (103.1668 * math.exp(-0.04354 * loss) - 3.1669).clamp(0.0, 100.0);
  }

  /// Sliding-window standard deviation across White Expected Points (CAPS2 volatility).
  static List<double> slidingVolatilities(List<double> whiteWpSeries, {int halfWindow = 2}) {
    final n = whiteWpSeries.length;
    if (n == 0) return const [];
    final out = List<double>.filled(n, 1.0);
    for (int i = 0; i < n; i++) {
      final start = math.max(0, i - halfWindow);
      final end = math.min(n - 1, i + halfWindow);
      final len = end - start + 1;
      if (len <= 1) {
        out[i] = 1.0;
        continue;
      }
      double sum = 0;
      for (int j = start; j <= end; j++) {
        sum += whiteWpSeries[j];
      }
      final mean = sum / len;
      double varSum = 0;
      for (int j = start; j <= end; j++) {
        final d = whiteWpSeries[j] - mean;
        varSum += d * d;
      }
      final sd = math.sqrt(varSum / len);
      // Scale into CAPS2-compatible [0.5, 12.0] weighting band (smoothly damped).
      out[i] = (0.5 + sd / 6.0).clamp(0.5, 2.8);
    }
    return out;
  }

  /// CAPS2 blend: 50% sliding-volatility-weighted mean + 50% harmonic mean.
  static double gameAccuracyDouble(List<double> rawMoveScores, [List<double>? volatilities]) {
    if (rawMoveScores.isEmpty) return 100.0;
    double wSum = 0.0;
    double vwSum = 0.0;
    double hDenom = 0.0;
    for (int i = 0; i < rawMoveScores.length; i++) {
      final acc = rawMoveScores[i].clamp(0.0, 100.0);
      final w = (volatilities != null && i < volatilities.length)
          ? volatilities[i].clamp(0.5, 2.8)
          : 1.0;
      vwSum += acc * w;
      wSum += w;
      hDenom += 1.0 / math.max(1.0, acc);
    }
    final weightedMean = wSum > 0 ? vwSum / wSum : 100.0;
    final harmonicMean = hDenom > 0 ? rawMoveScores.length / hDenom : 100.0;
    return (0.5 * weightedMean + 0.5 * harmonicMean).clamp(1.0, 100.0);
  }

  /// Estimates Chess.com-style Game Rating; avoids heavy 1200 bias when Elo/Result are missing!
  static GameRatingResult estimateGameRating(
    double accuracy, {
    int? oppElo,
    double? resultScore,
  }) {
    const anchors = <(double, double)>[
      (0, 100),
      (40, 300),
      (50, 450),
      (60, 650),
      (68, 850),
      (75, 1150),
      (80, 1400),
      (85, 1700),
      (90, 2000),
      (93, 2250),
      (95, 2450),
      (97, 2650),
      (99, 2850),
      (100, 2950),
    ];
    final x = accuracy.clamp(0.0, 100.0);
    double accElo = 2950;
    for (int i = 0; i < anchors.length - 1; i++) {
      final (x0, y0) = anchors[i];
      final (x1, y1) = anchors[i + 1];
      if (x <= x1) {
        final t = (x - x0) / math.max(1e-9, x1 - x0);
        accElo = y0 + (y1 - y0) * t;
        break;
      }
    }
    final hasRealElo = oppElo != null && oppElo >= 100;
    final hasKnownResult = resultScore != null;
    double blended = accElo;
    if (hasRealElo) {
      final opp = oppElo.clamp(400, 3200).toDouble();
      final gap = accElo - opp;
      final outcomeAdj = hasKnownResult
          ? (resultScore >= 0.9
              ? (220.0 - (gap.clamp(-300.0, 300.0) * 0.25)).clamp(100.0, 300.0)
              : (resultScore <= 0.1
                  ? (-220.0 - (gap.clamp(-300.0, 300.0) * 0.25)).clamp(-300.0, -100.0)
                  : 0.0))
          : 0.0;
      final oppPerf = (opp + outcomeAdj).clamp(100.0, 3200.0);
      blended = (0.65 * accElo + 0.35 * oppPerf).clamp(100.0, 3200.0);
    }
    return GameRatingResult(
      rating: (blended / 10.0).round() * 10,
      hasRealElo: hasRealElo,
      hasKnownResult: hasKnownResult,
    );
  }

  /// Finds the lowest-value legal capture onto [target] by [side] (king = 10000).
  static NormalMove? findSacrificeCapture(Position pos, Square target, Side side) {
    if (pos.turn != side) return null;
    NormalMove? best;
    int bestVal = 999999;
    for (final entry in pos.legalMoves.entries) {
      final from = entry.key;
      final piece = pos.board.pieceAt(from);
      if (piece == null) continue;
      for (final dest in entry.value.squares) {
        if (dest != target) continue;
        final cand = NormalMove(
          from: from,
          to: dest,
          promotion: piece.role == Role.pawn && (_rankOf(dest) == 0 || _rankOf(dest) == 7)
              ? Role.queen
              : null,
        );
        if (!pos.isLegal(cand)) continue;
        final val = attackerValue(piece.role);
        if (val < bestVal) {
          bestVal = val;
          best = cand;
        }
      }
    }
    return best;
  }

  /// Strict Chess.com-aligned sacrifice detector:
  /// - Actually honors [isRecapture]
  /// - Uses `attackerValue` (King = 10000)
  /// - Indirect sacrifice ONLY fires when the moved piece actually **stopped defending**
  ///   or **unblocked an attack onto** `sq` (never random quiet moves like `a3` or `Kf1`!).
  static SacrificeResult detectTrueSacrifice(
    Position before,
    Position after,
    NormalMove mv, {
    required bool isRecapture,
  }) {
    final mover = before.board.pieceAt(mv.from);
    if (mover == null) return const SacrificeResult(isSacrifice: false);
    final victim = before.board.pieceAt(mv.to);
    final isEnPassant =
        mover.role == Role.pawn && victim == null && _fileOf(mv.from) != _fileOf(mv.to);
    final moverVal = materialValue(mover.role);
    final victimVal = victim != null ? materialValue(victim.role) : (isEnPassant ? 100 : 0);
    final opp = before.turn.opposite;
    final us = before.turn;
    final destSq = visualMoveDestSquare(before, mv);

    // 1. Direct sacrifice of the moved piece (pieces + tactical pawn sacrifices).
    final isRealValueDrop = victimVal + 100 < moverVal;
    final allowedRecaptureSac =
        !isRecapture || (victimVal <= 100 && moverVal >= 320) || (victimVal + 200 < moverVal);
    if (mover.role != Role.pawn && mover.role != Role.king && isRealValueDrop && allowedRecaptureSac) {
      final attackers = after.board.attacksTo(destSq, opp).squares;
      if (attackers.isNotEmpty) {
        final defenders = after.board.attacksTo(destSq, us).squares;
        int minAtk = 999999;
        for (final sq in attackers) {
          final ap = after.board.pieceAt(sq);
          if (ap != null) minAtk = math.min(minAtk, attackerValue(ap.role));
        }
        final losingIfTaken = defenders.isEmpty || minAtk + 100 < moverVal;
        if (losingIfTaken && findSacrificeCapture(after, destSq, opp) != null) {
          return SacrificeResult(isSacrifice: true, targetSquare: destSq);
        }
      }
    }
    // 1b. Direct tactical pawn sacrifice (undefended non-capture pawn giving check,
    //     forking >= 2 targets, or attacking an undefended piece worth >= 320).
    if (!isRecapture && mover.role == Role.pawn && victim == null && !isEnPassant) {
      final attackers = after.board.attacksTo(destSq, opp).squares;
      final defenders = after.board.attacksTo(destSq, us).squares;
      final hitsHighVal = attacks(mover, destSq, after.board.occupied).squares.any((sq) {
        final t = after.board.pieceAt(sq);
        return t != null && t.color == opp && materialValue(t.role) >= 320 &&
            after.board.attacksTo(sq, opp).squares.isEmpty;
      });
      if (attackers.isNotEmpty &&
          defenders.isEmpty &&
          (after.isCheck || forkTargetCount(after, destSq) >= 2 || hitsHighVal) &&
          findSacrificeCapture(after, destSq, opp) != null) {
        return SacrificeResult(isSacrifice: true, targetSquare: destSq);
      }
    }

    // 2. Indirect / pawn-push / discovered / desperado sacrifice:
    //    ONLY triggers when `sq` was NOT already losing material before, OR our move
    //    actively removed a defender / opened an attack line onto `sq`.
    if (!isRecapture) {
      for (final sq in after.board.occupied.squares) {
        if (sq == destSq) continue;
        final p = after.board.pieceAt(sq);
        if (p == null || p.color != us || p.role == Role.pawn || p.role == Role.king) continue;
        final pVal = materialValue(p.role);
        if (pVal <= victimVal + 100) continue;

        final oppBefore = before.board.attacksTo(sq, opp).squares;
        final oppNow = after.board.attacksTo(sq, opp).squares;
        if (oppNow.isEmpty) continue;

        final defBefore = before.board.attacksTo(sq, us).squares;
        final defNow = after.board.attacksTo(sq, us).squares;

        int minAtkNow = 999999;
        for (final asq in oppNow) {
          final ap = after.board.pieceAt(asq);
          if (ap != null) minAtkNow = math.min(minAtkNow, attackerValue(ap.role));
        }
        final hangingNow = defNow.isEmpty || minAtkNow + 100 < pVal;
        if (!hangingNow) continue;

        // Require CAUSAL change caused by `mv`!
        final newlyAttacked = oppNow.length > oppBefore.length;
        final lostDefender = defNow.length < defBefore.length;
        final createdWithCheck = after.isCheck && (newlyAttacked || lostDefender || !before.isCheck && oppBefore.isEmpty);
        final wasAttackedAndLosingBefore = oppBefore.isNotEmpty && (() {
          int minAtkBefore = 999999;
          for (final asq in oppBefore) {
            final ap = before.board.pieceAt(asq);
            if (ap != null) minAtkBefore = math.min(minAtkBefore, attackerValue(ap.role));
          }
          return defBefore.isEmpty || minAtkBefore + 100 < pVal;
        })();

        // Causal indirect sacrifices only (no false desperado firing on ordinary checks).
        if ((!wasAttackedAndLosingBefore && (newlyAttacked || lostDefender)) ||
            (createdWithCheck && newlyAttacked)) {
          if (findSacrificeCapture(after, sq, opp) != null) {
            return SacrificeResult(isSacrifice: true, targetSquare: sq);
          }
        }
      }
    }

    return const SacrificeResult(isSacrifice: false);
  }

  /// Brilliant underpromotion: prevents stalemate/insufficient-material OR delivers forced checkmate
  /// where queen promotion doesn't (excludes pointless `=N+` that isn't winning).
  static bool isBrilliantUnderpromotion(Position before, NormalMove move, double playedWpAfter) {
    if (move.promotion == null || move.promotion == Role.queen) return false;
    final after = before.play(move);
    final qMove = NormalMove(from: move.from, to: move.to, promotion: Role.queen);
    if (!before.isLegal(qMove)) return false;
    final bQueen = before.play(qMove);
    if ((bQueen.isStalemate || bQueen.isInsufficientMaterial) && playedWpAfter >= 55.0) return true;
    if (move.promotion == Role.knight && after.isCheckmate && !bQueen.isCheckmate) return true;
    if (move.promotion == Role.knight && after.isCheck && !bQueen.isCheck && playedWpAfter >= 85.0) {
      return true;
    }
    return false;
  }

  /// Chess.com Support-aligned Classification V2 classifier:
  /// Precedence: Book -> Forced -> Brilliant -> Mate Blunder -> Miss -> Blunder ->
  ///             Tricky -> Mistake -> Inaccuracy -> Great -> Best / Excellent / Good.
  /// - Strict `0 / 2 / 5 / 10 / 20%` Expected Points cutoffs
  /// - Brilliant requires Best/Excellent (<= 2.0%), non-losing (>= 50% EP), not already winning
  /// - Miss fires only when failing to punish an opponent slip without collapsing below 35% EP
  /// - Tricky requires an OK move (>= 42% EP) posing a practical threat not shared by bestMove
  static ChessMoveClass classifyMoveV2({
    required double loss,
    required bool isBest,
    required double playedWpAfter,
    required double bestWp,
    required double? secondWp,
    required bool sacrifice,
    required double oppPrevWp,
    required int playerElo,
    required bool underpromoBrilliant,
    required bool isBook,
    required bool isForced,
    required int? cpAfter,
    required int? bestCp,
    required int? secondCp,
    required bool isRecapture,
    required bool isCheckmate,
    required int matDiffBefore,
    required bool strictChessCom,
    bool isTricky = false,
    bool isCapture = false,
  }) {
    if (isBook) return ChessMoveClass.book;
    if (isForced) return ChessMoveClass.forced;

    final effLoss = math.max(0.0, loss);
    const double excThresh = 2.0;
    const double inaccThresh = 5.0;
    const double mistThresh = 10.0;
    const double blunThresh = 20.0;

    // Rating-based calibration for Brilliant / Great (matches Chess.com Support article).
    // Brilliant is strictly Best or Excellent (never Good -> capped at 2.0% EP loss).
    final brilMaxLoss = playerElo < 1400 ? 2.0 : (playerElo < 2000 ? 1.6 : 1.2);
    final brilMinGapCp = playerElo < 1400 ? 35 : (playerElo < 2000 ? 55 : 80);
    final brilMinGapWp = playerElo < 1400 ? 2.8 : (playerElo < 2000 ? 4.2 : 5.5);
    final greatGap = playerElo < 1400 ? 10.0 : (playerElo < 2000 ? 12.0 : 14.0);
    final oppSwing = bestWp - oppPrevWp;

    // 1. Brilliant (!!): true piece sacrifice (or saving/mating underpromotion),
    //    top/near-top move, doesn't leave you worse, and requires real multi-PV superiority
    //    (or forced mate) so single-PV fallbacks never invent fake Brilliants.
    if ((sacrifice || underpromoBrilliant) && (isBest || effLoss <= brilMaxLoss)) {
      final notBadAfter = playedWpAfter >= 50.0 && (cpAfter == null || cpAfter >= 0);
      final clearGapCp = secondCp != null && bestCp != null && (bestCp - secondCp) >= brilMinGapCp;
      final clearGapWp = secondWp != null && (bestWp - secondWp) >= brilMinGapWp;
      final hasClearSuperiority = clearGapCp || clearGapWp;
      final notAlreadyWonWithoutSac =
          (secondWp == null && (bestCp == null || bestCp < 450) && matDiffBefore < 400) ||
          (secondWp != null && secondWp < 75.0 && matDiffBefore < 400);
      final mateSac = bestCp != null &&
          bestCp >= 9000 &&
          (isBest || effLoss <= 1.0) &&
          matDiffBefore < 400 &&
          (secondCp == null || secondCp < 350);
      if (notBadAfter && (underpromoBrilliant || (notAlreadyWonWithoutSac && (mateSac || hasClearSuperiority)))) {
        return ChessMoveClass.brilliant;
      }
    }

    // 2. Allowing forced checkmate from a playable position -> ALWAYS Blunder (??)
    if (cpAfter != null && cpAfter <= -9000 && bestWp >= 22.0 && (bestCp == null || bestCp > -8000)) {
      return ChessMoveClass.blunder;
    }

    // 3. Miss (✕): Failing to punish an opponent blunder or forced mate.
    //    - Missed mate into < +8.0 stays Miss when still playable (>= 42% WP).
    //    - Big opponent gift (oppSwing >= 15% & bestWp >= 65%): failing to punish it
    //      is a Miss even if eval slips below 42% WP (as long as no forced mate allowed).
    //    - Self-inflicted collapses without an opponent gift remain Blunder (??).
    final missedMate = bestCp != null && bestCp >= 9000 && (cpAfter == null || cpAfter < 800);
    if (missedMate && effLoss >= 4.0 && playedWpAfter >= 42.0) {
      return ChessMoveClass.miss;
    }
    final oppGift = oppSwing >= 10.0 && bestWp >= 60.0 && (bestCp == null || bestCp >= 120);
    final bigOppGift = oppSwing >= 15.0 && bestWp >= 65.0 && (bestCp == null || bestCp >= 200);
    // Self-inflicted collapses below 35% EP remain Blunder (??), not Miss (✕).
    if (oppGift && effLoss >= mistThresh && (playedWpAfter >= 42.0 || (bigOppGift && playedWpAfter >= 35.0))) {
      return ChessMoveClass.miss;
    }

    // 4. Strict Chess.com Blunder cutoff: >= 20% Expected Points loss is Blunder (??)
    if (effLoss >= blunThresh) {
      return ChessMoveClass.blunder;
    }

    // 5. Tricky (!?) — Chess.com Support rule: Good (> 2–5%) OR Inaccuracy (5–10%)
    //    posing a practical tactical threat that the best move doesn't already pose.
    //    Strictly `> 2.0` so Excellent (<= 2.0%) is never stolen!
    final trickyMaxLoss = playerElo < 1200 ? 10.0 : (playerElo < 1800 ? 8.5 : 6.5);
    if (!strictChessCom &&
        isTricky &&
        !isBest &&
        !isRecapture &&
        effLoss > excThresh &&
        effLoss <= trickyMaxLoss &&
        playedWpAfter >= 42.0 &&
        playedWpAfter <= 88.0) {
      return ChessMoveClass.tricky;
    }

    // 6. Strict Mistake (10% - 20%) and Inaccuracy (5% - 10%)
    if (effLoss > mistThresh) return ChessMoveClass.mistake;
    if (effLoss > inaccThresh) return ChessMoveClass.inaccuracy;

    // Delaying checkmate / allowing faster mate against you
    if (!isBest && bestCp != null && bestCp <= -9000 && cpAfter != null && cpAfter <= -9000 && cpAfter < bestCp) {
      return (bestCp - cpAfter) >= 40 ? ChessMoveClass.mistake : ChessMoveClass.inaccuracy;
    }
    if (!isBest && bestCp != null && bestCp >= 9000 && cpAfter != null && cpAfter >= 9000) {
      final delta = bestCp - cpAfter;
      if (delta >= 50) return ChessMoveClass.mistake;
      if (delta >= 25) return ChessMoveClass.inaccuracy;
    }

    // 7. Great (!): Must be the Best move (exact top choice) and uniquely critical
    //    (turning losing->draw, draw->win, or sole move preserving a winning edge).
    if (isBest) {
      if (bestCp != null && bestCp >= 9000) {
        final uniqueMate = secondCp != null && secondCp < 8000;
        final nonTrivial = bestCp < 9990 || matDiffBefore <= 150;
        final mateNotAlreadyWon = !isCheckmate || (secondCp != null && secondCp < 350 && matDiffBefore <= 150);
        if (uniqueMate && nonTrivial && mateNotAlreadyWon) {
          return ChessMoveClass.great;
        }
      } else if (secondWp != null) {
        final gapWp = bestWp - secondWp;
        final savesDraw = playedWpAfter >= 40.0 &&
            playedWpAfter <= 62.0 &&
            secondWp <= 35.0 &&
            gapWp >= greatGap;
        final findsOnlyWin = playedWpAfter >= 65.0 &&
            secondWp < 50.0 &&
            gapWp >= greatGap;
        final sharpOnlyMove = oppSwing >= 10.0 &&
            secondWp < 50.0 &&
            playedWpAfter >= 52.0 &&
            gapWp >= greatGap;
        final recapOk = !isRecapture || (gapWp >= greatGap + 5.0 && secondWp <= 45.0);
        if (recapOk && (savesDraw || findsOnlyWin || sharpOnlyMove)) {
          return ChessMoveClass.great;
        }
      }
    }

    // 8. Best / Excellent / Good (strict 0 / 2 / 5% brackets)
    if (isBest) return ChessMoveClass.best;
    if (effLoss <= excThresh) return ChessMoveClass.excellent;
    return ChessMoveClass.good;
  }

  /// Counts undefended or higher-value targets attacked simultaneously from `sq`.
  static int forkTargetCount(Position after, Square fromSq) {
    final attacker = after.board.pieceAt(fromSq);
    if (attacker == null) return 0;
    final ownVal = materialValue(attacker.role);
    int hits = 0;
    for (final sq in attacks(attacker, fromSq, after.board.occupied).squares) {
      final t = after.board.pieceAt(sq);
      if (t == null || t.color == attacker.color) continue;
      final defended = after.board.attacksTo(sq, t.color).squares.isNotEmpty;
      if (t.role == Role.king ||
          (t.role != Role.pawn && (materialValue(t.role) > ownVal || !defended))) {
        hits++;
      }
    }
    return hits;
  }

  /// Detects if a moved piece created a passed pawn.
  static bool isPassedPawn(Position pos, Square sq, Side side) {
    final p = pos.board.pieceAt(sq);
    if (p == null || p.role != Role.pawn || p.color != side) return false;
    final f = _fileOf(sq);
    final r = _rankOf(sq);
    final opp = side.opposite;
    for (final osq in pos.board.occupied.squares) {
      final op = pos.board.pieceAt(osq);
      if (op == null || op.color != opp || op.role != Role.pawn) continue;
      final df = (_fileOf(osq) - f).abs();
      if (df > 1) continue;
      final or = _rankOf(osq);
      if (side == Side.white ? or > r : or < r) return false;
    }
    return true;
  }

  /// Detects if a piece moved onto an enemy piece creating a direct pin to the enemy king.
  static bool createsPinToKing(Position after, Square fromSq, Side us) {
    final mover = after.board.pieceAt(fromSq);
    if (mover == null) return false;
    if (mover.role != Role.bishop && mover.role != Role.rook && mover.role != Role.queen) {
      return false;
    }
    final opp = us.opposite;
    final kingSq = after.board.kingOf(opp);
    if (kingSq == null) return false;
    final df = _fileOf(kingSq) - _fileOf(fromSq);
    final dr = _rankOf(kingSq) - _rankOf(fromSq);
    final isDiag = df.abs() == dr.abs() && df != 0;
    final isOrtho = (df == 0 || dr == 0) && (df != 0 || dr != 0);
    if (mover.role == Role.bishop && !isDiag) return false;
    if (mover.role == Role.rook && !isOrtho) return false;
    if (mover.role == Role.queen && !isDiag && !isOrtho) return false;

    final sf = df == 0 ? 0 : (df > 0 ? 1 : -1);
    final sr = dr == 0 ? 0 : (dr > 0 ? 1 : -1);
    int f = _fileOf(fromSq) + sf;
    int r = _rankOf(fromSq) + sr;
    int blockers = 0;
    bool enemyBlocker = false;
    while (f != _fileOf(kingSq) || r != _rankOf(kingSq)) {
      final sq = Square(r * 8 + f);
      final pc = after.board.pieceAt(sq);
      if (pc != null) {
        blockers++;
        if (pc.color == opp && pc.role != Role.pawn) enemyBlocker = true;
      }
      f += sf;
      r += sr;
    }
    return blockers == 1 && enemyBlocker;
  }

  /// Returns a practical tactical threat tag if [move] poses a real trap/problem
  /// that [bestMove] does not already pose identically (Chess.com Tricky !? rules).
  static String _rawThreatType(
    Position before,
    Position after,
    NormalMove move, {
    required bool isRecapture,
  }) {
    final mover = before.board.pieceAt(move.from);
    if (mover == null) return '';
    final us = before.turn;
    final opp = us.opposite;
    final destSq = visualMoveDestSquare(before, move);
    final sacRes = detectTrueSacrifice(before, after, move, isRecapture: isRecapture);
    if (sacRes.isSacrifice) return 'trap_bait';
    final forks = forkTargetCount(after, destSq);
    if (forks >= 2) return 'fork:$forks';
    if (createsPinToKing(after, destSq, us)) return 'pin';

    // Direct mate-zone threat: defended piece concentrates >= 2 attackers on an empty
    // or enemy-occupied king-ring square while outnumbering defenders.
    final kingSq = after.board.kingOf(opp);
    if (kingSq != null && mover.role != Role.pawn && mover.role != Role.king) {
      final kf = _fileOf(kingSq);
      final kr = _rankOf(kingSq);
      final moverDefended = after.board.attacksTo(destSq, us).squares.isNotEmpty;
      if (moverDefended) {
        for (final sq in attacks(mover, destSq, after.board.occupied).squares) {
          final df = (_fileOf(sq) - kf).abs();
          final dr = (_rankOf(sq) - kr).abs();
          if (df <= 1 && dr <= 1 && !(df == 0 && dr == 0)) {
            final sqPiece = after.board.pieceAt(sq);
            if (sqPiece != null && sqPiece.color == us) continue;
            final usAtkAfter = after.board.attacksTo(sq, us).squares.length;
            final usAtkBefore = before.board.attacksTo(sq, us).squares.length;
            final oppDef = after.board.attacksTo(sq, opp).squares.length;
            if (usAtkAfter >= 2 && usAtkAfter > usAtkBefore && usAtkAfter > oppDef) {
              return 'mate_threat:${sq.name}';
            }
          }
        }
      }
    }

    // Newly attacking an undefended non-pawn piece or higher-value enemy piece.
    if (mover.role != Role.king) {
      final ownVal = materialValue(mover.role);
      for (final sq in attacks(mover, destSq, after.board.occupied).squares) {
        final target = after.board.pieceAt(sq);
        if (target == null || target.color != opp || target.role == Role.pawn || target.role == Role.king) {
          continue;
        }
        final tDef = after.board.attacksTo(sq, opp).squares.isNotEmpty;
        final tVal = materialValue(target.role);
        final alreadyHit = before.board.attacksTo(sq, us).squares.length >=
            after.board.attacksTo(sq, us).squares.length;
        if (!alreadyHit && (!tDef || tVal > ownVal)) {
          return 'undefended_attack:${sq.name}';
        }
      }
    }
    return '';
  }

  /// Shared Chess.com-style `Tricky (!?)` detector:
  /// - Excludes recaptures, backward retreats (without check/capture), stalemate, mate
  /// - Flags real bait sacrifice, fork, pin, concentrated mate-zone threat, or attack on
  ///   an undefended/higher-value piece
  /// - Properly checks whether [bestMove] is a recapture using [prevCaptureSq]
  /// - Rejects only when [bestMove] poses the **same specific threat**.
  static String detectTrickyMove(
    Position before,
    Position after,
    NormalMove move, {
    NormalMove? bestMove,
    Square? prevCaptureSq,
    required bool isRecapture,
  }) {
    if (isRecapture) return '';
    if (after.isStalemate || after.isInsufficientMaterial || after.isCheckmate) return '';
    final mover = before.board.pieceAt(move.from);
    if (mover == null) return '';
    final us = before.turn;
    final destSq = visualMoveDestSquare(before, move);
    final isCastling = mover.role == Role.king && (_fileOf(move.from) - _fileOf(move.to)).abs() >= 2;
    if (mover.role == Role.king && !isCastling && !after.isCheck) return '';

    final victim = before.board.pieceAt(move.to);
    final isRetreat = us == Side.white
        ? _rankOf(destSq) < _rankOf(move.from)
        : _rankOf(destSq) > _rankOf(move.from);
    final wasAttackedOnFrom = before.board.attacksTo(move.from, us.opposite).squares.isNotEmpty;
    final isSidewaysEscape = wasAttackedOnFrom &&
        _rankOf(destSq) == _rankOf(move.from) &&
        victim == null &&
        !after.isCheck;
    if ((isRetreat || isSidewaysEscape) && victim == null && !after.isCheck) return '';

    final threat = _rawThreatType(before, after, move, isRecapture: false);
    if (threat.isEmpty) return '';

    if (bestMove != null && before.isLegal(bestMove)) {
      final bestAfter = before.play(bestMove);
      final bestIsRecap = prevCaptureSq != null &&
          bestMove.to == prevCaptureSq &&
          before.board.pieceAt(bestMove.to) != null;
      final bestThreat = _rawThreatType(before, bestAfter, bestMove, isRecapture: bestIsRecap);
      if (bestThreat == threat) return '';
    }
    return threat.split(':').first;
  }

  /// Returns a friendly piece square newly left undefended or attacked by a cheaper piece
  /// after [move] (excluding the moved piece itself).
  static (Square, Piece)? _findNewlyHangingAlly(Position before, Position after, Square movedDest, Side us) {
    final opp = us.opposite;
    for (final sq in after.board.occupied.squares) {
      if (sq == movedDest) continue;
      final ally = after.board.pieceAt(sq);
      if (ally == null || ally.color != us || ally.role == Role.pawn || ally.role == Role.king) continue;
      final oppAfter = after.board.attacksTo(sq, opp).squares;
      if (oppAfter.isEmpty) continue;
      final defAfter = after.board.attacksTo(sq, us).squares;
      final oppBefore = before.board.attacksTo(sq, opp).squares;
      final defBefore = before.board.attacksTo(sq, us).squares;
      int minAtkAfter = 999999;
      for (final asq in oppAfter) {
        final ap = after.board.pieceAt(asq);
        if (ap != null) minAtkAfter = math.min(minAtkAfter, attackerValue(ap.role));
      }
      final losingAfter = defAfter.isEmpty || minAtkAfter + 100 < materialValue(ally.role);
      if (!losingAfter) continue;
      final newlyExposed = oppAfter.length > oppBefore.length || defAfter.length < defBefore.length;
      if (newlyExposed) return (sq, ally);
    }
    return null;
  }

  /// Plain-English position-aware explanation (no future-move spoilers on good moves!).
  static String explainMove({
    required Position before,
    required Position after,
    required NormalMove move,
    required String san,
    required ChessMoveClass type,
    required String? bestSan,
    required int dropCp,
    required bool mateShortening,
    required bool delayedMate,
    String? openingName,
    NormalMove? bestMove,
    NormalMove? threatMove,
    double? playedWpAfter,
    double? bestWp,
    double? secondWp,
    double? oppPrevWp,
    String? trickyTag,
  }) {
    final mover = before.board.pieceAt(move.from);
    final victim = before.board.pieceAt(move.to);
    final destSq = visualMoveDestSquare(before, move);
    final us = before.turn;
    final opp = us.opposite;
    final oppName = opp == Side.white ? 'White' : 'Black';
    final oppAttackers = after.board.attacksTo(destSq, opp).squares;
    final isAttacked = oppAttackers.isNotEmpty;
    final isDefended = after.board.attacksTo(destSq, us).squares.isNotEmpty;
    final isCastling = mover?.role == Role.king && (_fileOf(move.from) - _fileOf(move.to)).abs() >= 2;
    final isCenter = _fileOf(destSq) >= 2 && _fileOf(destSq) <= 5 && _rankOf(destSq) >= 2 && _rankOf(destSq) <= 5;
    int minOppAtkVal = 999999;
    for (final asq in oppAttackers) {
      final ap = after.board.pieceAt(asq);
      if (ap != null) minOppAtkVal = math.min(minOppAtkVal, attackerValue(ap.role));
    }
    final isUnderDefended = mover != null &&
        mover.role != Role.pawn &&
        mover.role != Role.king &&
        isAttacked &&
        minOppAtkVal + 100 < materialValue(mover.role);

    if (after.isCheckmate) return 'Checkmate! $san ends the game immediately.';
    if (type == ChessMoveClass.forced) return 'Only legal move — $san is forced.';
    if (type == ChessMoveClass.book) {
      final cleanOpening = (openingName ?? '').trim();
      final idea = isCastling
          ? 'securing the king and connecting the rooks'
          : ((mover?.role == Role.knight || mover?.role == Role.bishop)
              ? 'developing a minor piece actively'
              : (mover?.role == Role.pawn && isCenter
                  ? 'fighting for central space'
                  : 'following sound opening principles'));
      if (cleanOpening.isNotEmpty && cleanOpening != 'Starting position') {
        return '$san follows $cleanOpening theory, $idea.';
      }
      return '$san follows established opening theory, $idea.';
    }
    if (type == ChessMoveClass.brilliant) {
      final sacName = mover != null ? roleName(mover.role) : 'piece';
      final isEqualizing = playedWpAfter != null && playedWpAfter < 58.0;
      if (isEqualizing) {
        return victim != null
            ? 'Brilliant $sacName sacrifice! $san fights back and holds the tactical balance.'
            : 'Brilliant move! $san offers the $sacName to neutralize $oppName\'s pressure.';
      }
      return victim != null
          ? 'Brilliant $sacName sacrifice! $san shatters $oppName\'s position.'
          : 'Brilliant move! $san offers the $sacName for a decisive attack.';
    }
    if (type == ChessMoveClass.great) {
      if (after.isCheckmate) {
        return 'Great find! $san delivers the only winning checkmate.';
      }
      final wasLosing = (secondWp != null && secondWp <= 35.0) || (oppPrevWp != null && oppPrevWp < 40.0);
      if (wasLosing && (playedWpAfter == null || playedWpAfter < 62.0)) {
        return 'Great defensive find! $san is the only move that saves the position.';
      }
      if (playedWpAfter != null && playedWpAfter >= 65.0) {
        return 'Great find! $san is the only move that keeps a winning advantage.';
      }
      return 'Great find! $san was the critical move holding the position together.';
    }
    if (type == ChessMoveClass.tricky) {
      final tag = (trickyTag != null && trickyTag.isNotEmpty)
          ? trickyTag
          : detectTrickyMove(before, after, move, bestMove: bestMove, isRecapture: false);
      return explainTrickyTag(tag, san, oppName);
    }
    if (type == ChessMoveClass.miss) {
      if (dropCp >= 9000) {
        return 'Missed checkmate! ${bestSan != null ? "$bestSan forced checkmate." : "A forced mate was available."}';
      }
      if (bestMove != null && before.isLegal(bestMove) && bestSan != null) {
        final bestCap = before.board.pieceAt(bestMove.to);
        if (bestCap != null && bestCap.color == opp && bestCap.role != Role.pawn) {
          final capDef = before.board.attacksTo(bestMove.to, opp).squares.isNotEmpty;
          return capDef
              ? 'Missed tactic! $bestSan won the ${roleName(bestCap.role)} on ${bestMove.to.name}.'
              : 'Missed free ${roleName(bestCap.role)}! $bestSan picked it up cleanly on ${bestMove.to.name}.';
        }
        final bAfter = before.play(bestMove);
        final bDest = visualMoveDestSquare(before, bestMove);
        if (forkTargetCount(bAfter, bDest) >= 2) {
          return 'Missed fork! $bestSan attacked multiple targets at once.';
        }
        if (createsPinToKing(bAfter, bDest, us)) {
          return 'Missed pin! $bestSan pinned a piece against $oppName\'s king.';
        }
      }
      return 'Missed opportunity! ${bestSan != null ? "$bestSan punished $oppName cleanly." : "A strong winning tactic was available."}';
    }
    if (type == ChessMoveClass.blunder || type == ChessMoveClass.mistake) {
      if (dropCp >= 9000) {
        return '$san walks into a forced checkmate. ${bestSan != null ? "$bestSan kept you fighting." : "Check king safety first."}';
      }
      if (isAttacked && !isDefended && mover != null && mover.role != Role.pawn) {
        return '$san leaves your ${roleName(mover.role)} hanging on ${destSq.name}. ${bestSan != null ? "Best was $bestSan." : ""}';
      }
      if (isUnderDefended && mover != null) {
        return '$san puts your ${roleName(mover.role)} on ${destSq.name} under attack from a cheaper piece. ${bestSan != null ? "Best was $bestSan." : ""}';
      }
      final hangingAlly = _findNewlyHangingAlly(before, after, destSq, us);
      if (hangingAlly != null) {
        return '$san leaves your ${roleName(hangingAlly.$2.role)} on ${hangingAlly.$1.name} vulnerable. ${bestSan != null ? "Best was $bestSan." : ""}';
      }
      if (threatMove != null) {
        final tPiece = after.board.pieceAt(threatMove.to);
        if (tPiece != null && tPiece.color == us && tPiece.role != Role.pawn) {
          return '$san lets $oppName target your ${roleName(tPiece.role)} on ${threatMove.to.name}. ${bestSan != null ? "Best was $bestSan." : ""}';
        }
      }
      if (bestWp != null && bestWp >= 65.0 && playedWpAfter != null && playedWpAfter < 42.0) {
        return '$san throws away a winning position. ${bestSan != null ? "$bestSan kept the win intact." : "Check threats first."}';
      }
      if (playedWpAfter != null && playedWpAfter < 35.0 && bestWp != null && bestWp >= 48.0) {
        return '$san drops into a losing position. ${bestSan != null ? "$bestSan kept things playable." : "Look for active defense."}';
      }
      if (!after.isCheck && dropCp >= 180) {
        final pawns = (dropCp / 100.0).toStringAsFixed(1);
        final tip = bestSan != null ? '$bestSan was much stronger.' : "Check $oppName's threats first.";
        final leadPhrase = (bestWp != null && bestWp >= 58.0)
            ? 'drops roughly $pawns pawns of advantage'
            : ((bestWp != null && bestWp < 42.0)
                ? 'loses roughly $pawns pawns and falls further behind'
                : 'gives up roughly $pawns pawns of position');
        return '$san $leadPhrase. $tip';
      }
      return '$san weakens your position sharply. ${bestSan != null ? "$bestSan kept things solid." : "Look for more active defense."}';
    }
    if (type == ChessMoveClass.inaccuracy) {
      if (mateShortening) {
        return '$san allows a faster mating net — ${bestSan ?? "another reply"} resisted longer.';
      }
      if (delayedMate) {
        return '$san delays your forced checkmate — ${bestSan ?? "another line"} finished faster.';
      }
      if (playedWpAfter != null && playedWpAfter < 42.0) {
        return '$san makes defending harder — ${bestSan != null ? "$bestSan offered stiffer resistance" : "a tougher defense existed"}.';
      }
      if (bestWp != null && bestWp >= 62.0 && playedWpAfter != null && playedWpAfter < 58.0) {
        return '$san gives back some of your edge — ${bestSan != null ? "$bestSan kept stronger pressure" : "a sharper move existed"}.';
      }
      return '$san is playable, though ${bestSan != null ? "$bestSan kept tighter control" : "a sharper square existed"}.';
    }
    if (isCastling) {
      return type == ChessMoveClass.best
          ? 'Best move! Castling secures your king and activates the rook.'
          : 'Smart castling — king tucked away and rook ready to join.';
    }
    final forkCount = forkTargetCount(after, destSq);
    if (forkCount >= 2) {
      return '$san creates a dangerous fork attacking multiple targets at once!';
    }
    if (createsPinToKing(after, destSq, us)) {
      return '$san pins a piece directly against $oppName\'s king.';
    }
    if (after.isCheck) {
      return type == ChessMoveClass.best
          ? 'Best move! $san delivers check and keeps the initiative.'
          : '$san gives check and keeps pressure on the king.';
    }
    if (mover?.role == Role.pawn && isPassedPawn(after, destSq, us)) {
      return '$san advances a dangerous passed pawn toward promotion!';
    }
    if (victim != null) {
      return type == ChessMoveClass.best
          ? 'Best move! $san wins the ${roleName(victim.role)} on ${destSq.name}.'
          : '$san captures the ${roleName(victim.role)} on ${destSq.name}.';
    }
    // Check rescuing an attacked piece or defending a hanging ally for Best moves.
    if (type == ChessMoveClass.best && mover != null && mover.role != Role.pawn) {
      final wasAttacked = before.board.attacksTo(move.from, opp).squares.isNotEmpty;
      if (wasAttacked && !isAttacked) {
        return 'Best move! $san saves your ${roleName(mover.role)} and improves its square.';
      }
      for (final sq in after.board.occupied.squares) {
        if (sq == destSq) continue;
        final ally = after.board.pieceAt(sq);
        if (ally == null || ally.color != us || ally.role == Role.king) continue;
        final atkBefore = before.board.attacksTo(sq, opp).squares.isNotEmpty;
        final defBefore = before.board.attacksTo(sq, us).squares.isNotEmpty;
        final defAfter = after.board.attacksTo(sq, us).squares.isNotEmpty;
        if (atkBefore && !defBefore && defAfter) {
          return 'Best move! $san defends your ${roleName(ally.role)} on ${sq.name}.';
        }
      }
    }
    if ((mover?.role == Role.knight || mover?.role == Role.bishop) &&
        ((us == Side.white && _rankOf(move.from) == 0) ||
            (us == Side.black && _rankOf(move.from) == 7))) {
      return '$san develops a minor piece actively${isCenter ? " toward the center" : ""}.';
    }
    if (mover?.role == Role.rook) {
      final destFile = _fileOf(destSq);
      bool hasOwnPawnOnFile = false;
      bool doubledRook = false;
      for (int r = 0; r < 8; r++) {
        final p = after.board.pieceAt(Square(r * 8 + destFile));
        if (p == null) continue;
        if (p.color == us && p.role == Role.pawn) hasOwnPawnOnFile = true;
        if (Square(r * 8 + destFile) != destSq && p.color == us && p.role == Role.rook) doubledRook = true;
      }
      if (doubledRook) {
        return type == ChessMoveClass.best
            ? 'Best move! $san doubles your rooks to control the file.'
            : '$san doubles your rooks and builds pressure down the file.';
      }
      if (!hasOwnPawnOnFile) {
        return type == ChessMoveClass.best
            ? 'Best move! $san puts the rook on an open file with active scope.'
            : '$san activates your rook on an open file.';
      }
    }
    if (mover?.role == Role.king && isEndgamePosition(after) && isCenter) {
      return type == ChessMoveClass.best
          ? 'Best move! $san activates your king toward the center for the endgame.'
          : '$san centralizes your king, a key endgame strength.';
    }
    if (type == ChessMoveClass.best) {
      if (playedWpAfter != null && playedWpAfter < 45.0) {
        return 'Best move! $san puts up the toughest possible defense.';
      }
      return 'Best move! $san matches the top engine choice.';
    }
    if (type == ChessMoveClass.excellent) return '$san is nearly as strong as the engine\'s top choice.';
    if (mover?.role == Role.pawn && isCenter) return '$san claims important central space and opens lines.';
    return '$san improves piece activity and prepares your next plan.';
  }

  /// Shared plain-English explanation for a `Tricky (!?)` archetype tag.
  static String explainTrickyTag(String tag, String san, String oppName) {
    if (tag == 'fork') return 'Tricky fork! $san puts sudden pressure on multiple targets.';
    if (tag == 'pin') return 'Tricky pin! $san pins a piece against $oppName\'s king.';
    if (tag == 'mate_threat') return 'Tricky attack! $san creates dangerous mating pressure near the king.';
    if (tag == 'trap_bait') return 'Tricky trap! $san baits $oppName with an offered piece.';
    if (tag == 'undefended_attack') return 'Tricky threat! $san asks $oppName a sharp tactical question.';
    return 'Tricky move! $san poses a practical tactical test for $oppName.';
  }

  /// Human-readable label for a Key Moment ply in Game Review.
  static String keyMomentLabel(ChessMoveClass type, {bool isOutOfBook = false}) {
    if (isOutOfBook) return 'Last Book Move';
    return switch (type) {
      ChessMoveClass.brilliant => 'Brilliant Find',
      ChessMoveClass.great => 'Great Find',
      ChessMoveClass.tricky => 'Tricky Threat',
      ChessMoveClass.miss => 'Missed Win',
      ChessMoveClass.mistake => 'Mistake',
      ChessMoveClass.blunder => 'Blunder',
      _ => 'Turning Point',
    };
  }
}
