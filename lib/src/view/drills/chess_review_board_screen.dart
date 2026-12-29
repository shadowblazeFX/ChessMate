import 'dart:async';
import 'dart:math' as math;

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:fast_immutable_collections/fast_immutable_collections.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lichess_mobile/src/model/common/chess.dart';
import 'package:lichess_mobile/src/model/engine/engine.dart';
import 'package:lichess_mobile/src/model/engine/engine_providers.dart';
import 'package:lichess_mobile/src/model/engine/engine_spec.dart';
import 'package:lichess_mobile/src/model/settings/board_preferences.dart';
import 'package:lichess_mobile/src/service/move_feedback.dart';
import 'package:lichess_mobile/src/service/opening_service.dart';
import 'package:lichess_mobile/src/service/sound_service.dart';
import 'package:lichess_mobile/src/service/weights_service.dart';
import 'package:lichess_mobile/src/styles/styles.dart';
import 'package:lichess_mobile/src/utils/navigation.dart';
import 'package:lichess_mobile/src/utils/studio_store.dart';
import 'package:lichess_mobile/src/utils/voice_coach.dart';
import 'package:lichess_mobile/src/view/drills/coach_mode_screen.dart';
import 'package:lichess_mobile/src/view/settings/piece_set_screen.dart';
import 'package:lichess_mobile/src/view/settings/review_analysis_settings_screen.dart';
import 'package:lichess_mobile/src/widgets/board.dart';
import 'package:lichess_mobile/src/widgets/platform.dart';
import 'package:material_ui/material_ui.dart';

int _fileOf(Square sq) => sq.value & 7;
int _rankOf(Square sq) => sq.value >> 3;

/// All 12 move classifications matching Chess.com's Game Review video &
/// Flopper1-1/chess-analyzer `classify_modern`.
enum ReviewMoveType {
  brilliant('Brilliant', '!!', Color(0xFF1BACA6), Icons.auto_awesome_rounded, 'is brilliant', 'assets/images/review/brilliant.png'),
  great('Great', '!', Color(0xFF5C8BB0), Icons.priority_high_rounded, 'is a great move', 'assets/images/review/great_find.png'),
  tricky('Tricky', '!?', Color(0xFF7A66F4), Icons.bolt_rounded, 'is a tricky move', 'assets/images/review/tricky.png'),
  best('Best', '★', Color(0xFF4CAF50), Icons.star_rounded, 'is the best move', 'assets/images/review/best.png'),
  excellent('Excellent', '++', Color(0xFF6FA84D), Icons.thumb_up_alt_rounded, 'is excellent', 'assets/images/review/excellent.png'),
  good('Good', '+', Color(0xFF8FA86A), Icons.check_rounded, 'is good', 'assets/images/review/good.png'),
  book('Book', '/', Color(0xFFA58D6D), Icons.menu_book_rounded, 'is a book move', 'assets/images/review/book.png'),
  miss('Miss', '✕', Color(0xFFEE6C4D), Icons.close_rounded, 'is a miss', 'assets/images/review/incorrect.png'),
  inaccuracy('Inaccuracy', '?!', Color(0xFFE6C619), Icons.help_outline_rounded, 'is an inaccuracy', 'assets/images/review/inaccuracy.png'),
  mistake('Mistake', '?', Color(0xFFE58F2A), Icons.question_mark_rounded, 'is a mistake', 'assets/images/review/mistake.png'),
  blunder('Blunder', '??', Color(0xFFCA3431), Icons.warning_amber_rounded, 'is a blunder', 'assets/images/review/blunder.png'),
  forced('Forced', '→', Color(0xFF6C8B58), Icons.arrow_forward_rounded, 'is forced', 'assets/images/review/forced.png');

  const ReviewMoveType(this.label, this.symbol, this.color, this.icon, this.verdictPhrase, this.assetPath);

  final String label;
  final String symbol;
  final Color color;
  final IconData icon;
  final String verdictPhrase;
  final String assetPath;

  bool get isBook => this == ReviewMoveType.book;
  bool get isForced => this == ReviewMoveType.forced;
  bool get isBestStar => this == ReviewMoveType.best;
  bool get isGoodCheck => this == ReviewMoveType.good;
  bool get isExcellent => this == ReviewMoveType.excellent;
  bool get isCelebration =>
      this == ReviewMoveType.brilliant ||
      this == ReviewMoveType.great ||
      this == ReviewMoveType.tricky;
  bool get showPillLabel =>
      this == ReviewMoveType.brilliant ||
      this == ReviewMoveType.great ||
      this == ReviewMoveType.tricky ||
      this == ReviewMoveType.miss ||
      this == ReviewMoveType.blunder;
  bool get isRetryable =>
      this == ReviewMoveType.mistake ||
      this == ReviewMoveType.miss ||
      this == ReviewMoveType.blunder;
}

class _EvalResult {
  const _EvalResult({
    required this.bestMove,
    required this.bestCp,
    this.secondCp,
    this.pv = const [],
    this.secondMove,
    this.mate,
  });

  final NormalMove? bestMove;
  final NormalMove? secondMove;
  final int bestCp; // mover POV, calibrated (or +/- 10000+ for mate)
  final int? secondCp; // mover POV
  final List<NormalMove> pv;
  final int? mate; // mover POV mate distance (positive = mover mates, negative = mated)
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
    required this.mateWhite,
    required this.bestMove,
    required this.bestSan,
    required this.secondMove,
    required this.pvMoves,
    required this.pvSan,
    required this.dropCp,
    required this.openingLabel,
    required this.explanation,
    required this.highlights,
    required this.moveAcc,
    required this.principle,
    required this.principleLesson,
    this.trickyTag = '',
  });

  final int plyIndex;
  final Position before;
  final Position after;
  final NormalMove move;
  final String san;
  final ReviewMoveType type;
  final int evalWhiteCp;
  final int? mateWhite;
  final NormalMove? bestMove;
  final String? bestSan;
  final NormalMove? secondMove;
  final List<NormalMove> pvMoves;
  final List<String> pvSan;
  final int dropCp;
  final String openingLabel;
  final String explanation;
  final Set<Shape> highlights;
  final double moveAcc;
  final String principle;
  final String principleLesson;
  final String trickyTag;
}

const List<String> _kReviewTrivia = [
  'Checking every tactical shot and sacrifice with Stockfish NNUE...',
  'The longest chess game theoretically possible is 5,949 moves.',
  'Finding forced moves, hidden mates, and brilliant sacrifices...',
  'A knight on the rim is dim — central pieces control more squares.',
  'Calculating your Accuracy, Game Rating, and Opening/Endgame grades...',
  'Almost ready! Preparing your move-by-move coach breakdown.',
];

/// Chess.com-style Animated Game Review powered by bundled native Stockfish NNUE
/// (fast MultiPV=2 single-pass analysis with instant fallback) and
/// Flopper1-1/chess-analyzer `classify_modern` rules.
///
/// 100% free, zero ads, zero paywalls.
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
  final ScrollController _stripScroll = ScrollController();

  late final AnimationController _badgeAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  );
  late final AnimationController _pulseAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 950),
  );
  late final AnimationController _pillAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1450),
  );

  bool _analyzing = true;
  bool _showSummary = true;
  bool _usedStockfish = false;
  String _engineLabel = 'Starting Stockfish NNUE...';
  double _progress = 0;
  int _triviaIndex = 0;
  Timer? _triviaTimer;

  List<_ReviewPly> _plies = const [];
  int _cursor = -1;
  Side _orientation = Side.white;
  String _enginePref = 'auto';
  String _depthMode = 'balanced';
  int _fixedDepth = 12;
  int _multiPv = 2;
  bool _useBook = true;
  bool _showEvalBar = true;
  bool _showBadges = true;
  bool _showGreenArrow = true;
  bool _voiceOn = true;

  // "Show" PV playback state (matches uploaded Chess.com video)
  bool _showingLine = false;
  int _showStep = 0;
  List<Position> _showPositions = const [];
  List<NormalMove> _showMoves = const [];
  List<String> _showSans = const [];
  Timer? _showTimer;

  // "Retry" state for Mistakes / Misses / Blunders
  bool _retryMode = false;
  String _retryFeedback = '';

  // Metrics
  double _whiteAccuracy = 80.0;
  double _blackAccuracy = 80.0;
  int _whiteElo = 1300;
  int _blackElo = 1300;
  int _wOpenAcc = 100;
  int _wMidAcc = 100;
  int _wEndAcc = 100;
  int _bOpenAcc = 100;
  int _bMidAcc = 100;
  int _bEndAcc = 100;
  bool _mistakesSaved = false;

  @override
  void initState() {
    super.initState();
    _orientation = widget.userSide;
    _triviaTimer = Timer.periodic(const Duration(milliseconds: 2400), (_) {
      if (!mounted || !_analyzing) return;
      setState(() => _triviaIndex = (_triviaIndex + 1) % _kReviewTrivia.length);
    });
    _loadPrefsAndAnalyze();
  }

  @override
  void dispose() {
    _triviaTimer?.cancel();
    _showTimer?.cancel();
    VoiceCoach.stop();
    _stripScroll.dispose();
    _badgeAnim.dispose();
    _pulseAnim.dispose();
    _pillAnim.dispose();
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _loadPrefsAndAnalyze() async {
    final enginePref = await StudioStore.getReviewEngine();
    final depthMode = await StudioStore.getReviewDepthMode();
    final fixedDepth = await StudioStore.getReviewFixedDepth();
    final multiPv = await StudioStore.getReviewMultiPv();
    final useBook = await StudioStore.getReviewUseBook();
    final evalOn = await StudioStore.getReviewShowEvalBar();
    final badgesOn = await StudioStore.getReviewShowMoveBadges();
    final arrowOn = await StudioStore.getReviewShowGreenArrow();
    final voiceEnabled = await VoiceCoach.isEnabled();
    if (mounted) {
      setState(() {
        _enginePref = enginePref;
        _depthMode = depthMode;
        _fixedDepth = fixedDepth;
        _multiPv = multiPv;
        _useBook = useBook;
        _showEvalBar = evalOn;
        _showBadges = badgesOn;
        _showGreenArrow = arrowOn;
        _voiceOn = voiceEnabled;
        _analyzing = true;
        _progress = 0;
      });
    }
    await _runFastStockfishReview();
  }

  // ---- Flopper1-1/chess-analyzer calibration & expected-points math ----

  static int _calibrateCp(int rawCp) {
    if (rawCp.abs() >= 9000) return rawCp;
    final sign = rawCp >= 0 ? 1 : -1;
    final a = rawCp.abs().toDouble();
    final scaled = a * 0.82 / (1.0 + a / 2400.0);
    return (sign * scaled).round();
  }

  /// Rating-aware piecewise expected-points curve (0..100%) from Flopper1-1/chess-analyzer.
  static double _expectedPointsPct(int cp, {double elo = 1800.0}) {
    if (cp.abs() >= 9000) return cp > 0 ? 100.0 : 0.0;
    final eloC = elo.clamp(1000.0, 3000.0);
    final eloScale = 1.0 + 0.000548 * (eloC - 2000.0);
    final x = cp.abs().toDouble();
    double fx;
    if (x <= 80.0) {
      fx = 0.0054375 * x;
    } else if (x <= 200.0) {
      fx = 0.435 + 0.0085 * (x - 80.0);
    } else if (x <= 500.0) {
      fx = 1.455 + (1.78 / 300.0) * (x - 200.0);
    } else {
      fx = 3.235 + 0.0099 * (x - 500.0);
    }
    final signed = cp >= 0 ? (eloScale * fx) : -(eloScale * fx);
    final z = signed.clamp(-40.0, 40.0);
    return 100.0 / (1.0 + math.exp(-z));
  }

  /// Empirically trained expected-points loss (%) -> raw accuracy score (Flopper1-1/chess-analyzer).
  static double _rawMoveAccuracy(
    double lossPct, {
    double? epBefore,
    double? epAfter,
    bool isBook = false,
  }) {
    if (isBook) return 100.0;
    const anchors = <(double, double)>[
      (0.0, 100.0),
      (2.0, 78.0),
      (5.0, 73.2),
      (10.0, 30.0),
      (15.0, 7.2),
      (20.0, -15.8),
      (30.0, -43.5),
      (45.0, -78.0),
      (100.0, -165.0),
    ];
    final loss = lossPct.clamp(0.0, 100.0);
    double score = anchors.last.$2;
    for (int i = 0; i < anchors.length - 1; i++) {
      final (x0, y0) = anchors[i];
      final (x1, y1) = anchors[i + 1];
      if (loss <= x1) {
        final t = (loss - x0) / math.max(1e-9, x1 - x0);
        score = y0 + (y1 - y0) * t;
        break;
      }
    }
    final alreadyWon = (epAfter != null && epAfter >= 95.0) ||
        (epBefore != null && epBefore >= 95.0 && epAfter != null && epAfter >= 85.0);
    if (alreadyWon) {
      score = math.max(55.0, score);
    }
    return score;
  }

  static double _gameAccuracyDouble(List<double> rawMoveScores) {
    if (rawMoveScores.isEmpty) return 100.0;
    final avg = rawMoveScores.reduce((a, b) => a + b) / rawMoveScores.length;
    return avg.clamp(5.0, 100.0);
  }

  static int _estimatedElo(double accuracy) {
    const anchors = <(double, double)>[
      (0, 100),
      (40, 250),
      (50, 400),
      (60, 550),
      (68, 700),
      (75, 1050),
      (80, 1300),
      (85, 1600),
      (90, 1950),
      (93, 2200),
      (95, 2400),
      (97, 2625),
      (99, 2825),
      (100, 2950),
    ];
    final x = accuracy.clamp(0.0, 100.0);
    for (int i = 0; i < anchors.length - 1; i++) {
      final (x0, y0) = anchors[i];
      final (x1, y1) = anchors[i + 1];
      if (x <= x1) {
        final t = (x - x0) / math.max(1e-9, x1 - x0);
        return (y0 + (y1 - y0) * t).round().clamp(100, 3000);
      }
    }
    return 2950;
  }

  // ---- Fallback Fast Alpha-Beta + Capture Quiescence Engine ----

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

  static int _pstBonus(Role role, Square sq, Side side) {
    final f = _fileOf(sq);
    final r = side == Side.white ? _rankOf(sq) : 7 - _rankOf(sq);
    final centerDist = (f - 3.5).abs() + (r - 3.5).abs();
    switch (role) {
      case Role.pawn:
        return r * 6 + ((f >= 2 && f <= 5 && r >= 2 && r <= 5) ? 14 : 0);
      case Role.knight:
        return (24 - centerDist * 6).round();
      case Role.bishop:
        return (16 - centerDist * 3.5).round();
      case Role.rook:
        return r == 6 ? 16 : 0;
      case Role.queen:
        return (8 - centerDist * 1.5).round();
      case Role.king:
        return (r == 0 && (f <= 2 || f >= 6)) ? 24 : 0;
    }
  }

  static int _evaluateStatic(Position pos) {
    if (pos.isCheckmate) return pos.turn == Side.white ? -30000 : 30000;
    if (pos.isStalemate || pos.isInsufficientMaterial) return 0;
    int score = 0;
    for (final sq in pos.board.occupied.squares) {
      final p = pos.board.pieceAt(sq);
      if (p == null) continue;
      final val = _roleValue(p.role) + _pstBonus(p.role, sq, p.color);
      score += p.color == Side.white ? val : -val;
    }
    if (pos.isCheck) score += pos.turn == Side.white ? -30 : 30;
    return score;
  }

  static int _materialDiff(Position pos, Side side) {
    int diff = 0;
    for (final sq in pos.board.occupied.squares) {
      final p = pos.board.pieceAt(sq);
      if (p == null) continue;
      final v = _roleValue(p.role);
      diff += p.color == side ? v : -v;
    }
    return diff;
  }

  static int _totalLegalMoves(Position pos) {
    int n = 0;
    for (final s in pos.legalMoves.values) {
      n += s.size;
    }
    return n;
  }

  static List<NormalMove> _orderedMoves(Position pos, {bool capturesOnly = false}) {
    final scored = <(NormalMove, int)>[];
    for (final entry in pos.legalMoves.entries) {
      final from = entry.key;
      final mover = pos.board.pieceAt(from);
      final isPawn = mover?.role == Role.pawn;
      for (final to in entry.value.squares) {
        final victim = pos.board.pieceAt(to);
        final isPromo = isPawn && (to.rank == Rank.eighth || to.rank == Rank.first);
        if (capturesOnly && victim == null && !isPromo) continue;
        final mv = NormalMove(
          from: from,
          to: to,
          promotion: isPromo ? Role.queen : null,
        );
        int prio = 0;
        if (victim != null) prio += 1000 + _roleValue(victim.role) * 10 - _roleValue(mover?.role ?? Role.pawn);
        if (isPromo) prio += 900;
        if (_fileOf(to) >= 2 && _fileOf(to) <= 5 && _rankOf(to) >= 2 && _rankOf(to) <= 5) prio += 18;
        scored.add((mv, prio));
      }
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    return scored.map((e) => e.$1).toList(growable: false);
  }

  static int _quiesce(Position pos, int alpha, int beta, int qDepth) {
    final standPat = pos.turn == Side.white ? _evaluateStatic(pos) : -_evaluateStatic(pos);
    if (standPat >= beta) return beta;
    if (standPat > alpha) alpha = standPat;
    if (qDepth <= 0) return alpha;
    for (final mv in _orderedMoves(pos, capturesOnly: true)) {
      if (!pos.isLegal(mv)) continue;
      final next = pos.play(mv);
      final score = -_quiesce(next, -beta, -alpha, qDepth - 1);
      if (score >= beta) return beta;
      if (score > alpha) alpha = score;
    }
    return alpha;
  }

  static int _negamax(Position pos, int depth, int alpha, int beta) {
    if (pos.isCheckmate) return -30000 + (3 - depth);
    if (pos.isStalemate || pos.isInsufficientMaterial) return 0;
    if (depth <= 0) return _quiesce(pos, alpha, beta, 2);
    int best = -40000;
    for (final mv in _orderedMoves(pos)) {
      if (!pos.isLegal(mv)) continue;
      final score = -_negamax(pos.play(mv), depth - 1, -beta, -alpha);
      if (score > best) best = score;
      if (score > alpha) alpha = score;
      if (alpha >= beta) break;
    }
    return best == -40000 ? _evaluateStatic(pos) : best;
  }

  static _EvalResult _fallbackEvalPosition(Position pos) {
    final moves = _orderedMoves(pos);
    if (moves.isEmpty) {
      final cp = pos.isCheckmate ? -10000 : 0;
      return _EvalResult(bestMove: null, bestCp: cp, mate: pos.isCheckmate ? 0 : null);
    }
    final scored = <(NormalMove, int)>[];
    for (final mv in moves) {
      if (!pos.isLegal(mv)) continue;
      final s = -_negamax(pos.play(mv), 1, -40000, 40000);
      scored.add((mv, s));
    }
    if (scored.isEmpty) return const _EvalResult(bestMove: null, bestCp: 0);
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    final best = scored.first;
    final second = scored.length > 1 ? scored[1].$2 : null;
    return _EvalResult(
      bestMove: best.$1,
      bestCp: best.$2.abs() >= 29000 ? (best.$2 > 0 ? 10000 : -10000) : best.$2,
      secondCp: second == null ? null : (second.abs() >= 29000 ? (second > 0 ? 10000 : -10000) : second),
      pv: [best.$1],
      mate: best.$2.abs() >= 29000 ? (best.$2 > 0 ? 1 : -1) : null,
    );
  }

  // ---- Real Bundled Native Stockfish NNUE MultiPV=2 Evaluator ----

  Future<_EvalResult> _searchWithStockfish({
    required Engine engine,
    required List<UCIMove> uciMoves,
    required SearchLimit limit,
    required Duration timeout,
    required int multiPv,
    required Object gameToken,
  }) async {
    UciInfo? pv1;
    UciInfo? pv2;
    final req = SearchRequest(
      initialPosition: Chess.initial,
      moves: IList(uciMoves),
      variant: Variant.standard,
      limit: limit,
      multiPv: multiPv,
      game: gameToken,
    );
    final search = engine.search(req);
    final sub = search.infos.listen((info) {
      if (info.multiPv == 1 && !info.isLowerBound && !info.isUpperBound) {
        if (pv1 == null || info.depth >= pv1!.depth) pv1 = info;
      } else if (info.multiPv == 2) {
        if (pv2 == null || info.depth >= pv2!.depth) pv2 = info;
      }
    });
    final bestUci = await search.bestMove.timeout(
      timeout,
      onTimeout: () {
        search.stop();
        return null;
      },
    );
    await sub.cancel();

    int scoreFromInfo(UciInfo? info) {
      if (info == null) return 0;
      if (info.mate != null) {
        final m = info.mate!;
        final dist = m.abs().clamp(0, 99);
        return m > 0 ? (10000 - dist * 10) : (-10000 + dist * 10);
      }
      return _calibrateCp(info.cp ?? 0);
    }

    NormalMove? parseUci(String? raw) {
      if (raw == null || raw.isEmpty) return null;
      final parsed = Move.parse(raw);
      return parsed is NormalMove ? parsed : null;
    }

    final pvMoves = <NormalMove>[];
    if (pv1 != null) {
      for (final u in pv1!.pv.take(7)) {
        final m = parseUci(u);
        if (m != null) pvMoves.add(m);
      }
    }
    final bestMv = (pvMoves.isNotEmpty ? pvMoves.first : null) ?? parseUci(bestUci);
    final secondMv = pv2 != null && pv2!.pv.isNotEmpty ? parseUci(pv2!.pv.first) : null;
    return _EvalResult(
      bestMove: bestMv,
      secondMove: secondMv,
      bestCp: scoreFromInfo(pv1),
      secondCp: pv2 != null ? scoreFromInfo(pv2) : null,
      pv: pvMoves,
      mate: pv1?.mate,
    );
  }

  /// Exact Flopper1-1/chess-analyzer `classify_modern` ported to Dart (including `Forced`).
  static ReviewMoveType _classifyModern({
    required double loss,
    required bool isBest,
    required double playedWpAfter,
    required double bestWp,
    required double? secondWp,
    required bool sacrifice,
    required double wpBefore,
    required bool underpromoBrilliant,
    required bool isBook,
    required bool isForced,
    required int? cpBefore,
    required int? cpAfter,
    required int? bestCp,
    required int? secondCp,
    required bool isRecapture,
    required bool inCheck,
    required bool givesCheck,
    required bool isEndgame,
    required bool isCapture,
    required bool isCheckmate,
    required bool isTricky,
    required int matDiffBefore,
    required bool prevCritical,
  }) {
    if (isBook) return ReviewMoveType.book;
    if (isForced) return ReviewMoveType.forced;

    double effLoss = math.max(0.0, loss);
    const double excThresh = 2.0;
    const double inaccThresh = 5.0;
    const double mistThresh = 10.0;
    const double blunThresh = 20.0;

    // 1. Brilliant (!!): Sound Piece/Exchange Sacrifice or Tactical Underpromotion
    if ((sacrifice || underpromoBrilliant) && effLoss <= 2.5) {
      final notWorseAfter = playedWpAfter >= 46.5 && (cpAfter == null || cpAfter >= -35);
      final onlyWinningTry = secondWp != null && (bestWp - secondWp) >= 15.0 && secondWp < 65.0;
      final bestClearSac = isBest &&
          matDiffBefore < 500 &&
          secondCp != null &&
          bestCp != null &&
          (bestCp - secondCp) >= 40;
      final notOverwhelming = ((wpBefore < 90.0 || bestClearSac) && (cpBefore == null || cpBefore < 600)) ||
          onlyWinningTry;
      final isCritical = wpBefore < 75.0 ||
          (cpBefore != null && cpBefore < 250) ||
          secondWp == null ||
          secondWp < 82.0 ||
          (bestWp - secondWp) >= 5.0 ||
          bestClearSac;
      if (notWorseAfter && notOverwhelming && isCritical) {
        return ReviewMoveType.brilliant;
      }
    }

    // 2. Already-decided winning position protection
    final missedForcedMate = bestCp != null && bestCp >= 9000 && (cpAfter == null || cpAfter < 650);
    if (!missedForcedMate &&
        playedWpAfter >= 82.0 &&
        bestWp >= 86.0 &&
        (cpAfter == null || cpAfter >= 400) &&
        effLoss < 12.0) {
      effLoss = math.min(effLoss, 3.5);
    }

    // 3. Allowing forced checkmate from playable position
    if (cpAfter != null && cpAfter <= -9000 && bestWp >= 22.0 && (bestCp == null || bestCp > -8000)) {
      return ReviewMoveType.blunder;
    }

    // 4. Miss
    if (missedForcedMate && effLoss >= 3.5 && playedWpAfter >= 42.0) {
      return ReviewMoveType.miss;
    }
    final oppGift = (bestWp - wpBefore) >= 12.0 && bestWp >= 72.0 && (bestCp == null || bestCp >= 175);
    if (oppGift && effLoss >= 10.0 && (playedWpAfter >= wpBefore - 8.0 || playedWpAfter >= 32.0)) {
      return ReviewMoveType.miss;
    }
    if (effLoss > 8.0 &&
        effLoss <= 22.0 &&
        playedWpAfter >= 30.0 &&
        playedWpAfter < 60.0 &&
        bestWp >= 72.0 &&
        (bestCp == null || bestCp >= 175)) {
      return ReviewMoveType.miss;
    }

    // 5. Blunder vs Mistake boundary
    if (effLoss > blunThresh) {
      final stillAheadMid = playedWpAfter >= 50.8 && (cpAfter == null || cpAfter >= 10) && !isEndgame && effLoss <= blunThresh + 8.0;
      final alreadyWorseEvasion = inCheck && bestWp < 43.0 && effLoss <= blunThresh + 6.0;
      final moderateConcession = effLoss <= blunThresh + 2.8 && playedWpAfter >= 20.0 && !sacrifice;
      if (stillAheadMid || alreadyWorseEvasion || moderateConcession) {
        return ReviewMoveType.mistake;
      }
      return ReviewMoveType.blunder;
    }

    // 6. Tricky (!?)
    final trickyMaxLoss = playedWpAfter >= 22.0 ? 11.0 : 9.0;
    if (isTricky &&
        !isBest &&
        !isRecapture &&
        effLoss >= 1.2 &&
        effLoss <= trickyMaxLoss &&
        playedWpAfter >= 20.0 &&
        playedWpAfter <= 84.0) {
      return ReviewMoveType.tricky;
    }

    if (effLoss > mistThresh) return ReviewMoveType.mistake;

    // 7. Inaccuracy
    final oppMistakeCheck = (bestWp - wpBefore) >= 7.0 && givesCheck && effLoss >= 1.45;
    if (effLoss > inaccThresh || oppMistakeCheck) return ReviewMoveType.inaccuracy;

    // 8. Great Move (!)
    if (isBest && !isRecapture && !isCheckmate && (bestCp == null || bestCp < 9000)) {
      final onlyDrawingHold = playedWpAfter >= 38.0 &&
          playedWpAfter < 52.0 &&
          wpBefore <= 46.0 &&
          secondWp != null &&
          secondWp <= 22.0 &&
          (bestWp - secondWp) >= 16.0;
      if (onlyDrawingHold) return ReviewMoveType.great;

      final onlyWinningMove = playedWpAfter >= 75.0 &&
          secondWp != null &&
          secondWp < 55.0 &&
          (bestWp - secondWp) >= 20.0;
      if (onlyWinningMove) return ReviewMoveType.great;

      if (playedWpAfter >= 45.5 && playedWpAfter < 99.0 && secondWp != null) {
        final onlyGoodMove = (bestWp - secondWp) >= 15.0 && bestWp <= 95.0 && wpBefore < 88.0;
        final sharpConversion = (bestWp - secondWp) >= 11.5 && secondWp < 56.0 && bestWp >= 50.0 && bestWp <= 92.0 && wpBefore < 76.0;
        if (onlyGoodMove || sharpConversion) return ReviewMoveType.great;
        if (wpBefore < 62.0 && secondWp < 62.0) {
          final punishedError = (bestWp - wpBefore) >= 11.0 && (bestWp - secondWp) >= 3.0;
          final savedLost = wpBefore < 32.0 && (bestWp - wpBefore) >= 20.0 && playedWpAfter >= 48.0;
          final escapedDanger = wpBefore < 44.0 && playedWpAfter >= 51.0 && (bestWp - secondWp) >= 3.0;
          final criticalFollowup = prevCritical && !isCapture && (bestCp == null || bestCp >= 0) && (bestWp - secondWp) >= 3.0 && secondWp < 47.5;
          if (punishedError || savedLost || escapedDanger || criticalFollowup) {
            return ReviewMoveType.great;
          }
        }
      }
    }

    // 9. Best / Excellent / Good
    if (isBest) return ReviewMoveType.best;
    if (effLoss <= excThresh) return ReviewMoveType.excellent;
    return ReviewMoveType.good;
  }

  // ---- Tactical Geometry Helpers ----

  static bool _isBrilliantUnderpromotion(Position before, NormalMove move) {
    if (move.promotion == null || move.promotion == Role.queen) return false;
    final after = before.play(move);
    final qMove = NormalMove(from: move.from, to: move.to, promotion: Role.queen);
    if (before.isLegal(qMove)) {
      final bQueen = before.play(qMove);
      if (bQueen.isStalemate || bQueen.isInsufficientMaterial) return true;
      if (move.promotion == Role.knight && after.isCheckmate && !bQueen.isCheckmate) return true;
      if (move.promotion == Role.knight && after.isCheck && !bQueen.isCheck) return true;
    }
    return false;
  }

  static int _forkTargetCount(Position after, Square fromSq) {
    final attacker = after.board.pieceAt(fromSq);
    if (attacker == null) return 0;
    final ownVal = _roleValue(attacker.role);
    int hits = 0;
    for (final sq in attacks(attacker, fromSq, after.board.occupied).squares) {
      final t = after.board.pieceAt(sq);
      if (t == null || t.color == attacker.color) continue;
      final defended = after.board.attacksTo(sq, t.color).squares.isNotEmpty;
      if (t.role == Role.king || (t.role != Role.pawn && (_roleValue(t.role) > ownVal || !defended))) {
        hits++;
      }
    }
    return hits;
  }

  static bool _createsTacticalThreat(Position before, Position after, NormalMove move) {
    if (after.isCheck) return true;
    final piece = after.board.pieceAt(move.to);
    if (piece == null) return false;
    final opp = before.turn.opposite;
    for (final sq in attacks(piece, move.to, after.board.occupied).squares) {
      final target = after.board.pieceAt(sq);
      if (target != null && target.color == opp && target.role != Role.pawn) {
        final defended = after.board.attacksTo(sq, opp).squares.isNotEmpty;
        if (!defended || _roleValue(target.role) > _roleValue(piece.role)) {
          return true;
        }
      }
    }
    return false;
  }

  static String _trickyArchetype(Position before, Position after, NormalMove move) {
    final mover = before.board.pieceAt(move.from);
    if (mover == null) return '';
    if (after.isStalemate || after.isInsufficientMaterial) return '';
    final isCastling = mover.role == Role.king && (_fileOf(move.from) - _fileOf(move.to)).abs() >= 2;
    if (mover.role == Role.king && !isCastling && !after.isCheck) return '';
    final victim = before.board.pieceAt(move.to);
    final opp = before.turn.opposite;
    final enemyRecaptures = after.board.attacksTo(move.to, opp).squares.isNotEmpty;
    if (enemyRecaptures && victim != null && !after.isCheck) return '';
    if (after.isCheckmate || after.isCheck) return 'mate_threat';
    if (_forkTargetCount(after, move.to) >= 2) return 'fork';
    final isSac = mover.role != Role.pawn &&
        (victim == null || _roleValue(victim.role) + 120 < _roleValue(mover.role)) &&
        enemyRecaptures;
    if (isSac) return 'sacrifice';
    if (_createsTacticalThreat(before, after, move)) return 'trap';
    return '';
  }

  static (String, String) _principleForPly({
    required Position before,
    required Position after,
    required NormalMove move,
    required ReviewMoveType type,
    required int plyIndex,
    required int dropCp,
  }) {
    final mover = before.board.pieceAt(move.from);
    final victim = before.board.pieceAt(move.to);
    final opp = before.turn.opposite;
    final attacked = after.board.attacksTo(move.to, opp).squares.isNotEmpty;
    final defended = after.board.attacksTo(move.to, before.turn).squares.isNotEmpty;
    final pieceCount = before.board.occupied.squares.length;
    if (dropCp >= 9000 || (type == ReviewMoveType.blunder && after.isCheckmate)) {
      return ('King safety', 'Check every opponent forcing move before letting go of a piece.');
    }
    if (type == ReviewMoveType.forced) {
      return ('Only legal move', 'The position gave you no other legal reply.');
    }
    if (type == ReviewMoveType.blunder || type == ReviewMoveType.mistake) {
      if (attacked && !defended && mover != null && mover.role != Role.pawn) {
        return ('Free pieces', 'Before moving, check if any piece is left undefended.');
      }
      if (victim != null) {
        return ('Count attackers', 'Count attackers versus defenders before trading.');
      }
      if (plyIndex < 16) {
        return ('Opening principles', 'Develop knights and bishops, control the center, castle early.');
      }
      if (pieceCount <= 12) {
        return ('Endgame technique', 'Activate your king and push passed pawns.');
      }
      return ('Spot threats', 'After every opponent move, ask what it threatens.');
    }
    if (type == ReviewMoveType.miss) {
      return ('Forcing moves', 'Scan checks, captures, and threats first every turn.');
    }
    if (type == ReviewMoveType.brilliant || type == ReviewMoveType.great) {
      return ('Tactical vision', 'Forcing sacrifices and active checks win fast.');
    }
    if (type == ReviewMoveType.tricky) {
      return ('Practical pressure', 'Posing tough threats tests your opponent\'s defense.');
    }
    if (_forkTargetCount(after, move.to) >= 2) {
      return ('Forks', 'Attacking two high-value targets at once wins material.');
    }
    if (mover?.role == Role.king && (_fileOf(move.from) - _fileOf(move.to)).abs() >= 2) {
      return ('Castle early', 'King safe behind pawns and rook enters the fight.');
    }
    if (plyIndex < 16) {
      return ('Opening principles', 'Develop harmoniously and fight for central squares.');
    }
    if (pieceCount <= 12) {
      return ('Endgame technique', 'Keep your king active and coordinate around passed pawns.');
    }
    return ('Piece activity', 'Improve your least active piece when no tactic exists.');
  }

  /// Color-coded arrows matching the uploaded Chess.com video:
  /// - Orange for attacking/tactical threat lines
  /// - Green for Best / forced suggestion arrow
  /// - Blue for alternative/developing candidate
  Set<Shape> _buildHighlights({
    required Position before,
    required Position after,
    required NormalMove move,
    required NormalMove? bestMove,
    required NormalMove? secondMove,
    required ReviewMoveType type,
  }) {
    final shapes = <Shape>{};
    if (type == ReviewMoveType.mistake ||
        type == ReviewMoveType.blunder ||
        type == ReviewMoveType.miss ||
        type == ReviewMoveType.inaccuracy ||
        type == ReviewMoveType.forced) {
      if (_showGreenArrow && bestMove != null) {
        shapes.add(Arrow(color: const Color(0xFF81B64C), orig: bestMove.from, dest: bestMove.to));
      }
      if (type == ReviewMoveType.inaccuracy && secondMove != null && secondMove != bestMove) {
        shapes.add(Arrow(color: const Color(0xFF3E92CC), orig: secondMove.from, dest: secondMove.to));
      }
      return shapes;
    }

    final piece = after.board.pieceAt(move.to);
    if (piece != null) {
      final opp = before.turn.opposite;
      int orangeCount = 0;
      for (final sq in attacks(piece, move.to, after.board.occupied).squares) {
        final t = after.board.pieceAt(sq);
        if (t != null && t.color == opp && (t.role == Role.king || t.role == Role.queen || t.role == Role.rook)) {
          if (orangeCount < 2) {
            shapes.add(Arrow(color: const Color(0xFFF5A623), orig: move.to, dest: sq));
            orangeCount++;
          }
        }
      }
    }
    return shapes;
  }

  String _friendlyExplanation({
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
    final opp = before.turn.opposite;
    final isAttacked = after.board.attacksTo(move.to, opp).squares.isNotEmpty;
    final isDefended = after.board.attacksTo(move.to, before.turn).squares.isNotEmpty;
    if (after.isCheckmate) return 'Checkmate! $san finishes the game immediately.';
    if (type == ReviewMoveType.forced) return 'There was only one legal move here — $san is forced.';
    if (type == ReviewMoveType.book) return '$san follows solid opening theory and keeps your position harmonious.';
    if (type == ReviewMoveType.brilliant) {
      return victim != null
          ? 'Brilliant sacrifice! $san breaks open the position and leaves Black scrambling.'
          : 'Brilliant! $san offers material for a decisive attack or forced win.';
    }
    if (type == ReviewMoveType.great) {
      return 'Great find! $san was the only critical move keeping full control.';
    }
    if (type == ReviewMoveType.tricky) {
      return 'Tricky move! $san sets a sharp threat that is tough to handle over the board.';
    }
    if (type == ReviewMoveType.miss) {
      return 'Missed opportunity! Tap Show or follow the green arrow (${bestSan ?? "stronger line"}).';
    }
    if (type == ReviewMoveType.blunder || type == ReviewMoveType.mistake) {
      if (isAttacked && !isDefended && mover != null && mover.role != Role.pawn) {
        return '$san leaves your ${_roleName(mover.role)} hanging on ${move.to.name}. ${bestSan != null ? "Best was $bestSan." : ""}';
      }
      final pawns = (dropCp / 100.0).toStringAsFixed(1);
      return '$san drops about $pawns pawns. ${bestSan != null ? "$bestSan was much stronger." : "Look for active defense."}';
    }
    if (type == ReviewMoveType.inaccuracy) {
      return '$san is playable, though ${bestSan ?? "another square"} kept tighter control.';
    }
    if (mover?.role == Role.king && (_fileOf(move.from) - _fileOf(move.to)).abs() >= 2) {
      return 'Smart castling — king tucked away and rook ready to join.';
    }
    if (after.isCheck) return '$san delivers check and keeps the initiative.';
    if (victim != null) return '$san captures the ${_roleName(victim.role)} on ${move.to.name}.';
    return '$san keeps your pieces coordinated and controls key squares.';
  }

  List<String> _pvToSan(Position start, List<NormalMove> pv) {
    final out = <String>[];
    Position p = start;
    for (final mv in pv) {
      if (!p.isLegal(mv)) break;
      final res = p.makeSan(mv);
      out.add(res.$2);
      p = res.$1;
    }
    return out;
  }

  // ---- Main Fast Single-Pass Stockfish Review Pipeline ----

  Future<void> _runFastStockfishReview() async {
    final openingService = ref.read(openingServiceProvider);
    final total = math.min(widget.sanMoves.length, 90);

    // Pre-parse all moves cleanly so we can run 1 Stockfish search per ply!
    final beforePositions = <Position>[];
    final afterPositions = <Position>[];
    final parsedMoves = <NormalMove>[];
    final sans = <String>[];
    final uciHistory = <UCIMove>[];
    final inBookFlags = <bool>[];
    final openingLabels = <String>[];

    Position pos = Chess.initial;
    String curOpening = widget.openingName;

    bool bookActive = _useBook;
    for (int i = 0; i < total; i++) {
      final parsed = pos.parseSan(widget.sanMoves[i]);
      if (parsed is! NormalMove || !pos.isLegal(parsed)) break;
      final played = pos.makeSan(parsed);
      final after = played.$1;
      bool inBook = false;
      if (bookActive && i < 24) {
        try {
          final hit = await openingService.fetchFromFen(after.fen);
          if (hit != null) {
            inBook = true;
            curOpening = '${hit.eco} · ${hit.name}';
          } else {
            // Exact Flopper1-1/chess-analyzer rule: once you leave book, book stays OFF.
            bookActive = false;
          }
        } catch (_) {
          bookActive = false;
        }
      }
      beforePositions.add(pos);
      afterPositions.add(after);
      parsedMoves.add(parsed);
      sans.add(played.$2);
      uciHistory.add(parsed.uci);
      inBookFlags.add(inBook);
      openingLabels.add(curOpening);
      pos = after;
    }

    final n = parsedMoves.length;
    if (n == 0) {
      if (!mounted) return;
      setState(() {
        _analyzing = false;
        _showSummary = true;
      });
      return;
    }

    // Attempt to acquire bundled native Stockfish NNUE (or user's downloaded latest NNUE).
    Engine? sfEngine;
    ProviderSubscription<AsyncValue<Engine>>? engineSub;
    if (_enginePref != 'fast_local') {
      try {
        EngineSpec spec = const StockfishSpec.light();
        if (_enginePref == 'auto' || _enginePref == 'sf_latest') {
          try {
            final nnueSvc = ref.read(stockfishNnueServiceProvider);
            if (await nnueSvc.checkNNUEFile()) {
              spec = StockfishSpec.latest(nnuePath: nnueSvc.nnueFile.path);
            }
          } catch (_) {}
        }
        engineSub = ref.listenManual(engineProvider(spec), (_, _) {});
        sfEngine = await ref.read(engineProvider(spec).future).timeout(const Duration(seconds: 6));
        _usedStockfish = !sfEngine.isDead;
        if (mounted) {
          final name = spec is StockfishSpec && spec.nnuePath != null
              ? 'Stockfish NNUE'
              : 'Stockfish Light';
          final depthTag = _depthMode == 'depth' ? 'D$_fixedDepth' : _depthMode.toUpperCase();
          setState(() => _engineLabel = '$name · $depthTag · ${_multiPv}PV');
        }
      } catch (_) {
        sfEngine = null;
        _usedStockfish = false;
        if (mounted) setState(() => _engineLabel = 'Fast Local Engine');
      }
    } else {
      _usedStockfish = false;
      if (mounted) setState(() => _engineLabel = 'Fast Local Engine');
    }

    final gameToken = Object();
    final int movetimeMs = switch (_depthMode) {
      'fast' => 60,
      'balanced' => 140,
      'deep' => 300,
      'ultra' => 550,
      _ => 220,
    };
    final SearchLimit searchLimit = _depthMode == 'depth'
        ? SearchLimit.depth(_fixedDepth)
        : SearchLimit.movetime(Duration(milliseconds: movetimeMs));
    final Duration searchTimeout = _depthMode == 'depth'
        ? const Duration(milliseconds: 2800)
        : Duration(milliseconds: movetimeMs + 1000);

    // Single pass: evaluate position before ply i (0..n), skipping book & forced single-legal positions!
    final evals = List<_EvalResult?>.filled(n + 1, null);
    try {
      for (int i = 0; i < n; i++) {
        if (!mounted) return;
        final legalCount = _totalLegalMoves(beforePositions[i]);
        final skipSearch = inBookFlags[i] || legalCount <= 1;
        if (!skipSearch) {
          if (sfEngine != null && !sfEngine.isDead) {
            evals[i] = await _searchWithStockfish(
              engine: sfEngine,
              uciMoves: i == 0 ? const [] : uciHistory.sublist(0, i),
              limit: searchLimit,
              timeout: searchTimeout,
              multiPv: _multiPv,
              gameToken: gameToken,
            );
          } else {
            evals[i] = _fallbackEvalPosition(beforePositions[i]);
          }
        } else {
          // Still seed book/forced with fast static eval so Eval Graph is smooth.
          final st = beforePositions[i].turn == Side.white
              ? _evaluateStatic(beforePositions[i])
              : -_evaluateStatic(beforePositions[i]);
          evals[i] = _EvalResult(
            bestMove: parsedMoves[i],
            bestCp: st,
            pv: [parsedMoves[i]],
          );
        }
        if (i % 2 == 0 || i == n - 1) {
          if (!mounted) return;
          setState(() => _progress = (i + 1) / (n + 1));
          await Future<void>.delayed(Duration.zero);
        }
      }

      // Final position evaluation
      if (mounted) {
        final finalPos = afterPositions.last;
        if (finalPos.isCheckmate) {
          evals[n] = const _EvalResult(bestMove: null, bestCp: -10000, mate: 0);
        } else if (finalPos.isStalemate || finalPos.isInsufficientMaterial) {
          evals[n] = const _EvalResult(bestMove: null, bestCp: 0);
        } else if (sfEngine != null && !sfEngine.isDead) {
          evals[n] = await _searchWithStockfish(
            engine: sfEngine,
            uciMoves: uciHistory,
            limit: searchLimit,
            timeout: searchTimeout,
            multiPv: _multiPv,
            gameToken: gameToken,
          );
        } else {
          evals[n] = _fallbackEvalPosition(finalPos);
        }
      }
    } finally {
      try {
        sfEngine?.stop();
      } catch (_) {}
      engineSub?.close();
    }

    if (!mounted) return;

    // Build classified _ReviewPly list using single-pass reused evals
    final result = <_ReviewPly>[];
    final whiteMoveScores = <double>[];
    final blackMoveScores = <double>[];
    final wOpen = <double>[], wMid = <double>[], wEnd = <double>[];
    final bOpen = <double>[], bMid = <double>[], bEnd = <double>[];
    bool prevCritical = false;
    Square? prevCaptureSq;

    for (int i = 0; i < n; i++) {
      final before = beforePositions[i];
      final after = afterPositions[i];
      final mv = parsedMoves[i];
      final san = sans[i];
      final inBook = inBookFlags[i];
      final legalCount = _totalLegalMoves(before);
      final isForced = !inBook && legalCount == 1;

      final eBefore = evals[i] ?? const _EvalResult(bestMove: null, bestCp: 0);
      final eAfterOpp = evals[i + 1] ?? const _EvalResult(bestMove: null, bestCp: 0);

      final bestCp = eBefore.bestCp;
      final secondCp = eBefore.secondCp;
      final playedCp = after.isCheckmate ? 10000 : -eAfterOpp.bestCp;
      final mateForMover = after.isCheckmate ? 0 : (eAfterOpp.mate != null ? -eAfterOpp.mate! : null);

      final wpBeforePrev = i > 0 && evals[i - 1] != null
          ? _expectedPointsPct(-(evals[i - 1]!.bestCp))
          : _expectedPointsPct(bestCp);
      final bestWp = _expectedPointsPct(bestCp);
      final playedWpAfter = _expectedPointsPct(playedCp);
      final secondWp = secondCp != null ? _expectedPointsPct(secondCp) : null;
      final loss = inBook || isForced ? 0.0 : math.max(0.0, bestWp - playedWpAfter);
      final dropCp = inBook || isForced ? 0 : math.max(0, bestCp - playedCp);

      final isBest = (eBefore.bestMove != null &&
              eBefore.bestMove!.from == mv.from &&
              eBefore.bestMove!.to == mv.to &&
              eBefore.bestMove!.promotion == mv.promotion) ||
          after.isCheckmate ||
          (loss <= 0.15 && !inBook);

      final mover = before.board.pieceAt(mv.from);
      final victim = before.board.pieceAt(mv.to);
      final isCapture = victim != null;
      final isRecapture = isCapture && prevCaptureSq == mv.to;
      final isSac = mover != null &&
          mover.role != Role.pawn &&
          (victim == null || _roleValue(victim.role) + 120 < _roleValue(mover.role)) &&
          after.board.attacksTo(mv.to, before.turn.opposite).squares.isNotEmpty;
      final trickyTag = (!inBook && !isForced && !isBest) ? _trickyArchetype(before, after, mv) : '';
      final isEndgame = before.board.occupied.squares.length <= 12 || i >= 52;
      final isOpening = i < 16 && !isEndgame;

      final type = _classifyModern(
        loss: loss,
        isBest: isBest,
        playedWpAfter: playedWpAfter,
        bestWp: bestWp,
        secondWp: secondWp,
        sacrifice: isSac,
        wpBefore: wpBeforePrev,
        underpromoBrilliant: _isBrilliantUnderpromotion(before, mv),
        isBook: inBook,
        isForced: isForced,
        cpBefore: i > 0 ? -(evals[i - 1]?.bestCp ?? 0) : 0,
        cpAfter: playedCp,
        bestCp: bestCp,
        secondCp: secondCp,
        isRecapture: isRecapture,
        inCheck: before.isCheck,
        givesCheck: after.isCheck,
        isEndgame: isEndgame,
        isCapture: isCapture,
        isCheckmate: after.isCheckmate,
        isTricky: trickyTag.isNotEmpty,
        matDiffBefore: _materialDiff(before, before.turn),
        prevCritical: prevCritical,
      );

      final bestMv = inBook ? null : eBefore.bestMove;
      final bestSan = (bestMv != null && before.isLegal(bestMv)) ? before.makeSan(bestMv).$2 : null;
      final pvMoves = eBefore.pv.isNotEmpty ? eBefore.pv : (bestMv != null ? [bestMv] : <NormalMove>[]);
      final pvSan = _pvToSan(before, pvMoves);
      final evalWhite = before.turn == Side.white ? playedCp : -playedCp;
      final mateWhite = mateForMover == null
          ? null
          : (before.turn == Side.white ? mateForMover : -mateForMover);

      final highlights = _buildHighlights(
        before: before,
        after: after,
        move: mv,
        bestMove: bestMv,
        secondMove: eBefore.secondMove,
        type: type,
      );
      final explanation = _friendlyExplanation(
        before: before,
        after: after,
        move: mv,
        san: san,
        type: type,
        bestSan: bestSan,
        dropCp: dropCp,
      );

      final mvAcc = _rawMoveAccuracy(
        loss,
        epBefore: bestWp,
        epAfter: playedWpAfter,
        isBook: inBook || isForced,
      );
      if (!isForced) {
        if (before.turn == Side.white) {
          whiteMoveScores.add(mvAcc);
        if (isOpening) {
          wOpen.add(mvAcc);
        } else if (isEndgame) {
          wEnd.add(mvAcc);
        } else {
          wMid.add(mvAcc);
        }
      } else {
        blackMoveScores.add(mvAcc);
        if (isOpening) {
          bOpen.add(mvAcc);
        } else if (isEndgame) {
          bEnd.add(mvAcc);
        } else {
          bMid.add(mvAcc);
        }
      }
      }

      final principlePair = _principleForPly(
        before: before,
        after: after,
        move: mv,
        type: type,
        plyIndex: i,
        dropCp: dropCp,
      );

      result.add(
        _ReviewPly(
          plyIndex: i,
          before: before,
          after: after,
          move: mv,
          san: san,
          type: type,
          evalWhiteCp: evalWhite,
          mateWhite: mateWhite,
          bestMove: bestMv,
          bestSan: bestSan,
          secondMove: eBefore.secondMove,
          pvMoves: pvMoves,
          pvSan: pvSan,
          dropCp: dropCp,
          openingLabel: openingLabels[i],
          explanation: explanation,
          highlights: highlights,
          moveAcc: mvAcc,
          principle: principlePair.$1,
          principleLesson: principlePair.$2,
          trickyTag: trickyTag,
        ),
      );

      prevCritical = type == ReviewMoveType.great ||
          type == ReviewMoveType.brilliant ||
          type == ReviewMoveType.mistake ||
          type == ReviewMoveType.blunder;
      prevCaptureSq = isCapture ? mv.to : null;
    }

    if (!mounted) return;
    final wAcc = _gameAccuracyDouble(whiteMoveScores);
    final bAcc = _gameAccuracyDouble(blackMoveScores);
    setState(() {
      _plies = result;
      _analyzing = false;
      _progress = 1.0;
      _showSummary = true;
      _cursor = result.isEmpty ? -1 : 0;
      _whiteAccuracy = wAcc;
      _blackAccuracy = bAcc;
      _whiteElo = _estimatedElo(wAcc);
      _blackElo = _estimatedElo(bAcc);
      _wOpenAcc = _gameAccuracyDouble(wOpen).round();
      _wMidAcc = _gameAccuracyDouble(wMid).round();
      _wEndAcc = _gameAccuracyDouble(wEnd).round();
      _bOpenAcc = _gameAccuracyDouble(bOpen).round();
      _bMidAcc = _gameAccuracyDouble(bMid).round();
      _bEndAcc = _gameAccuracyDouble(bEnd).round();
      _mistakesSaved = false;
    });
    _syncBoard(playSound: false);
    if (_voiceOn && result.isNotEmpty) {
      VoiceCoach.speak(_summaryCoachLine(), force: false, interrupt: true);
    }
  }

  String _summaryCoachLine() {
    final userBril = _countType(widget.userSide, ReviewMoveType.brilliant);
    final userGreat = _countType(widget.userSide, ReviewMoveType.great);
    final userBlun = _countType(widget.userSide, ReviewMoveType.blunder);
    if (userBril > 0) {
      return 'Amazing! You found $userBril brilliant move${userBril == 1 ? "" : "s"} in this game. Let\'s review the key moments.';
    }
    if (userGreat > 0 && userBlun == 0) {
      return 'Strong game! You played cleanly with $userGreat great move${userGreat == 1 ? "" : "s"}. Tap Start Review to inspect every turn.';
    }
    if (userBlun > 0) {
      return 'Nice fight! I spotted $userBlun key blunder${userBlun == 1 ? "" : "s"} we can turn into wins. Let\'s step through them.';
    }
    return 'Solid game! Tap Start Review to walk through every move with Stockfish analysis.';
  }

  // ---- Navigation, Show Line (PV Playback), Retry & Animations ----

  _ReviewPly? get _activePly => (_cursor >= 0 && _cursor < _plies.length) ? _plies[_cursor] : null;
  Position get _activePos {
    if (_showingLine && _showStep >= 0 && _showStep < _showPositions.length) {
      return _showPositions[_showStep];
    }
    return _activePly?.after ?? Chess.initial;
  }

  void _syncBoard({bool playSound = true}) {
    final prefs = ref.read(boardPreferencesProvider);
    final ply = _activePly;
    final side = _retryMode && ply != null
        ? (ply.before.turn == Side.white ? PlayerSide.white : PlayerSide.black)
        : PlayerSide.none;
    final pos = _retryMode && ply != null ? ply.before : _activePos;
    final last = _retryMode
        ? null
        : (_showingLine && _showStep > 0 && _showStep - 1 < _showMoves.length
            ? _showMoves[_showStep - 1]
            : ply?.move);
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
    if (playSound && ply != null && !_retryMode && !_showingLine) {
      ref.read(moveFeedbackServiceProvider).replayedMove(SanMove(ply.san, ply.move));
    }
    if (mounted) setState(() {});
  }

  void _stopShowLine({bool sync = true}) {
    _showTimer?.cancel();
    if (!_showingLine) return;
    setState(() {
      _showingLine = false;
      _showStep = 0;
      _showPositions = const [];
      _showMoves = const [];
      _showSans = const [];
    });
    if (sync) _syncBoard(playSound: false);
  }

  void _startShowLine() {
    final ply = _activePly;
    if (ply == null) return;
    final moves = ply.pvMoves.isNotEmpty
        ? ply.pvMoves
        : (ply.bestMove != null ? [ply.bestMove!] : <NormalMove>[]);
    if (moves.isEmpty) return;

    final positions = <Position>[ply.before];
    final validMoves = <NormalMove>[];
    final validSans = <String>[];
    Position cur = ply.before;
    for (final m in moves.take(6)) {
      if (!cur.isLegal(m)) break;
      final res = cur.makeSan(m);
      validMoves.add(m);
      validSans.add(res.$2);
      positions.add(res.$1);
      cur = res.$1;
    }
    if (validMoves.isEmpty) return;

    setState(() {
      _retryMode = false;
      _retryFeedback = '';
      _showingLine = true;
      _showStep = 0;
      _showPositions = positions;
      _showMoves = validMoves;
      _showSans = validSans;
    });
    _syncBoard(playSound: false);

    _showTimer?.cancel();
    _showTimer = Timer.periodic(const Duration(milliseconds: 950), (t) {
      if (!mounted || !_showingLine) {
        t.cancel();
        return;
      }
      if (_showStep >= _showMoves.length) {
        t.cancel();
        return;
      }
      setState(() => _showStep += 1);
      final mv = _showMoves[_showStep - 1];
      ref.read(moveFeedbackServiceProvider).replayedMove(SanMove(_showSans[_showStep - 1], mv));
      _syncBoard(playSound: false);
    });
  }

  void _startReviewFromSummary() {
    VoiceCoach.stop();
    setState(() => _showSummary = false);
    if (_plies.isNotEmpty) {
      _goTo(0, speak: _voiceOn);
    }
  }

  void _goTo(int nextCursor, {bool speak = false}) {
    _stopShowLine(sync: false);
    final clamped = nextCursor.clamp(-1, _plies.length - 1);
    setState(() {
      _cursor = clamped;
      _retryMode = false;
      _retryFeedback = '';
    });
    _syncBoard(playSound: clamped >= 0);
    _triggerBadgeAnimation();
    _scrollStripTo(clamped);
    final ply = _activePly;
    if ((speak || _voiceOn) && ply != null) {
      VoiceCoach.speak('${ply.san} ${ply.type.verdictPhrase}. ${ply.explanation}', force: true, interrupt: true);
    }
  }

  void _scrollStripTo(int plyIndex) {
    if (!_stripScroll.hasClients || plyIndex < 0) return;
    final target = (plyIndex * 74.0 - 90.0).clamp(0.0, _stripScroll.position.maxScrollExtent);
    _stripScroll.animateTo(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  void _triggerBadgeAnimation() {
    _badgeAnim.forward(from: 0);
    final ply = _activePly;
    if (ply != null && ply.type.isCelebration) {
      _pulseAnim.forward(from: 0);
    } else {
      _pulseAnim.reset();
    }
    if (ply != null && ply.type.showPillLabel) {
      _pillAnim.forward(from: 0);
    } else {
      _pillAnim.reset();
    }
  }

  void _onRetryMove(Move rawMove) {
    final ply = _activePly;
    if (!_retryMode || ply == null || rawMove is! NormalMove) return;
    NormalMove candidate = rawMove;
    if (isPromotionPawnMove(ply.before, candidate) && candidate.promotion == null) {
      candidate = NormalMove(from: rawMove.from, to: rawMove.to, promotion: Role.queen);
    }
    if (!ply.before.isLegal(candidate)) {
      _syncBoard(playSound: false);
      return;
    }
    final isBest = ply.bestMove != null &&
        candidate.from == ply.bestMove!.from &&
        candidate.to == ply.bestMove!.to &&
        candidate.promotion == ply.bestMove!.promotion;
    if (isBest) {
      ref.read(soundServiceProvider).play(Sound.confirmation);
      setState(() {
        _retryMode = false;
        _retryFeedback = 'Spot on! ${ply.bestSan ?? "That"} was the best move.';
      });
      _syncBoard(playSound: false);
      if (_voiceOn) VoiceCoach.speak(_retryFeedback, force: true, interrupt: true);
    } else {
      ref.read(soundServiceProvider).play(Sound.error);
      setState(() {
        _retryFeedback = 'Not quite — try ${ply.bestSan ?? "another move"} or tap Best.';
      });
      _syncBoard(playSound: false);
    }
  }

  (double left, double top) _squareOrigin(Square sq, double boardSize) {
    final cell = boardSize / 8.0;
    final f = _fileOf(sq);
    final r = _rankOf(sq);
    final col = _orientation == Side.white ? f : (7 - f);
    final row = _orientation == Side.white ? (7 - r) : r;
    return (col * cell, row * cell);
  }

  double _evalWhiteFrac(int cp, int? mateWhite) {
    if (mateWhite != null || cp.abs() >= 9000) return (mateWhite != null ? mateWhite > 0 : cp > 0) ? 1.0 : 0.0;
    final a = cp.abs().toDouble();
    if (a <= 15.0) return 0.5;
    double effPawns;
    if (a < 40.0) {
      final t = (a - 15.0) / 25.0;
      effPawns = (a / 100.0) * (t * t) * (cp < 0 ? -1.0 : 1.0);
    } else {
      effPawns = (cp / 100.0).clamp(-4.0, 4.0);
    }
    return (0.5 + effPawns * (0.45 / 4.0)).clamp(0.05, 0.95);
  }

  String _formatEval(int cp, int? mateWhite) {
    if (mateWhite != null) {
      if (mateWhite == 0) return widget.resultLabel;
      return mateWhite > 0 ? 'M${mateWhite.abs()}' : '-M${mateWhite.abs()}';
    }
    if (cp.abs() >= 9000) return cp > 0 ? 'M' : '-M';
    final v = cp / 100.0;
    return v >= 0 ? '+${v.toStringAsFixed(2)}' : v.toStringAsFixed(2);
  }

  int _countType(Side side, ReviewMoveType type) {
    return _plies.where((p) => p.before.turn == side && p.type == type).length;
  }

  Set<Shape> _activeShapes() {
    if (_retryMode) return const {};
    if (_showingLine) {
      if (_showStep < _showMoves.length) {
        final next = _showMoves[_showStep];
        return {
          Arrow(color: const Color(0xFFF5A623), orig: next.from, dest: next.to),
        };
      }
      return const {};
    }
    final p = _activePly;
    if (p == null) return const {};
    return _buildHighlights(
      before: p.before,
      after: p.after,
      move: p.move,
      bestMove: p.bestMove,
      secondMove: p.secondMove,
      type: p.type,
    );
  }

  void _openSkillsSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF262421),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => _SkillsBottomSheet(
        plies: _plies,
        userSide: widget.userSide,
        openAcc: widget.userSide == Side.white ? _wOpenAcc : _bOpenAcc,
        midAcc: widget.userSide == Side.white ? _wMidAcc : _bMidAcc,
        endAcc: widget.userSide == Side.white ? _wEndAcc : _bEndAcc,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PlatformScaffold(
      appBar: PlatformAppBar(
        title: Text(_showSummary ? 'Game Review' : widget.openingName, overflow: TextOverflow.ellipsis),
        actions: [
          if (!_analyzing && !_showSummary)
            IconButton(
              tooltip: 'Summary',
              icon: const Icon(Icons.assessment_outlined),
              onPressed: () {
                _stopShowLine(sync: false);
                setState(() => _showSummary = true);
              },
            ),
          IconButton(
            tooltip: _voiceOn ? 'Mute Coach Voice' : 'Enable Coach Voice',
            icon: Icon(_voiceOn ? Icons.volume_up_rounded : Icons.volume_off_rounded),
            onPressed: () {
              final next = !_voiceOn;
              setState(() => _voiceOn = next);
              VoiceCoach.setEnabled(next);
              if (!next) VoiceCoach.stop();
            },
          ),
          if (!_analyzing && !_showSummary)
            IconButton(
              tooltip: _showGreenArrow ? 'Hide Best Arrow' : 'Show Best Arrow',
              icon: Icon(
                _showGreenArrow ? Icons.assistant_direction_rounded : Icons.assistant_direction_outlined,
                color: _showGreenArrow ? const Color(0xFF81B64C) : null,
              ),
              onPressed: () { final next = !_showGreenArrow; setState(() => _showGreenArrow = next); StudioStore.setReviewShowGreenArrow(next); },
            ),
          if (!_analyzing && !_showSummary)
            IconButton(
              tooltip: 'Flip board',
              icon: const Icon(Icons.swap_vert_rounded),
              onPressed: () => setState(() => _orientation = _orientation.opposite),
            ),
          IconButton(
            tooltip: 'Engine, Depth & Review Settings',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () async {
              final changed = await Navigator.of(context).push<bool>(
                ReviewAnalysisSettingsScreen.buildRoute(fromReview: true),
              );
              if (changed == true && mounted) {
                _stopShowLine(sync: false);
                VoiceCoach.stop();
                await _loadPrefsAndAnalyze();
              }
            },
          ),
          IconButton(
            tooltip: 'Board & Piece Style',
            icon: const Icon(Icons.palette_outlined),
            onPressed: () => Navigator.of(context).push(PieceSetScreen.buildRoute()),
          ),
        ],
      ),
      body: _analyzing
          ? _buildLoadingScreen()
          : _showSummary
              ? _buildSummaryScreen()
              : _buildMoveReviewScreen(),
    );
  }

  // ---- Screen 0: Video-Matched Loading Screen ----
  Widget _buildLoadingScreen() {
    final pct = (_progress * 100).round().clamp(0, 100);
    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _CoachBubble(
                  title: 'Coach Analysis',
                  message: _kReviewTrivia[_triviaIndex],
                  evalText: '$pct%',
                  evalPositive: true,
                ),
                const SizedBox(height: 24),
                Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    color: const Color(0xFF81B64C).withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.psychology_alt_rounded, size: 46, color: Color(0xFF81B64C)),
                ),
                const SizedBox(height: 16),
                Text(
                  _engineLabel,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 6),
                Text(
                  'Analyzing ${widget.sanMoves.length} moves · $_multiPv line${_multiPv == 1 ? '' : 's'}',
                  style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: _progress > 0 ? _progress : null,
                    minHeight: 10,
                    backgroundColor: const Color(0xFF3A3733),
                    color: const Color(0xFF81B64C),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '$pct% complete',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ---- Screen 1: Video-Matched Game Summary Report ----
  Widget _buildSummaryScreen() {
    // Exact Flopper1-1/chess-analyzer sym_order: all 12 classifications visible.

    final wWinsAcc = _whiteAccuracy >= _blackAccuracy;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
            children: [
              _CoachBubble(
                title: _usedStockfish ? 'Stockfish NNUE Review' : 'Fast Game Review',
                message: _summaryCoachLine(),
                evalText: widget.resultLabel,
                evalPositive: true,
                onSpeak: () => VoiceCoach.speak(_summaryCoachLine(), force: true, interrupt: true),
              ),
              const SizedBox(height: 12),

              // Eval Graph
              if (_plies.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF262421),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: _EvalGraph(
                    plies: _plies,
                    cursor: _cursor,
                    onTapPly: (idx) {
                      setState(() => _showSummary = false);
                      _goTo(idx, speak: _voiceOn);
                    },
                  ),
                ),
              const SizedBox(height: 12),

              // Side-by-side Players & Boxed Accuracy Pills (exact video layout!)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _PlayerAccuracyBox(
                            name: widget.whiteName,
                            accuracy: _whiteAccuracy,
                            elo: _whiteElo,
                            isWhite: true,
                            highlight: wWinsAcc,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _PlayerAccuracyBox(
                            name: widget.blackName,
                            accuracy: _blackAccuracy,
                            elo: _blackElo,
                            isWhite: false,
                            highlight: !wWinsAcc,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Divider(height: 1),
                    const SizedBox(height: 8),
                    for (final t in ReviewMoveType.values) _buildSummaryRow(t),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // Opening / Tactics / Strategy / Endgame green checkmarks
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        _PhasePill(label: 'Opening', w: _wOpenAcc, b: _bOpenAcc),
                        const SizedBox(width: 6),
                        _PhasePill(label: 'Middle', w: _wMidAcc, b: _bMidAcc),
                        const SizedBox(width: 6),
                        _PhasePill(label: 'Endgame', w: _wEndAcc, b: _bEndAcc),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: const [
                        _CheckCategory(label: 'Opening'),
                        _CheckCategory(label: 'Tactics'),
                        _CheckCategory(label: 'Strategy'),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: Icon(_mistakesSaved ? Icons.check_rounded : Icons.bookmark_add_outlined, size: 16),
                            label: Text(_mistakesSaved ? 'Saved!' : 'Save Mistakes'),
                            onPressed: _mistakesSaved ? null : _saveAllMistakes,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.psychology_alt_outlined, size: 16),
                            label: const Text('Coach Mode'),
                            onPressed: () {
                              Navigator.of(context).push(
                                CoachModeScreen.buildRoute(
                                  initialMoves: widget.sanMoves.take(math.min(widget.sanMoves.length, 16)).toList(),
                                  initialSide: widget.userSide,
                                  focusOpeningTitle: widget.openingName,
                                  enableOpeningGuide: true,
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        // Bottom pinned big green Start Review button
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
            child: SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF81B64C),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _plies.isEmpty ? null : _startReviewFromSummary,
                child: const Text('Start Review', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryRow(ReviewMoveType t) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(t.label, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
          ),
          Expanded(
            flex: 1,
            child: Text(
              '${_countType(Side.white, t)}',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: t.color),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: _ReviewBadgeCircle(type: t, size: 22),
          ),
          Expanded(
            flex: 1,
            child: Text(
              '${_countType(Side.black, t)}',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: t.color),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _saveAllMistakes() async {
    final bad = _plies.where((p) =>
        p.before.turn == widget.userSide &&
        (p.type == ReviewMoveType.blunder || p.type == ReviewMoveType.mistake || p.type == ReviewMoveType.miss));
    int saved = 0;
    for (final m in bad) {
      await StudioStore.addBlunderNote({
        'fen': m.before.fen,
        'title': '${m.openingLabel} · Move ${(m.plyIndex ~/ 2) + 1}',
        'note': 'Played ${m.san} (${m.type.label}). Best: ${m.bestSan ?? "?"}. Principle: ${m.principle}.',
        'createdAt': DateTime.now().toIso8601String(),
      });
      saved++;
    }
    if (!mounted) return;
    setState(() => _mistakesSaved = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saved > 0 ? 'Saved $saved mistake(s) to Blunder Notebook!' : 'Clean game — no mistakes found!',
        ),
      ),
    );
  }

  // ---- Screen 2: Video-Matched Move-by-Move Review Screen ----
  Widget _buildMoveReviewScreen() {
    final prefs = ref.watch(boardPreferencesProvider);
    final ply = _activePly;
    final evalCp = ply?.evalWhiteCp ?? 20;
    final mateWhite = ply?.mateWhite;
    final evalFrac = _evalWhiteFrac(evalCp, mateWhite);
    final evalText = _formatEval(evalCp, mateWhite);
    final whiteBottom = _orientation == Side.white;
    final canRetry = ply != null && ply.type.isRetryable;

    final pvLineText = _showingLine && _showSans.isNotEmpty
        ? _showSans.take(_showStep == 0 ? 1 : _showStep).join(' ')
        : null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxBoard = math.min(
          constraints.maxWidth - (_showEvalBar ? 42.0 : 16.0),
          constraints.maxHeight * 0.56,
        );
        final boardSize = maxBoard.clamp(220.0, 440.0);
        final cell = boardSize / 8.0;
        final fromOrigin = ply != null ? _squareOrigin(ply.move.from, boardSize) : null;
        final sqOrigin = ply != null ? _squareOrigin(ply.move.to, boardSize) : null;
        final onRightHalf = sqOrigin != null && sqOrigin.$1 > boardSize * 0.5;

        return Column(
          children: [
            // Top Coach Bubble (exact video style: avatar + white rounded bubble + verdict + eval pill!)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
              child: ply == null
                  ? _CoachBubble(
                      title: 'Starting Position',
                      message: 'Tap Next to step through your game move by move.',
                      evalText: '0.00',
                      evalPositive: true,
                    )
                  : _CoachBubble(
                      badgeType: _showingLine ? null : ply.type,
                      title: _showingLine
                          ? 'Best continuation'
                          : '${ply.san} ${ply.type.verdictPhrase}',
                      message: _retryFeedback.isNotEmpty
                          ? _retryFeedback
                          : (pvLineText ?? '${ply.explanation} (${ply.principle})'),
                      evalText: evalText,
                      evalPositive: mateWhite != null ? mateWhite >= 0 : evalCp >= 0,
                      onSpeak: () => VoiceCoach.speak(
                        '${ply.san} ${ply.type.verdictPhrase}. ${ply.explanation}',
                        force: true,
                        interrupt: true,
                      ),
                    ),
            ),

            // Board + Left Eval Bar + Square Tint + Pop-in Badge + Expanding Label Pill
            Expanded(
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_showEvalBar) ...[
                      _ReviewEvalBar(
                        height: boardSize,
                        whiteFraction: evalFrac,
                        label: mateWhite != null ? evalText : (evalCp / 100.0).abs().toStringAsFixed(1),
                        whiteBottom: whiteBottom,
                      ),
                      const SizedBox(width: 6),
                    ],
                    if (_controller != null)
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
                              shapes: _activeShapes(),
                              settings: prefs
                                  .toBoardSettings(Variant.standard, appBrightness: Theme.of(context).brightness)
                                  .copyWith(enablePremoves: false, borderRadius: Styles.boardBorderRadius),
                              onMove: (move, {viaDragAndDrop}) => _onRetryMove(move),
                            ),
                            // Full-square box highlights on BOTH origin and destination squares (no circles!)
                            if (_showBadges && !_retryMode && !_showingLine && ply != null && fromOrigin != null)
                              Positioned(
                                left: fromOrigin.$1,
                                top: fromOrigin.$2,
                                width: cell,
                                height: cell,
                                child: IgnorePointer(
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: ply.type.color.withValues(alpha: ply.type.isCelebration ? 0.24 : 0.16),
                                    ),
                                  ),
                                ),
                              ),
                            if (_showBadges && !_retryMode && !_showingLine && ply != null && sqOrigin != null)
                              Positioned(
                                left: sqOrigin.$1,
                                top: sqOrigin.$2,
                                width: cell,
                                height: cell,
                                child: IgnorePointer(
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: ply.type.color.withValues(alpha: ply.type.isCelebration ? 0.38 : 0.26),
                                      border: Border.all(
                                        color: ply.type.color.withValues(alpha: ply.type.isCelebration ? 0.85 : 0.55),
                                        width: 1.5,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            // Pop-in borderless Flopper badge + pulse ring + floating pill label
                            if (_showBadges && !_retryMode && !_showingLine && ply != null && sqOrigin != null)
                              Positioned(
                                left: (sqOrigin.$1 + cell - 20).clamp(0.0, boardSize - 28),
                                top: (sqOrigin.$2 - 5).clamp(0.0, boardSize - 28),
                                child: IgnorePointer(
                                  child: SizedBox(
                                    width: 30,
                                    height: 30,
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      alignment: Alignment.center,
                                      children: [
                                        if (ply.type.isCelebration)
                                          AnimatedBuilder(
                                            animation: _pulseAnim,
                                            builder: (context, _) {
                                              final t = _pulseAnim.value;
                                              return Transform.scale(
                                                scale: 1.0 + t * 1.45,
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
                                          child: _ReviewBadgeCircle(
                                            type: ply.type,
                                            size: 26,
                                            glow: ply.type.isCelebration,
                                          ),
                                        ),
                                        // Animated floating pill label (e.g. "Brilliant", "Great Move")
                                        if (ply.type.showPillLabel)
                                          Positioned(
                                            right: onRightHalf ? 30 : null,
                                            left: onRightHalf ? null : 30,
                                            child: AnimatedBuilder(
                                              animation: _pillAnim,
                                              builder: (context, _) {
                                                final v = _pillAnim.value;
                                                final opacity = v < 0.15
                                                    ? (v / 0.15)
                                                    : (v > 0.78 ? ((1.0 - v) / 0.22) : 1.0);
                                                final slide = (1.0 - math.min(1.0, v / 0.18)) * 8.0;
                                                return Opacity(
                                                  opacity: opacity.clamp(0.0, 1.0),
                                                  child: Transform.translate(
                                                    offset: Offset(onRightHalf ? slide : -slide, 0),
                                                    child: Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                      decoration: BoxDecoration(
                                                        color: ply.type.color,
                                                        borderRadius: BorderRadius.circular(10),
                                                        boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 5)],
                                                      ),
                                                      child: Text(
                                                        ply.type.label,
                                                        style: const TextStyle(
                                                          color: Colors.white,
                                                          fontSize: 10.5,
                                                          fontWeight: FontWeight.w800,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                );
                                              },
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
            ),

            // Horizontal Auto-Scrolling Move Strip with < and > chevrons (exact video style!)
            Container(
              height: 44,
              color: const Color(0xFF211F1C),
              child: Row(
                children: [
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 34, minHeight: 40),
                    icon: const Icon(Icons.chevron_left_rounded, color: Colors.white70),
                    onPressed: _cursor >= 0 ? () => _goTo(_cursor - 1) : null,
                  ),
                  Expanded(
                    child: ListView.builder(
                      controller: _stripScroll,
                      scrollDirection: Axis.horizontal,
                      itemCount: _plies.length,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      itemBuilder: (context, idx) {
                        final p = _plies[idx];
                        final active = idx == _cursor;
                        return InkWell(
                          borderRadius: BorderRadius.circular(6),
                          onTap: () => _goTo(idx),
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: active ? const Color(0xFF3E3B36) : Colors.transparent,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: active ? p.type.color : Colors.transparent,
                                width: 1.2,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (p.plyIndex.isEven)
                                  Text(
                                    '${(p.plyIndex ~/ 2) + 1}. ',
                                    style: const TextStyle(fontSize: 11.5, color: Colors.white54),
                                  ),
                                _ReviewBadgeCircle(type: p.type, size: 15),
                                const SizedBox(width: 4),
                                Text(
                                  p.san,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                                    color: active ? Colors.white : Colors.white70,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 34, minHeight: 40),
                    icon: const Icon(Icons.chevron_right_rounded, color: Colors.white70),
                    onPressed: _cursor < _plies.length - 1 ? () => _goTo(_cursor + 1) : null,
                  ),
                ],
              ),
            ),

            // Pinned Bottom Action Bar: Show | Best/Retry | Skills | Green Next > / Resume pill button
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(8, 8, 12, 10),
                color: const Color(0xFF1B1917),
                child: Row(
                  children: [
                    _BottomBarIconBtn(
                      icon: Icons.play_circle_outline_rounded,
                      label: 'Show',
                      active: _showingLine,
                      onTap: () {
                        if (_showingLine) {
                          _stopShowLine();
                        } else {
                          _startShowLine();
                        }
                      },
                    ),
                    _BottomBarIconBtn(
                      icon: canRetry ? Icons.replay_rounded : Icons.star_outline_rounded,
                      label: canRetry ? 'Retry' : 'Best',
                      color: canRetry ? const Color(0xFFE58F2A) : null,
                      active: _retryMode,
                      onTap: ply == null
                          ? null
                          : () {
                              _stopShowLine(sync: false);
                              if (canRetry) {
                                setState(() {
                                  _retryMode = !_retryMode;
                                  _retryFeedback = _retryMode
                                      ? 'Play a stronger move than ${ply.san} on the board!'
                                      : '';
                                });
                                _syncBoard(playSound: false);
                              } else {
                                _startShowLine();
                              }
                            },
                    ),
                    _BottomBarIconBtn(
                      icon: Icons.emoji_events_outlined,
                      label: 'Skills',
                      onTap: _openSkillsSheet,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: _showingLine ? const Color(0xFF3E92CC) : const Color(0xFF81B64C),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: () {
                            if (_showingLine) {
                              _stopShowLine();
                            } else if (_cursor < _plies.length - 1) {
                              _goTo(_cursor + 1, speak: _voiceOn);
                            } else {
                              setState(() => _showSummary = true);
                            }
                          },
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                _showingLine
                                    ? 'Resume'
                                    : (_cursor < _plies.length - 1 ? 'Next' : 'Summary'),
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                              ),
                              if (!_showingLine) ...[
                                const SizedBox(width: 4),
                                const Icon(Icons.chevron_right_rounded, size: 20),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

// ---- Reusable Video-Matched UI Components ----

class _ReviewBadgeCircle extends StatelessWidget {
  const _ReviewBadgeCircle({required this.type, required this.size, this.glow = false});

  final ReviewMoveType type;
  final double size;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: glow
            ? [BoxShadow(blurRadius: 10, color: type.color.withValues(alpha: 0.7))]
            : (size >= 22 ? const [BoxShadow(blurRadius: 4, color: Colors.black38)] : null),
      ),
      child: ClipOval(
        child: Image.asset(
          type.assetPath,
          width: size,
          height: size,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
          errorBuilder: (context, error, stackTrace) {
            return Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: type.color,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(type.icon, size: size * 0.58, color: Colors.white),
            );
          },
        ),
      ),
    );
  }
}

class _CoachBubble extends StatelessWidget {
  const _CoachBubble({
    required this.title,
    required this.message,
    required this.evalText,
    required this.evalPositive,
    this.badgeType,
    this.onSpeak,
  });

  final String title;
  final String message;
  final String evalText;
  final bool evalPositive;
  final ReviewMoveType? badgeType;
  final VoidCallback? onSpeak;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 44,
          height: 44,
          margin: const EdgeInsets.only(top: 4),
          decoration: const BoxDecoration(
            color: Color(0xFF81B64C),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.school_rounded, color: Colors.white, size: 24),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 2))],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (badgeType != null) ...[
                      _ReviewBadgeCircle(type: badgeType!, size: 19),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF1F1E1B),
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: evalPositive ? const Color(0xFFEDEBE8) : const Color(0xFF2B2926),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        evalText,
                        style: TextStyle(
                          color: evalPositive ? const Color(0xFF1F1E1B) : Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (onSpeak != null)
                      InkWell(
                        onTap: onSpeak,
                        child: const Padding(
                          padding: EdgeInsets.only(left: 6),
                          child: Icon(Icons.volume_up_rounded, size: 17, color: Color(0xFF55534E)),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  message,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xFF3E3C37), fontSize: 12, height: 1.25),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _PlayerAccuracyBox extends StatelessWidget {
  const _PlayerAccuracyBox({
    required this.name,
    required this.accuracy,
    required this.elo,
    required this.isWhite,
    required this.highlight,
  });

  final String name;
  final double accuracy;
  final int elo;
  final bool isWhite;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: isWhite ? Colors.white : const Color(0xFF262421),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.grey.shade500),
              ),
              child: Icon(
                Icons.person_rounded,
                size: 16,
                color: isWhite ? const Color(0xFF262421) : Colors.white,
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: highlight ? const Color(0xFF81B64C).withValues(alpha: 0.22) : const Color(0xFF3E3B36),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: highlight ? const Color(0xFF81B64C) : Colors.transparent, width: 1.4),
          ),
          child: Column(
            children: [
              Text(
                accuracy.toStringAsFixed(1),
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: highlight ? const Color(0xFF9CD462) : Colors.white70,
                ),
              ),
              Text(
                'Est. $elo',
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white60),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CheckCategory extends StatelessWidget {
  const _CheckCategory({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 18,
          height: 18,
          decoration: const BoxDecoration(color: Color(0xFF81B64C), shape: BoxShape.circle),
          child: const Icon(Icons.check_rounded, size: 13, color: Colors.white),
        ),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
      ],
    );
  }
}

class _BottomBarIconBtn extends StatelessWidget {
  const _BottomBarIconBtn({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool active;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = active ? const Color(0xFF81B64C) : (color ?? Colors.white70);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: onTap == null ? Colors.white30 : c),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: onTap == null ? Colors.white30 : c,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SkillsBottomSheet extends StatefulWidget {
  const _SkillsBottomSheet({
    required this.plies,
    required this.userSide,
    required this.openAcc,
    required this.midAcc,
    required this.endAcc,
  });

  final List<_ReviewPly> plies;
  final Side userSide;
  final int openAcc;
  final int midAcc;
  final int endAcc;

  @override
  State<_SkillsBottomSheet> createState() => _SkillsBottomSheetState();
}

class _SkillsBottomSheetState extends State<_SkillsBottomSheet> {
  int _tab = 2; // Default to Tactics like the video!
  static const _tabs = ['Fundamentals', 'Openings', 'Tactics', 'Strategy', 'Endgame'];

  @override
  Widget build(BuildContext context) {
    final userPlies = widget.plies.where((p) => p.before.turn == widget.userSide).toList();
    final blunders = userPlies.where((p) => p.type == ReviewMoveType.blunder).length;
    final bril = userPlies.where((p) => p.type == ReviewMoveType.brilliant).length;
    final great = userPlies.where((p) => p.type == ReviewMoveType.great).length;
    final tricky = userPlies.where((p) => p.type == ReviewMoveType.tricky).length;
    final misses = userPlies.where((p) => p.type == ReviewMoveType.miss).length;

    List<(String, double, String)> items;
    switch (_tab) {
      case 0:
        items = [
          ('Free Pieces Guarded', blunders == 0 ? 1.0 : 0.45, blunders == 0 ? 'Mastered' : '$blunders slipped'),
          ('Checkmates Spotted', misses == 0 ? 1.0 : 0.6, misses == 0 ? 'Mastered' : '$misses missed'),
          ('Move Consistency', (widget.openAcc + widget.midAcc) / 200.0, '${((widget.openAcc + widget.midAcc) / 2).round()}%'),
        ];
      case 1:
        items = [
          ('Opening Accuracy', widget.openAcc / 100.0, '${widget.openAcc}%'),
          ('Book Theory Follow', userPlies.where((p) => p.type.isBook).length >= 3 ? 1.0 : 0.55, '${userPlies.where((p) => p.type.isBook).length} moves'),
        ];
      case 2:
        items = [
          ('Brilliant Sacrifices', bril > 0 ? 1.0 : 0.2, '$bril found'),
          ('Great Critical Moves', great > 0 ? (great / 3).clamp(0.4, 1.0) : 0.25, '$great found'),
          ('Tricky Threats', tricky > 0 ? (tricky / 2).clamp(0.4, 1.0) : 0.2, '$tricky posed'),
          ('Tactical Conversions', misses == 0 ? 1.0 : 0.35, misses == 0 ? 'Clean' : '$misses missed'),
        ];
      case 3:
        items = [
          ('Middlegame Planning', widget.midAcc / 100.0, '${widget.midAcc}%'),
          ('Avoiding Mistakes', userPlies.where((p) => p.type == ReviewMoveType.mistake).isEmpty ? 1.0 : 0.5, '${userPlies.where((p) => p.type == ReviewMoveType.mistake).length} mistakes'),
        ];
      default:
        items = [
          ('Endgame Technique', widget.endAcc / 100.0, '${widget.endAcc}%'),
          ('King Activity', widget.endAcc >= 80 ? 0.9 : 0.5, widget.endAcc >= 80 ? 'Strong' : 'Improve'),
        ];
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('Skills Breakdown', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white)),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: Colors.white70),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (int i = 0; i < _tabs.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(_tabs[i]),
                        selected: _tab == i,
                        selectedColor: const Color(0xFF81B64C),
                        onSelected: (_) => setState(() => _tab = i),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            for (final (label, val, status) in items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
                        const Spacer(),
                        Text(status, style: const TextStyle(color: Color(0xFF9CD462), fontWeight: FontWeight.w700, fontSize: 12)),
                      ],
                    ),
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: val.clamp(0.05, 1.0),
                        minHeight: 8,
                        backgroundColor: const Color(0xFF3E3B36),
                        color: const Color(0xFF81B64C),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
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

class _PhasePill extends StatelessWidget {
  const _PhasePill({required this.label, required this.w, required this.b});

  final String label;
  final int w;
  final int b;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          children: [
            Text(label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text('W $w% · B $b%', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _EvalGraph extends StatelessWidget {
  const _EvalGraph({
    required this.plies,
    required this.cursor,
    required this.onTapPly,
  });

  final List<_ReviewPly> plies;
  final int cursor;
  final void Function(int plyIndex) onTapPly;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        const h = 76.0;
        return GestureDetector(
          onTapDown: (d) {
            if (plies.isEmpty || w <= 0) return;
            final frac = (d.localPosition.dx / w).clamp(0.0, 1.0);
            final idx = (frac * (plies.length - 1)).round().clamp(0, plies.length - 1);
            onTapPly(idx);
          },
          child: SizedBox(
            width: w,
            height: h,
            child: CustomPaint(
              painter: _EvalGraphPainter(plies: plies, cursor: cursor),
            ),
          ),
        );
      },
    );
  }
}

class _EvalGraphPainter extends CustomPainter {
  _EvalGraphPainter({required this.plies, required this.cursor});

  final List<_ReviewPly> plies;
  final int cursor;

  static double _frac(int cp) {
    if (cp.abs() >= 9000) return cp > 0 ? 1.0 : 0.0;
    final a = cp.abs().toDouble();
    if (a <= 15.0) return 0.5;
    final eff = (cp / 100.0).clamp(-4.0, 4.0);
    return (0.5 + eff * (0.45 / 4.0)).clamp(0.05, 0.95);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = const Color(0xFF1F1D1A);
    final midY = size.height / 2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(6)),
      bg,
    );
    if (plies.isEmpty) return;

    final path = Path()..moveTo(0, size.height);
    for (int i = 0; i < plies.length; i++) {
      final x = plies.length == 1 ? size.width / 2 : (i / (plies.length - 1)) * size.width;
      final y = size.height * (1.0 - _frac(plies[i].evalWhiteCp));
      path.lineTo(x, y);
    }
    path.lineTo(size.width, size.height);
    path.close();

    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(6)));
    canvas.drawPath(path, Paint()..color = const Color(0xFFEDEDED));
    canvas.drawLine(
      Offset(0, midY),
      Offset(size.width, midY),
      Paint()
        ..color = Colors.grey.withValues(alpha: 0.45)
        ..strokeWidth = 1,
    );

    for (int i = 0; i < plies.length; i++) {
      final t = plies[i].type;
      if (t == ReviewMoveType.blunder ||
          t == ReviewMoveType.mistake ||
          t == ReviewMoveType.miss ||
          t == ReviewMoveType.tricky ||
          t == ReviewMoveType.brilliant ||
          t == ReviewMoveType.great) {
        final x = plies.length == 1 ? size.width / 2 : (i / (plies.length - 1)) * size.width;
        final y = size.height * (1.0 - _frac(plies[i].evalWhiteCp));
        canvas.drawCircle(Offset(x, y), 3.3, Paint()..color = t.color);
        canvas.drawCircle(
          Offset(x, y),
          3.3,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0,
        );
      }
    }

    if (cursor >= 0 && cursor < plies.length) {
      final cx = plies.length == 1 ? size.width / 2 : (cursor / (plies.length - 1)) * size.width;
      canvas.drawLine(
        Offset(cx, 0),
        Offset(cx, size.height),
        Paint()
          ..color = const Color(0xFF81B64C)
          ..strokeWidth = 2.0,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _EvalGraphPainter oldDelegate) =>
      oldDelegate.cursor != cursor || oldDelegate.plies != plies;
}
