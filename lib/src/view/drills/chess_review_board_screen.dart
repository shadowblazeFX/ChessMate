import 'dart:async';
import 'dart:math' as math;

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lichess_mobile/src/model/common/chess.dart';
import 'package:lichess_mobile/src/model/settings/board_preferences.dart';
import 'package:lichess_mobile/src/service/move_feedback.dart';
import 'package:lichess_mobile/src/service/opening_service.dart';
import 'package:lichess_mobile/src/service/sound_service.dart';
import 'package:lichess_mobile/src/styles/styles.dart';
import 'package:lichess_mobile/src/utils/navigation.dart';
import 'package:lichess_mobile/src/utils/studio_store.dart';
import 'package:lichess_mobile/src/utils/voice_coach.dart';
import 'package:lichess_mobile/src/view/drills/coach_mode_screen.dart';
import 'package:lichess_mobile/src/view/settings/piece_set_screen.dart';
import 'package:lichess_mobile/src/widgets/board.dart';
import 'package:lichess_mobile/src/widgets/platform.dart';
import 'package:material_ui/material_ui.dart';

/// 11-type Chess.com-style move classification including Chess.com's new "Tricky" (!?) badge.
enum ReviewMoveType {
  brilliant('Brilliant', '!!', Color(0xFF1BADA6), Icons.auto_awesome),
  great('Great', '!', Color(0xFF5B8BBF), Icons.priority_high_rounded),
  tricky('Tricky', '!?', Color(0xFF9B51E0), Icons.bolt_rounded),
  best('Best', '★', Color(0xFF629924), Icons.star_rounded),
  excellent('Excellent', '✓', Color(0xFF7CB342), Icons.thumb_up_alt_rounded),
  good('Good', '●', Color(0xFF8CA473), Icons.check_rounded),
  book('Book', 'B', Color(0xFFA88865), Icons.menu_book_rounded),
  inaccuracy('Inaccuracy', '?!', Color(0xFFE5A93B), Icons.help_outline_rounded),
  mistake('Mistake', '?', Color(0xFFE58F2A), Icons.question_mark_rounded),
  miss('Miss', '✕', Color(0xFFCA6B34), Icons.close_rounded),
  blunder('Blunder', '??', Color(0xFFCA3431), Icons.warning_amber_rounded);

  const ReviewMoveType(this.label, this.symbol, this.color, this.icon);
  final String label;
  final String symbol;
  final Color color;
  final IconData icon;

  bool get isBook => this == ReviewMoveType.book;
  bool get isCelebration =>
      this == ReviewMoveType.brilliant ||
      this == ReviewMoveType.great ||
      this == ReviewMoveType.tricky;
}

class _ReviewPly {
  const _ReviewPly({
    required this.plyIndex,
    required this.before,
    required this.after,
    required this.move,
    required this.san,
    required this.type,
    required this.evalWhiteCp,
    required this.bestMove,
    required this.bestSan,
    required this.dropCp,
    required this.openingLabel,
    required this.explanation,
    required this.highlights,
  });

  final int plyIndex;
  final Position before;
  final Position after;
  final NormalMove move;
  final String san;
  final ReviewMoveType type;
  final int evalWhiteCp;
  final NormalMove? bestMove;
  final String? bestSan;
  final int dropCp;
  final String openingLabel;
  final String explanation;
  final Set<Shape> highlights;
}

/// 100% Chess.com-style Animated Game Review Board on official chessground!
/// Features:
/// - Deeper alpha-beta + capture quiescence search for far more accurate evaluations
/// - All 11 move types including Chess.com's new purple "Tricky" (!?) badge
/// - Crisp white-bordered Book icon badge & celebratory pulse-burst animations for Brilliant / Great / Tricky
/// - Prominent green suggestion arrows right ON the board (never buried at the bottom)
/// - Animated eval bar, accuracy %, key moments jumper, move scrubber, Retry Mistake & Voice Coach
class ChessReviewBoardScreen extends ConsumerStatefulWidget {
  const ChessReviewBoardScreen({
    required this.whiteName,
    required this.blackName,
    required this.resultLabel,
    required this.openingName,
    required this.userSide,
    required this.sanMoves,
    this.platformLabel = 'Game',
    super.key,
  });

  final String whiteName;
  final String blackName;
  final String resultLabel;
  final String openingName;
  final Side userSide;
  final List<String> sanMoves;
  final String platformLabel;

  static Route<dynamic> buildRoute({
    required String whiteName,
    required String blackName,
    required String resultLabel,
    required String openingName,
    required Side userSide,
    required List<String> sanMoves,
    String platformLabel = 'Game',
  }) {
    return buildScreenRoute(
      screen: ChessReviewBoardScreen(
        whiteName: whiteName,
        blackName: blackName,
        resultLabel: resultLabel,
        openingName: openingName,
        userSide: userSide,
        sanMoves: sanMoves,
        platformLabel: platformLabel,
      ),
    );
  }

  @override
  ConsumerState<ChessReviewBoardScreen> createState() => _ChessReviewBoardScreenState();
}

class _ChessReviewBoardScreenState extends ConsumerState<ChessReviewBoardScreen>
    with TickerProviderStateMixin {
  ChessboardController? _controller;
  late final AnimationController _badgeAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 340),
  );
  late final AnimationController _pulseAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  bool _analyzing = true;
  double _progress = 0;
  List<_ReviewPly> _plies = const [];
  int _cursor = -1;
  Side _orientation = Side.white;
  bool _showEvalBar = true;
  bool _showBadges = true;
  bool _showGreenArrow = true;
  bool _autoPlaying = false;
  bool _voiceOn = false;
  bool _retryMode = false;
  String _retryFeedback = '';
  Timer? _autoTimer;

  int _whiteAccuracy = 80;
  int _blackAccuracy = 80;

  @override
  void initState() {
    super.initState();
    _orientation = widget.userSide;
    _loadPrefsAndAnalyze();
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    _badgeAnim.dispose();
    _pulseAnim.dispose();
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _loadPrefsAndAnalyze() async {
    final evalOn = await StudioStore.getReviewShowEvalBar();
    final badgesOn = await StudioStore.getReviewShowMoveBadges();
    if (mounted) {
      setState(() {
        _showEvalBar = evalOn;
        _showBadges = badgesOn;
      });
    }
    await _runAccurateReview();
  }

  // ---- Accurate Alpha-Beta + Capture Quiescence Engine ----

  static int _roleValue(Role r) {
    switch (r) {
      case Role.pawn:
        return 100;
      case Role.knight:
        return 320;
      case Role.bishop:
        return 335;
      case Role.rook:
        return 500;
      case Role.queen:
        return 900;
      case Role.king:
        return 0;
    }
  }

  static String _roleName(Role r) {
    switch (r) {
      case Role.pawn:
        return 'pawn';
      case Role.knight:
        return 'knight';
      case Role.bishop:
        return 'bishop';
      case Role.rook:
        return 'rook';
      case Role.queen:
        return 'queen';
      case Role.king:
        return 'king';
    }
  }

  static int _fileOf(Square sq) => sq.name.codeUnitAt(0) - 97;
  static int _rankOf(Square sq) => sq.name.codeUnitAt(1) - 49;

  static int _evaluate(Position pos) {
    if (pos.isCheckmate) return pos.turn == Side.white ? -30000 : 30000;
    if (pos.isStalemate || pos.isInsufficientMaterial) return 0;

    int score = 0;
    int nonPawn = 0;
    int wBishops = 0;
    int bBishops = 0;

    for (final sq in Square.values) {
      final p = pos.board.pieceAt(sq);
      if (p == null) continue;
      final base = _roleValue(p.role);
      if (p.role != Role.pawn && p.role != Role.king) nonPawn += base;
      if (p.role == Role.bishop) {
        if (p.color == Side.white) {
          wBishops++;
        } else {
          bBishops++;
        }
      }
      final f = _fileOf(sq);
      final r = _rankOf(sq);
      final adv = p.color == Side.white ? r : 7 - r;
      final center = (f - 3.5).abs() + (r - 3.5).abs();
      int b = 0;
      switch (p.role) {
        case Role.pawn:
          b = adv * 9 + ((f == 3 || f == 4) && adv >= 2 ? 16 : 0);
          if (adv >= 5) b += (adv - 4) * 28; // Passed/advanced pawn push bonus
        case Role.knight:
          b = ((4.5 - center) * 11).round();
          if (f == 0 || f == 7) b -= 12; // Knight on rim
        case Role.bishop:
          b = ((4.2 - center) * 7).round() + (adv >= 1 ? 10 : 0);
        case Role.rook:
          b = (adv == 6 ? 24 : 0) + ((f == 3 || f == 4) ? 10 : 0);
        case Role.queen:
          b = ((3.5 - center) * 2).round();
          if (adv >= 2 && nonPawn > 4000) b -= 8; // Avoid premature queen wandering
        case Role.king:
          b = nonPawn <= 2600
              ? ((4.0 - center) * 10).round()
              : (adv == 0 && (f <= 2 || f >= 6) ? 34 : -adv * 12);
      }
      final t = base + b;
      score += p.color == Side.white ? t : -t;
    }

    if (wBishops >= 2) score += 32;
    if (bBishops >= 2) score -= 32;
    if (pos.isCheck) score += pos.turn == Side.white ? -18 : 18;
    return score;
  }

  static List<NormalMove> _orderedMoves(Position pos, {bool capturesOnly = false}) {
    final moves = <NormalMove>[];
    for (final entry in pos.legalMoves.entries) {
      final isPawn = pos.board.roleAt(entry.key) == Role.pawn;
      for (final to in entry.value.squares) {
        final victim = pos.board.pieceAt(to);
        final promo = isPawn &&
            ((pos.turn == Side.white && to.rank == Rank.eighth) ||
                (pos.turn == Side.black && to.rank == Rank.first));
        if (capturesOnly && victim == null && !promo) continue;
        if (promo) {
          moves.add(NormalMove(from: entry.key, to: to, promotion: Role.queen));
          moves.add(NormalMove(from: entry.key, to: to, promotion: Role.knight));
        } else {
          moves.add(NormalMove(from: entry.key, to: to));
        }
      }
    }
    moves.sort((a, b) {
      final va = pos.board.pieceAt(a.to);
      final aa = pos.board.pieceAt(a.from);
      final vb = pos.board.pieceAt(b.to);
      final ab = pos.board.pieceAt(b.from);
      final sa = (va != null && aa != null ? 10 * _roleValue(va.role) - _roleValue(aa.role) + 60 : 0) +
          (a.promotion != null ? 800 : 0);
      final sb = (vb != null && ab != null ? 10 * _roleValue(vb.role) - _roleValue(ab.role) + 60 : 0) +
          (b.promotion != null ? 800 : 0);
      return sb.compareTo(sa);
    });
    return moves;
  }

  // 1-ply quiescence search so hanging pieces aren't missed on the horizon!
  static int _quiesce(Position pos, int alpha, int beta, int qDepth) {
    final standPat = pos.turn == Side.white ? _evaluate(pos) : -_evaluate(pos);
    if (standPat >= beta) return beta;
    if (standPat > alpha) alpha = standPat;
    if (qDepth <= 0) return alpha;

    final caps = _orderedMoves(pos, capturesOnly: true);
    final lim = math.min(caps.length, 10);
    for (int i = 0; i < lim; i++) {
      final score = -_quiesce(pos.play(caps[i]), -beta, -alpha, qDepth - 1);
      if (score >= beta) return beta;
      if (score > alpha) alpha = score;
    }
    return alpha;
  }

  static int _negamax(Position pos, int depth, int alpha, int beta) {
    if (pos.isCheckmate) return -30000 - depth;
    if (pos.isStalemate || pos.isInsufficientMaterial) return 0;
    if (depth == 0) return _quiesce(pos, alpha, beta, 2);

    final moves = _orderedMoves(pos);
    final lim = math.min(moves.length, 24);
    int best = -40000;
    for (int i = 0; i < lim; i++) {
      final v = -_negamax(pos.play(moves[i]), depth - 1, -beta, -alpha);
      if (v > best) best = v;
      if (v > alpha) alpha = v;
      if (alpha >= beta) break;
    }
    return best;
  }

  static (NormalMove?, int) _bestMoveFor(Position pos) {
    final moves = _orderedMoves(pos);
    NormalMove? bestMv;
    int bestScore = -40000;
    final lim = math.min(moves.length, 28);
    for (int i = 0; i < lim; i++) {
      final mv = moves[i];
      final score = -_negamax(pos.play(mv), 1, -40000, 40000);
      if (score > bestScore) {
        bestScore = score;
        bestMv = mv;
      }
    }
    return (bestMv, bestScore);
  }

  static bool _createsTacticalThreat(Position before, Position after, NormalMove move) {
    final movedNow = after.board.pieceAt(move.to);
    if (movedNow == null) return false;
    final victim = before.board.pieceAt(move.to);
    // Routine recapture isn't "Tricky".
    if (victim != null && _roleValue(victim.role) >= _roleValue(movedNow.role)) return false;
    // Simple quiet pawn push usually isn't "Tricky" unless giving check.
    if (movedNow.role == Role.pawn && !after.isCheck && victim == null) return false;

    final opp = before.turn.opposite;
    if (after.isCheck) return true;
    int threats = 0;
    for (final sq in attacks(movedNow, move.to, after.board.occupied).squares) {
      final p = after.board.pieceAt(sq);
      if (p != null && p.color == opp && (p.role == Role.king || _roleValue(p.role) >= 320)) {
        final defended = after.board.attacksTo(sq, opp).squares.isNotEmpty;
        if (!defended || _roleValue(p.role) > _roleValue(movedNow.role)) threats++;
      }
    }
    return threats >= 1;
  }

  /// Official Lichess Win% logistic curve (from lichess-org/lila AccuracyPercent.scala).
  static double _winPct(int cp) {
    final clamped = cp.clamp(-1500, 1500);
    return 50.0 + 50.0 * (2.0 / (1.0 + math.exp(-0.00368208 * clamped)) - 1.0);
  }

  /// Official Lichess per-move accuracy % from winning-chance loss.
  static double _moveAccFromWinDrop(double winDrop) {
    if (winDrop <= 0.0) return 100.0;
    return (103.1668 * math.exp(-0.04354 * winDrop) - 3.1669).clamp(0.0, 100.0);
  }

  /// Lichess-style blended game accuracy (harmonic + arithmetic mean) so one blunder
  /// in an equal game counts fairly vs tiny inaccuracies in a dead-won endgame.
  static int _gameAccuracy(List<double> moveAccs) {
    if (moveAccs.isEmpty) return 100;
    double arith = 0.0;
    double harmDenom = 0.0;
    for (final a in moveAccs) {
      final safe = a.clamp(1.0, 100.0);
      arith += safe;
      harmDenom += 1.0 / safe;
    }
    arith /= moveAccs.length;
    final harm = moveAccs.length / harmDenom;
    return ((arith * 0.55 + harm * 0.45)).round().clamp(12, 100);
  }

  Set<Shape> _buildHighlights({
    required Position before,
    required Position after,
    required NormalMove move,
    required NormalMove? bestMove,
    required ReviewMoveType type,
  }) {
    final shapes = <Shape>{};
    final movedNow = after.board.pieceAt(move.to);
    final mySide = before.turn;
    final oppSide = mySide.opposite;

    if (type == ReviewMoveType.blunder ||
        type == ReviewMoveType.mistake ||
        type == ReviewMoveType.miss ||
        type == ReviewMoveType.inaccuracy) {
      shapes.add(Circle(color: type.color, orig: move.to));
      if (_showGreenArrow &&
          bestMove != null &&
          (bestMove.from != move.from || bestMove.to != move.to)) {
        shapes.add(Arrow(color: ShapeColor.green.color, orig: bestMove.from, dest: bestMove.to));
      }
      return shapes;
    }

    if (movedNow != null) {
      int added = 0;
      for (final sq in attacks(movedNow, move.to, after.board.occupied).squares) {
        final f = _fileOf(sq);
        final r = _rankOf(sq);
        final target = after.board.pieceAt(sq);
        if (target != null && target.color == oppSide) {
          shapes.add(Circle(color: ShapeColor.yellow.color, orig: sq));
          added++;
        } else if (f >= 2 && f <= 5 && r >= 2 && r <= 5 && added < 3) {
          shapes.add(Circle(color: ShapeColor.green.color, orig: sq));
          added++;
        }
        if (added >= 4) break;
      }
    }

    for (final sq in Square.values) {
      final ally = before.board.pieceAt(sq);
      if (ally == null || ally.color != mySide || ally.role == Role.king || sq == move.from) continue;
      final attackedBefore = before.board.attacksTo(sq, oppSide).squares.isNotEmpty;
      final defendedBefore = before.board.attacksTo(sq, mySide).squares.isNotEmpty;
      final defendedAfter = after.board.attacksTo(sq, mySide).squares.isNotEmpty;
      if (attackedBefore && !defendedBefore && defendedAfter) {
        shapes.add(Arrow(color: ShapeColor.blue.color, orig: move.to, dest: sq));
        break;
      }
    }
    return shapes;
  }

  static String _friendlyExplanation({
    required Position before,
    required Position after,
    required NormalMove move,
    required String san,
    required ReviewMoveType type,
    required String? bestSan,
    required int dropCp,
  }) {
    final mover = before.board.pieceAt(move.from);
    final victim = before.board.pieceAt(move.to);
    final mySide = before.turn;
    final oppSide = mySide.opposite;
    final isCastling = mover?.role == Role.king && (_fileOf(move.from) - _fileOf(move.to)).abs() == 2;
    final isAttacked = after.board.attacksTo(move.to, oppSide).squares.isNotEmpty;
    final isDefended = after.board.attacksTo(move.to, mySide).squares.isNotEmpty;

    if (after.isCheckmate) return 'Checkmate with $san! A clean, clinical finish.';
    if (type == ReviewMoveType.book) return '$san is trusted opening theory — keeps your setup harmonious and active.';
    if (type == ReviewMoveType.brilliant) {
      return 'Brilliant!! $san is a bold tactical sacrifice that breaks the position open and seizes the initiative.';
    }
    if (type == ReviewMoveType.great) {
      return 'Great find! $san discovers a sharp, crucial idea right at a turning point.';
    }
    if (type == ReviewMoveType.tricky) {
      return 'Tricky move! $san isn\'t the engine\'s quietest choice, yet it sets a nasty practical threat that is tough to defend over the board.';
    }
    if (type == ReviewMoveType.miss) {
      return 'A missed chance — the opponent slipped, and the green arrow (${bestSan ?? "stronger line"}) kept the winning pressure.';
    }
    if (type == ReviewMoveType.blunder || type == ReviewMoveType.mistake) {
      if (isAttacked && !isDefended && mover != null && mover.role != Role.pawn) {
        return 'Heads-up: $san leaves your ${_roleName(mover.role)} undefended on ${move.to.name}. Follow the green arrow (${bestSan ?? "safer move"}).';
      }
      final pawns = (dropCp / 100.0).toStringAsFixed(1);
      return '$san drops about $pawns pawns of advantage. The green arrow highlights the stronger idea (${bestSan ?? "active defense"}).';
    }
    if (type == ReviewMoveType.inaccuracy) {
      return '$san is playable, though the green arrow (${bestSan ?? "tighter square"}) kept firmer control.';
    }
    if (isCastling) return 'Smart castling! King tucked away safely and the rook enters the game.';
    if (victim != null) return '$san wins the ${_roleName(victim.role)} on ${move.to.name} cleanly.';
    if (after.isCheck) return '$san checks the king and takes the initiative.';
    if (mover?.role == Role.knight || mover?.role == Role.bishop) {
      return 'Great development — $san controls key central squares highlighted on the board.';
    }
    return '$san maintains strong coordination and controls the highlighted squares.';
  }

  Future<void> _runAccurateReview() async {
    final openingService = ref.read(openingServiceProvider);
    final result = <_ReviewPly>[];
    Position pos = Chess.initial;
    String curOpening = widget.openingName;
    final whiteMoveAccs = <double>[];
    final blackMoveAccs = <double>[];
    ReviewMoveType prevType = ReviewMoveType.good;

    final total = math.min(widget.sanMoves.length, 90);
    for (int i = 0; i < total; i++) {
      final rawSan = widget.sanMoves[i];
      final parsed = pos.parseSan(rawSan);
      if (parsed is! NormalMove || !pos.isLegal(parsed)) break;

      final played = pos.makeSan(parsed);
      final after = played.$1;
      final san = played.$2;

      bool inBook = false;
      if (i < 16) {
        try {
          final hit = await openingService.fetchFromFen(after.fen);
          if (hit != null) {
            inBook = true;
            curOpening = '${hit.eco} · ${hit.name}';
          }
        } catch (_) {}
      }

      final (bestMv, bestScoreForMover) = inBook ? (parsed, 0) : _bestMoveFor(pos);
      final playedEvalForMover = inBook
          ? (pos.turn == Side.white ? _evaluate(after) : -_evaluate(after))
          : -_negamax(after, 1, -40000, 40000);
      final drop = inBook ? 0 : math.max(0, bestScoreForMover - playedEvalForMover);
      final winBefore = _winPct(bestScoreForMover);
      final winAfter = _winPct(playedEvalForMover);
      final winDrop = inBook ? 0.0 : math.max(0.0, winBefore - winAfter);
      final sameBest = bestMv != null &&
          bestMv.from == parsed.from &&
          bestMv.to == parsed.to &&
          bestMv.promotion == parsed.promotion;

      final mover = pos.board.pieceAt(parsed.from);
      final victim = pos.board.pieceAt(parsed.to);
      final isSac = mover != null &&
          mover.role != Role.pawn &&
          (victim == null || _roleValue(victim.role) + 120 < _roleValue(mover.role));
      final enemyTakes = after.board.attacksTo(parsed.to, pos.turn.opposite).squares.isNotEmpty;
      final trickyThreat = !inBook && !sameBest && _createsTacticalThreat(pos, after, parsed);
      final notAlreadyCrushing = bestScoreForMover < 850 && bestScoreForMover > -450;

      ReviewMoveType type;
      if (inBook) {
        type = ReviewMoveType.book;
      } else if (winDrop <= 1.2 && sameBest && isSac && enemyTakes && notAlreadyCrushing) {
        type = ReviewMoveType.brilliant;
      } else if (winDrop <= 1.5 && sameBest && (after.isCheck || victim != null)) {
        type = ReviewMoveType.great;
      } else if (winDrop <= 2.0 && sameBest) {
        type = ReviewMoveType.best;
      } else if (winDrop >= 2.2 && winDrop <= 9.5 && trickyThreat) {
        // Chess.com's new "Tricky" (!?) move classification!
        type = ReviewMoveType.tricky;
      } else if (winDrop <= 3.0) {
        type = ReviewMoveType.excellent;
      } else if (winDrop <= 6.0) {
        type = ReviewMoveType.good;
      } else if ((prevType == ReviewMoveType.blunder || prevType == ReviewMoveType.mistake) && winDrop >= 11.0) {
        type = ReviewMoveType.miss;
      } else if (winDrop <= 10.0) {
        type = ReviewMoveType.inaccuracy;
      } else if (winDrop <= 19.0) {
        type = ReviewMoveType.mistake;
      } else {
        type = ReviewMoveType.blunder;
      }

      final bestSan = (!inBook && bestMv != null) ? pos.makeSan(bestMv).$2 : null;
      // Use searched evaluation (with quiescence) so hanging pieces never lie on the eval bar!
      final evalWhite = pos.turn == Side.white ? playedEvalForMover : -playedEvalForMover;
      final highlights = _buildHighlights(
        before: pos,
        after: after,
        move: parsed,
        bestMove: bestMv,
        type: type,
      );
      final explanation = _friendlyExplanation(
        before: pos,
        after: after,
        move: parsed,
        san: san,
        type: type,
        bestSan: bestSan,
        dropCp: drop,
      );

      if (!inBook) {
        final mvAcc = _moveAccFromWinDrop(winDrop);
        if (pos.turn == Side.white) {
          whiteMoveAccs.add(mvAcc);
        } else {
          blackMoveAccs.add(mvAcc);
        }
      }

      result.add(
        _ReviewPly(
          plyIndex: i,
          before: pos,
          after: after,
          move: parsed,
          san: san,
          type: type,
          evalWhiteCp: evalWhite,
          bestMove: bestMv,
          bestSan: bestSan,
          dropCp: drop,
          openingLabel: curOpening,
          explanation: explanation,
          highlights: highlights,
        ),
      );
      prevType = type;
      pos = after;

      if (i % 3 == 0) {
        if (!mounted) return;
        setState(() => _progress = (i + 1) / math.max(1, total));
        await Future<void>.delayed(Duration.zero);
      }
    }

    if (!mounted) return;
    setState(() {
      _plies = result;
      _analyzing = false;
      _cursor = result.isEmpty ? -1 : 0;
      _whiteAccuracy = _gameAccuracy(whiteMoveAccs);
      _blackAccuracy = _gameAccuracy(blackMoveAccs);
    });
    _syncBoard(playSound: false);
    _triggerBadgeAnimation();
  }

  void _triggerBadgeAnimation() {
    _badgeAnim.forward(from: 0);
    final ply = _activePly;
    if (ply != null && ply.type.isCelebration) {
      _pulseAnim.forward(from: 0);
    } else {
      _pulseAnim.reset();
    }
  }

  _ReviewPly? get _activePly => (_cursor >= 0 && _cursor < _plies.length) ? _plies[_cursor] : null;
  Position get _activePos => _activePly?.after ?? Chess.initial;

  void _syncBoard({bool playSound = true}) {
    final prefs = ref.read(boardPreferencesProvider);
    final ply = _activePly;
    final side = _retryMode && ply != null
        ? (ply.before.turn == Side.white ? PlayerSide.white : PlayerSide.black)
        : PlayerSide.none;
    final pos = _retryMode && ply != null ? ply.before : _activePos;
    final last = _retryMode ? null : ply?.move;
    final data = buildGameData(
      fen: pos.fen,
      variant: Variant.standard,
      position: pos,
      playerSide: side,
      lastMove: last,
      castlingMethod: prefs.castlingMethod,
      boardHighlights: prefs.boardHighlights,
    );
    if (_controller == null) {
      _controller = ChessboardController(game: data);
    } else {
      _controller!.updatePosition(data, resetPremove: true);
    }
    if (playSound && ply != null && !_retryMode) {
      ref.read(moveFeedbackServiceProvider).replayedMove(SanMove(ply.san, ply.move));
    }
    if (mounted) setState(() {});
  }

  void _goTo(int nextCursor, {bool speak = false}) {
    final clamped = nextCursor.clamp(-1, _plies.length - 1);
    setState(() {
      _cursor = clamped;
      _retryMode = false;
      _retryFeedback = '';
    });
    _syncBoard(playSound: clamped >= 0);
    _triggerBadgeAnimation();
    final ply = _activePly;
    if ((speak || _voiceOn) && ply != null) {
      VoiceCoach.speak(ply.explanation, force: true, interrupt: true);
    }
  }

  void _toggleAutoPlay() {
    if (_autoPlaying) {
      _autoTimer?.cancel();
      setState(() => _autoPlaying = false);
      return;
    }
    if (_cursor >= _plies.length - 1) _goTo(-1);
    setState(() => _autoPlaying = true);
    _autoTimer = Timer.periodic(const Duration(milliseconds: 1450), (_) {
      if (!mounted || !_autoPlaying) return;
      if (_cursor >= _plies.length - 1) {
        _autoTimer?.cancel();
        setState(() => _autoPlaying = false);
        return;
      }
      _goTo(_cursor + 1);
    });
  }

  void _onRetryMove(Move rawMove) {
    final ply = _activePly;
    if (!_retryMode || ply == null || rawMove is! NormalMove) return;
    NormalMove candidate = rawMove;
    if (isPromotionPawnMove(ply.before, candidate)) {
      candidate = NormalMove(from: rawMove.from, to: rawMove.to, promotion: Role.queen);
    }
    if (!ply.before.isLegal(candidate)) {
      _syncBoard(playSound: false);
      return;
    }
    final isBest = ply.bestMove != null &&
        candidate.from == ply.bestMove!.from &&
        candidate.to == ply.bestMove!.to;
    if (isBest) {
      ref.read(soundServiceProvider).play(Sound.confirmation);
      setState(() {
        _retryMode = false;
        _retryFeedback = 'Spot on! ${ply.bestSan ?? "That"} was the strongest move.';
      });
      _syncBoard(playSound: false);
      if (_voiceOn) VoiceCoach.speak(_retryFeedback, force: true, interrupt: true);
    } else {
      ref.read(soundServiceProvider).play(Sound.error);
      setState(() {
        _retryFeedback = 'Good try — look for ${ply.bestSan ?? "a stronger move"}!';
      });
      _syncBoard(playSound: false);
    }
  }

  (double left, double top) _badgeOffsetForSquare(Square sq, double boardSize) {
    final cell = boardSize / 8.0;
    final f = _fileOf(sq);
    final r = _rankOf(sq);
    final col = _orientation == Side.white ? f : (7 - f);
    final row = _orientation == Side.white ? (7 - r) : r;
    return ((col + 1) * cell - 20, row * cell - 4);
  }

  double _evalWhiteFrac(int cp) => (0.5 + (cp.clamp(-900, 900) / 1800.0)).clamp(0.05, 0.95);

  String _formatEval(int cp) {
    if (cp.abs() >= 29000) return cp > 0 ? 'M' : '-M';
    final v = cp / 100.0;
    return v >= 0 ? '+${v.toStringAsFixed(1)}' : v.toStringAsFixed(1);
  }

  int _countType(Side side, ReviewMoveType type) {
    return _plies.where((p) => p.before.turn == side && p.type == type).length;
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(boardPreferencesProvider);
    final ply = _activePly;
    final evalCp = ply?.evalWhiteCp ?? 20;
    final evalFrac = _evalWhiteFrac(evalCp);
    final whiteBottom = _orientation == Side.white;
    final keyMoments = _plies
        .where(
          (p) =>
              p.type == ReviewMoveType.brilliant ||
              p.type == ReviewMoveType.great ||
              p.type == ReviewMoveType.tricky ||
              p.type == ReviewMoveType.mistake ||
              p.type == ReviewMoveType.miss ||
              p.type == ReviewMoveType.blunder,
        )
        .toList();

    return PlatformScaffold(
      appBar: PlatformAppBar(
        title: Text('${widget.platformLabel} Game Review'),
        actions: [
          IconButton(
            tooltip: _showGreenArrow ? 'Hide Green Arrow' : 'Show Green Arrow',
            icon: Icon(_showGreenArrow ? Icons.arrow_circle_right_outlined : Icons.block_outlined),
            onPressed: () => setState(() => _showGreenArrow = !_showGreenArrow),
          ),
          IconButton(
            tooltip: _voiceOn ? 'Mute Voice Review' : 'Read Explanations Aloud',
            icon: Icon(_voiceOn ? Icons.volume_up_outlined : Icons.volume_off_outlined),
            onPressed: () {
              final next = !_voiceOn;
              if (!next) VoiceCoach.stop();
              setState(() => _voiceOn = next);
            },
          ),
          IconButton(
            tooltip: 'Toggle Evaluation Bar',
            icon: Icon(_showEvalBar ? Icons.bar_chart_rounded : Icons.bar_chart_outlined),
            onPressed: () async {
              final next = !_showEvalBar;
              await StudioStore.setReviewShowEvalBar(next);
              if (mounted) setState(() => _showEvalBar = next);
            },
          ),
          IconButton(
            tooltip: 'Toggle On-Board Move Badges',
            icon: Icon(_showBadges ? Icons.verified_rounded : Icons.verified_outlined),
            onPressed: () async {
              final next = !_showBadges;
              await StudioStore.setReviewShowMoveBadges(next);
              if (mounted) setState(() => _showBadges = next);
            },
          ),
          IconButton(
            tooltip: 'Piece Style',
            icon: const Icon(Icons.extension_outlined),
            onPressed: () => Navigator.of(context).push(PieceSetScreen.buildRoute()),
          ),
        ],
      ),
      body: _analyzing
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 16),
                    const Text(
                      'Running deep offline review...',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Checking Brilliant, Great, Tricky (!?), Book & Mistake swings',
                      style: TextStyle(fontSize: 12),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 10),
                    LinearProgressIndicator(value: _progress, minHeight: 6, color: const Color(0xFF629924)),
                  ],
                ),
              ),
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                final evalW = _showEvalBar ? 22.0 : 0.0;
                final boardSize = math.min(constraints.maxWidth - 22 - evalW, 420.0);
                final badgePos = ply != null ? _badgeOffsetForSquare(ply.move.to, boardSize) : null;

                return ListView(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 28),
                  children: [
                    // Accuracy Header
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(widget.whiteName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                                Text('Accuracy: $_whiteAccuracy%', style: const TextStyle(fontSize: 11.5, color: Color(0xFF629924), fontWeight: FontWeight.w700)),
                              ],
                            ),
                          ),
                          Text(widget.resultLabel, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(widget.blackName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                                Text('Accuracy: $_blackAccuracy%', style: const TextStyle(fontSize: 11.5, color: Color(0xFF3692E7), fontWeight: FontWeight.w700)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),

                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        ply?.openingLabel ?? widget.openingName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(height: 6),

                    // Board + Eval Bar + White-Bordered Animated Move Badge (with Pulse Ring for !! / ! / !?)
                    if (_controller != null)
                      Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_showEvalBar) ...[
                              _ReviewEvalBar(
                                height: boardSize,
                                whiteFraction: evalFrac,
                                label: _formatEval(evalCp),
                                whiteBottom: whiteBottom,
                              ),
                              const SizedBox(width: 6),
                            ],
                            SizedBox(
                              width: boardSize,
                              height: boardSize,
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  BoardWidget(
                                    size: boardSize,
                                    orientation: _orientation,
                                    controller: _controller!,
                                    shapes: _retryMode ? const {} : (ply?.highlights ?? const {}),
                                    settings: prefs
                                        .toBoardSettings(Variant.standard, appBrightness: Theme.of(context).brightness)
                                        .copyWith(enablePremoves: false, borderRadius: Styles.boardBorderRadius),
                                    onMove: (move, {viaDragAndDrop}) => _onRetryMove(move),
                                  ),
                                  if (_showBadges && !_retryMode && ply != null && badgePos != null)
                                    Positioned(
                                      left: badgePos.$1.clamp(0.0, boardSize - 26),
                                      top: badgePos.$2.clamp(0.0, boardSize - 26),
                                      child: IgnorePointer(
                                        child: SizedBox(
                                          width: 30,
                                          height: 30,
                                          child: Stack(
                                            alignment: Alignment.center,
                                            children: [
                                              if (ply.type.isCelebration)
                                                AnimatedBuilder(
                                                  animation: _pulseAnim,
                                                  builder: (context, _) {
                                                    final t = _pulseAnim.value;
                                                    return Transform.scale(
                                                      scale: 1.0 + t * 1.4,
                                                      child: Opacity(
                                                        opacity: (1.0 - t).clamp(0.0, 1.0),
                                                        child: Container(
                                                          width: 26,
                                                          height: 26,
                                                          decoration: BoxDecoration(
                                                            shape: BoxShape.circle,
                                                            border: Border.all(color: ply.type.color, width: 3),
                                                          ),
                                                        ),
                                                      ),
                                                    );
                                                  },
                                                ),
                                              ScaleTransition(
                                                scale: CurvedAnimation(parent: _badgeAnim, curve: Curves.easeOutBack),
                                                child: Container(
                                                  width: 26,
                                                  height: 26,
                                                  decoration: BoxDecoration(
                                                    color: ply.type.color,
                                                    shape: BoxShape.circle,
                                                    border: Border.all(color: Colors.white, width: 2.2),
                                                    boxShadow: [
                                                      BoxShadow(
                                                        blurRadius: ply.type.isCelebration ? 10 : 4,
                                                        color: ply.type.isCelebration
                                                            ? ply.type.color.withValues(alpha: 0.7)
                                                            : Colors.black38,
                                                      ),
                                                    ],
                                                  ),
                                                  alignment: Alignment.center,
                                                  child: ply.type.isBook
                                                      ? const Icon(Icons.menu_book_rounded, size: 13.5, color: Colors.white)
                                                      : Text(
                                                          ply.type.symbol,
                                                          style: const TextStyle(
                                                            color: Colors.white,
                                                            fontSize: 9.5,
                                                            fontWeight: FontWeight.w900,
                                                          ),
                                                        ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 8),

                    if (_plies.isNotEmpty)
                      Slider(
                        value: (_cursor + 1).toDouble(),
                        min: 0,
                        max: _plies.length.toDouble(),
                        divisions: _plies.length,
                        label: ply != null ? '${(ply.plyIndex ~/ 2) + 1}. ${ply.san}' : 'Start',
                        onChanged: (v) => _goTo(v.round() - 1),
                      ),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        IconButton.filledTonal(
                          tooltip: 'Start',
                          icon: const Icon(Icons.first_page_rounded),
                          onPressed: _cursor >= 0 ? () => _goTo(-1) : null,
                        ),
                        IconButton.filledTonal(
                          tooltip: 'Previous move',
                          icon: const Icon(Icons.chevron_left_rounded),
                          onPressed: _cursor >= 0 ? () => _goTo(_cursor - 1) : null,
                        ),
                        IconButton.filled(
                          tooltip: _autoPlaying ? 'Pause' : 'Auto-review',
                          icon: Icon(_autoPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
                          onPressed: _toggleAutoPlay,
                        ),
                        IconButton.filledTonal(
                          tooltip: 'Next move',
                          icon: const Icon(Icons.chevron_right_rounded),
                          onPressed: _cursor < _plies.length - 1 ? () => _goTo(_cursor + 1) : null,
                        ),
                        IconButton.filledTonal(
                          tooltip: 'End',
                          icon: const Icon(Icons.last_page_rounded),
                          onPressed: _cursor < _plies.length - 1 ? () => _goTo(_plies.length - 1) : null,
                        ),
                        IconButton.outlined(
                          tooltip: 'Flip board',
                          icon: const Icon(Icons.flip_camera_android_outlined, size: 20),
                          onPressed: () => setState(() => _orientation = _orientation.opposite),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Coach Explanation Card
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: (ply?.type.color ?? Theme.of(context).colorScheme.primary).withValues(alpha: 0.12),
                        border: Border.all(
                          color: (ply?.type.color ?? Theme.of(context).colorScheme.primary).withValues(alpha: 0.48),
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              if (ply != null) ...[
                                Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    color: ply.type.color,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white, width: 1.6),
                                  ),
                                  alignment: Alignment.center,
                                  child: ply.type.isBook
                                      ? const Icon(Icons.menu_book_rounded, size: 12.5, color: Colors.white)
                                      : Text(ply.type.symbol, style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w900)),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${(ply.plyIndex ~/ 2) + 1}${ply.plyIndex.isEven ? "." : "..."} ${ply.san} · ${ply.type.label}',
                                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: ply.type.color),
                                ),
                              ] else
                                const Text('Starting Position', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                              const Spacer(),
                              if (ply != null)
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Listen to explanation',
                                  icon: const Icon(Icons.volume_up_outlined, size: 18),
                                  onPressed: () => VoiceCoach.speak(ply.explanation, force: true, interrupt: true),
                                ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            _retryFeedback.isNotEmpty
                                ? _retryFeedback
                                : (_retryMode
                                    ? 'Your turn! Find a stronger move on the board from this position.'
                                    : (ply?.explanation ?? 'Tap Next or Play to walk through the game move by move.')),
                            style: const TextStyle(fontSize: 13, height: 1.35),
                          ),
                          if (ply != null &&
                              (ply.type == ReviewMoveType.blunder ||
                                  ply.type == ReviewMoveType.mistake ||
                                  ply.type == ReviewMoveType.miss)) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              children: [
                                FilledButton.tonalIcon(
                                  icon: Icon(_retryMode ? Icons.close : Icons.replay_rounded, size: 16),
                                  label: Text(_retryMode ? 'Cancel Retry' : 'Retry Mistake'),
                                  onPressed: () {
                                    setState(() {
                                      _retryMode = !_retryMode;
                                      _retryFeedback = '';
                                    });
                                    _syncBoard(playSound: false);
                                  },
                                ),
                                OutlinedButton.icon(
                                  icon: const Icon(Icons.psychology_alt_outlined, size: 16),
                                  label: const Text('Open in Coach Mode'),
                                  onPressed: () {
                                    Navigator.of(context).push(
                                      CoachModeScreen.buildRoute(
                                        initialMoves: widget.sanMoves.take(ply.plyIndex).toList(),
                                        initialSide: ply.before.turn,
                                        focusOpeningTitle: ply.openingLabel,
                                        enableOpeningGuide: true,
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),

                    // Compact 11-Type Summary Table (White vs Black)
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        children: [
                          for (final t in ReviewMoveType.values)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 30,
                                    child: Text(
                                      '${_countType(Side.white, t)}',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: t.color),
                                    ),
                                  ),
                                  Expanded(
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Container(
                                          width: 18,
                                          height: 18,
                                          decoration: BoxDecoration(
                                            color: t.color,
                                            shape: BoxShape.circle,
                                            border: Border.all(color: Colors.white, width: 1.2),
                                          ),
                                          alignment: Alignment.center,
                                          child: t.isBook
                                              ? const Icon(Icons.menu_book_rounded, size: 10, color: Colors.white)
                                              : Text(t.symbol, style: const TextStyle(color: Colors.white, fontSize: 7.5, fontWeight: FontWeight.bold)),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(t.label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                                      ],
                                    ),
                                  ),
                                  SizedBox(
                                    width: 30,
                                    child: Text(
                                      '${_countType(Side.black, t)}',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: t.color),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),

                    if (keyMoments.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text('Key Moments', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 36,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            for (final km in keyMoments)
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ActionChip(
                                  avatar: CircleAvatar(
                                    radius: 9,
                                    backgroundColor: km.type.color,
                                    child: Text(km.type.symbol, style: const TextStyle(color: Colors.white, fontSize: 7.5, fontWeight: FontWeight.bold)),
                                  ),
                                  label: Text('${(km.plyIndex ~/ 2) + 1}${km.plyIndex.isEven ? "." : "..."} ${km.san}', style: const TextStyle(fontSize: 11.5)),
                                  onPressed: () => _goTo(km.plyIndex),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 12),
                    const Text('All Moves (tap any move to jump)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 5,
                      runSpacing: 5,
                      children: [
                        for (final p in _plies)
                          InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () => _goTo(p.plyIndex),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                color: _cursor == p.plyIndex
                                    ? p.type.color.withValues(alpha: 0.28)
                                    : p.type.color.withValues(alpha: 0.10),
                                border: Border.all(color: _cursor == p.plyIndex ? p.type.color : Colors.transparent),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '${p.plyIndex.isEven ? "${(p.plyIndex ~/ 2) + 1}. " : ""}${p.san}${_showBadges ? " ${p.type.symbol}" : ""}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: _cursor == p.plyIndex ? FontWeight.w800 : FontWeight.w600,
                                  color: p.type.color,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
    );
  }
}

class _ReviewEvalBar extends StatelessWidget {
  const _ReviewEvalBar({
    required this.height,
    required this.whiteFraction,
    required this.label,
    required this.whiteBottom,
  });

  final double height;
  final double whiteFraction;
  final String label;
  final bool whiteBottom;

  @override
  Widget build(BuildContext context) {
    final whiteHeight = (height * whiteFraction).clamp(16.0, height - 16.0);
    final blackHeight = height - whiteHeight;
    final whiteOnTop = !whiteBottom;
    final whiteAdv = whiteFraction >= 0.5;
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        width: 22,
        height: height,
        child: Stack(
          children: [
            Column(
              children: whiteOnTop
                  ? [
                      AnimatedContainer(duration: const Duration(milliseconds: 260), height: whiteHeight, width: 22, color: const Color(0xFFF2F2F2)),
                      Expanded(child: Container(width: 22, color: const Color(0xFF282828))),
                    ]
                  : [
                      AnimatedContainer(duration: const Duration(milliseconds: 260), height: blackHeight, width: 22, color: const Color(0xFF282828)),
                      Expanded(child: Container(width: 22, color: const Color(0xFFF2F2F2))),
                    ],
            ),
            Align(
              alignment: (whiteOnTop == whiteAdv) ? Alignment.topCenter : Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: RotatedBox(
                  quarterTurns: 3,
                  child: Text(
                    label,
                    style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: whiteAdv ? const Color(0xFF1F1F1F) : Colors.white),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
