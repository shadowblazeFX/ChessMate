import 'dart:async';
import 'dart:math' as math;

import 'package:chessground/chessground.dart';
import 'package:flutter/services.dart';
import 'package:dartchess/dartchess.dart';
import 'package:fast_immutable_collections/fast_immutable_collections.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lichess_mobile/src/model/analysis/analysis_controller.dart';
import 'package:lichess_mobile/src/model/analysis/chess_review_classifier.dart';
import 'package:lichess_mobile/src/model/common/chess.dart';
import 'package:lichess_mobile/src/model/common/id.dart';
import 'package:lichess_mobile/src/model/engine/engine.dart';
import 'package:lichess_mobile/src/model/engine/engine_budget.dart';
import 'package:lichess_mobile/src/model/engine/engine_providers.dart';
import 'package:lichess_mobile/src/model/engine/engine_spec.dart';
import 'package:lichess_mobile/src/model/settings/board_preferences.dart';
import 'package:lichess_mobile/src/network/connectivity.dart';
import 'package:lichess_mobile/src/service/move_feedback.dart';
import 'package:lichess_mobile/src/service/opening_service.dart';
import 'package:lichess_mobile/src/service/chess_review_apis.dart';
import 'package:lichess_mobile/src/service/sound_service.dart';
import 'package:lichess_mobile/src/service/weights_service.dart';
import 'package:lichess_mobile/src/styles/styles.dart';
import 'package:lichess_mobile/src/utils/navigation.dart';
import 'package:lichess_mobile/src/utils/studio_store.dart';
import 'package:lichess_mobile/src/utils/voice_coach.dart';
import 'package:lichess_mobile/src/view/analysis/analysis_screen.dart';
import 'package:lichess_mobile/src/view/drills/coach_mode_screen.dart';
import 'package:lichess_mobile/src/view/drills/coach_personas.dart';
import 'package:lichess_mobile/src/view/settings/board_style_sheet.dart';
import 'package:lichess_mobile/src/view/settings/review_analysis_settings_screen.dart';
import 'package:lichess_mobile/src/view/settings/review_system_support_screen.dart';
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
  tricky('Tricky', '!?', Color(0xFF7B67F7), Icons.bolt_rounded, 'is a tricky move', 'assets/images/review/tricky.png'),
  best('Best', '★', Color(0xFF95BB4A), Icons.star_rounded, 'is the best move', 'assets/images/review/best.png'),
  excellent('Excellent', '👍', Color(0xFF81B64C), Icons.thumb_up_alt_rounded, 'is excellent', 'assets/images/review/excellent.png'),
  good('Good', '✓', Color(0xFF8FA86A), Icons.check_rounded, 'is good', 'assets/images/review/good.png'),
  book('Book', 'B', Color(0xFFA88865), Icons.menu_book_rounded, 'is a book move', 'assets/images/review/book.png'),
  miss('Miss', '✕', Color(0xFFEE6C4D), Icons.close_rounded, 'is a miss', 'assets/images/review/incorrect.png'),
  inaccuracy('Inaccuracy', '?!', Color(0xFFF7C045), Icons.help_outline_rounded, 'is an inaccuracy', 'assets/images/review/inaccuracy.png'),
  mistake('Mistake', '?', Color(0xFFE58F2A), Icons.question_mark_rounded, 'is a mistake', 'assets/images/review/mistake.png'),
  blunder('Blunder', '??', Color(0xFFCA3431), Icons.warning_amber_rounded, 'is a blunder', 'assets/images/review/blunder.png'),
  forced('Forced', '→', Color(0xFF96AF8B), Icons.arrow_forward_rounded, 'is forced', 'assets/images/review/forced.png');

  const ReviewMoveType(this.label, this.symbol, this.color, this.icon, this.verdictPhrase, this.assetPath);

  ReviewBadgeKind get badgeKind => switch (this) {
        ReviewMoveType.brilliant => ReviewBadgeKind.brilliant,
        ReviewMoveType.great => ReviewBadgeKind.great,
        ReviewMoveType.tricky => ReviewBadgeKind.tricky,
        ReviewMoveType.best => ReviewBadgeKind.best,
        ReviewMoveType.excellent => ReviewBadgeKind.excellent,
        ReviewMoveType.good => ReviewBadgeKind.good,
        ReviewMoveType.book => ReviewBadgeKind.book,
        ReviewMoveType.miss => ReviewBadgeKind.miss,
        ReviewMoveType.inaccuracy => ReviewBadgeKind.inaccuracy,
        ReviewMoveType.mistake => ReviewBadgeKind.mistake,
        ReviewMoveType.blunder => ReviewBadgeKind.blunder,
        ReviewMoveType.forced => ReviewBadgeKind.forced,
      };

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
    this.secondMate,
    this.depth = 0,
  });

  final NormalMove? bestMove;
  final NormalMove? secondMove;
  final int bestCp; // mover POV, raw cp (or +/- 10000+ for mate)
  final int? secondCp; // mover POV
  final List<NormalMove> pv;
  final int? mate; // mover POV mate distance (positive = mover mates, negative = mated)
  final int? secondMate;
  final int depth; // actual Stockfish depth reached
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
    this.proofStart,
    this.proofMoves = const [],
    this.proofSans = const [],
    this.proofNotes = const [],
    this.isSacrifice = false,
    this.secondWpLoss,
    this.depth = 0,
    this.threatMove,
    this.isOutOfBook = false,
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
  final Position? proofStart;
  final List<NormalMove> proofMoves;
  final List<String> proofSans;
  final List<String> proofNotes;
  final bool isSacrifice;
  final double? secondWpLoss;
  final int depth;
  final NormalMove? threatMove;
  final bool isOutOfBook;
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
    this.initialFen,
    this.whiteElo,
    this.blackElo,
    super.key,
  });

  final String whiteName;
  final String blackName;
  final String resultLabel;
  final String openingName;
  final Side userSide;
  final List<String> sanMoves;
  final String platformLabel;
  final String? initialFen;
  final int? whiteElo;
  final int? blackElo;

  static Route<dynamic> buildRoute({
    required String whiteName,
    required String blackName,
    required String resultLabel,
    required String openingName,
    required Side userSide,
    required List<String> sanMoves,
    String platformLabel = 'Game',
    String? initialFen,
    int? whiteElo,
    int? blackElo,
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
        initialFen: initialFen,
        whiteElo: whiteElo,
        blackElo: blackElo,
      ),
    );
  }

  @override
  ConsumerState<ChessReviewBoardScreen> createState() => _ChessReviewBoardScreenState();
}

class _ChessReviewBoardScreenState extends ConsumerState<ChessReviewBoardScreen>
    with TickerProviderStateMixin {
  ChessboardController? _controller;
  Position get _startPosition {
    final fen = widget.initialFen?.trim();
    if (fen != null && fen.isNotEmpty) {
      try {
        return Position.setupPosition(Rule.chess, Setup.parseFen(fen));
      } catch (_) {}
    }
    return Chess.initial;
  }

  static String _sanitizeSan(String raw) {
    var s = raw.trim().replaceAll('0-0-0', 'O-O-O').replaceAll('0-0', 'O-O');
    s = s.replaceAll(RegExp(r'[!?]+$'), '');
    s = s.replaceAll(RegExp(r'^\d+\.+'), '');
    return s.trim();
  }
  final ScrollController _stripScroll = ScrollController();

  late final AnimationController _badgeAnim;
  late final AnimationController _pulseAnim;
  late final AnimationController _pillAnim;
  Engine? _activeSfEngine;
  ProviderSubscription<AsyncValue<Engine>>? _activeSfSub;
  bool _cancelled = false;
  bool _lowRamMode = false;

  bool _analyzing = true;
  bool _showSummary = true;
  bool _hasStartedReview = false;
  bool _expandAllRows = false;
  bool _usedStockfish = false;
  String _engineLabel = 'Starting Stockfish NNUE...';
  String _loadingStage = 'Preparing game…';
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
  bool _showThreatArrow = false;
  bool _strictChessCom = false;
  bool _showForcedBadge = false;
  bool _useTablebase = true;
  int _maxPlies = 0; // 0 = Full Game
  bool _feedbackSfxOn = true;
  bool _showInlineGraph = false;
  bool _voiceOn = true;
  bool _voiceSpeaking = false;
  bool _autoPlay = false;
  int _autoDelayMs = 2200; // Slow 3200 / Normal 2200 / Fast 1300
  final Map<String, TablebaseResult> _tbByFen = {};
  int _retryAttempts = 0;
  final Set<int> _retriedFixed = {};
  bool _hasRealWhiteElo = false;
  bool _hasRealBlackElo = false;
  int _autoGen = 0;
  Timer? _autoTimer;
  Timer? _sfxTimer;
  Timer? _voiceDelayTimer;
  String _detectedOpening = '';
  CoachPersonality _coach = kCoachPersonalities.first;
  // "Show" tactical proof / PV playback state (matches uploaded Chess.com video)
  bool _showingLine = false;
  int _showStep = 0;
  List<Position> _showPositions = const [];
  List<NormalMove> _showMoves = const [];
  List<String> _showSans = const [];
  List<String> _showNotes = const [];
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
  bool _wHasOpen = false;
  bool _wHasMid = false;
  bool _wHasEnd = false;
  bool _bHasOpen = false;
  bool _bHasMid = false;
  bool _bHasEnd = false;
  bool _mistakesSaved = false;

  @override
  void initState() {
    super.initState();
    _badgeAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
    _pulseAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );
    _pillAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1450),
    );
    _orientation = widget.userSide;
    _triviaTimer = Timer.periodic(const Duration(milliseconds: 2400), (_) {
      if (!mounted || !_analyzing) return;
      setState(() => _triviaIndex = (_triviaIndex + 1) % _kReviewTrivia.length);
    });
    VoiceCoach.setListeners(
      owner: 'game_review',
      onStart: () {
        if (mounted) setState(() => _voiceSpeaking = true);
      },
      onDone: () {
        if (mounted && _voiceSpeaking) setState(() => _voiceSpeaking = false);
        _onVoiceNarrationDone();
      },
      onError: (_) {
        if (mounted && _voiceSpeaking) setState(() => _voiceSpeaking = false);
        _onVoiceNarrationDone();
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _controller != null) return;
      Position p = _startPosition;
      Move? last;
      for (final raw in widget.sanMoves) {
        final cleaned = _sanitizeSan(raw);
        if (cleaned.isEmpty || const {'1-0', '0-1', '1/2-1/2', '*', '½-½'}.contains(cleaned)) {
          continue;
        }
        final mv = p.parseSan(cleaned);
        if (mv is NormalMove) {
          p = p.play(mv);
          last = mv;
        } else {
          break;
        }
      }
      final prefs = ref.read(boardPreferencesProvider);
      final data = buildGameData(
        fen: p.fen,
        variant: Variant.standard,
        position: p,
        playerSide: PlayerSide.none,
        lastMove: last,
        castlingMethod: prefs.castlingMethod,
        boardHighlights: prefs.boardHighlights,
      );
      setState(() {
        _controller = ChessboardController(game: data);
      });
    });
    _loadPrefsAndAnalyze();
  }

  void _stopActiveEngine() {
    try {
      _activeSfEngine?.stop();
    } catch (_) {}
    _activeSfEngine = null;
    _activeSfSub?.close();
    _activeSfSub = null;
  }

  void _cancelReview() {
    _cancelled = true;
    _stopActiveEngine();
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  void dispose() {
    _cancelled = true;
    _stopActiveEngine();
    _triviaTimer?.cancel();
    _showTimer?.cancel();
    _autoTimer?.cancel();
    _sfxTimer?.cancel();
    _voiceDelayTimer?.cancel();
    VoiceCoach.clearListeners(owner: 'game_review');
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
    final threatOn = await StudioStore.getReviewShowThreatArrow();
    final strictCC = await StudioStore.getReviewStrictChessCom();
    final showForced = await StudioStore.getReviewShowForcedBadge();
    final useTb = await StudioStore.getReviewUseTablebase();
    final maxPlies = await StudioStore.getReviewMaxPlies();
    final sfxOn = await StudioStore.getReviewFeedbackSfx();
    final evalGraphOn = await StudioStore.getReviewShowEvalGraph();
    final autoDelayMs = await StudioStore.getReviewAutoDelayMs();
    final voiceEnabled = await VoiceCoach.isEnabled();
    final coachId = await StudioStore.getCoachStyle();
    final lowRamMode = await StudioStore.getLowRamMode();
    // Preload move + all 7 review feedback chimes into SoundPool RAM upfront for zero-lag playback!
    await ref.read(soundServiceProvider).preloadReviewSounds();
    if (mounted) {
      setState(() {
        _coach = coachById(coachId);
        _enginePref = enginePref;
        _depthMode = depthMode;
        _fixedDepth = fixedDepth;
        _multiPv = multiPv;
        _useBook = useBook;
        _showEvalBar = evalOn;
        _showBadges = badgesOn;
        _showGreenArrow = arrowOn;
        _showThreatArrow = threatOn;
        _strictChessCom = strictCC;
        _showForcedBadge = showForced;
        _useTablebase = useTb;
        _maxPlies = maxPlies;
        _feedbackSfxOn = sfxOn;
        _showInlineGraph = evalGraphOn;
        _autoDelayMs = autoDelayMs;
        _voiceOn = voiceEnabled;
        _lowRamMode = lowRamMode;
        _cancelled = false;
        _analyzing = true;
        _progress = 0;
        _retriedFixed.clear();
        _retryAttempts = 0;
      });
    }
    await _runFastStockfishReview();
  }

  // ---- Chess.com Support–aligned Expected Points, CAPS2 Accuracy & Game Rating ----

  /// Single clean rating-aware Expected Points curve (0..100%) with zero double-damping.
  /// Raw Stockfish centipawns map directly to win probability; higher ratings apply a
  /// slightly steeper slope so identical errors carry accurate weight by skill level.
  static double _expectedPointsPct(
    int cp, {
    int? mate,
    int elo = 1800,
    bool isEndgame = false,
  }) =>
      ChessReviewClassifier.expectedPointsPct(
        cp,
        mate: mate,
        elo: elo,
        isEndgame: isEndgame,
      );

  static double _rawMoveAccuracy(double lossPct, {bool isBook = false}) =>
      ChessReviewClassifier.rawMoveAccuracy(lossPct, isBookOrForced: isBook);

  static double _gameAccuracyDouble(List<double> rawMoveScores, [List<double>? volatilities]) =>
      ChessReviewClassifier.gameAccuracyDouble(rawMoveScores, volatilities);

  /// Parse result score for a given side (returns null when result is unknown).
  double? _resultScoreFor(Side side) {
    final norm = ChessReviewClassifier.normalizePgnResult(
      widget.resultLabel,
      userSide: widget.userSide,
    );
    if (norm == '1-0') return side == Side.white ? 1.0 : 0.0;
    if (norm == '0-1') return side == Side.black ? 1.0 : 0.0;
    if (norm == '1/2-1/2') return 0.5;
    return null;
  }

  static ReviewMoveType _typeFromClass(ChessMoveClass c) => switch (c) {
        ChessMoveClass.brilliant => ReviewMoveType.brilliant,
        ChessMoveClass.great => ReviewMoveType.great,
        ChessMoveClass.tricky => ReviewMoveType.tricky,
        ChessMoveClass.best => ReviewMoveType.best,
        ChessMoveClass.excellent => ReviewMoveType.excellent,
        ChessMoveClass.good => ReviewMoveType.good,
        ChessMoveClass.book => ReviewMoveType.book,
        ChessMoveClass.forced => ReviewMoveType.forced,
        ChessMoveClass.miss => ReviewMoveType.miss,
        ChessMoveClass.inaccuracy => ReviewMoveType.inaccuracy,
        ChessMoveClass.mistake => ReviewMoveType.mistake,
        ChessMoveClass.blunder => ReviewMoveType.blunder,
      };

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
    int threads = 1,
  }) async {
    final pv1ByDepth = <int, UciInfo>{};
    final pv2ByDepth = <int, UciInfo>{};
    UciInfo? pv1;
    UciInfo? pv1Fallback;
    UciInfo? pv2;
    UciInfo? pv2Fallback;
    final req = SearchRequest(
      initialPosition: _startPosition,
      moves: IList(uciMoves),
      variant: Variant.standard,
      limit: limit,
      threads: threads,
      multiPv: multiPv,
      game: gameToken,
    );
    final search = engine.search(req);
    final sub = search.infos.listen((info) {
      if (info.multiPv == 1) {
        if (!info.isLowerBound && !info.isUpperBound) {
          pv1ByDepth[info.depth] = info;
          if (pv1 == null || info.depth >= pv1!.depth) pv1 = info;
        } else if (pv1Fallback == null || info.depth >= pv1Fallback!.depth) {
          pv1Fallback = info;
        }
      } else if (info.multiPv == 2) {
        if (!info.isLowerBound && !info.isUpperBound) {
          pv2ByDepth[info.depth] = info;
          if (pv2 == null || info.depth >= pv2!.depth) pv2 = info;
        } else if (pv2Fallback == null || info.depth >= pv2Fallback!.depth) {
          pv2Fallback = info;
        }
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
      return info.cp ?? 0;
    }

    NormalMove? parseUci(String? raw) {
      if (raw == null || raw.isEmpty) return null;
      final parsed = Move.parse(raw);
      return parsed is NormalMove ? parsed : null;
    }

    // Prefer exact-depth synced PV1 & PV2 pair so secondCp NEVER compares unequal depths!
    UciInfo? usePv1 = pv1 ?? pv1Fallback;
    UciInfo? usePv2;
    if (usePv1 != null) {
      if (pv2ByDepth.containsKey(usePv1.depth)) {
        usePv2 = pv2ByDepth[usePv1.depth];
      } else if (pv2ByDepth.containsKey(usePv1.depth - 1) && pv1ByDepth.containsKey(usePv1.depth - 1)) {
        // Only fall back to depth-1 when bestUci agrees or depth-1 is within 1 ply.
        usePv2 = pv2ByDepth[usePv1.depth - 1];
      } else {
        usePv2 = pv2 ?? pv2Fallback;
        if (usePv2 != null && (usePv1.depth - usePv2.depth).abs() > 2) {
          usePv2 = null; // Ignore wildly stale PV2 from a much shallower depth
        }
      }
    }

    // Stockfish's emitted `bestmove` is authoritative over an older PV1 first move.
    final authBest = parseUci(bestUci);
    final pv1First = usePv1 != null && usePv1.pv.isNotEmpty ? parseUci(usePv1.pv.first) : null;
    final pv2First = usePv2 != null && usePv2.pv.isNotEmpty ? parseUci(usePv2.pv.first) : null;
    if (authBest != null && pv1First != null && authBest != pv1First && pv2First == authBest) {
      // Swap so bestCp, mate, and PV line truly belong to the authoritative bestmove.
      final tmp = usePv1;
      usePv1 = usePv2;
      usePv2 = tmp;
    }
    final pvMoves = <NormalMove>[];
    if (usePv1 != null) {
      for (final u in usePv1.pv.take(7)) {
        final m = parseUci(u);
        if (m != null) pvMoves.add(m);
      }
    }
    final bestMv = authBest ?? (pvMoves.isNotEmpty ? pvMoves.first : null);
    final alignedPv1 = bestMv != null && pvMoves.isNotEmpty && pvMoves.first == bestMv;
    NormalMove? secondMv = usePv2 != null && usePv2.pv.isNotEmpty ? parseUci(usePv2.pv.first) : null;
    int bestCpOut = scoreFromInfo(usePv1);
    int? secondCpOut = usePv2 != null ? scoreFromInfo(usePv2) : null;
    int? secondMateOut = usePv2?.mate;
    // Never treat PV2 identical to PV1 or higher-scored than PV1 as a valid gap!
    if (secondMv != null && bestMv != null && secondMv == bestMv) {
      secondMv = null;
      secondCpOut = null;
      secondMateOut = null;
    } else if (secondCpOut != null && secondCpOut > bestCpOut) {
      secondCpOut = bestCpOut;
      if (usePv1?.mate != null) secondMateOut = usePv1!.mate;
    }
    // If bestmove came from a late fail-high without a matching PV1 line, clear PV mismatch.
    if (!alignedPv1 && bestMv != null) {
      pvMoves
        ..clear()
        ..add(bestMv);
    }
    return _EvalResult(
      bestMove: bestMv,
      secondMove: secondMv,
      bestCp: bestCpOut,
      secondCp: secondCpOut,
      pv: pvMoves,
      mate: usePv1?.mate,
      secondMate: secondMateOut,
      depth: usePv1?.depth ?? 0,
    );
  }

  static String _trickyArchetype(
    Position before,
    Position after,
    NormalMove move, {
    NormalMove? bestMove,
    Square? prevCaptureSq,
    required bool isRecapture,
  }) =>
      ChessReviewClassifier.detectTrickyMove(
        before,
        after,
        move,
        bestMove: bestMove,
        prevCaptureSq: prevCaptureSq,
        isRecapture: isRecapture,
      );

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
    final destSq = ChessReviewClassifier.visualMoveDestSquare(before, move);
    final attacked = after.board.attacksTo(destSq, opp).squares.isNotEmpty;
    final defended = after.board.attacksTo(destSq, before.turn).squares.isNotEmpty;
    final pieceCount = before.board.occupied.squares.length;
    if (dropCp >= 9000) {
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
    if (ChessReviewClassifier.forkTargetCount(after, ChessReviewClassifier.visualMoveDestSquare(before, move)) >= 2) {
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
    NormalMove? threatMove,
    required ReviewMoveType type,
  }) {
    final shapes = <Shape>{};
    if (type == ReviewMoveType.forced) {
      return shapes;
    }
    if (type == ReviewMoveType.mistake ||
        type == ReviewMoveType.blunder ||
        type == ReviewMoveType.miss ||
        type == ReviewMoveType.inaccuracy) {
      if (_showGreenArrow && bestMove != null) {
        final bestDest = visualMoveDestSquare(before, bestMove);
        shapes.add(Arrow(color: const Color(0xFF81B64C), orig: bestMove.from, dest: bestDest));
      }
      if (_showThreatArrow && threatMove != null) {
        final threatDest = visualMoveDestSquare(after, threatMove);
        shapes.add(Arrow(color: const Color(0xFFCA3431), orig: threatMove.from, dest: threatDest));
      }
      if (type == ReviewMoveType.inaccuracy && secondMove != null && secondMove != bestMove) {
        final secDest = visualMoveDestSquare(before, secondMove);
        shapes.add(Arrow(color: const Color(0xFF3E92CC), orig: secondMove.from, dest: secDest));
      }
      return shapes;
    }

    final visualDest = visualMoveDestSquare(before, move);
    final piece = after.board.pieceAt(visualDest);
    if (piece != null) {
      final opp = before.turn.opposite;
      final candidates = <(int, Square)>[];
      for (final sq in attacks(piece, visualDest, after.board.occupied).squares) {
        final t = after.board.pieceAt(sq);
        if (t == null || t.color != opp) continue;
        final defended = after.board.attacksTo(sq, opp).squares.isNotEmpty;
        if (t.role == Role.king) {
          candidates.add((100, sq));
        } else if (t.role == Role.queen) {
          candidates.add((80, sq));
        } else if (t.role == Role.rook) {
          candidates.add((60, sq));
        } else if (t.role != Role.pawn && !defended) {
          candidates.add((40, sq));
        } else if (t.role == Role.pawn && !defended && type.isCelebration) {
          candidates.add((20, sq));
        }
      }
      candidates.sort((a, b) => b.$1.compareTo(a.$1));
      for (final item in candidates.take(2)) {
        shapes.add(Arrow(color: const Color(0xFFF5A623), orig: visualDest, dest: item.$2));
      }
    }
    return shapes;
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
    final total = _maxPlies > 0
        ? math.min(widget.sanMoves.length, _maxPlies)
        : widget.sanMoves.length;

    // Pre-parse all moves cleanly so we can run 1 Stockfish search per ply!
    final beforePositions = <Position>[];
    final afterPositions = <Position>[];
    final parsedMoves = <NormalMove>[];
    final sans = <String>[];
    final uciHistory = <UCIMove>[];
    final inBookFlags = <bool>[];
    final openingLabels = <String>[];

    final isOnlineNow = ref.read(isDeviceOnlineProvider);
    if (!isOnlineNow) ChessReviewApis.markOfflineHint();
    if (mounted) {
      setState(() {
        _progress = 0.02;
        _loadingStage = isOnlineNow ? 'Reading opening book…' : 'Offline mode — starting local engine…';
      });
    }
    Position pos = _startPosition;
    String curOpening = widget.openingName;
    bool bookActive = _useBook && (widget.initialFen == null || widget.initialFen!.trim().isEmpty);
    bool bookDbHadHit = false;
    for (int i = 0; i < total; i++) {
      final cleaned = _sanitizeSan(widget.sanMoves[i]);
      if (cleaned.isEmpty || const {'1-0', '0-1', '1/2-1/2', '*', '½-½'}.contains(cleaned)) {
        continue;
      }
      final parsed = pos.parseSan(cleaned);
      if (parsed is! NormalMove || !pos.isLegal(parsed)) {
        if (parsedMoves.isNotEmpty) break;
        continue;
      }
      final played = pos.makeSan(parsed);
      final after = played.$1;
      bool inBook = false;
      if (bookActive && i < 32) {
        try {
          final hit = await openingService
              .fetchFromFen(after.fen)
              .timeout(const Duration(milliseconds: 900));
          if (hit != null) {
            inBook = true;
            bookDbHadHit = true;
            curOpening = '${hit.eco} · ${hit.name}';
          } else {
            bookActive = false;
          }
        } catch (_) {
          // Fail fast if local openings DB stalls on cold offline launch.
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
      if (!mounted || _cancelled) return;
      setState(() {
        _analyzing = false;
        _showSummary = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not read legal moves from this PGN — check the game text or FEN header.'),
        ),
      );
      return;
    }

    // Use multi-core Stockfish threads (kept CONSTANT across the whole session so the engine
    // never tears down/recreates its thread pool between moves).
    final budget = ref.read(engineBudgetProvider);
    final int maxThreads = _lowRamMode ? 2 : 4;
    final int reviewThreads = budget.analysisThreads(math.max(1, budget.maxCores - 1)).clamp(1, maxThreads);

    // Attempt to acquire bundled native Stockfish NNUE (full downloaded NNUE preferred, light fallback).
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
        _activeSfSub = engineSub;
        sfEngine = await ref.read(engineProvider(spec).future).timeout(const Duration(seconds: 4));
        _activeSfEngine = sfEngine;
        if (_cancelled || !mounted) {
          _stopActiveEngine();
          return;
        }
        _usedStockfish = !sfEngine.isDead;
        if (mounted) {
          final name = spec is StockfishSpec && spec.nnuePath != null
              ? 'Stockfish NNUE'
              : 'Stockfish Light';
          final depthTag = switch (_depthMode) {
            'depth' => 'D$_fixedDepth',
            'deep' => 'D16',
            'ultra' => 'D18',
            _ => _depthMode.toUpperCase(),
          };
          setState(() => _engineLabel = '$name · ${reviewThreads}T · $depthTag · ${_multiPv}PV');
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
      'fast' => 260,
      'balanced' => 850,
      'deep' => 1100,
      'ultra' => 1600,
      _ => 850,
    };
    final SearchLimit searchLimit = switch (_depthMode) {
      'depth' => SearchLimit.depth(_fixedDepth),
      'deep' => const SearchLimit.depth(16),
      'ultra' => const SearchLimit.depth(18),
      _ => SearchLimit.movetime(Duration(milliseconds: movetimeMs)),
    };
    final Duration searchTimeout = switch (_depthMode) {
      'depth' => const Duration(milliseconds: 12000),
      'deep' => const Duration(milliseconds: 16000),
      'ultra' => const Duration(milliseconds: 24000),
      _ => Duration(milliseconds: movetimeMs + 2800),
    };
    final int targetDepth = switch (_depthMode) {
      'depth' => _fixedDepth,
      'deep' => 16,
      'ultra' => 18,
      _ => 16,
    };
    final int maxPass2Rechecks = switch (_depthMode) {
      'fast' => 8,
      'balanced' => 14,
      'deep' => 20,
      'ultra' => 24,
      _ => 14,
    };
    final int pass2BudgetMs = switch (_depthMode) {
      'fast' => 6000,
      'balanced' => 14000,
      'deep' => 24000,
      'ultra' => 32000,
      _ => 14000,
    };
    final int confirmMs = switch (_depthMode) {
      'fast' => 450,
      'balanced' => 800,
      'deep' => 1100,
      'ultra' => 1500,
      _ => 800,
    };
    final SearchLimit confirmLimit = (_depthMode == 'deep' || _depthMode == 'ultra' || _depthMode == 'depth')
        ? SearchLimit.depth(targetDepth)
        : SearchLimit.movetime(Duration(milliseconds: confirmMs));
    final Duration confirmTimeout = switch (_depthMode) {
      'fast' => const Duration(milliseconds: 1800),
      'balanced' => const Duration(milliseconds: 2400),
      'deep' => const Duration(milliseconds: 3500),
      'ultra' => const Duration(milliseconds: 4500),
      _ => const Duration(milliseconds: 2400),
    };
    int pass2Rechecks = 0;

    // Single pass: evaluate position before ply i (0..n), skipping book & forced single-legal positions!
    // (sfEngine remains alive until after the classification loop for deep sacrifice confirmation.)
    final evals = List<_EvalResult?>.filled(n + 1, null);
    try {
      for (int i = 0; i < n; i++) {
        if (!mounted) return;
        final legalCount = _totalLegalMoves(beforePositions[i]);
        final isLastBookPos = inBookFlags[i] && i + 1 < n && !inBookFlags[i + 1];
        final isInteriorBook = inBookFlags[i] && !isLastBookPos;
        if (!isInteriorBook) {
          if (sfEngine != null && !sfEngine.isDead) {
            final useLimit = legalCount <= 1
                ? const SearchLimit.movetime(Duration(milliseconds: 200))
                : searchLimit;
            final useTimeout = legalCount <= 1
                ? const Duration(milliseconds: 1400)
                : searchTimeout;
            evals[i] = await _searchWithStockfish(
              engine: sfEngine,
              uciMoves: i == 0 ? const [] : uciHistory.sublist(0, i),
              limit: useLimit,
              timeout: useTimeout,
              multiPv: legalCount <= 1 ? 1 : math.max(2, _multiPv),
              gameToken: gameToken,
              threads: reviewThreads,
            );
          } else {
            evals[i] = _fallbackEvalPosition(beforePositions[i]);
          }
        } else {
          evals[i] = _EvalResult(
            bestMove: parsedMoves[i],
            bestCp: beforePositions[i].turn == Side.white ? 25 : -25,
            pv: [parsedMoves[i]],
          );
        }
        if (_cancelled || !mounted) {
          _stopActiveEngine();
          return;
        }
        if (n <= 40 || i % 2 == 0 || i == n - 1) {
          setState(() {
            _progress = 0.04 + 0.68 * ((i + 1) / math.max(1, n));
            _loadingStage = 'Evaluating moves (${i + 1}/$n)…';
          });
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
          if (mounted) {
            setState(() {
              _progress = 0.72;
              _loadingStage = 'Evaluating final position…';
            });
          }
          final finalTimeout = Duration(milliseconds: math.min(searchTimeout.inMilliseconds, 4000));
          evals[n] = await _searchWithStockfish(
            engine: sfEngine,
            uciMoves: uciHistory,
            limit: searchLimit,
            timeout: finalTimeout,
            multiPv: math.max(2, _multiPv),
            gameToken: gameToken,
            threads: reviewThreads,
          );
        } else {
          evals[n] = _fallbackEvalPosition(finalPos);
        }
      }
    } catch (_) {}

    // Smoothly interpolate interior book evals from starting +0.25 to the real
    // Stockfish evaluation at the last book position (eliminates graph spikes).
    int lastBookIdx = -1;
    for (int i = 0; i < n; i++) {
      if (inBookFlags[i]) {
        lastBookIdx = i;
      } else {
        break;
      }
    }
    if (lastBookIdx >= 0 && evals[lastBookIdx] != null) {
      final anchorCpWhite = beforePositions[lastBookIdx].turn == Side.white
          ? evals[lastBookIdx]!.bestCp
          : -evals[lastBookIdx]!.bestCp;
      final targetWhite = anchorCpWhite.abs() >= 9000 ? 0 : anchorCpWhite.clamp(-120, 120);
      for (int i = 0; i < lastBookIdx; i++) {
        final t = (i + 1) / (lastBookIdx + 1);
        final whiteCp = (25.0 + (targetWhite - 25.0) * t).round();
        final moverCp = beforePositions[i].turn == Side.white ? whiteCp : -whiteCp;
        evals[i] = _EvalResult(
          bestMove: parsedMoves[i],
          bestCp: moverCp,
          pv: [parsedMoves[i]],
        );
      }
    }
    if (_cancelled || !mounted) {
      _stopActiveEngine();
      return;
    }

    final wBaseElo = widget.whiteElo ?? 1200;
    final bBaseElo = widget.blackElo ?? 1200;
    final avgElo = ((wBaseElo + bBaseElo) / 2).round();

    // Bounded Pass 2 BEFORE classification with honest live progress & wall-clock budget
    // (fixes the 99% stuck loading bug on long games and offline devices!).
    if (sfEngine != null && !sfEngine.isDead) {
      final pass2Watch = Stopwatch()..start();
      Square? p2PrevCap;
      for (int i = 0; i < n && pass2Rechecks < maxPass2Rechecks; i++) {
        if (!mounted || pass2Watch.elapsedMilliseconds >= pass2BudgetMs) break;
        final before = beforePositions[i];
        final after = afterPositions[i];
        final mv = parsedMoves[i];
        final inBook = inBookFlags[i];
        final isForced = !inBook && _totalLegalMoves(before) <= 1;
        final victim = before.board.pieceAt(mv.to);
        final isRecap = victim != null && p2PrevCap == mv.to;
        p2PrevCap = victim != null ? mv.to : null;
        if (inBook || isForced || after.isCheckmate) continue;
        final eB = evals[i] ?? const _EvalResult(bestMove: null, bestCp: 0);
        final eA = evals[i + 1] ?? const _EvalResult(bestMove: null, bestCp: 0);
        final p2Elo = before.turn == Side.white ? wBaseElo : bBaseElo;
        final p2End = ChessReviewClassifier.isEndgamePosition(before);
        final sac = ChessReviewClassifier.detectTrueSacrifice(before, after, mv, isRecapture: isRecap);
        final bWp = _expectedPointsPct(eB.bestCp, mate: eB.mate, elo: p2Elo, isEndgame: p2End);
        final aWp = _expectedPointsPct(-eA.bestCp, mate: eA.mate != null ? -eA.mate! : null, elo: p2Elo, isEndgame: p2End);
        final initLoss = math.max(0.0, bWp - aWp);
        final isBorderline = (initLoss >= 1.4 && initLoss <= 2.8) ||
            (initLoss >= 3.8 && initLoss <= 6.2) ||
            (initLoss >= 8.6 && initLoss <= 11.6) ||
            (initLoss >= 18.0 && initLoss <= 22.0);
        final isMateSwing = (eB.mate != null) != (eA.mate != null);
        final isShallowError = initLoss >= 5.0 && (eB.depth < 13 || eA.depth < 13);
        final isUnderestimatedBest = aWp > bWp + 4.0;
        final isGreatCand = eB.secondCp != null && (bWp - _expectedPointsPct(eB.secondCp!, mate: eB.secondMate, elo: p2Elo, isEndgame: p2End)) >= 7.0;
        final needsSac = sac.isSacrifice && (initLoss > 1.2 || eB.depth < targetDepth);
        final needsCheck = needsSac || isBorderline || isMateSwing || isShallowError || isUnderestimatedBest || isGreatCand;
        if (_cancelled || !mounted) {
          _stopActiveEngine();
          return;
        }
        if (!needsCheck) continue;
        if (eB.depth >= targetDepth && eA.depth >= targetDepth) continue;
        pass2Rechecks++;
        if (mounted) {
          setState(() {
            _progress = 0.74 + 0.20 * (pass2Rechecks / maxPass2Rechecks);
            _loadingStage = 'Checking critical moments ($pass2Rechecks/$maxPass2Rechecks)…';
          });
          await Future<void>.delayed(Duration.zero);
        }
        try {
          if (eB.depth < targetDepth) {
            final deepBefore = await _searchWithStockfish(
              engine: sfEngine,
              uciMoves: i == 0 ? const [] : uciHistory.sublist(0, i),
              limit: confirmLimit,
              timeout: confirmTimeout,
              multiPv: math.max(2, _multiPv),
              gameToken: gameToken,
              threads: reviewThreads,
            );
            if (deepBefore.depth >= eB.depth) {
              evals[i] = deepBefore;
              // Balance previous neighbor eval so Pass 2 never creates fake oppSwing spikes
              // (skipped in fast mode to keep review snappy).
              if (_depthMode != 'fast' &&
                  pass2Watch.elapsedMilliseconds < pass2BudgetMs &&
                  i > 0 &&
                  evals[i - 1] != null &&
                  evals[i - 1]!.depth < targetDepth - 1) {
                final prevShift = (deepBefore.bestCp - eB.bestCp).abs();
                if (prevShift >= 80) {
                  final deepPrev = await _searchWithStockfish(
                    engine: sfEngine,
                    uciMoves: i == 1 ? const [] : uciHistory.sublist(0, i - 1),
                    limit: confirmLimit,
                    timeout: confirmTimeout,
                    multiPv: 1,
                    gameToken: gameToken,
                    threads: reviewThreads,
                  );
                  if (deepPrev.depth >= evals[i - 1]!.depth) evals[i - 1] = deepPrev;
                }
              }
            }
          }
          if (eA.depth < targetDepth) {
            final deepAfter = await _searchWithStockfish(
              engine: sfEngine,
              uciMoves: uciHistory.sublist(0, i + 1),
              limit: confirmLimit,
              timeout: confirmTimeout,
              multiPv: 1,
              gameToken: gameToken,
              threads: reviewThreads,
            );
            if (deepAfter.depth >= eA.depth) evals[i + 1] = deepAfter;
          }
        } catch (_) {}
      }
    }

    // Build sliding-window CAPS2 volatilities from the full white WP curve
    final whiteWpCurve = <double>[
      for (int k = 0; k <= n; k++)
        () {
          final ev = evals[k];
          if (ev == null) return 50.0;
          final turn = k < n ? beforePositions[k].turn : afterPositions.last.turn;
          final wCp = turn == Side.white ? ev.bestCp : -ev.bestCp;
          final wMate = ev.mate == null ? null : (turn == Side.white ? ev.mate! : -ev.mate!);
          final posAtK = k < n ? beforePositions[k] : afterPositions.last;
          return _expectedPointsPct(
            wCp,
            mate: wMate,
            elo: avgElo,
            isEndgame: ChessReviewClassifier.isEndgamePosition(posAtK),
          );
        }(),
    ];
    final allVols = ChessReviewClassifier.slidingVolatilities(whiteWpCurve, halfWindow: 2);

    // Build classified _ReviewPly list using confirmed evals
    final hasRealWhite = widget.whiteElo != null && widget.whiteElo! >= 100;
    final hasRealBlack = widget.blackElo != null && widget.blackElo! >= 100;
    final result = <_ReviewPly>[];
    final whiteMoveScores = <double>[];
    final whiteMoveVols = <double>[];
    final blackMoveScores = <double>[];
    final blackMoveVols = <double>[];
    final wOpen = <double>[], wMid = <double>[], wEnd = <double>[];
    final bOpen = <double>[], bMid = <double>[], bEnd = <double>[];
    final wOpenV = <double>[], wMidV = <double>[], wEndV = <double>[];
    final bOpenV = <double>[], bMidV = <double>[], bEndV = <double>[];
    if (mounted) {
      setState(() {
        _progress = 0.94;
        _loadingStage = 'Preparing coach notes…';
      });
    }
    final refWatch = Stopwatch()..start();
    int refSearchesDone = 0;
    const int maxRefSearches = 6;
    const int maxRefBudgetMs = 6000;
    Square? prevCaptureSq;

    for (int i = 0; i < n; i++) {
      final before = beforePositions[i];
      final after = afterPositions[i];
      final mv = parsedMoves[i];
      final san = sans[i];
      final inBook = inBookFlags[i];
      final isOutOfBook = i > 0 && inBookFlags[i - 1] && !inBook;
      final legalCount = _totalLegalMoves(before);
      final isForced = _showForcedBadge && !inBook && legalCount == 1;
      final playerElo = before.turn == Side.white ? wBaseElo : bBaseElo;

      final eBefore = evals[i] ?? const _EvalResult(bestMove: null, bestCp: 0);
      final eAfterOpp = evals[i + 1] ?? const _EvalResult(bestMove: null, bestCp: 0);

      final exactTop = eBefore.bestMove != null &&
          ChessReviewClassifier.sameMove(before, eBefore.bestMove!, mv);
      final victim = before.board.pieceAt(mv.to);
      final isCapture = victim != null;
      final isRecapture = isCapture && prevCaptureSq == mv.to;
      final sacRes = ChessReviewClassifier.detectTrueSacrifice(
        before,
        after,
        mv,
        isRecapture: isRecapture,
      );
      final isSac = sacRes.isSacrifice;
      final sacSquare = sacRes.targetSquare;

      final bestCp = eBefore.bestCp;
      final secondCp = eBefore.secondCp;
      final rawPlayedCp = after.isCheckmate ? 10000 : -eAfterOpp.bestCp;
      final playedCp = (exactTop && !after.isCheckmate && rawPlayedCp < bestCp - 2)
          ? bestCp
          : rawPlayedCp;
      final rawMateForMover = after.isCheckmate ? 0 : (eAfterOpp.mate != null ? -eAfterOpp.mate! : null);
      final mateForMover = (exactTop && rawMateForMover == null && eBefore.mate != null && eBefore.mate! > 0)
          ? (eBefore.mate! - 1).clamp(0, 99)
          : rawMateForMover;
      final mateBefore = eBefore.mate;
      final mateShortening = mateBefore != null &&
          mateBefore > 0 &&
          mateForMover != null &&
          mateForMover >= 0 &&
          mateForMover < mateBefore;
      final delayedMate = mateBefore != null &&
          mateBefore > 0 &&
          (mateForMover == null || mateForMover > mateBefore + 1);

      // Piece-based game phase (computed before EP so endgame draw-sensitivity applies)
      int nonPawnPieces = 0;
      int queenCount = 0;
      for (final sq in before.board.occupied.squares) {
        final pc = before.board.pieceAt(sq);
        if (pc == null || pc.role == Role.pawn || pc.role == Role.king) continue;
        nonPawnPieces++;
        if (pc.role == Role.queen) queenCount++;
      }
      final isEndgame = nonPawnPieces <= 6 || (queenCount == 0 && nonPawnPieces <= 8);
      final isOpening = inBook || (!bookDbHadHit && !isEndgame && i < 16 && nonPawnPieces >= 12);

      final isAfterEndgame = ChessReviewClassifier.isEndgamePosition(after);
      final prevIsEndgame = i > 0
          ? ChessReviewClassifier.isEndgamePosition(beforePositions[i - 1])
          : isEndgame;
      final bestWp = _expectedPointsPct(bestCp, mate: mateBefore, elo: playerElo, isEndgame: isEndgame);
      final oppPrevEval = i > 0 ? evals[i - 1] : null;
      final oppPrevWp = oppPrevEval != null
          ? _expectedPointsPct(
              -oppPrevEval.bestCp,
              mate: oppPrevEval.mate != null ? -oppPrevEval.mate! : null,
              elo: playerElo,
              isEndgame: prevIsEndgame,
            )
          : bestWp;
      final playedWpAfter = _expectedPointsPct(playedCp, mate: mateForMover, elo: playerElo, isEndgame: isAfterEndgame);
      final secondWp = secondCp != null
          ? _expectedPointsPct(secondCp, mate: eBefore.secondMate, elo: playerElo, isEndgame: isEndgame)
          : null;
      final secondWpLoss = secondWp != null ? math.max(0.0, bestWp - secondWp) : null;
      final rawLoss = math.max(0.0, bestWp - playedWpAfter);
      final rawDropCp = math.max(0, bestCp - playedCp);
      // Book parity with Coach Mode: if the evaluated book edge move drops >= 6% EP / 80 cp,
      // grade it on merit instead of masking a dubious gambit blunder as Book.
      final isLastBookCheck = inBook && i + 1 < n && !inBookFlags[i + 1];
      final cleanBook = inBook && (!isLastBookCheck || (rawLoss < 6.0 && rawDropCp < 80));
      final isSingleLegal = !cleanBook && legalCount == 1;
      final loss = (cleanBook || isForced || isSingleLegal) ? 0.0 : rawLoss;
      final dropCp = (cleanBook || isForced || isSingleLegal) ? 0 : rawDropCp;

      final tiedTop = !inBook && !isForced && loss <= 0.15 && (bestCp - playedCp) <= 5;
      final isBest = exactTop || tiedTop || isSingleLegal || after.isCheckmate;
      final trickyTag = (!_strictChessCom && !inBook && !isForced && !isBest)
          ? _trickyArchetype(
              before,
              after,
              mv,
              bestMove: eBefore.bestMove,
              prevCaptureSq: prevCaptureSq,
              isRecapture: isRecapture,
            )
          : '';

      final cls = ChessReviewClassifier.classifyMoveV2(
        loss: loss,
        isBest: isBest,
        playedWpAfter: playedWpAfter,
        bestWp: bestWp,
        secondWp: secondWp,
        sacrifice: isSac,
        oppPrevWp: oppPrevWp,
        playerElo: playerElo,
        underpromoBrilliant: ChessReviewClassifier.isBrilliantUnderpromotion(before, mv, playedWpAfter),
        isBook: cleanBook,
        isForced: isForced,
        cpAfter: playedCp,
        bestCp: bestCp,
        secondCp: secondCp,
        isRecapture: isRecapture,
        isCheckmate: after.isCheckmate,
        matDiffBefore: ChessReviewClassifier.materialDiff(before, before.turn),
        strictChessCom: _strictChessCom,
        isTricky: trickyTag.isNotEmpty,
        isCapture: isCapture,
      );
      final type = _typeFromClass(cls);

      final horizonBeatEngine = !exactTop && playedCp > bestCp + 5 && !inBook && !isForced;
      final bestMv = inBook ? null : (horizonBeatEngine ? mv : eBefore.bestMove);
      final bestSan = (bestMv != null && before.isLegal(bestMv)) ? before.makeSan(bestMv).$2 : null;
      final threatMv = (!inBook && !isForced && !after.isCheckmate &&
              (type == ReviewMoveType.blunder ||
                  type == ReviewMoveType.mistake ||
                  type == ReviewMoveType.miss ||
                  type == ReviewMoveType.inaccuracy))
          ? eAfterOpp.bestMove
          : null;
      final pvMoves = horizonBeatEngine ? [mv, ...eAfterOpp.pv.take(6)] : (eBefore.pv.isNotEmpty ? eBefore.pv : (bestMv != null ? [bestMv] : <NormalMove>[]));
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
        threatMove: threatMv,
        type: type,
      );
      final explanation = ChessReviewClassifier.explainMove(
        before: before,
        after: after,
        move: mv,
        san: san,
        type: cls,
        bestSan: bestSan,
        dropCp: dropCp,
        mateShortening: mateShortening,
        delayedMate: delayedMate,
        openingName: openingLabels[i],
        bestMove: bestMv,
        threatMove: threatMv,
        playedWpAfter: playedWpAfter,
        bestWp: bestWp,
        secondWp: secondWp,
        oppPrevWp: oppPrevWp,
        trickyTag: trickyTag,
      );

      final mvAcc = _rawMoveAccuracy(loss, isBook: inBook || isForced);
      if (!inBook && !isForced) {
        final volIdx = math.min(i + 1, math.max(0, allVols.length - 1));
        final vol = (volIdx < allVols.length ? allVols[volIdx] : 1.0).clamp(0.5, 2.5);
        if (before.turn == Side.white) {
          whiteMoveScores.add(mvAcc);
          whiteMoveVols.add(vol);
          if (isOpening) {
            wOpen.add(mvAcc);
            wOpenV.add(vol);
          } else if (isEndgame) {
            wEnd.add(mvAcc);
            wEndV.add(vol);
          } else {
            wMid.add(mvAcc);
            wMidV.add(vol);
          }
        } else {
          blackMoveScores.add(mvAcc);
          blackMoveVols.add(vol);
          if (isOpening) {
            bOpen.add(mvAcc);
            bOpenV.add(vol);
          } else if (isEndgame) {
            bEnd.add(mvAcc);
            bEndV.add(vol);
          } else {
            bMid.add(mvAcc);
            bMidV.add(vol);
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

            // Build tactical proof line starting AFTER the move for Brilliant / Great,
      // or starting BEFORE the move for Mistake / Miss / Blunder.
      Position? proofStart;
      List<NormalMove> proofMoves = const [];
      List<String> proofSans = const [];
      List<String> proofNotes = const [];
      String richExplanation = explanation;

      if (type == ReviewMoveType.brilliant || type == ReviewMoveType.great || type == ReviewMoveType.tricky) {
        proofStart = after;
        final opp = after.turn;
        final capMove = sacSquare != null ? ChessReviewClassifier.findSacrificeCapture(after, sacSquare, opp) : null;
        if ((type == ReviewMoveType.brilliant || type == ReviewMoveType.tricky) && capMove != null) {
          final capRes = after.makeSan(capMove);
          final afterCap = capRes.$1;
          List<NormalMove> refPv = const [];
          int? refMoverCp;
          if (sfEngine != null &&
              !sfEngine.isDead &&
              !afterCap.isCheckmate &&
              !afterCap.isStalemate &&
              refSearchesDone < maxRefSearches &&
              refWatch.elapsedMilliseconds < maxRefBudgetMs) {
            refSearchesDone++;
            if (mounted) {
              setState(() {
                _progress = 0.94 + 0.05 * (refSearchesDone / maxRefSearches);
                _loadingStage = 'Checking tactical proof lines ($refSearchesDone/$maxRefSearches)…';
              });
            }
            final refEval = await _searchWithStockfish(
              engine: sfEngine,
              uciMoves: [...uciHistory.sublist(0, i + 1), capMove.uci],
              limit: const SearchLimit.movetime(Duration(milliseconds: 280)),
              timeout: const Duration(milliseconds: 950),
              multiPv: 1,
              gameToken: gameToken,
              threads: reviewThreads,
            );
            refPv = refEval.pv;
            refMoverCp = refEval.bestCp;
          }
          if (refPv.isEmpty) {
            final fb = _fallbackEvalPosition(afterCap);
            refPv = fb.pv;
          }
          final pMoves = <NormalMove>[capMove];
          final pSans = <String>[capRes.$2];
          final pNotes = <String>[
            'If ${opp == Side.white ? "White" : "Black"} takes with ${capRes.$2}...',
          ];
          Position cur = afterCap;
          for (int k = 0; k < refPv.length && k < 5; k++) {
            final rm = refPv[k];
            if (!cur.isLegal(rm)) break;
            final rr = cur.makeSan(rm);
            pMoves.add(rm);
            pSans.add(rr.$2);
            if (rr.$1.isCheckmate) {
              pNotes.add('...${rr.$2} is checkmate!');
              break;
            } else if (k == 0) {
              final refLineNote = (refMoverCp == null || refMoverCp >= 350)
                  ? '...${rr.$2} crashes through with a winning advantage!'
                  : (refMoverCp >= 100
                      ? '...${rr.$2} keeps strong compensation and pressure!'
                      : '...${rr.$2} holds the tactical balance!');
              pNotes.add(refLineNote);
            } else if (rr.$1.isCheck) {
              pNotes.add('${rr.$2} keeps the king under check.');
            } else if (refMoverCp != null && refMoverCp < 120) {
              pNotes.add('${rr.$2} keeps the position dynamically balanced.');
            } else {
              pNotes.add('${rr.$2} maintains strong tactical pressure.');
            }
            cur = rr.$1;
          }
          proofMoves = pMoves;
          proofSans = pSans;
          proofNotes = pNotes;
          final refKey = pSans.length >= 2 ? pSans[1] : null;
          final sacPiece = sacSquare != null ? after.board.pieceAt(sacSquare) : null;
          final sacName = sacPiece != null ? _roleName(sacPiece.role) : 'piece';
          final refFavorsUs = refMoverCp == null || refMoverCp >= 100;
          final refDecisive = refMoverCp != null && refMoverCp >= 350;
          if (type == ReviewMoveType.tricky) {
            richExplanation = (refKey != null && refFavorsUs)
                ? 'Sets a trap! If ${capRes.$2} takes the bait, $refKey answers sharply.'
                : 'Sharp practical move — tap Show to explore what happens after ${capRes.$2}.';
          } else {
            richExplanation = refKey != null
                ? (refDecisive
                    ? '${_coach.brilliantLead}! Offers the $sacName — if ${capRes.$2}, $refKey keeps a decisive attack.'
                    : (refFavorsUs
                        ? '${_coach.brilliantLead}! Offers the $sacName — if ${capRes.$2}, $refKey keeps strong compensation.'
                        : '${_coach.brilliantLead}! Offers the $sacName — if ${capRes.$2}, $refKey holds the tactical balance.'))
                : '${_coach.brilliantLead}! Offers the $sacName to keep the initiative. Tap Show to inspect.';
          }
        } else {
          final afterPv = eAfterOpp.pv;
          final pMoves = <NormalMove>[];
          final pSans = <String>[];
          final pNotes = <String>[];
          Position cur = after;
          for (int k = 0; k < afterPv.length && k < 5; k++) {
            final rm = afterPv[k];
            if (!cur.isLegal(rm)) break;
            final rr = cur.makeSan(rm);
            pMoves.add(rm);
            pSans.add(rr.$2);
            if (rr.$1.isCheckmate) {
              pNotes.add('${rr.$2} delivers checkmate!');
              break;
            } else if (k == 0) {
              pNotes.add(playedWpAfter < 62.0
                  ? 'Best reply is ${rr.$2} in a tense position.'
                  : 'Best reply is ${rr.$2}, facing tough pressure.');
            } else if (k == 1) {
              pNotes.add(playedWpAfter >= 65.0
                  ? 'Then ${rr.$2} seals the advantage!'
                  : 'Then ${rr.$2} holds the position together.');
            } else {
              pNotes.add(playedWpAfter >= 65.0
                  ? '${rr.$2} keeps strong control.'
                  : '${rr.$2} keeps things solid.');
            }
            cur = rr.$1;
          }
          proofMoves = pMoves;
          proofSans = pSans;
          proofNotes = pNotes;
          if (type == ReviewMoveType.great) {
            final isSave = ((secondWp != null && secondWp <= 35.0) || oppPrevWp < 40.0) && playedWpAfter < 62.0;
            final isWin = playedWpAfter >= 65.0;
            richExplanation = pSans.isNotEmpty
                ? (isSave
                    ? '${_coach.greatLead}! Crucial defensive find — saves a tough position against ${pSans.first}.'
                    : (isWin
                        ? '${_coach.greatLead}! Only move keeping a winning edge after ${pSans.first}.'
                        : '${_coach.greatLead}! Only move keeping a slight edge against ${pSans.first}.'))
                : (isSave
                    ? '${_coach.greatLead}! The only move holding the position together.'
                    : (isWin
                        ? '${_coach.greatLead}! The only winning continuation.'
                        : '${_coach.greatLead}! The only move keeping control.'));
          } else if (type == ReviewMoveType.tricky) {
            richExplanation = pSans.isNotEmpty
                ? 'Sets a tactical threat — watch ${pSans.first} closely. Tap Show to inspect.'
                : 'Creates a tricky practical threat. Tap Show to inspect.';
          } else {
            richExplanation = playedWpAfter < 58.0
                ? '${_coach.brilliantLead}! Bold sacrifice that holds the tactical balance. Tap Show to see the line.'
                : '${_coach.brilliantLead}! Creates a powerful tactical threat. Tap Show to see the line.';
          }
        }
      } else if (type == ReviewMoveType.blunder || type == ReviewMoveType.mistake) {
        // Show HOW the opponent PUNISHES the blunder/mistake starting AFTER the move!
        // (Tap "Best" button to compare the stronger move from BEFORE!)
        proofStart = after;
        final punishPv = eAfterOpp.pv;
        final pMoves = <NormalMove>[];
        final pSans = <String>[];
        final pNotes = <String>[];
        Position cur = after;
        for (int k = 0; k < punishPv.length && k < 5; k++) {
          final rm = punishPv[k];
          if (!cur.isLegal(rm)) break;
          final rr = cur.makeSan(rm);
          pMoves.add(rm);
          pSans.add(rr.$2);
          final wonPiece = k == 0 ? cur.board.pieceAt(rm.to) : null;
          if (rr.$1.isCheckmate) {
            pNotes.add('${rr.$2} is checkmate!');
            break;
          } else if (k == 0) {
            pNotes.add(wonPiece != null
                ? 'Opponent wins your ${_roleName(wonPiece.role)} with ${rr.$2}!'
                : 'Opponent punishes this with ${rr.$2}!');
          } else if (k == 1) {
            pNotes.add('After ${rr.$2}, the position stays tough.');
          } else {
            pNotes.add(playedWpAfter < 45.0
                ? 'Then ${rr.$2} keeps winning pressure.'
                : 'Then ${rr.$2} keeps strong pressure.');
          }
          cur = rr.$1;
        }
        if (pMoves.isNotEmpty) {
          proofMoves = pMoves;
          proofSans = pSans;
          proofNotes = pNotes;
        } else {
          proofStart = before;
          proofMoves = pvMoves.take(5).toList();
          proofSans = pvSan.take(5).toList();
          final bestReason = (bestMv != null && before.isLegal(bestMv) && bestSan != null)
              ? ChessReviewClassifier.explainMove(
                  before: before,
                  after: before.play(bestMv),
                  move: bestMv,
                  san: bestSan,
                  type: ChessMoveClass.best,
                  bestSan: bestSan,
                  dropCp: 0,
                  mateShortening: false,
                  delayedMate: false,
                  playedWpAfter: bestWp,
                  bestWp: bestWp,
                )
              : null;
          proofNotes = [
            for (int k = 0; k < proofSans.length; k++)
              k == 0 ? (bestReason ?? 'Better move was ${proofSans[k]}.') : 'Then ${proofSans[k]}.',
          ];
        }
      } else if (type == ReviewMoveType.miss || type == ReviewMoveType.inaccuracy) {
        proofStart = before;
        proofMoves = pvMoves.take(5).toList();
        proofSans = pvSan.take(5).toList();
        final bestReason = (bestMv != null && before.isLegal(bestMv) && bestSan != null)
            ? ChessReviewClassifier.explainMove(
                before: before,
                after: before.play(bestMv),
                move: bestMv,
                san: bestSan,
                type: ChessMoveClass.best,
                bestSan: bestSan,
                dropCp: 0,
                mateShortening: false,
                delayedMate: false,
                playedWpAfter: bestWp,
                bestWp: bestWp,
              )
            : null;
        final altOutcome = bestWp >= 62.0
            ? 'keeps a strong edge.'
            : (bestWp >= 45.0 ? 'keeps the game solid and equal.' : 'resists much better.');
        proofNotes = [
          for (int k = 0; k < proofSans.length; k++)
            k == 0 ? (bestReason ?? 'Better move was ${proofSans[k]}.') : 'Then ${proofSans[k]} $altOutcome',
        ];
      }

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
          explanation: richExplanation,
          highlights: highlights,
          moveAcc: mvAcc,
          principle: principlePair.$1,
          principleLesson: principlePair.$2,
          trickyTag: trickyTag,
          proofStart: proofStart,
          proofMoves: proofMoves,
          proofSans: proofSans,
          proofNotes: proofNotes,
          isSacrifice: isSac,
          secondWpLoss: secondWpLoss,
          depth: (eBefore.depth > 0 && eAfterOpp.depth > 0)
              ? math.min(eBefore.depth, eAfterOpp.depth)
              : (eBefore.depth > 0 ? eBefore.depth : eAfterOpp.depth),
          threatMove: threatMv,
          isOutOfBook: isOutOfBook,
        ),
      );
      prevCaptureSq = isCapture ? mv.to : null;
    }
    _stopActiveEngine();
    if (_cancelled || !mounted) return;
    final wAcc = _gameAccuracyDouble(whiteMoveScores, whiteMoveVols);
    final bAcc = _gameAccuracyDouble(blackMoveScores, blackMoveVols);
    final wRatingRes = ChessReviewClassifier.estimateGameRating(
      wAcc,
      oppElo: hasRealBlack ? bBaseElo : null,
      resultScore: _resultScoreFor(Side.white),
    );
    final bRatingRes = ChessReviewClassifier.estimateGameRating(
      bAcc,
      oppElo: hasRealWhite ? wBaseElo : null,
      resultScore: _resultScoreFor(Side.black),
    );
    setState(() {
      _plies = result;
      _analyzing = false;
      _progress = 1.0;
      _showSummary = true;
      _cursor = result.isEmpty ? -1 : 0;
      _whiteAccuracy = wAcc;
      _blackAccuracy = bAcc;
      _whiteElo = wRatingRes.rating;
      _blackElo = bRatingRes.rating;
      _hasRealWhiteElo = wRatingRes.hasRealElo;
      _hasRealBlackElo = bRatingRes.hasRealElo;
      _wOpenAcc = _gameAccuracyDouble(wOpen, wOpenV).round();
      _wMidAcc = _gameAccuracyDouble(wMid, wMidV).round();
      _wEndAcc = _gameAccuracyDouble(wEnd, wEndV).round();
      _bOpenAcc = _gameAccuracyDouble(bOpen, bOpenV).round();
      _bMidAcc = _gameAccuracyDouble(bMid, bMidV).round();
      _bEndAcc = _gameAccuracyDouble(bEnd, bEndV).round();
      _wHasOpen = wOpen.isNotEmpty;
      _wHasMid = wMid.isNotEmpty;
      _wHasEnd = wEnd.isNotEmpty;
      _bHasOpen = bOpen.isNotEmpty;
      _bHasMid = bMid.isNotEmpty;
      _bHasEnd = bEnd.isNotEmpty;
      _detectedOpening = openingLabels.lastWhere(
        (s) => s.trim().isNotEmpty,
        orElse: () => widget.openingName,
      );
      _mistakesSaved = false;
    });
    _syncBoard(playSound: false);
    if (_voiceOn && result.isNotEmpty) {
      VoiceCoach.speak(_summaryCoachLine(), rate: _coach.voiceRateFactor, pitch: _coach.voicePitch, coachId: _coach.id, force: false, interrupt: true);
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
    return _activePly?.after ?? _startPosition;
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
      _playReviewFeedbackSfx(ply.type);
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
      _showNotes = const [];
    });
    if (sync) _syncBoard(playSound: false);
  }
  void _jumpShowStep(int step) {
    if (!_showingLine || _showMoves.isEmpty) return;
    final clamped = step.clamp(1, _showMoves.length);
    setState(() => _showStep = clamped);
    final mv = _showMoves[clamped - 1];
    ref.read(moveFeedbackServiceProvider).replayedMove(SanMove(_showSans[clamped - 1], mv));
    _syncBoard(playSound: false);
    if (_voiceOn && clamped - 1 < _showNotes.length) {
      VoiceCoach.speak(
        _showNotes[clamped - 1],
        rate: _coach.voiceRateFactor,
        pitch: _coach.voicePitch,
        coachId: _coach.id,
        force: true,
        interrupt: true,
      );
    }
  }

  /// Manual step-by-step interactive Show line (NO auto-advance timer!).
  /// Lets beginners click each move chip in the Coach dialogue one by one.
  void _startShowLine({bool forceBestFromBefore = false}) {
    final ply = _activePly;
    if (ply == null) return;
    final useProof = !forceBestFromBefore && ply.proofMoves.isNotEmpty && ply.proofStart != null;
    final startPos = useProof ? ply.proofStart! : ply.before;
    final moves = useProof
        ? ply.proofMoves
        : (ply.pvMoves.isNotEmpty
            ? ply.pvMoves
            : (ply.bestMove != null ? [ply.bestMove!] : <NormalMove>[]));
    if (moves.isEmpty) return;
    final positions = <Position>[startPos];
    final validMoves = <NormalMove>[];
    final validSans = <String>[];
    final validNotes = <String>[];
    Position cur = startPos;
    for (int k = 0; k < moves.length && k < 6; k++) {
      final m = moves[k];
      if (!cur.isLegal(m)) break;
      final res = cur.makeSan(m);
      validMoves.add(m);
      validSans.add(res.$2);
      validNotes.add(
        useProof && k < ply.proofNotes.length
            ? ply.proofNotes[k]
            : (k == 0 ? 'Best move was ${res.$2}.' : 'Then ${res.$2} continues nicely.'),
      );
      positions.add(res.$1);
      cur = res.$1;
    }
    if (validMoves.isEmpty) return;
    _showTimer?.cancel();
    setState(() {
      _retryMode = false;
      _retryFeedback = '';
      _showingLine = true;
      _showStep = 1;
      _showPositions = positions;
      _showMoves = validMoves;
      _showSans = validSans;
      _showNotes = validNotes;
    });
    ref.read(moveFeedbackServiceProvider).replayedMove(SanMove(validSans.first, validMoves.first));
    if (_voiceOn && validNotes.isNotEmpty) {
      VoiceCoach.speak(
        validNotes.first,
        rate: _coach.voiceRateFactor,
        pitch: _coach.voicePitch,
        coachId: _coach.id,
        force: true,
        interrupt: true,
      );
    }
    _syncBoard(playSound: false);
  }

  static bool _sameMove(Position pos, NormalMove a, NormalMove b) {
    if (a.from == b.from && a.to == b.to && a.promotion == b.promotion) return true;
    final normA = pos.normalizeMove(a);
    final normB = pos.normalizeMove(b);
    return normA is NormalMove &&
        normB is NormalMove &&
        normA.from == normB.from &&
        normA.to == normB.to &&
        normA.promotion == normB.promotion;
  }

  void _playReviewFeedbackSfx(ReviewMoveType type) {
    _sfxTimer?.cancel();
    if (!_feedbackSfxOn) return;
    final Sound? sound = switch (type) {
      ReviewMoveType.brilliant => Sound.reviewBrilliant,
      ReviewMoveType.tricky => Sound.reviewGreat,
      _ => null,
    };
    if (sound == null) return;
    // Play immediately with zero artificial timer delay (already preloaded in RAM).
    ref.read(soundServiceProvider).play(
      sound,
      volume: type == ReviewMoveType.brilliant ? 0.95 : 0.88,
    );
  }

  void _stopAutoPlay({bool silent = false}) {
    _autoTimer?.cancel();
    _autoGen++;
    if (!_autoPlay) return;
    if (!silent && mounted) {
      setState(() => _autoPlay = false);
    } else {
      _autoPlay = false;
    }
  }

  void _toggleAutoPlay() {
    if (_plies.isEmpty) return;
    if (_autoPlay) {
      _stopAutoPlay();
      VoiceCoach.stop();
      return;
    }
    _voiceDelayTimer?.cancel();
    _stopShowLine(sync: false);
    setState(() {
      _autoPlay = true;
      _retryMode = false;
      _retryFeedback = '';
    });
    final startIdx = _cursor >= _plies.length - 1 ? 0 : (_cursor < 0 ? 0 : _cursor + 1);
    _goTo(startIdx, speak: _voiceOn, fromAuto: true);
  }

  void _scheduleAutoAdvance(int gen, {required bool waitForVoice}) {
    _autoTimer?.cancel();
    if (!_autoPlay || !mounted || gen != _autoGen) return;
    if (_cursor >= _plies.length - 1) {
      _stopAutoPlay();
      return;
    }
    final ply = _activePly;
    final extraMs = (ply != null && (ply.type.isCelebration || ply.type.isRetryable)) ? 850 : 0;
    final waitMs = waitForVoice ? 35000 : (_autoDelayMs + extraMs);
    _autoTimer = Timer(Duration(milliseconds: waitMs), () {
      if (!_autoPlay || !mounted || gen != _autoGen || _showSummary || _showingLine || _retryMode) {
        return;
      }
      if (_cursor < _plies.length - 1) {
        _goTo(_cursor + 1, speak: _voiceOn, fromAuto: true);
      } else {
        _stopAutoPlay();
      }
    });
  }

  void _onVoiceNarrationDone() {
    if (!_autoPlay || !mounted || _showSummary || _showingLine || _retryMode) return;
    final gen = _autoGen;
    _autoTimer?.cancel();
    if (_cursor >= _plies.length - 1) {
      _autoTimer = Timer(const Duration(milliseconds: 550), () {
        if (mounted && gen == _autoGen) _stopAutoPlay();
      });
      return;
    }
    _autoTimer = Timer(const Duration(milliseconds: 480), () {
      if (!_autoPlay || !mounted || gen != _autoGen || _showSummary || _showingLine || _retryMode) {
        return;
      }
      _goTo(_cursor + 1, speak: _voiceOn, fromAuto: true);
    });
  }

  String _buildFullPgn({bool annotated = false}) {
    final buf = StringBuffer();
    buf.writeln('[Event "${widget.platformLabel} Review"]');
    final safeWhite = widget.whiteName.replaceAll('"', "'");
    final safeBlack = widget.blackName.replaceAll('"', "'");
    buf.writeln('[White "$safeWhite"]');
    buf.writeln('[Black "$safeBlack"]');
    if (widget.whiteElo != null) buf.writeln('[WhiteElo "${widget.whiteElo}"]');
    if (widget.blackElo != null) buf.writeln('[BlackElo "${widget.blackElo}"]');
    final res = ChessReviewClassifier.normalizePgnResult(
      widget.resultLabel,
      userSide: widget.userSide,
    );
    buf.writeln('[Result "$res"]');
    final fen = widget.initialFen?.trim();
    if (fen != null && fen.isNotEmpty) {
      buf.writeln('[SetUp "1"]');
      buf.writeln('[FEN "$fen"]');
    }
    buf.writeln();
    for (int i = 0; i < _plies.length; i++) {
      final p = _plies[i];
      if (i == 0 && p.before.turn == Side.black) {
        buf.write('${p.before.fullmoves}... ${p.san}');
      } else if (p.before.turn == Side.white) {
        buf.write('${p.before.fullmoves}. ${p.san}');
      } else {
        buf.write(p.san);
      }
      if (annotated) {
        final nag = switch (p.type) {
          ReviewMoveType.brilliant => r' $3',
          ReviewMoveType.great => r' $1',
          ReviewMoveType.inaccuracy => r' $6',
          ReviewMoveType.mistake => r' $2',
          ReviewMoveType.blunder => r' $4',
          ReviewMoveType.miss => r' $2',
          _ => '',
        };
        buf.write(nag);
        if (p.explanation.trim().isNotEmpty && p.type != ReviewMoveType.book) {
          final safeNote = p.explanation.replaceAll('{', '(').replaceAll('}', ')');
          buf.write(' {$safeNote}');
        }
      }
      buf.write(' ');
    }
    buf.write(res);
    return buf.toString();
  }

  void _openLichessAnalysis() {
    _stopAutoPlay();
    _stopShowLine(sync: false);
    VoiceCoach.stop();
    final pgn = _buildFullPgn();
    final targetCursor = (_cursor + 1).clamp(0, _plies.length);
    Navigator.of(context).push(
      AnalysisScreen.buildRoute(
        AnalysisOptions.pgn(
          id: const StringId('chessmate_review_to_lichess'),
          orientation: _orientation,
          pgn: pgn,
          variant: Variant.standard,
          isComputerAnalysisAllowed: true,
          initialMoveCursor: targetCursor,
        ),
      ),
    );
  }

  String _oneLineSpeakText(_ReviewPly ply) {
    final clean = ply.explanation.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.isEmpty) return '${ply.san} ${ply.type.verdictPhrase}.';
    final firstSentenceEnd = clean.indexOf(RegExp(r'[.!?](?:\s|$)'));
    var short = firstSentenceEnd != -1 ? clean.substring(0, firstSentenceEnd + 1) : clean;
    final words = short.split(' ');
    if (words.length > 16) {
      short = '${words.take(16).join(' ')}.';
    }
    return '${ply.san}. $short';
  }

  void _showMoveExplainSheet(_ReviewPly ply) {
    _stopAutoPlay(silent: true);
    final evalText = ply.mateWhite != null
        ? (ply.mateWhite == 0 ? 'Checkmate' : 'M${ply.mateWhite!.abs()}')
        : '${ply.evalWhiteCp >= 0 ? '+' : ''}${(ply.evalWhiteCp / 100.0).toStringAsFixed(2)}';
    final moveRole = ply.before.turn == Side.white ? 'White' : 'Black';
    final epStr = '${ply.moveAcc.round()}% move accuracy';
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF211F1C),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _ReviewBadgeCircle(type: ply.type, size: 36, glow: false),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$moveRole played ${ply.san} · ${ply.type.label}',
                          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Eval $evalText · $epStr',
                          style: TextStyle(color: ply.type.color, fontSize: 12.5, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Read aloud',
                    icon: const Icon(Icons.volume_up_rounded, color: Color(0xFF1BACA6)),
                    onPressed: () => VoiceCoach.speak(
                      '${ply.san} ${ply.type.verdictPhrase}. ${ply.explanation}',
                      rate: _coach.voiceRateFactor,
                      pitch: _coach.voicePitch,
                      coachId: _coach.id,
                      force: true,
                      interrupt: true,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Text(
                'What this move did',
                style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                ply.explanation,
                style: const TextStyle(color: Colors.white, fontSize: 14.5, height: 1.45),
              ),
              if (ply.principleLesson.trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    ply.principleLesson.trim(),
                    style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.35),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white24),
                      ),
                      icon: const Icon(Icons.volume_up_outlined, size: 18),
                      label: const Text('Hear Coach'),
                      onPressed: () => VoiceCoach.speak(
                        '${ply.san} ${ply.type.verdictPhrase}. ${ply.explanation}',
                        rate: _coach.voiceRateFactor,
                        pitch: _coach.voicePitch,
                        coachId: _coach.id,
                        force: true,
                        interrupt: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFF81B64C)),
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('Got it', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _startReviewFromSummary() {
    _stopAutoPlay(silent: true);
    VoiceCoach.stop();
    setState(() {
      _hasStartedReview = true;
      _showSummary = false;
      _autoPlay = _plies.isNotEmpty;
    });
    if (_plies.isNotEmpty) {
      _goTo(0, speak: _voiceOn, fromAuto: true);
    }
  }

  void _goTo(int nextCursor, {bool speak = false, bool fromAuto = false}) {
    if (!fromAuto) _stopAutoPlay(silent: true);
    _stopShowLine(sync: false);
    final clamped = nextCursor.clamp(-1, _plies.length - 1);
    setState(() {
      _cursor = clamped;
      _retryMode = false;
      _retryFeedback = '';
      _retryAttempts = 0;
    });
    _syncBoard(playSound: clamped >= 0);
    _triggerBadgeAnimation();
    _scrollStripTo(clamped);
    final ply = _activePly;
    final willSpeak = (speak || _voiceOn) && ply != null;
    if (willSpeak) {
      final hasCelebrationSfx = _feedbackSfxOn &&
          (ply.type == ReviewMoveType.brilliant || ply.type == ReviewMoveType.tricky);
      final speakText = _oneLineSpeakText(ply);
      if (hasCelebrationSfx) {
        _voiceDelayTimer?.cancel();
        _voiceDelayTimer = Timer(const Duration(milliseconds: 450), () {
          if (!mounted || _cursor != clamped) return;
          VoiceCoach.speak(
            speakText,
            rate: _coach.voiceRateFactor,
            pitch: _coach.voicePitch,
            coachId: _coach.id,
            force: true,
            interrupt: true,
          );
        });
      } else {
        VoiceCoach.speak(
          speakText,
          rate: _coach.voiceRateFactor,
          pitch: _coach.voicePitch,
          coachId: _coach.id,
          force: true,
          interrupt: true,
        );
      }
    }
    if (fromAuto && _autoPlay) {
      _scheduleAutoAdvance(_autoGen, waitForVoice: willSpeak);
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
        ChessReviewClassifier.sameMove(ply.before, candidate, ply.bestMove!);
    final candAfter = ply.before.play(candidate);
    final isMateRetry = candAfter.isCheckmate;
    final isStrongAlt = !isBest &&
        !isMateRetry &&
        ply.secondMove != null &&
        ply.secondWpLoss != null &&
        ply.secondWpLoss! <= 3.0 &&
        ChessReviewClassifier.sameMove(ply.before, candidate, ply.secondMove!);
    if (isBest || isMateRetry || isStrongAlt) {
      final candSan = ply.before.makeSan(candidate).$2;
      ref.read(soundServiceProvider).play(Sound.confirmation);
      setState(() {
        _retryMode = false;
        _retryAttempts = 0;
        _retriedFixed.add(ply.plyIndex);
        final principleSuffix = ply.principle.isNotEmpty ? ' (${ply.principle})' : '';
        _retryFeedback = isBest
            ? 'Spot on! That was the exact Best move: ${ply.bestSan ?? candSan}.$principleSuffix'
            : (isMateRetry
                ? 'Checkmate! $candSan ends the game immediately.'
                : 'Strong alternative! $candSan is nearly as strong, though ${ply.bestSan ?? "the engine choice"} was the top move.');
      });
      _syncBoard(playSound: false);
      if (_voiceOn) VoiceCoach.speak(_retryFeedback, rate: _coach.voiceRateFactor, pitch: _coach.voicePitch, coachId: _coach.id, force: true, interrupt: true);
    } else {
      ref.read(soundServiceProvider).play(Sound.error);
      final nextAttempt = _retryAttempts + 1;
      String hint = 'Not quite — look for a stronger candidate move!';
      if (ply.bestMove != null) {
        final bm = ply.bestMove!;
        final bestPiece = ply.before.board.pieceAt(bm.from);
        final pieceName = bestPiece != null ? _roleName(bestPiece.role) : 'piece';
        if (nextAttempt == 1) {
          hint = 'Hint: try moving your $pieceName on ${bm.from.name}.';
        } else {
          hint = 'Try ${ply.bestSan ?? "the best move"} (${bm.from.name}→${bm.to.name}) or tap Best.';
        }
      }
      setState(() {
        _retryAttempts = nextAttempt;
        _retryFeedback = hint;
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
      if (mateWhite == 0) {
        final r = widget.resultLabel.trim();
        return (r.isEmpty || r == '*') ? '#' : r;
      }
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
      if (_showStep > 0 && _showStep - 1 < _showMoves.length) {
        final cur = _showMoves[_showStep - 1];
        final curBefore = _showStep - 1 < _showPositions.length ? _showPositions[_showStep - 1] : _activePos;
        final dest = visualMoveDestSquare(curBefore, cur);
        return {
          Arrow(color: const Color(0xFFF5A623), orig: cur.from, dest: dest),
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
      threatMove: p.threatMove,
      type: p.type,
    );
  }

  Future<void> _maybeLoadTablebase() async {
    if (!_useTablebase) return;
    if (!ref.read(isDeviceOnlineProvider)) return;
    final pos = _activePos;
    if (pos.board.occupied.squares.length > 7) return;
    final fen = pos.fen;
    if (_tbByFen.containsKey(fen)) return;
    final res = await ChessReviewApis.fetchTablebase(fen);
    if (res == null || !mounted) return;
    setState(() => _tbByFen[fen] = res);
  }

  Future<void> _openExplorerSheet() async {
    if (!ref.read(isDeviceOnlineProvider)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Offline — Opening Explorer requires an internet connection.')),
      );
      return;
    }
    final pos = _activePos;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF262421),
      showDragHandle: true,
      builder: (ctx) => FutureBuilder<ExplorerResponse?>(
        future: ChessReviewApis.fetchOpeningExplorer(pos.fen),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const SizedBox(
              height: 220,
              child: Center(child: CircularProgressIndicator(color: Color(0xFF81B64C))),
            );
          }
          final data = snap.data;
          if (data == null || data.moves.isEmpty) {
            return const SizedBox(
              height: 180,
              child: Center(
                child: Text(
                  'No opening explorer data for this position.',
                  style: TextStyle(color: Colors.white70),
                ),
              ),
            );
          }
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${data.source} Explorer${data.openingName != null ? " · ${data.openingName}" : ""}',
                    style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  for (final m in data.moves.take(7))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 58,
                            child: Text(m.san, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5)),
                          ),
                          SizedBox(
                            width: 56,
                            child: Text('${m.total}', style: const TextStyle(color: Colors.white54, fontSize: 11.5)),
                          ),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: SizedBox(
                                height: 10,
                                child: Row(
                                  children: [
                                    if (m.whitePct > 0) Expanded(flex: m.whitePct.round().clamp(1, 100), child: Container(color: const Color(0xFFEDEDED))),
                                    if (m.drawPct > 0) Expanded(flex: m.drawPct.round().clamp(1, 100), child: Container(color: const Color(0xFF7D7B78))),
                                    if (m.blackPct > 0) Expanded(flex: m.blackPct.round().clamp(1, 100), child: Container(color: const Color(0xFF3E3B37))),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${m.whitePct.round()}%/${m.drawPct.round()}%/${m.blackPct.round()}%',
                            style: const TextStyle(color: Colors.white70, fontSize: 10.5),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _openSelfAnalysisSheet() async {
    final pos = _activePos;
    final ply = _activePly;
    final candidates = <(String, String)>[];
    if (ply != null && ply.pvSan.isNotEmpty) {
      final cpWhite = ply.evalWhiteCp;
      candidates.add((_formatEval(cpWhite, ply.mateWhite), ply.pvSan.take(6).join(' ')));
    }
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF262421),
      showDragHandle: true,
      builder: (ctx) => FutureBuilder<List<(String, String)>>(
        future: () async {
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
            final eng = await ref.read(engineProvider(spec).future).timeout(const Duration(seconds: 5));
            if (eng.isDead) return candidates;
            final byPv = <int, UciInfo>{};
            final req = SearchRequest(
              initialPosition: pos,
              moves: IList(const <UCIMove>[]),
              variant: Variant.standard,
              limit: const SearchLimit.movetime(Duration(milliseconds: 1400)),
              threads: 2,
              multiPv: 3,
              game: Object(),
            );
            final search = eng.search(req);
            final sub = search.infos.listen((info) {
              final cur = byPv[info.multiPv];
              if (cur == null || info.depth >= cur.depth) {
                byPv[info.multiPv] = info;
              }
            });
            await search.bestMove.timeout(const Duration(milliseconds: 3500), onTimeout: () {
              search.stop();
              return null;
            });
            await sub.cancel();
            final lines = <(String, String)>[];
            final keys = byPv.keys.toList()..sort();
            for (final k in keys.take(3)) {
              final info = byPv[k]!;
              final mvs = <NormalMove>[];
              for (final u in info.pv.take(7)) {
                final mv = Move.parse(u);
                if (mv is NormalMove) mvs.add(mv);
              }
              final sanLine = _pvToSan(pos, mvs).join(' ');
              final whiteCp = pos.turn == Side.white ? (info.cp ?? 0) : -(info.cp ?? 0);
              final whiteMate = info.mate == null ? null : (pos.turn == Side.white ? info.mate! : -info.mate!);
              lines.add((_formatEval(whiteCp, whiteMate), 'D${info.depth} · $sanLine'));
            }
            return lines.isNotEmpty ? lines : candidates;
          } catch (_) {
            return candidates;
          }
        }(),
        builder: (context, snap) {
          final lines = snap.data ?? candidates;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text('Self-Analysis (Multi-PV)', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
                      const Spacer(),
                      if (snap.connectionState == ConnectionState.waiting)
                        const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF81B64C))),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (lines.isEmpty)
                    const Text('Calculating top candidate lines...', style: TextStyle(color: Colors.white70))
                  else
                    for (int i = 0; i < lines.length; i++)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF33312E),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: i == 0 ? const Color(0xFF81B64C) : const Color(0xFF4B4945),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(lines[i].$1, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(lines[i].$2, style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.3)),
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _finishVsCoachFromHere() {
    _stopAutoPlay(silent: true);
    _stopShowLine(sync: false);
    VoiceCoach.stop();
    Navigator.of(context).push(
      CoachModeScreen.buildRoute(
        initialFen: _activePos.fen,
        initialSide: widget.userSide,
        focusOpeningTitle: _detectedOpening.isNotEmpty ? _detectedOpening : widget.openingName,
        enableOpeningGuide: false,
      ),
    );
  }

  void _retryMistakesFromSummary() {
    final idx = _plies.indexWhere(
      (p) => p.before.turn == widget.userSide && p.type.isRetryable,
    );
    if (idx < 0) return;
    final ply = _plies[idx];
    setState(() {
      _hasStartedReview = true;
      _showSummary = false;
    });
    _goTo(idx, speak: false);
    setState(() {
      _retryMode = true;
      _retryAttempts = 0;
      _retryFeedback = 'Play a stronger move than ${ply.san} on the board!';
    });
    _syncBoard(playSound: false);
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
    final darkTheme = ThemeData.dark().copyWith(
      scaffoldBackgroundColor: const Color(0xFF302E2B),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF262421),
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
      ),
      colorScheme: const ColorScheme.dark(
        primary: Color(0xFF81B64C),
        surface: Color(0xFF302E2B),
        surfaceContainerLow: Color(0xFF262421),
        surfaceContainerHigh: Color(0xFF3D3B37),
      ),
    );
    return Theme(
      data: darkTheme,
      child: Scaffold(
        backgroundColor: const Color(0xFF302E2B),
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
            onPressed: () {
              _stopAutoPlay(silent: true);
              if (!_analyzing && !_showSummary) {
                _stopShowLine(sync: false);
                VoiceCoach.stop();
                setState(() => _showSummary = true);
              } else {
                Navigator.of(context).pop();
              }
            },
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Game Review', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              if (_detectedOpening.trim().isNotEmpty && !_analyzing)
                Text(
                  _detectedOpening,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: Colors.white60, fontWeight: FontWeight.w500),
                ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Open Full Analysis Board',
              icon: const Icon(Icons.biotech_rounded, color: Colors.white),
              onPressed: _analyzing || _plies.isEmpty ? null : _openLichessAnalysis,
            ),
            if (!_analyzing)
              IconButton(
                tooltip: 'Review Settings',
                icon: const Icon(Icons.settings_rounded, color: Colors.white),
                onPressed: _openReviewMenuSheet,
              ),
          ],
        ),
        body: _analyzing
            ? _buildLoadingScreen()
            : _showSummary
                ? _buildSummaryScreen()
                : _buildMoveReviewScreen(),
      ),
    );
  }

  Future<void> _openReviewMenuSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF262421),
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Coach Personality',
                    style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (final persona in kCoachPersonalities)
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () async {
                              Navigator.of(ctx).pop();
                              setState(() => _coach = persona);
                              await StudioStore.setCoachStyle(persona.id);
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                              child: Column(
                                children: [
                                  CoachAvatarWidget(
                                    persona: persona,
                                    size: 46,
                                    showBorder: persona.id == _coach.id,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    persona.name.replaceFirst('Coach ', ''),
                                    maxLines: 1,
                                    style: TextStyle(
                                      color: persona.id == _coach.id ? persona.accentColor : Colors.white70,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: Colors.white12),
            ListTile(
              leading: const Icon(Icons.bookmark_add_outlined, color: Color(0xFF81B64C)),
              title: Text(
                _mistakesSaved ? 'Mistakes Saved to Notebook' : 'Save Mistakes to Notebook',
                style: const TextStyle(color: Colors.white),
              ),
              onTap: _mistakesSaved
                  ? null
                  : () {
                      Navigator.of(ctx).pop();
                      _saveAllMistakes();
                    },
            ),
            ListTile(
              leading: const Icon(Icons.biotech_rounded, color: Color(0xFF81B64C)),
              title: const Text('Full Analysis Board', style: TextStyle(color: Colors.white)),
              subtitle: const Text('Full Stockfish lines, Opening Explorer & study tools', style: TextStyle(color: Colors.white54, fontSize: 11.5)),
              onTap: _plies.isEmpty
                  ? null
                  : () {
                      Navigator.of(ctx).pop();
                      _openLichessAnalysis();
                    },
            ),
            ListTile(
              leading: const Icon(Icons.school_outlined, color: Colors.white70),
              title: const Text('Practice in Coach Mode', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.of(ctx).pop();
                _stopAutoPlay(silent: true);
                _stopShowLine(sync: false);
                Navigator.of(context).push(
                  CoachModeScreen.buildRoute(
                    initialMoves: widget.sanMoves.take(math.min(widget.sanMoves.length, 16)).toList(),
                    initialSide: widget.userSide,
                    focusOpeningTitle: _detectedOpening.isNotEmpty ? _detectedOpening : widget.openingName,
                    enableOpeningGuide: true,
                  ),
                );
              },
            ),
            ListTile(
              leading: Icon(_voiceOn ? Icons.record_voice_over_rounded : Icons.voice_over_off_rounded, color: Colors.white),
              title: Text(_voiceOn ? 'Mute Coach Voice' : 'Enable Coach Voice', style: const TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.of(ctx).pop();
                final next = !_voiceOn;
                setState(() => _voiceOn = next);
                VoiceCoach.setEnabled(next);
                StudioStore.setCoachAutoVoice(next);
                if (!next) VoiceCoach.stop();
              },
            ),
            ListTile(
              leading: Icon(_feedbackSfxOn ? Icons.music_note_rounded : Icons.music_off_rounded, color: _feedbackSfxOn ? const Color(0xFF1BACA6) : Colors.white70),
              title: Text(_feedbackSfxOn ? 'Mute Brilliant & Tricky SFX' : 'Enable Brilliant & Tricky SFX', style: const TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.of(ctx).pop();
                final next = !_feedbackSfxOn;
                setState(() => _feedbackSfxOn = next);
                StudioStore.setReviewFeedbackSfx(next);
              },
            ),
            ListTile(
              leading: const Icon(Icons.speed_rounded, color: Colors.white70),
              title: Text(
                'Auto-Play Speed · ${_autoDelayMs <= 1400 ? "Fast" : (_autoDelayMs <= 2400 ? "Normal" : "Slow")}',
                style: const TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.of(ctx).pop();
                final next = _autoDelayMs == 2200 ? 1300 : (_autoDelayMs == 1300 ? 3200 : 2200);
                setState(() => _autoDelayMs = next);
                StudioStore.setReviewAutoDelayMs(next);
              },
            ),
            ListTile(
              leading: Icon(_showEvalBar ? Icons.view_sidebar_rounded : Icons.view_sidebar_outlined, color: _showEvalBar ? const Color(0xFF81B64C) : Colors.white70),
              title: Text(_showEvalBar ? 'Hide Eval Bar' : 'Show Eval Bar', style: const TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.of(ctx).pop();
                final next = !_showEvalBar;
                setState(() => _showEvalBar = next);
                StudioStore.setReviewShowEvalBar(next);
                StudioStore.setCoachShowEvalBar(next);
              },
            ),
            ListTile(
              leading: Icon(_showInlineGraph ? Icons.show_chart_rounded : Icons.ssid_chart_rounded, color: _showInlineGraph ? const Color(0xFF81B64C) : Colors.white70),
              title: Text(_showInlineGraph ? 'Hide Eval Graph' : 'Show Eval Graph', style: const TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.of(ctx).pop();
                final next = !_showInlineGraph;
                setState(() => _showInlineGraph = next);
                StudioStore.setReviewShowEvalGraph(next);
              },
            ),
            ListTile(
              leading: const Icon(Icons.swap_vert_rounded, color: Colors.white),
              title: const Text('Flip Board', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.of(ctx).pop();
                setState(() => _orientation = _orientation.opposite);
              },
            ),
            ListTile(
              leading: Icon(
                _showGreenArrow ? Icons.assistant_direction_rounded : Icons.assistant_direction_outlined,
                color: _showGreenArrow ? const Color(0xFF81B64C) : Colors.white,
              ),
              title: Text(_showGreenArrow ? 'Hide Best Arrow' : 'Show Best Arrow', style: const TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.of(ctx).pop();
                final next = !_showGreenArrow;
                setState(() => _showGreenArrow = next);
                StudioStore.setReviewShowGreenArrow(next);
              },
            ),

            ListTile(
              leading: const Icon(Icons.tune_rounded, color: Colors.white),
              title: const Text('Engine, Depth & MultiPV Settings', style: const TextStyle(color: Colors.white)),
              onTap: () async {
                Navigator.of(ctx).pop();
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
            ListTile(
              leading: const Icon(Icons.help_outline_rounded, color: Colors.white),
              title: const Text('Review System Support', style: TextStyle(color: Colors.white)),
              subtitle: const Text('Badge meanings, rules & offline mode guide', style: TextStyle(color: Colors.white54, fontSize: 11.5)),
              onTap: () {
                Navigator.of(ctx).pop();
                Navigator.of(context).push(ReviewSystemSupportScreen.buildRoute());
              },
            ),
            ListTile(
              leading: const Icon(Icons.palette_outlined, color: Color(0xFF81B64C)),
              title: const Text('Board Color & Piece Style', style: TextStyle(color: Colors.white)),
              subtitle: const Text('Quick colors, all 26 themes & piece sets', style: TextStyle(color: Colors.white54, fontSize: 11.5)),
              onTap: () {
                Navigator.of(ctx).pop();
                showBoardStyleQuickSheet(context);
              },
            ),
          ],
          ),
        ),
      ),
    );
  }

  // ---- Screen 0: Video-Matched Loading Screen ----
  Widget _buildLoadingScreen() {
    final prefs = ref.watch(boardPreferencesProvider);
    final pct = (_progress * 100).round().clamp(0, 100);
    return LayoutBuilder(
      builder: (context, constraints) {
        final boardSize = math.min(constraints.maxWidth, constraints.maxHeight * 0.62);
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
              child: _CoachBubble(
                coach: _coach,
                title: '',
                message: _kReviewTrivia[_triviaIndex],
                evalText: '',
                evalPositive: true,
                compactTrivia: true,
              ),
            ),
            Expanded(
              child: Center(
                child: _controller != null
                    ? BoardWidget(
                        size: boardSize,
                        orientation: _orientation,
                        controller: _controller!,
                        shapes: const {},
                        settings: prefs
                            .toBoardSettings(Variant.standard, appBrightness: Brightness.dark)
                            .copyWith(enablePremoves: false, borderRadius: BorderRadius.zero),
                        onMove: (_, {viaDragAndDrop}) {},
                      )
                    : SizedBox(
                        width: boardSize,
                        height: boardSize,
                        child: const Center(child: CircularProgressIndicator(color: Colors.white)),
                      ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$_loadingStage  ·  $pct%',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: _progress > 0 ? _progress : null,
                        minHeight: 14,
                        backgroundColor: const Color(0xFF4A4844),
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: Colors.white70),
                      icon: const Icon(Icons.close_rounded, size: 18),
                      label: const Text('Cancel Review'),
                      onPressed: _cancelReview,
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

  // ---- Screen 1: Video-Matched Game Summary Report ----
  Widget _buildSummaryScreen() {
    const compactOrder = [
      ReviewMoveType.brilliant,
      ReviewMoveType.great,
      ReviewMoveType.best,
      ReviewMoveType.mistake,
      ReviewMoveType.miss,
      ReviewMoveType.blunder,
    ];
    final allTypes = ReviewMoveType.values
        .where((t) => (!_strictChessCom || t != ReviewMoveType.tricky) && (_showForcedBadge || t != ReviewMoveType.forced))
        .toList();
    final hasTricky = !_strictChessCom &&
        (_countType(Side.white, ReviewMoveType.tricky) > 0 ||
            _countType(Side.black, ReviewMoveType.tricky) > 0);
    final compactWithTricky = hasTricky
        ? const [
            ReviewMoveType.brilliant,
            ReviewMoveType.great,
            ReviewMoveType.tricky,
            ReviewMoveType.best,
            ReviewMoveType.mistake,
            ReviewMoveType.miss,
            ReviewMoveType.blunder,
          ]
        : compactOrder;
    final rowsToShow = _expandAllRows ? allTypes : compactWithTricky;
    final accDiff = _whiteAccuracy - _blackAccuracy;
    final wWinsAcc = accDiff > 0.05;
    final bWinsAcc = accDiff < -0.05;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
            children: [
              _CoachBubble(
                coach: _coach,
                title: '',
                message: _summaryCoachLine(),
                evalText: '',
                evalPositive: true,
                compactTrivia: true,
                onSpeak: () => VoiceCoach.speak(_summaryCoachLine(), rate: _coach.voiceRateFactor, pitch: _coach.voicePitch, coachId: _coach.id, force: true, interrupt: true),
              ),
              const SizedBox(height: 10),
              if (_plies.isNotEmpty)
                Container(
                  color: const Color(0xFF211F1C),
                  padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                  child: _EvalGraph(
                    plies: _plies,
                    cursor: _cursor,
                    onTapPly: (idx) {
                      setState(() {
                        _hasStartedReview = true;
                        _showSummary = false;
                      });
                      _goTo(idx, speak: _voiceOn);
                    },
                  ),
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Expanded(
                    flex: 3,
                    child: Text('Players', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700)),
                  ),
                  Expanded(
                    flex: 2,
                    child: Column(
                      children: [
                        Text(widget.whiteName.trim().isNotEmpty ? widget.whiteName.trim() : 'White', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        _SummaryAvatarBox(isWhite: true, highlight: wWinsAcc),
                      ],
                    ),
                  ),
                  const SizedBox(width: 24),
                  Expanded(
                    flex: 2,
                    child: Column(
                      children: [
                        Text(widget.blackName.trim().isNotEmpty ? widget.blackName.trim() : 'Black', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        _SummaryAvatarBox(isWhite: false, highlight: bWinsAcc),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Expanded(
                    flex: 3,
                    child: Text('Accuracy', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700)),
                  ),
                  Expanded(
                    flex: 2,
                    child: _AccuracyPillBox(accuracy: _whiteAccuracy, isWhiteFill: true),
                  ),
                  const SizedBox(width: 24),
                  Expanded(
                    flex: 2,
                    child: _AccuracyPillBox(accuracy: _blackAccuracy, isWhiteFill: false),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Expanded(
                    flex: 3,
                    child: Text('Game Rating', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700)),
                  ),
                  Expanded(
                    flex: 2,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white10,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text('${_hasRealWhiteElo ? "" : "~"}$_whiteElo', style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 24),
                  Expanded(
                    flex: 2,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white10,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text('${_hasRealBlackElo ? "" : "~"}$_blackElo', style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Divider(color: Color(0xFF42403C), height: 1),
              const SizedBox(height: 6),
              for (final t in rowsToShow) _buildSummaryRow(t),
              Builder(
                builder: (_) {
                  final keyMomentCount = _plies.where(_isKeyMomentPly).length;
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (keyMomentCount > 0) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFF33302B),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Text(
                            '$keyMomentCount key ${keyMomentCount == 1 ? "moment" : "moments"}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      IconButton(
                        tooltip: _expandAllRows ? 'Show fewer' : 'Show all ${allTypes.length} move types',
                        icon: Icon(
                          _expandAllRows ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                          color: Colors.white70,
                          size: 26,
                        ),
                        onPressed: () => setState(() => _expandAllRows = !_expandAllRows),
                      ),
                    ],
                  );
                },
              ),
              const Divider(color: Color(0xFF42403C), height: 1),
              const SizedBox(height: 8),
              for (final row in _phaseGradeRows())
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Text(row.$1, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700)),
                      ),
                      Expanded(
                        flex: 2,
                        child: Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(row.$2.$1, color: row.$2.$2, size: 19),
                              const SizedBox(width: 4),
                              Text(row.$2.$3, style: TextStyle(color: row.$2.$2, fontSize: 11.5, fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        flex: 2,
                        child: Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(row.$3.$1, color: row.$3.$2, size: 19),
                              const SizedBox(width: 4),
                              Text(row.$3.$3, style: TextStyle(color: row.$3.$2, fontSize: 11.5, fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Container(
            color: const Color(0xFF262421),
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [

                if (_hasStartedReview) ...[
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF3D3B37),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('New Game', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 50,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white24),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          icon: const Icon(Icons.biotech_rounded, size: 19),
                          onPressed: _plies.isEmpty ? null : _openLichessAnalysis,
                          label: const Text('Analysis Board', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: SizedBox(
                        height: 50,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF81B64C),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: _plies.isEmpty ? null : _startReviewFromSummary,
                          child: Text(
                            _hasStartedReview ? 'Continue Review' : 'Start Review',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  (IconData, Color, String) _gradeFromAccuracy(int acc) {
    if (acc >= 88) return (Icons.star_rounded, const Color(0xFF81B64C), 'Great');
    if (acc >= 72) return (Icons.check_circle_rounded, const Color(0xFF81B64C), 'Good');
    if (acc >= 55) return (Icons.error_rounded, const Color(0xFFE6A23C), 'Fair');
    return (Icons.cancel_rounded, const Color(0xFFCA3431), 'Weak');
  }

  (IconData, Color, String) _tacticsGrade(Side side) {
    final totalMoves = _plies.where((pl) => pl.before.turn == side && !pl.type.isBook && !pl.type.isForced).length;
    final sharpFinds = _countType(side, ReviewMoveType.brilliant) + _countType(side, ReviewMoveType.great);
    final tacticalHits = _countType(side, ReviewMoveType.blunder) + _countType(side, ReviewMoveType.miss);
    if (totalMoves == 0) return (Icons.remove_rounded, Colors.white38, '—');
    final rate = tacticalHits / totalMoves;
    if (tacticalHits == 0 && sharpFinds > 0) {
      return (Icons.star_rounded, const Color(0xFF81B64C), 'Great');
    }
    if (rate <= 0.04) return (Icons.check_circle_rounded, const Color(0xFF81B64C), 'Good');
    if (rate <= 0.12) return (Icons.error_rounded, const Color(0xFFE6A23C), 'Fair');
    return (Icons.cancel_rounded, const Color(0xFFCA3431), 'Weak');
  }

  List<(String, (IconData, Color, String), (IconData, Color, String))> _phaseGradeRows() {
    const noData = (Icons.remove_rounded, Colors.white38, '—');
    return [
      ('Opening', _wHasOpen ? _gradeFromAccuracy(_wOpenAcc) : noData, _bHasOpen ? _gradeFromAccuracy(_bOpenAcc) : noData),
      ('Middlegame', _wHasMid ? _gradeFromAccuracy(_wMidAcc) : noData, _bHasMid ? _gradeFromAccuracy(_bMidAcc) : noData),
      ('Endgame', _wHasEnd ? _gradeFromAccuracy(_wEndAcc) : noData, _bHasEnd ? _gradeFromAccuracy(_bEndAcc) : noData),
      ('Tactics', _tacticsGrade(Side.white), _tacticsGrade(Side.black)),
    ];
  }

  bool _isKeyMomentPly(_ReviewPly pl) =>
      pl.isOutOfBook ||
      pl.type == ReviewMoveType.brilliant ||
      pl.type == ReviewMoveType.great ||
      pl.type == ReviewMoveType.tricky ||
      pl.type == ReviewMoveType.miss ||
      pl.type == ReviewMoveType.mistake ||
      pl.type == ReviewMoveType.blunder;

  static bool _isKeyMomentType(ReviewMoveType t) =>
      t == ReviewMoveType.brilliant ||
      t == ReviewMoveType.great ||
      t == ReviewMoveType.tricky ||
      t == ReviewMoveType.miss ||
      t == ReviewMoveType.mistake ||
      t == ReviewMoveType.blunder;

  void _jumpToNextKeyMoment() {
    if (_plies.isEmpty) return;
    final keyIdxs = [
      for (int i = 0; i < _plies.length; i++)
        if (_isKeyMomentPly(_plies[i])) i,
    ];
    if (keyIdxs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No critical mistakes or brilliant shots in this game!')),
      );
      return;
    }
    final nextIdx = keyIdxs.firstWhere(
      (idx) => idx > _cursor,
      orElse: () => keyIdxs.first,
    );
    _goTo(nextIdx, speak: _voiceOn);
    final target = _plies[nextIdx];
    final cls = ChessMoveClass.values.firstWhere(
      (c) => c.label == target.type.label,
      orElse: () => ChessMoveClass.good,
    );
    final kmLabel = ChessReviewClassifier.keyMomentLabel(cls, isOutOfBook: target.isOutOfBook);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(milliseconds: 1600),
          content: Text('Key Moment: $kmLabel — ${target.san}'),
        ),
      );
  }

  Widget _buildSummaryRow(ReviewMoveType t) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(t.label, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
          ),
          Expanded(
            flex: 2,
            child: Text(
              '${_countType(Side.white, t)}',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: t.color),
            ),
          ),
          SizedBox(
            width: 24,
            child: Center(child: _ReviewBadgeCircle(type: t, size: 22)),
          ),
          Expanded(
            flex: 2,
            child: Text(
              '${_countType(Side.black, t)}',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: t.color),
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
      await StudioStore.addBlunderNote(
        StudioStore.buildUnifiedBlunderNote(
          title: '${m.openingLabel} · Move ${m.before.fullmoves}',
          opening: m.openingLabel,
          summary: 'Played ${m.san} (${m.type.label}). Best: ${m.bestSan ?? "?"}. Principle: ${m.principle}.',
          fen: m.before.fen,
          playedSan: m.san,
          bestSan: m.bestSan ?? '',
          principle: m.principle,
          moveType: m.type.label,
        ),
      );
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
    final isFinalMove = _cursor == _plies.length - 1 && _plies.isNotEmpty;
    final isBoardGameOver = ply != null &&
        (ply.after.isCheckmate || ply.after.isStalemate || ply.after.isInsufficientMaterial);
    final cleanResult = widget.resultLabel.trim();
    final baseEvalText = isFinalMove && isBoardGameOver && cleanResult.isNotEmpty && cleanResult != '*'
        ? cleanResult
        : _formatEval(evalCp, mateWhite);
    final evalText = baseEvalText;
    final canRetry = ply != null && ply.type.isRetryable;

    final showNoteText = _showingLine && _showNotes.isNotEmpty
        ? _showNotes[(_showStep - 1).clamp(0, _showNotes.length - 1)]
        : null;
    final pvLineText = _showingLine && _showSans.isNotEmpty
        ? _showSans.take(_showStep == 0 ? 1 : _showStep).join(' ')
        : null;
    final hasInlineProof = ply != null &&
        (ply.type == ReviewMoveType.brilliant ||
            ply.type == ReviewMoveType.great ||
            ply.type == ReviewMoveType.tricky ||
            ply.type == ReviewMoveType.miss ||
            ply.type == ReviewMoveType.blunder ||
            ply.type == ReviewMoveType.mistake) &&
        (ply.proofMoves.isNotEmpty || ply.pvMoves.isNotEmpty || ply.bestMove != null);
    const pvHint = '';
    final bubbleMsg = _retryFeedback.isNotEmpty
        ? _retryFeedback
        : (_showingLine
            ? (showNoteText ?? pvLineText ?? '')
            : (ply?.explanation ?? ''));
    final rawShapes = _activeShapes();
    final knightArrows = rawShapes
        .whereType<Arrow>()
        .where((a) => _isKnightJump(a.orig, a.dest))
        .toList(growable: false);
    final boardShapes = knightArrows.isEmpty
        ? rawShapes
        : rawShapes.where((s) => s is! Arrow || !_isKnightJump(s.orig, s.dest)).toSet();
    final evalFrac = _evalWhiteFrac(evalCp, mateWhite);

    return LayoutBuilder(
      builder: (context, constraints) {
        final evalBarW = _showEvalBar ? 14.0 : 0.0;
        final evalGap = _showEvalBar ? 4.0 : 0.0;
        final maxBoardW = constraints.maxWidth - evalBarW - evalGap;
        final boardSize = math.min(maxBoardW, constraints.maxHeight * (_showInlineGraph ? 0.50 : 0.60));
        final cell = boardSize / 8.0;
        final fromOrigin = ply != null ? _squareOrigin(ply.move.from, boardSize) : null;
        final sqOrigin = ply != null ? _squareOrigin(visualMoveDestSquare(ply.before, ply.move), boardSize) : null;
        final onRightHalf = sqOrigin != null && sqOrigin.$1 > boardSize * 0.5;

        final displayWhite = widget.whiteName.trim().isNotEmpty ? widget.whiteName.trim() : 'White';
        final displayBlack = widget.blackName.trim().isNotEmpty ? widget.blackName.trim() : 'Black';
        final wEloTag = widget.whiteElo != null ? ' (${widget.whiteElo})' : '';
        final bEloTag = widget.blackElo != null ? ' (${widget.blackElo})' : '';
        return Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
              color: const Color(0xFF1E1C19),
              child: Row(
                children: [
                  const Icon(Icons.circle, color: Colors.white, size: 9),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      '$displayWhite$wEloTag',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6),
                    child: Text('vs', style: TextStyle(color: Colors.white38, fontSize: 11, fontWeight: FontWeight.w700)),
                  ),
                  Expanded(
                    child: Text(
                      '$displayBlack$bEloTag',
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 5),
                  const Icon(Icons.circle_outlined, color: Colors.white60, size: 9),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
              child: ply == null
                  ? _CoachBubble(
                      coach: _coach,
                      title: 'Starting Position',
                      message: 'Tap Next or Auto to walk through every move with explanations.',
                      evalText: '0.00',
                      evalPositive: true,
                    )
                  : _CoachBubble(
                      coach: _coach,
                      badgeType: ply.type,
                      title: '${_voiceSpeaking ? "● " : ""}${ply.san} ${ply.type.verdictPhrase}',
                      message: bubbleMsg,
                      evalText: evalText,
                      evalPositive: mateWhite != null ? mateWhite >= 0 : evalCp >= 0,
                      showActionLabel: 'Explain',
                      onShowAction: () => _showMoveExplainSheet(ply),
                      proofSans: _showingLine ? _showSans : const [],
                      proofActiveStep: _showStep,
                      onSelectProofStep: _showingLine ? _jumpShowStep : null,
                      onSpeak: () => VoiceCoach.speak(
                        '${ply.san} ${ply.type.verdictPhrase}. ${ply.explanation}',
                        rate: _coach.voiceRateFactor,
                        pitch: _coach.voicePitch,
                        coachId: _coach.id,
                        force: true,
                        interrupt: true,
                      ),
                    ),
            ),

            if (pvHint.isNotEmpty && !_retryMode)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                child: InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () {
                    _stopAutoPlay(silent: true);
                    _startShowLine(forceBestFromBefore: true);
                  },
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF262421),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'Best line: $pvHint',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white60, fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ),

            if (_showInlineGraph && _plies.isNotEmpty)
              Container(
                margin: const EdgeInsets.fromLTRB(10, 0, 10, 6),
                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF211F1C),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: _EvalGraph(
                  plies: _plies,
                  cursor: _cursor,
                  onTapPly: (idx) => _goTo(idx, speak: _voiceOn),
                ),
              ),

            Expanded(
              child: Center(
                child: _controller != null
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_showEvalBar) ...[
                            _VerticalEvalBar(
                              height: boardSize,
                              width: evalBarW,
                              whiteFraction: evalFrac,
                              flipped: _orientation == Side.black,
                            ),
                            SizedBox(width: evalGap),
                          ],
                          RepaintBoundary(
                            child: SizedBox(
                            width: boardSize,
                            height: boardSize,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                BoardWidget(
                                  size: boardSize,
                                  orientation: _orientation,
                                  controller: _controller!,
                                  shapes: boardShapes,
                                  settings: prefs
                                      .toBoardSettings(Variant.standard, appBrightness: Brightness.dark)
                                      .copyWith(enablePremoves: false, borderRadius: BorderRadius.zero),
                                  onMove: (move, {viaDragAndDrop}) => _onRetryMove(move),
                                ),
                                if (knightArrows.isNotEmpty)
                                  Positioned.fill(
                                    child: IgnorePointer(
                                      child: CustomPaint(
                                        painter: _KnightArrowPainter(
                                          arrows: knightArrows,
                                          orientation: _orientation,
                                        ),
                                      ),
                                    ),
                                  ),
                            if (_showBadges && !_retryMode && !_showingLine && ply != null && fromOrigin != null)
                              Positioned(
                                left: fromOrigin.$1,
                                top: fromOrigin.$2,
                                width: cell,
                                height: cell,
                                child: IgnorePointer(
                                  child: Container(
                                    color: ply.type.color.withValues(alpha: ply.type.isCelebration ? 0.34 : 0.24),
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
                                    color: ply.type.color.withValues(alpha: ply.type.isCelebration ? 0.44 : 0.34),
                                  ),
                                ),
                              ),
                            if (_showBadges && !_retryMode && !_showingLine && ply != null && sqOrigin != null)
                              Positioned(
                                left: (sqOrigin.$1 + cell - 21).clamp(0.0, boardSize - 26),
                                top: (sqOrigin.$2 - 5).clamp(0.0, boardSize - 26),
                                child: IgnorePointer(
                                  child: SizedBox(
                                    width: 28,
                                    height: 28,
                                    child: Stack(
                                      key: ValueKey('badge_$_cursor'),
                                      clipBehavior: Clip.none,
                                      alignment: Alignment.center,
                                      children: [
                                        if (ply.type.isCelebration && !_lowRamMode)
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
                                                      border: Border.all(color: ply.type.color, width: 2.5),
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
                                            glow: ply.type.isCelebration && !_lowRamMode,
                                          ),
                                        ),
                                        if (ply.type.showPillLabel)
                                          Positioned(
                                            right: onRightHalf ? 28 : null,
                                            left: onRightHalf ? null : 28,
                                            top: (sqOrigin.$2 < 36) ? 28 : -18,
                                            child: AnimatedBuilder(
                                              animation: _pillAnim,
                                              builder: (context, _) {
                                                final v = _pillAnim.value;
                                                final opacity = v < 0.14
                                                    ? (v / 0.14)
                                                    : (v > 0.78 ? ((1.0 - v) / 0.22) : 1.0);
                                                return Opacity(
                                                  opacity: opacity.clamp(0.0, 1.0),
                                                  child: Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: ply.type.color,
                                                      borderRadius: BorderRadius.circular(4),
                                                      boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 4)],
                                                    ),
                                                    child: Text(
                                                      ply.type == ReviewMoveType.great ? 'Great Move' : ply.type.label,
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 10.5,
                                                        fontWeight: FontWeight.w800,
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
                          ),
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
            ),

            Container(
              height: 44,
              color: const Color(0xFF262421),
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
                      itemBuilder: (context, idx) {
                        final p = _plies[idx];
                        final active = idx == _cursor;
                        return InkWell(
                          onTap: () => _goTo(idx),
                          child: Container(
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            decoration: BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: active ? Colors.white : Colors.transparent,
                                  width: 2.5,
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (p.before.turn == Side.white || idx == 0)
                                  Text(
                                    p.before.turn == Side.white
                                        ? '${p.before.fullmoves}. '
                                        : '${p.before.fullmoves}... ',
                                    style: const TextStyle(fontSize: 12.5, color: Colors.white54),
                                  ),
                                _ReviewBadgeCircle(type: p.type, size: 16),
                                const SizedBox(width: 4),
                                Text(
                                  p.san,
                                  style: TextStyle(
                                    fontSize: 12.5,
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
                  Tooltip(
                    message: 'Jump to next Key Moment (!!, !, Miss, Mistake, Blunder)',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: _plies.isEmpty ? null : _jumpToNextKeyMoment,
                      child: Container(
                        height: 30,
                        margin: const EdgeInsets.only(left: 2, right: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2E2B26),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFF5B72F).withValues(alpha: 0.55), width: 1),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.bolt_rounded, color: Color(0xFFF5B72F), size: 15),
                            SizedBox(width: 4),
                            Text(
                              'Key',
                              style: TextStyle(
                                color: Color(0xFFFCE4A6),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.2,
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

            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(6, 6, 10, 10),
                color: const Color(0xFF211F1C),
                child: Row(
                  children: [
                    _BottomBarIconBtn(
                      icon: _autoPlay ? Icons.pause_circle_filled_rounded : Icons.play_circle_outline_rounded,
                      label: _autoPlay ? 'Pause' : 'Auto',
                      active: _autoPlay,
                      onTap: _plies.isEmpty ? null : _toggleAutoPlay,
                    ),
                    _BottomBarIconBtn(
                      icon: Icons.lightbulb_rounded,
                      label: 'Explain',
                      active: false,
                      onTap: ply == null ? null : () => _showMoveExplainSheet(ply),
                    ),
                    if (ply != null &&
                        ply.type != ReviewMoveType.book &&
                        ply.type != ReviewMoveType.forced &&
                        !ply.after.isCheckmate &&
                        (ply.bestMove != null || ply.pvMoves.isNotEmpty))
                      _BottomBarIconBtn(
                        icon: Icons.lightbulb_outline_rounded,
                        label: 'Best',
                        onTap: () {
                          _stopAutoPlay(silent: true);
                          _startShowLine(forceBestFromBefore: true);
                        },
                      ),
                    if (canRetry)
                      _BottomBarIconBtn(
                        icon: Icons.replay_rounded,
                        label: 'Retry',
                        active: _retryMode,
                        onTap: () {
                          _stopAutoPlay(silent: true);
                          _stopShowLine(sync: false);
                          setState(() {
                            _retryMode = !_retryMode;
                            _retryFeedback = _retryMode
                                ? 'Play a stronger move than ${ply.san} on the board!'
                                : '';
                          });
                          _syncBoard(playSound: false);
                        },
                      )
                    else
                      _BottomBarIconBtn(
                        icon: Icons.star_rounded,
                        label: 'Skills',
                        onTap: _openSkillsSheet,
                      ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF81B64C),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: () {
                            _stopAutoPlay(silent: true);
                            if (_showingLine) {
                              _stopShowLine();
                            } else if (_cursor < _plies.length - 1) {
                              _goTo(_cursor + 1, speak: _voiceOn);
                            } else {
                              VoiceCoach.stop();
                              setState(() => _showSummary = true);
                            }
                          },
                          child: Text(
                            _showingLine
                                ? 'Resume'
                                : (isFinalMove ? 'Summary' : 'Next'),
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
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
    return FlatReviewBadge(
      kind: type.badgeKind,
      size: size,
      shadow: glow || size >= 24,
    );
  }
}

class _BubbleTailPainter extends CustomPainter {
  const _BubbleTailPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Path()
      ..moveTo(size.width, 0)
      ..lineTo(0, size.height * 0.5)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _BubbleTailPainter oldDelegate) => oldDelegate.color != color;
}

class _CoachBubble extends StatelessWidget {
  const _CoachBubble({
    required this.coach,
    required this.title,
    required this.message,
    required this.evalText,
    required this.evalPositive,
    this.badgeType,
    this.showActionLabel,
    this.onShowAction,
    this.proofSans = const [],
    this.proofActiveStep = 0,
    this.onSelectProofStep,
    this.onSpeak,
    this.compactTrivia = false,
  });
  final CoachPersonality coach;
  final String title;
  final String message;
  final String evalText;
  final bool evalPositive;
  final ReviewMoveType? badgeType;
  final String? showActionLabel;
  final VoidCallback? onShowAction;
  final List<String> proofSans;
  final int proofActiveStep;
  final ValueChanged<int>? onSelectProofStep;
  final VoidCallback? onSpeak;
  final bool compactTrivia;
  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        CoachAvatarWidget(persona: coach, size: 54, bustOnly: true),
        const Padding(
          padding: EdgeInsets.only(bottom: 16),
          child: CustomPaint(
            size: Size(9, 14),
            painter: _BubbleTailPainter(color: Colors.white),
          ),
        ),
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onSpeak,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: compactTrivia ? 10 : 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 1))],
              ),
              child: compactTrivia
                  ? Text(
                      message,
                      style: const TextStyle(color: Color(0xFF262421), fontSize: 13.5, fontWeight: FontWeight.w600, height: 1.3),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            if (badgeType != null) ...[
                              _ReviewBadgeCircle(type: badgeType!, size: 22),
                              const SizedBox(width: 8),
                            ],
                            Expanded(
                              child: Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFF262421),
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                            if (evalText.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: evalPositive ? const Color(0xFFF1F0ED) : const Color(0xFF302E2B),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  evalText,
                                  style: TextStyle(
                                    color: evalPositive ? const Color(0xFF262421) : Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (message.isNotEmpty || onShowAction != null) ...[
                          const SizedBox(height: 5),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(
                                child: Text(
                                  message,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Color(0xFF3E3C37),
                                    fontSize: 12.2,
                                    height: 1.28,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              if (onShowAction != null && showActionLabel != null) ...[
                                const SizedBox(width: 8),
                                GestureDetector(
                                  onTap: onShowAction,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
                                    decoration: BoxDecoration(
                                      color: badgeType?.color ?? const Color(0xFF81B64C),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      showActionLabel!,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                                                              ],
                              ],
                            ),
                            if (proofSans.isNotEmpty && onSelectProofStep != null) ...[
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  InkWell(
                                    borderRadius: BorderRadius.circular(5),
                                    onTap: proofActiveStep > 1
                                        ? () => onSelectProofStep!(proofActiveStep - 1)
                                        : null,
                                    child: Padding(
                                      padding: const EdgeInsets.all(2),
                                      child: Icon(
                                        Icons.chevron_left_rounded,
                                        size: 20,
                                        color: proofActiveStep > 1
                                            ? const Color(0xFF262421)
                                            : const Color(0xFFC5C2BC),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      child: Row(
                                        children: [
                                          for (int i = 0; i < proofSans.length; i++)
                                            Padding(
                                              padding: const EdgeInsets.only(right: 4),
                                              child: GestureDetector(
                                                onTap: () => onSelectProofStep!(i + 1),
                                                child: Container(
                                                  padding: const EdgeInsets.symmetric(
                                                    horizontal: 7,
                                                    vertical: 3,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: proofActiveStep == i + 1
                                                        ? (badgeType?.color ?? const Color(0xFF81B64C))
                                                        : const Color(0xFFECEAE6),
                                                    borderRadius: BorderRadius.circular(5),
                                                  ),
                                                  child: Text(
                                                    '${i + 1}. ${proofSans[i]}',
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.w800,
                                                      color: proofActiveStep == i + 1
                                                          ? Colors.white
                                                          : const Color(0xFF302E2B),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(5),
                                    onTap: proofActiveStep < proofSans.length
                                        ? () => onSelectProofStep!(proofActiveStep + 1)
                                        : null,
                                    child: Padding(
                                      padding: const EdgeInsets.all(2),
                                      child: Icon(
                                        Icons.chevron_right_rounded,
                                        size: 20,
                                        color: proofActiveStep < proofSans.length
                                            ? const Color(0xFF262421)
                                            : const Color(0xFFC5C2BC),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ],
                      ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SummaryAvatarBox extends StatelessWidget {
  const _SummaryAvatarBox({required this.isWhite, required this.highlight});
  final bool isWhite;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: isWhite ? const Color(0xFFC2BFB9) : const Color(0xFF8C8984),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: highlight ? const Color(0xFF81B64C) : Colors.transparent,
          width: 2.2,
        ),
      ),
      child: Icon(
        Icons.person_rounded,
        size: 38,
        color: isWhite ? Colors.white : const Color(0xFF42403C),
      ),
    );
  }
}

class _AccuracyPillBox extends StatelessWidget {
  const _AccuracyPillBox({required this.accuracy, required this.isWhiteFill});
  final double accuracy;
  final bool isWhiteFill;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: isWhiteFill ? Colors.white : const Color(0xFF262421),
        borderRadius: BorderRadius.circular(8),
      ),
      alignment: Alignment.center,
      child: Text(
        accuracy.toStringAsFixed(1),
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w900,
          color: isWhiteFill ? const Color(0xFF262421) : Colors.white,
        ),
      ),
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
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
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
    final mistakes = userPlies.where((p) => p.type == ReviewMoveType.mistake).length;
    final bookMoves = userPlies.where((p) => p.type.isBook).length;
    final forks = userPlies.where((p) => ChessReviewClassifier.forkTargetCount(p.after, visualMoveDestSquare(p.before, p.move)) >= 2).length;
    final denom = math.max(1, userPlies.length);
    switch (_tab) {
      case 0:
        items = [
          ('Blunder Avoidance', (1.0 - blunders / denom * 3.0).clamp(0.05, 1.0), blunders == 0 ? 'Clean' : '$blunders blunder(s)'),
          ('Opportunities Taken', (1.0 - misses / denom * 3.0).clamp(0.05, 1.0), misses == 0 ? 'Clean' : '$misses missed'),
          ('Overall Consistency', (widget.openAcc + widget.midAcc) / 200.0, '${((widget.openAcc + widget.midAcc) / 2).round()}%'),
        ];
      case 1:
        items = [
          ('Opening Accuracy', widget.openAcc / 100.0, '${widget.openAcc}%'),
          ('Book Theory Depth', (bookMoves / 6.0).clamp(0.05, 1.0), '$bookMoves move(s)'),
        ];
      case 2:
        items = [
          ('Brilliant Sacrifices', (bril / 2.0).clamp(0.05, 1.0), '$bril found'),
          ('Great Critical Moves', (great / 3.0).clamp(0.05, 1.0), '$great found'),
          ('Double Attacks / Forks', (forks / 3.0).clamp(0.05, 1.0), '$forks created'),
          ('Tactical Accuracy', (1.0 - (misses + blunders) / denom * 2.5).clamp(0.05, 1.0), '${misses + blunders} slip(s)'),
        ];
        if (tricky > 0) {
          items.add(('Tricky Threats', (tricky / 2.0).clamp(0.1, 1.0), '$tricky posed'));
        }
      case 3:
        items = [
          ('Middlegame Accuracy', widget.midAcc / 100.0, '${widget.midAcc}%'),
          ('Mistake Control', (1.0 - mistakes / denom * 2.5).clamp(0.05, 1.0), '$mistakes mistake(s)'),
        ];
      default:
        items = [
          ('Endgame Accuracy', widget.endAcc / 100.0, '${widget.endAcc}%'),
          ('Conversion Stability', (1.0 - blunders / math.max(1, userPlies.length) * 3.0).clamp(0.05, 1.0), blunders == 0 ? 'Solid' : '$blunders slip(s)'),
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
    double effPawns;
    if (a < 40.0) {
      final t = (a - 15.0) / 25.0;
      effPawns = (a / 100.0) * (t * t) * (cp < 0 ? -1.0 : 1.0);
    } else {
      effPawns = (cp / 100.0).clamp(-4.0, 4.0);
    }
    return (0.5 + effPawns * (0.45 / 4.0)).clamp(0.05, 0.95);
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


bool _isKnightJump(Square orig, Square dest) {
  final df = (_fileOf(dest) - _fileOf(orig)).abs();
  final dr = (_rankOf(dest) - _rankOf(orig)).abs();
  return (df == 1 && dr == 2) || (df == 2 && dr == 1);
}

class _VerticalEvalBar extends StatelessWidget {
  const _VerticalEvalBar({
    required this.height,
    required this.width,
    required this.whiteFraction,
    required this.flipped,
  });

  final double height;
  final double width;
  final double whiteFraction;
  final bool flipped;

  @override
  Widget build(BuildContext context) {
    final wf = whiteFraction.clamp(0.04, 0.96);
    final topColor = flipped ? const Color(0xFFF2F2F2) : const Color(0xFF1F1D1A);
    final botColor = flipped ? const Color(0xFF1F1D1A) : const Color(0xFFF2F2F2);
    final topFrac = flipped ? wf : (1.0 - wf);
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        width: width,
        height: height,
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              width: width,
              height: height * topFrac,
              color: topColor,
            ),
            Expanded(
              child: Container(width: width, color: botColor),
            ),
          ],
        ),
      ),
    );
  }
}

/// Draws crisp L-shaped knight arrows (2-square leg + rounded 90° bend + 1-square leg + arrowhead)
/// matching Chess.com's knight threat and move arrows while honoring board orientation.
class _KnightArrowPainter extends CustomPainter {
  const _KnightArrowPainter({
    required this.arrows,
    required this.orientation,
  });

  final List<Arrow> arrows;
  final Side orientation;

  Offset _center(Square sq, double cell) {
    final f = _fileOf(sq);
    final r = _rankOf(sq);
    final col = orientation == Side.white ? f : (7 - f);
    final row = orientation == Side.white ? (7 - r) : r;
    return Offset((col + 0.5) * cell, (row + 0.5) * cell);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / 8.0;
    final shaftW = (cell * 0.21).clamp(5.0, 12.0);
    final headLen = (cell * 0.42).clamp(11.0, 22.0);
    final headHalfW = (cell * 0.30).clamp(8.0, 16.0);
    final cornerR = (cell * 0.22).clamp(5.0, 11.0);

    for (final arrow in arrows) {
      final p0 = _center(arrow.orig, cell);
      final p2 = _center(arrow.dest, cell);
      final dx = p2.dx - p0.dx;
      final dy = p2.dy - p0.dy;

      // Always run the long (2-square) leg first, then turn 90° along the 1-square leg.
      final bool horizFirst = dx.abs() > dy.abs();
      final Offset corner = horizFirst ? Offset(p2.dx, p0.dy) : Offset(p0.dx, p2.dy);

      final v1 = corner - p0;
      final v1Len = v1.distance;
      final u1 = v1Len > 0 ? v1 / v1Len : Offset.zero;

      final v2 = p2 - corner;
      final v2Len = v2.distance;
      final u2 = v2Len > 0 ? v2 / v2Len : Offset.zero;

      final start = p0 + u1 * (cell * 0.26);
      final endTip = p2 - u2 * (cell * 0.14);
      final shaftEnd = endTip - u2 * (headLen * 0.86);
      final r = math.min(cornerR, math.min(v1Len * 0.35, v2Len * 0.35));
      final bendIn = corner - u1 * r;
      final bendOut = corner + u2 * r;

      final shaftPath = Path()
        ..moveTo(start.dx, start.dy)
        ..lineTo(bendIn.dx, bendIn.dy)
        ..quadraticBezierTo(corner.dx, corner.dy, bendOut.dx, bendOut.dy)
        ..lineTo(shaftEnd.dx, shaftEnd.dy);

      final perp = Offset(-u2.dy, u2.dx);
      final headPath = Path()
        ..moveTo(endTip.dx, endTip.dy)
        ..lineTo(shaftEnd.dx + perp.dx * headHalfW, shaftEnd.dy + perp.dy * headHalfW)
        ..lineTo(shaftEnd.dx - perp.dx * headHalfW, shaftEnd.dy - perp.dy * headHalfW)
        ..close();

      final color = arrow.color.withValues(alpha: 0.90);
      final shadowPaint = Paint()
        ..color = Colors.black.withValues(alpha: 0.28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = shaftW + 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final shaftPaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = shaftW
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final headShadowPaint = Paint()
        ..color = Colors.black.withValues(alpha: 0.24)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeJoin = StrokeJoin.round;
      final headPaint = Paint()
        ..color = color
        ..style = PaintingStyle.fill;

      canvas.drawPath(shaftPath, shadowPaint);
      canvas.drawPath(headPath, headShadowPaint);
      canvas.drawPath(shaftPath, shaftPaint);
      canvas.drawPath(headPath, headPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _KnightArrowPainter oldDelegate) {
    if (oldDelegate.orientation != orientation) return true;
    if (oldDelegate.arrows.length != arrows.length) return true;
    for (int i = 0; i < arrows.length; i++) {
      final a = oldDelegate.arrows[i];
      final b = arrows[i];
      if (a.orig != b.orig || a.dest != b.dest || a.color != b.color) return true;
    }
    return false;
  }
}
