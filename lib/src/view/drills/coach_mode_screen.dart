import 'dart:async';
import 'dart:math' as math;

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:fast_immutable_collections/fast_immutable_collections.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lichess_mobile/src/db/openings_database.dart';
import 'package:lichess_mobile/src/model/common/chess.dart';
import 'package:lichess_mobile/src/model/engine/engine.dart';
import 'package:lichess_mobile/src/model/engine/engine_budget.dart';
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
import 'package:lichess_mobile/src/utils/share.dart';
import 'package:lichess_mobile/src/view/drills/chess_review_board_screen.dart';
import 'package:lichess_mobile/src/view/drills/coach_personas.dart';
import 'package:lichess_mobile/src/view/more/all_in_one_tools_screen.dart';
import 'package:share_plus/share_plus.dart';
import 'package:lichess_mobile/src/model/analysis/chess_review_classifier.dart';
import 'package:lichess_mobile/src/view/settings/board_style_sheet.dart';
import 'package:lichess_mobile/src/widgets/board.dart';
import 'package:lichess_mobile/src/widgets/platform.dart';
import 'package:material_ui/material_ui.dart';

enum _CoachPersona {
  mentor('mentor', 'Gentle Mentor', 'Clear reasoning & steady confidence', Icons.psychology_alt_outlined),
  tactical('tactical', 'Tactical Hunter', 'Forks, loose pieces & surprise attacks', Icons.flash_on_outlined),
  opening('opening', 'Opening Guide', 'Book moves, styles & traps by playing', Icons.menu_book_outlined),
  endgame('endgame', 'Endgame Pro', 'Active king & passed pawn technique', Icons.workspace_premium_outlined);

  const _CoachPersona(this.id, this.label, this.tagline, this.icon);
  final String id;
  final String label;
  final String tagline;
    final IconData icon;
  CoachPersonality get visual => coachById(id);
  static _CoachPersona fromId(String id) {
    for (final p in _CoachPersona.values) {
      if (p.id == id) return p;
    }
    return _CoachPersona.tactical;
  }
}

enum _BotLevel {
  newbie('newbie', 'New to Chess', 100, 0, 1, 80, 280, 'Just learning how pieces move'),
  beginner('beginner', 'Beginner', 400, 1, 2, 100, 190, 'Friendly & forgiving'),
  novice('novice', 'Novice', 600, 3, 3, 120, 130, 'Spots simple hangs'),
  intermediate('intermediate', 'Intermediate', 900, 6, 4, 150, 85, 'Solid developing play'),
  club('club', 'Club', 1200, 9, 6, 200, 45, 'Balanced tactical sparring'),
  advanced('advanced', 'Advanced', 1600, 13, 8, 280, 15, 'Strong positional pressure'),
  expert('expert', 'Expert', 2000, 17, 10, 360, 0, 'Sharp & accurate calculation'),
  master('master', 'Master', 2400, 20, 13, 450, 0, 'Full Stockfish discipline');

  const _BotLevel(
    this.id,
    this.label,
    this.elo,
    this.skillLevel,
    this.depth,
    this.movetimeMs,
    this.noiseCp,
    this.tagline,
  );
  final String id;
  final String label;
  final int elo;
  final int skillLevel;
  final int depth;
  final int movetimeMs;
  final int noiseCp;
  final String tagline;

  static _BotLevel fromId(String id) {
    for (final l in _BotLevel.values) {
      if (l.id == id) return l;
    }
    return _BotLevel.club;
  }
}

enum _MoveQuality {
  brilliant('Brilliant', '!!', Color(0xFF1BACA6), 'assets/images/review/brilliant.png'),
  great('Great', '!', Color(0xFF5C8BB0), 'assets/images/review/great_find.png'),
  tricky('Tricky', '!?', Color(0xFF7B67F7), 'assets/images/review/tricky.png'),
  book('Book', 'B', Color(0xFFA88865), 'assets/images/review/book.png'),
  forced('Forced', '→', Color(0xFF96AF8B), 'assets/images/review/forced.png'),
  best('Best', '★', Color(0xFF95BB4A), 'assets/images/review/best.png'),
  excellent('Excellent', '👍', Color(0xFF81B64C), 'assets/images/review/excellent.png'),
  good('Good', '✓', Color(0xFF8FA86A), 'assets/images/review/good.png'),
  inaccuracy('Inaccuracy', '?!', Color(0xFFF7C045), 'assets/images/review/inaccuracy.png'),
  mistake('Mistake', '?', Color(0xFFE58F2A), 'assets/images/review/mistake.png'),
  miss('Miss', '✕', Color(0xFFEE6C4D), 'assets/images/review/incorrect.png'),
  blunder('Blunder', '??', Color(0xFFCA3431), 'assets/images/review/blunder.png');
  const _MoveQuality(this.label, this.symbol, this.color, this.assetPath);
  final String label;
  final String symbol;
  final Color color;
  final String assetPath;
  ReviewBadgeKind get badgeKind => switch (this) {
        _MoveQuality.brilliant => ReviewBadgeKind.brilliant,
        _MoveQuality.great => ReviewBadgeKind.great,
        _MoveQuality.tricky => ReviewBadgeKind.tricky,
        _MoveQuality.book => ReviewBadgeKind.book,
        _MoveQuality.forced => ReviewBadgeKind.forced,
        _MoveQuality.best => ReviewBadgeKind.best,
        _MoveQuality.excellent => ReviewBadgeKind.excellent,
        _MoveQuality.good => ReviewBadgeKind.good,
        _MoveQuality.inaccuracy => ReviewBadgeKind.inaccuracy,
        _MoveQuality.mistake => ReviewBadgeKind.mistake,
        _MoveQuality.miss => ReviewBadgeKind.miss,
        _MoveQuality.blunder => ReviewBadgeKind.blunder,
      };
}

class _HistoryEntry {
  const _HistoryEntry({
    required this.position,
    required this.san,
    required this.move,
    required this.quality,
    required this.evalWhiteCp,
    required this.reason,
  });

  final Position position;
  final String san;
  final NormalMove move;
  final _MoveQuality quality;
  final int evalWhiteCp;
  final String reason;
}

class _BookBranch {
  const _BookBranch({
    required this.san,
    required this.count,
    required this.sampleName,
    required this.isSharp,
  });

  final String san;
  final int count;
  final String sampleName;
  final bool isSharp;
}

class _PendingBlunder {
  const _PendingBlunder({
    required this.playerMove,
    required this.playerSan,
    required this.afterPlayer,
    required this.bestMove,
    this.threatMove,
    required this.dropCp,
    required this.explanation,
    required this.quality,
  });

  final NormalMove playerMove;
  final String playerSan;
  final Position afterPlayer;
  final NormalMove? bestMove;
  final NormalMove? threatMove;
  final int dropCp;
  final String explanation;
  final _MoveQuality quality;
}

class _CoachEval {
  const _CoachEval({
    required this.bestMove,
    required this.bestCp,
    this.secondMove,
    this.secondCp,
    this.mate,
    this.secondMate,
  });

  final NormalMove? bestMove;
  final int bestCp; // mover POV
  final NormalMove? secondMove;
  final int? secondCp; // mover POV
  final int? mate;
  final int? secondMate;
}

/// Dr. Wolf-style Live Coach Mode with:
/// - Auto-voice queued commentary explaining WHY each move is good or bad (no next-move spoilers!)
/// - Toggleable Live Evaluation Bar & Live Move Review badges
/// - Built-in Opening Guide powered by Lichess's 3,600+ bundled ECO database (Solid & Sharp styles)
/// - Blunder Interceptor with Take Back vs Keep Move
class CoachModeScreen extends ConsumerStatefulWidget {
  const CoachModeScreen({
    this.initialMoves = const [],
    this.initialSide = Side.white,
    this.focusOpeningTitle,
    this.enableOpeningGuide,
    this.initialFen,
    super.key,
  });

  final List<String> initialMoves;
  final Side initialSide;
  final String? focusOpeningTitle;
  final bool? enableOpeningGuide;
  final String? initialFen;

  static Route<dynamic> buildRoute({
    List<String> initialMoves = const [],
    Side initialSide = Side.white,
    String? focusOpeningTitle,
    bool? enableOpeningGuide,
    String? initialFen,
  }) {
    return buildScreenRoute(
      screen: CoachModeScreen(
        initialMoves: initialMoves,
        initialSide: initialSide,
        focusOpeningTitle: focusOpeningTitle,
        enableOpeningGuide: enableOpeningGuide,
        initialFen: initialFen,
      ),
    );
  }

  @override
  ConsumerState<CoachModeScreen> createState() => _CoachModeScreenState();
}

class _CoachModeScreenState extends ConsumerState<CoachModeScreen> {
  final math.Random _rng = math.Random();
  ChessboardController? _controller;

  Position _pos = Chess.initial;
  Side _playerSide = Side.white;
  Side _orientation = Side.white;
  _CoachPersona _persona = _CoachPersona.tactical;
  _BotLevel _level = _BotLevel.club;

  bool _autoVoice = true;
  bool _speakOpponent = false;
  int? _reviewCursor; // null = live game, 0..history.length-1 = inspecting previous move
  Set<Shape> _controlShapes = const {};
  bool _showEvalBar = true;
  bool _showLiveReview = true;
  bool _feedbackSfxOn = true;
  bool _showForcedBadge = false;
  bool _openingGuide = true;
  bool _interceptBlunders = true;
  String _bookStyle = 'all'; // 'all' | 'solid' | 'sharp'

  bool _thinking = false;
  bool _evaluating = false;
  int _evalWhiteCp = 20;
  _MoveQuality? _lastQuality;
  Move? _lastMove;
  NormalMove? _hintMove;
  int _hintStage = 0; // 0 = no hint, 1 = gentle nudge, 2 = full arrow revealed
  _PendingBlunder? _pendingBlunder;

  // Real bundled Stockfish engine (Latest NNUE when available, else bundled Light).
  ProviderSubscription<AsyncValue<Engine>>? _sfSub;
  Engine? _sfEngine;
  Search? _activeSearch;
  String _engineBadge = 'Loading Stockfish...';
  bool _engineReady = false;
  int _moveSeq = 0;
  String _lastSpokenKey = '';
  final Object _searchGameToken = Object();

  String _openingLabel = 'Starting position';
  String _openingKey = '';
  int _openingProblemsAhead = 0;
  List<_BookBranch> _bookBranches = const [];
  final List<String> _sanLine = [];
  final List<_HistoryEntry> _history = [];
  String _coachMessage = 'Okay, have fun, and hopefully we can learn something here.';
  String _prevCoachMessage = '';
  bool _inSetupMode = false;
  String _setupColor = 'white'; // 'white' | 'random' | 'black'
  final ScrollController _moveTickerScroll = ScrollController();
  Timer? _botTimer;
  bool _hadOpeningMistake = false;

  @override
  void initState() {
    super.initState();
    _playerSide = widget.initialSide;
    _orientation = widget.initialSide;
    _inSetupMode = widget.initialMoves.isEmpty && (widget.initialFen == null || widget.initialFen!.trim().isEmpty);
    _setupColor = widget.initialSide == Side.white ? 'white' : 'black';
    _applyInitialMoves();
    if (_inSetupMode) {
      _coachMessage =
          "Welcome! Let's play a game and I'll teach you strategy along the way. When you're ready, pick a color and let's begin.";
    }
    _loadPrefs();
    unawaited(ref.read(soundServiceProvider).preloadReviewSounds());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncBoard();
      _refreshOpeningAndBook();
      unawaited(_initStockfish());
      if (!_inSetupMode && _pos.turn != _playerSide && !_pos.isGameOver) {
        _scheduleBotMove();
      }
    });
  }

  Future<void> _initStockfish() async {
    try {
      EngineSpec spec = const StockfishSpec.light();
      try {
        final nnueSvc = ref.read(stockfishNnueServiceProvider);
        if (await nnueSvc.checkNNUEFile()) {
          spec = StockfishSpec.latest(nnuePath: nnueSvc.nnueFile.path);
        }
      } catch (_) {
        spec = const StockfishSpec.light();
      }
      if (!mounted) return;
      _sfSub?.close();
      final sub = ref.listenManual(engineProvider(spec), (_, _) {});
      _sfSub = sub;
      final engine = await ref.read(engineProvider(spec).future).timeout(const Duration(seconds: 7));
      if (!mounted) {
        sub.close();
        _sfSub = null;
        return;
      }
      _sfEngine = engine;
      _engineReady = true;
      final name = spec is StockfishSpec && spec.nnuePath != null ? 'SF NNUE' : 'SF Light';
      setState(() => _engineBadge = name);
      if (_pos.turn != _playerSide && !_pos.isGameOver && !_thinking && _history.isEmpty) {
        _scheduleBotMove();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _engineReady = false;
        _engineBadge = 'Local Engine';
      });
    }
  }

  List<UCIMove> _uciMovesUpToHistory([int? count]) {
    final limit = count ?? _history.length;
    final out = <UCIMove>[];
    for (int i = 0; i < limit && i < _history.length; i++) {
      out.add(_history[i].move.uci);
    }
    return out;
  }

  Future<_CoachEval?> _searchCoachStockfish({
    required List<UCIMove> uciMoves,
    required SearchLimit limit,
    int multiPv = 2,
    IMap<String, String> options = const IMapConst({}),
    Duration timeout = const Duration(milliseconds: 1400),
  }) async {
    final engine = _sfEngine;
    if (engine == null || !_engineReady) return null;
    try {
      _activeSearch?.stop();
    } catch (_) {}
    UciInfo? pv1;
    UciInfo? pv1Fallback;
    UciInfo? pv2;
    UciInfo? pv2Fallback;
    try {
      final budget = ref.read(engineBudgetProvider);
      final coachThreads = budget.offlineEvalThreads.clamp(1, 2);
      final req = SearchRequest(
        initialPosition: _coachStartPosition,
        moves: IList(uciMoves),
        variant: Variant.standard,
        limit: limit,
        threads: coachThreads,
        multiPv: multiPv,
        options: options,
        game: _searchGameToken,
      );
      final search = engine.search(req);
      _activeSearch = search;
      final sub = search.infos.listen((info) {
        if (info.multiPv == 1) {
          if (!info.isLowerBound && !info.isUpperBound) {
            if (pv1 == null || info.depth >= pv1!.depth) pv1 = info;
          } else if (pv1Fallback == null || info.depth >= pv1Fallback!.depth) {
            pv1Fallback = info;
          }
        } else if (info.multiPv == 2) {
          if (!info.isLowerBound && !info.isUpperBound) {
            if (pv2 == null || info.depth >= pv2!.depth) pv2 = info;
          } else if (pv2Fallback == null || info.depth >= pv2Fallback!.depth) {
            pv2Fallback = info;
          }
        }
      });
      final bestUci = await search.bestMove.timeout(
        timeout,
        onTimeout: () {
          try {
            search.stop();
          } catch (_) {}
          return null;
        },
      );
      await sub.cancel();
      if (identical(_activeSearch, search)) _activeSearch = null;

      int scoreFrom(UciInfo? info) {
        if (info == null) return 0;
        if (info.mate != null) {
          final m = info.mate!;
          final d = m.abs().clamp(0, 99);
          return m > 0 ? (10000 - d * 10) : (-10000 + d * 10);
        }
        return info.cp ?? 0;
      }

      NormalMove? parseUci(String? raw) {
        if (raw == null || raw.isEmpty) return null;
        final parsed = Move.parse(raw);
        return parsed is NormalMove ? parsed : null;
      }

      final usePv1 = pv1 ?? pv1Fallback;
      final usePv2 = pv2 ?? pv2Fallback;
      final pv1First = usePv1 != null && usePv1.pv.isNotEmpty ? usePv1.pv.first : null;
      final pv2First = usePv2 != null && usePv2.pv.isNotEmpty ? usePv2.pv.first : null;
      final bestMove = parseUci(bestUci) ?? parseUci(pv1First);
      if (bestMove == null && usePv1 == null) return null;
      return _CoachEval(
        bestMove: bestMove,
        bestCp: scoreFrom(usePv1),
        secondMove: parseUci(pv2First),
        secondCp: usePv2 != null ? scoreFrom(usePv2) : null,
        mate: usePv1?.mate,
        secondMate: usePv2?.mate,
      );
    } catch (_) {
      return null;
    }
  }

  static double _winProb(int cp) {
    final clamped = cp.clamp(-2000, 2000);
    return 100.0 / (1.0 + math.exp(-0.00368208 * clamped));
  }

  String _pickLine(List<String> pool) {
    if (pool.isEmpty) return '';
    if (pool.length == 1) return pool.first;
    final candidates = pool.where((s) => s != _lastSpokenKey).toList();
    final pick = candidates[_rng.nextInt(candidates.length)];
    _lastSpokenKey = pick;
    return pick;
  }

  @override
  void dispose() {
    _moveSeq++;
    _botTimer?.cancel();
    try {
      _activeSearch?.stop();
    } catch (_) {}
    _sfSub?.close();
    VoiceCoach.clearListeners(owner: 'coach_mode');
    VoiceCoach.stop();
    _moveTickerScroll.dispose();
    _controller?.dispose();
    super.dispose();
  }

  Position get _coachStartPosition {
    final fen = widget.initialFen?.trim();
    if (fen != null && fen.isNotEmpty) {
      try {
        return Position.setupPosition(Rule.chess, Setup.parseFen(fen));
      } catch (_) {}
    }
    return Chess.initial;
  }

  void _applyInitialMoves() {
    Position p = _coachStartPosition;
    for (final raw in widget.initialMoves) {
      final clean = raw.trim();
      if (clean.isEmpty) continue;
      final mv = p.parseSan(clean);
      if (mv is NormalMove) {
        final next = p.makeSan(mv);
        _history.add(
          _HistoryEntry(
            position: p,
            san: next.$2,
            move: mv,
            quality: _MoveQuality.book,
            evalWhiteCp: _evaluate(next.$1),
            reason: 'Book opening move.',
          ),
        );
        _sanLine.add(next.$2);
        p = next.$1;
        _lastMove = mv;
      } else {
        break;
      }
    }
    _pos = p;
    _evalWhiteCp = _evaluate(p);
    if (widget.focusOpeningTitle != null) {
      _openingLabel = widget.focusOpeningTitle!;
      _coachMessage =
          'Practicing ${widget.focusOpeningTitle!}. Choose your next move — I will explain why it works or where danger hides.';
    }
  }

  Future<void> _loadPrefs() async {
    final styleId = await StudioStore.getCoachStyle();
    final levelId = await StudioStore.getCoachLevelId();
    final autoVoice = await VoiceCoach.isEnabled();
    final speakOpp = await StudioStore.getCoachSpeakOpponent();
    final evalBar = await StudioStore.getReviewShowEvalBar();
    final liveReview = await StudioStore.getReviewShowMoveBadges();
    final feedbackSfx = await StudioStore.getReviewFeedbackSfx();
    final showForced = await StudioStore.getReviewShowForcedBadge();
    final openingGuide = widget.enableOpeningGuide ?? await StudioStore.getCoachOpeningGuide();
    if (!mounted) return;
    setState(() {
      _persona = _CoachPersona.fromId(styleId);
      _level = _BotLevel.fromId(levelId);
      _autoVoice = autoVoice;
      _speakOpponent = speakOpp;
      _showEvalBar = evalBar;
      _showLiveReview = liveReview;
      _feedbackSfxOn = feedbackSfx;
      _showForcedBadge = showForced;
      _openingGuide = openingGuide;
    });
    _refreshOpeningAndBook();
  }

  bool get _isViewingPast => _reviewCursor != null && _reviewCursor! < _history.length - 1;

  bool get _canPlayerMove =>
      !_inSetupMode &&
      !_isViewingPast &&
      !_pos.isGameOver &&
      !_thinking &&
      !_evaluating &&
      _pos.turn == _playerSide;

  GameData _makeGameData() {
    final prefs = ref.read(boardPreferencesProvider);
    final Position shownPos;
    final Move? shownLast;
    if (_reviewCursor != null && _reviewCursor! >= 0 && _reviewCursor! < _history.length) {
      final entry = _history[_reviewCursor!];
      if (entry.position.isLegal(entry.move)) {
        try {
          shownPos = entry.position.play(entry.move);
          shownLast = entry.move;
        } catch (_) {
          shownPos = entry.position;
          shownLast = null;
        }
      } else {
        shownPos = entry.position;
        shownLast = null;
      }
    } else if (_reviewCursor == -1) {
      shownPos = _coachStartPosition;
      shownLast = null;
    } else {
      shownPos = _pos;
      shownLast = _lastMove;
    }
    final side = _canPlayerMove
        ? (_playerSide == Side.white ? PlayerSide.white : PlayerSide.black)
        : PlayerSide.none;
    return buildGameData(
      fen: shownPos.fen,
      variant: Variant.standard,
      position: shownPos,
      playerSide: side,
      lastMove: shownLast,
      castlingMethod: prefs.castlingMethod,
      boardHighlights: prefs.boardHighlights,
    );
  }

  void _syncBoard() {
    final data = _makeGameData();
    if (_controller == null) {
      _controller = ChessboardController(game: data);
    } else {
      _controller!.updatePosition(data, resetPremove: true);
    }
    if (mounted) setState(() {});
  }

  static bool _isSharpOpeningName(String name) {
    final lower = name.toLowerCase();
    return lower.contains('gambit') ||
        lower.contains('attack') ||
        lower.contains('fried liver') ||
        lower.contains('dragon') ||
        lower.contains('traxler') ||
        lower.contains('najdorf') ||
        lower.contains('counter') ||
        lower.contains('stafford') ||
        lower.contains('smith-morra') ||
        lower.contains('evans') ||
        lower.contains('budapest') ||
        lower.contains('king\'s') ||
        lower.contains('halloween');
  }

  Future<void> _refreshOpeningAndBook() async {
    try {
      final hit = await ref.read(openingServiceProvider).fetchFromFen(_pos.fen);
      if (mounted && hit != null) {
        setState(() {
          _openingLabel = '${hit.eco} · ${hit.name}';
          _openingKey = '${hit.eco}:${hit.name}';
        });
      }
    } catch (_) {
      // Best-effort DB lookup.
    }

    if (_sanLine.length > 14) {
      if (mounted) {
        setState(() {
          _bookBranches = const [];
          _openingProblemsAhead = 0;
        });
      }
      return;
    }

    try {
      final db = await ref.read(openingsDatabaseProvider.future);
      final prefixPgn = _buildPgnPrefix(_sanLine);
      final rows = prefixPgn.isEmpty
          ? await db.rawQuery('SELECT eco, name, pgn FROM openings LIMIT 400')
          : await db.query(
              'openings',
              columns: ['eco', 'name', 'pgn'],
              where: 'pgn LIKE ?',
              whereArgs: ['$prefixPgn%'],
              limit: 400,
            );

      final Map<String, ({int count, String name, bool sharp})> grouped = {};
      int matching = 0;
      for (final row in rows) {
        final pgn = (row['pgn'] as String? ?? '').trim();
        final name = (row['name'] as String? ?? '').trim();
        final tokens = _extractSanTokens(pgn);
        if (tokens.length <= _sanLine.length) continue;
        bool matches = true;
        for (int i = 0; i < _sanLine.length; i++) {
          if (tokens[i] != _sanLine[i]) {
            matches = false;
            break;
          }
        }
        if (!matches) continue;
        matching++;
        final nextSan = tokens[_sanLine.length];
        final prev = grouped[nextSan];
        final sharp = _isSharpOpeningName(name);
        if (prev == null) {
          grouped[nextSan] = (count: 1, name: name, sharp: sharp);
        } else {
          grouped[nextSan] = (
            count: prev.count + 1,
            name: prev.name,
            sharp: prev.sharp || sharp,
          );
        }
      }

      final branches = grouped.entries
          .map(
            (e) => _BookBranch(
              san: e.key,
              count: e.value.count,
              sampleName: e.value.name,
              isSharp: e.value.sharp,
            ),
          )
          .toList()
        ..sort((a, b) => b.count.compareTo(a.count));

      if (mounted) {
        setState(() {
          _openingProblemsAhead = matching;
          _bookBranches = branches.take(12).toList();
        });
      }
    } catch (_) {
      // Offline / DB error ignored gracefully.
    }
  }

  static String _buildPgnPrefix(List<String> sans) {
    if (sans.isEmpty) return '';
    final buf = StringBuffer();
    for (int i = 0; i < sans.length; i++) {
      if (i.isEven) buf.write('${(i ~/ 2) + 1}. ');
      buf.write('${sans[i]} ');
    }
    return buf.toString().trim();
  }

  static List<String> _extractSanTokens(String pgn) {
    final out = <String>[];
    for (final raw in pgn.split(RegExp(r'\s+'))) {
      if (raw.isEmpty) continue;
      if (RegExp(r'^\d+\.+$').hasMatch(raw)) continue;
      out.add(raw);
    }
    return out;
  }

  void _say(String text, {bool forceVoice = false, bool interrupt = false, bool speakVoice = true}) {
    if (!mounted) return;
    setState(() {
      if (_coachMessage.isNotEmpty && _coachMessage != text) {
        _prevCoachMessage = _coachMessage;
      }
      _coachMessage = text;
    });
    if (forceVoice || (_autoVoice && speakVoice)) {
      VoiceCoach.speak(text, rate: _persona.visual.voiceRateFactor, pitch: _persona.visual.voicePitch, coachId: _persona.id, force: forceVoice, interrupt: interrupt);
    }
  }

  void _scrollTickerToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_moveTickerScroll.hasClients) return;
      _moveTickerScroll.animateTo(
        _moveTickerScroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Set<Shape> _buildControlHighlights({
    required Position before,
    required Position after,
    required NormalMove move,
    required _MoveQuality quality,
  }) {
    final shapes = <Shape>{};
    final movedNow = after.board.pieceAt(move.to);
    final mySide = before.turn;
    final oppSide = mySide.opposite;

    if (quality == _MoveQuality.blunder || quality == _MoveQuality.mistake) {
      return shapes;
    }

    // Highlight key tactical targets with subtle arrows (no circles!).
    if (movedNow != null && quality != _MoveQuality.book) {
      int n = 0;
      for (final sq in attacks(movedNow, move.to, after.board.occupied).squares) {
        final target = after.board.pieceAt(sq);
        if (target != null && target.color == oppSide && (target.role == Role.king || _roleValue(target.role) >= 320)) {
          shapes.add(Arrow(color: const Color(0xFFF5A623), orig: move.to, dest: sq));
          n++;
        }
        if (n >= 2) break;
      }
    }

    // Highlight a friendly piece rescued/defended by this move with a calm blue arrow.
    for (final sq in Square.values) {
      final ally = before.board.pieceAt(sq);
      if (ally == null || ally.color != mySide || ally.role == Role.king || sq == move.from) continue;
      final attackedBefore = _countAttackersOn(before, sq, oppSide) > 0;
      final defendedBefore = _countAttackersOn(before, sq, mySide) > 0;
      final defendedAfter = _countAttackersOn(after, sq, mySide) > 0;
      if (attackedBefore && !defendedBefore && defendedAfter) {
        shapes.add(Arrow(color: ShapeColor.blue.color, orig: move.to, dest: sq));
        break;
      }
    }
    return shapes;
  }

  // ---- Chess Engine & Tactical Reason Explainer (NO spoilers / NO next-move dump!) ----

  static int _roleValue(Role role) {
    switch (role) {
      case Role.pawn:
        return 100;
      case Role.knight:
        return 320;
      case Role.bishop:
        return 330;
      case Role.rook:
        return 500;
      case Role.queen:
        return 900;
      case Role.king:
        return 0;
    }
  }

  static int _fileOf(Square sq) => sq.name.codeUnitAt(0) - 97;
  static int _rankOf(Square sq) => sq.name.codeUnitAt(1) - 49;

  static String _roleName(Role role) {
    switch (role) {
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

  static int _evaluate(Position pos) {
    if (pos.isCheckmate) return pos.turn == Side.white ? -30000 : 30000;
    if (pos.isStalemate || pos.isInsufficientMaterial) return 0;
    int score = 0;
    int nonPawnMaterial = 0;
    for (final sq in Square.values) {
      final p = pos.board.pieceAt(sq);
      if (p == null) continue;
      final base = _roleValue(p.role);
      if (p.role != Role.pawn && p.role != Role.king) nonPawnMaterial += base;
      final f = _fileOf(sq);
      final r = _rankOf(sq);
      final rankForSide = p.color == Side.white ? r : (7 - r);
      final centerDist = (f - 3.5).abs() + (r - 3.5).abs();
      int bonus = 0;
      switch (p.role) {
        case Role.pawn:
          bonus = rankForSide * 8 + ((f == 3 || f == 4) && rankForSide >= 2 ? 14 : 0);
        case Role.knight:
          bonus = ((4.5 - centerDist) * 10).round();
        case Role.bishop:
          bonus = ((4.0 - centerDist) * 6).round() + (rankForSide >= 1 ? 8 : 0);
        case Role.rook:
          bonus = (rankForSide == 6 ? 18 : 0) + ((f == 3 || f == 4) ? 6 : 0);
        case Role.queen:
          bonus = ((3.5 - centerDist) * 2).round();
        case Role.king:
          if (nonPawnMaterial <= 2600) {
            bonus = ((4.0 - centerDist) * 8).round();
          } else {
            bonus = rankForSide == 0 && (f <= 2 || f >= 6) ? 30 : -rankForSide * 10;
          }
      }
      final total = base + bonus;
      score += p.color == Side.white ? total : -total;
    }
    if (pos.isCheck) score += pos.turn == Side.white ? -15 : 15;
    return score;
  }

  static List<NormalMove> _legalMoves(Position pos) {
    final moves = <NormalMove>[];
    for (final entry in pos.legalMoves.entries) {
      final from = entry.key;
      final isPawn = pos.board.roleAt(from) == Role.pawn;
      for (final to in entry.value.squares) {
        final promotes = isPawn &&
            ((pos.turn == Side.white && to.rank == Rank.eighth) ||
                (pos.turn == Side.black && to.rank == Rank.first));
        moves.add(NormalMove(from: from, to: to, promotion: promotes ? Role.queen : null));
      }
    }
    moves.sort((a, b) => _moveOrderScore(pos, b).compareTo(_moveOrderScore(pos, a)));
    return moves;
  }

  static int _moveOrderScore(Position pos, NormalMove mv) {
    int s = 0;
    final victim = pos.board.pieceAt(mv.to);
    final attacker = pos.board.pieceAt(mv.from);
    if (victim != null && attacker != null) {
      s += 10 * _roleValue(victim.role) - _roleValue(attacker.role) + 50;
    }
    if (mv.promotion != null) s += 800;
    final f = _fileOf(mv.to);
    final r = _rankOf(mv.to);
    if (f >= 2 && f <= 5 && r >= 2 && r <= 5) s += 20;
    return s;
  }

  static int _quiesce(Position pos, int alpha, int beta, int qDepth) {
    final raw = _evaluate(pos);
    final standPat = pos.turn == Side.white ? raw : -raw;
    if (standPat >= beta) return beta;
    if (standPat > alpha) alpha = standPat;
    if (qDepth <= 0) return alpha;
    final moves = _legalMoves(pos);
    int tried = 0;
    for (final mv in moves) {
      if (pos.board.pieceAt(mv.to) == null && mv.promotion == null) continue;
      final score = -_quiesce(pos.play(mv), -beta, -alpha, qDepth - 1);
      if (score >= beta) return beta;
      if (score > alpha) alpha = score;
      if (++tried >= 8) break;
    }
    return alpha;
  }

  static int _negamax(Position pos, int depth, int alpha, int beta) {
    if (pos.isCheckmate) return -30000 - depth;
    if (pos.isStalemate || pos.isInsufficientMaterial) return 0;
    if (depth == 0) return _quiesce(pos, alpha, beta, 2);
    final moves = _legalMoves(pos);
    final limit = moves.length > 24 ? 24 : moves.length;
    int best = -40000;
    for (int i = 0; i < limit; i++) {
      final next = pos.play(moves[i]);
      final val = -_negamax(next, depth - 1, -beta, -alpha);
      if (val > best) best = val;
      if (val > alpha) alpha = val;
      if (alpha >= beta) break;
    }
    return best;
  }

  (NormalMove?, int) _findBestMove(Position pos, {required int depth, int noiseCp = 0}) {
    final moves = _legalMoves(pos);
    if (moves.isEmpty) return (null, _evaluate(pos));
    final limit = moves.length > 30 ? 30 : moves.length;
    final scored = <(NormalMove, int)>[];
    int bestScore = -40000;
    NormalMove? bestMove;
    for (int i = 0; i < limit; i++) {
      final mv = moves[i];
      final next = pos.play(mv);
      final score = -_negamax(next, depth - 1, -40000, 40000);
      scored.add((mv, score));
      if (score > bestScore) {
        bestScore = score;
        bestMove = mv;
      }
    }
    if (noiseCp > 0 && scored.length > 1) {
      final pool = scored.where((e) => bestScore - e.$2 <= noiseCp).toList();
      if (pool.isNotEmpty) {
        final pick = pool[_rng.nextInt(pool.length)];
        return (pick.$1, pick.$2);
      }
    }
    return (bestMove, bestScore);
  }

  static int _countAttackersOn(Position pos, Square target, Side bySide) {
    int count = 0;
    for (final _ in pos.board.attacksTo(target, bySide).squares) {
      // Just count attackers.
      count++;
    }
    return count;
  }

  static _MoveQuality _classifyMove({
    required Position before,
    required NormalMove move,
    NormalMove? bestMove,
    required int bestCp,
    required int playedCp,
    required int? secondCp,
    int? bestMate,
    int? playedMate,
    int? secondMate,
    Square? prevCaptureSq,
    required bool showForcedBadge,
    required bool isBook,
    required bool isTopMove,
    required bool usedStockfish,
    bool isRecapture = false,
    double? oppPrevWpOverride,
    int playerElo = 1200,
  }) {
    final after = before.play(move);
    final isEndgame = ChessReviewClassifier.isEndgamePosition(before);
    final isAfterEndgame = ChessReviewClassifier.isEndgamePosition(after);
    final dropCp = math.max(0, bestCp - playedCp);
    final wpBefore = ChessReviewClassifier.expectedPointsPct(bestCp, mate: bestMate, elo: playerElo, isEndgame: isEndgame);
    final wpAfter = ChessReviewClassifier.expectedPointsPct(playedCp, mate: playedMate, elo: playerElo, isEndgame: isAfterEndgame);
    final wpDrop = math.max(0.0, wpBefore - wpAfter);
    final secondWp = secondCp != null
        ? ChessReviewClassifier.expectedPointsPct(secondCp, mate: secondMate, elo: playerElo, isEndgame: isEndgame)
        : null;
    final cleanBook = isBook && wpDrop < 6.0 && dropCp < 80;
    final isSingleLegal = !cleanBook && _legalMoves(before).length == 1;
    final isForced = showForcedBadge && isSingleLegal;
    final isBest = isTopMove || isSingleLegal || (dropCp <= 3 && wpDrop <= 0.05) || after.isCheckmate;

    final sac = usedStockfish && !cleanBook && !isForced
        ? ChessReviewClassifier.detectTrueSacrifice(before, after, move, isRecapture: isRecapture)
        : const SacrificeResult(isSacrifice: false);
    final trickyTag = usedStockfish && !cleanBook && !isForced && !isBest
        ? ChessReviewClassifier.detectTrickyMove(
            before,
            after,
            move,
            bestMove: bestMove,
            prevCaptureSq: prevCaptureSq,
            isRecapture: isRecapture,
          )
        : '';
    final cls = ChessReviewClassifier.classifyMoveV2(
      loss: wpDrop,
      isBest: isBest,
      playedWpAfter: wpAfter,
      bestWp: wpBefore,
      secondWp: secondWp,
      sacrifice: sac.isSacrifice,
      oppPrevWp: oppPrevWpOverride ?? wpBefore,
      playerElo: playerElo,
      underpromoBrilliant: ChessReviewClassifier.isBrilliantUnderpromotion(before, move, wpAfter),
      isBook: cleanBook,
      isForced: isForced,
      cpAfter: playedCp,
      bestCp: bestCp,
      secondCp: secondCp,
      isRecapture: isRecapture,
      isCheckmate: after.isCheckmate,
      matDiffBefore: ChessReviewClassifier.materialDiff(before, before.turn),
      strictChessCom: false,
      isTricky: trickyTag.isNotEmpty,
      isCapture: before.board.pieceAt(move.to) != null,
    );
    return switch (cls) {
      ChessMoveClass.brilliant => _MoveQuality.brilliant,
      ChessMoveClass.great => _MoveQuality.great,
      ChessMoveClass.tricky => _MoveQuality.tricky,
      ChessMoveClass.book => _MoveQuality.book,
      ChessMoveClass.forced => _MoveQuality.forced,
      ChessMoveClass.best => _MoveQuality.best,
      ChessMoveClass.excellent => _MoveQuality.excellent,
      ChessMoveClass.good => _MoveQuality.good,
      ChessMoveClass.inaccuracy => _MoveQuality.inaccuracy,
      ChessMoveClass.mistake => _MoveQuality.mistake,
      ChessMoveClass.miss => _MoveQuality.miss,
      ChessMoveClass.blunder => _MoveQuality.blunder,
    };
  }

  /// Explains WHY a move is good or bad in plain English — WITHOUT spoiling the next moves!
  String _explainMoveOutcome({
    required Position before,
    required Position after,
    required NormalMove move,
    required String san,
    required _MoveQuality quality,
    required int dropCp,
    required bool isPlayer,
    NormalMove? bestMove,
    String? bestSan,
    String trickyTag = '',
    double? secondWp,
    double? oppPrevWp,
    double? playedWpAfter,
  }) {
    final mover = before.board.pieceAt(move.from);
    final victim = before.board.pieceAt(move.to);
    final oppSide = before.turn.opposite;
    final mySide = before.turn;

    if (after.isCheckmate) return '$san delivers checkmate!';

    // Check tactical features on the resulting board (no future move sequences leaked!)
    final isCastling = mover?.role == Role.king && (_fileOf(move.from) - _fileOf(move.to)).abs() == 2;
    final isCenter = _fileOf(move.to) >= 2 && _fileOf(move.to) <= 5 && _rankOf(move.to) >= 2 && _rankOf(move.to) <= 5;
    final developed = (mover?.role == Role.knight || mover?.role == Role.bishop) &&
        ((mySide == Side.white && _rankOf(move.from) == 0) ||
            (mySide == Side.black && _rankOf(move.from) == 7));

    // Surprise attack / double attack check from destination square
    int highValueTargets = 0;
    String firstTargetDesc = '';
    final movedPieceNow = after.board.pieceAt(move.to);
    final attackedSquares = movedPieceNow != null
        ? attacks(movedPieceNow, move.to, after.board.occupied).squares
        : const <Square>[];
    for (final attackedSq in attackedSquares) {
      final p = after.board.pieceAt(attackedSq);
      if (p != null && p.color == oppSide && (p.role == Role.king || _roleValue(p.role) >= 300)) {
        final defended = _countAttackersOn(after, attackedSq, oppSide) > 0;
        if (!defended || p.role == Role.king || (mover != null && _roleValue(p.role) > _roleValue(mover.role))) {
          highValueTargets++;
          if (firstTargetDesc.isEmpty) {
            firstTargetDesc = '${_roleName(p.role)} on ${attackedSq.name}';
          }
        }
      }
    }

    // Did this move rescue/defend a previously attacked friendly piece?
    String defendedPiece = '';
    for (final sq in Square.values) {
      final ally = before.board.pieceAt(sq);
      if (ally == null || ally.color != mySide || ally.role == Role.king || sq == move.from) continue;
      final attackedBefore = _countAttackersOn(before, sq, oppSide) > 0;
      final defendedBefore = _countAttackersOn(before, sq, mySide) > 0;
      final defendedAfter = _countAttackersOn(after, sq, mySide) > 0;
      if (attackedBefore && !defendedBefore && defendedAfter) {
        defendedPiece = 'your ${_roleName(ally.role)} on ${sq.name}';
        break;
      }
    }

    // Did the moved piece step onto an attacked, undefended square?
    final movedNowAttacked = _countAttackersOn(after, move.to, oppSide) > 0;
    final movedNowDefended = _countAttackersOn(after, move.to, mySide) > 0;

    // Detect if player rescued an attacked piece by moving it out of danger!
    final wasAttackedBefore = _countAttackersOn(before, move.from, oppSide) > 0;
    final steppedToSafety = wasAttackedBefore && !movedNowAttacked && mover != null && mover.role != Role.pawn;

    // Bot natural first-person thoughts (warm, conversational, never robotic!)
    if (!isPlayer) {
      if (after.isCheck) {
        return _pickLine([
          'Giving check with $san to test how you answer.',
          'Throwing in a check with $san — watch your king options.',
        ]);
      }
      if (victim != null) {
        return _pickLine([
          'I will scoop up that ${_roleName(victim.role)} on ${move.to.name}.',
          'Taking the ${_roleName(victim.role)} with $san to keep the pressure up.',
        ]);
      }
      if (mover?.role == Role.queen) {
        return _pickLine([
          'I think I will move my queen now and see how you react.',
          'Getting my queen to a safer, more active spot.',
        ]);
      }
      if (developed) {
        return _pickLine([
          'Developing another piece with $san and keeping an eye on the center.',
          'I want to get my pieces coordinated before starting any attack.',
        ]);
      }
      if (mover?.role == Role.pawn && isCenter) {
        return _pickLine([
          'I am trying to grab a little central space here.',
          'Pushing $san to challenge your grip on the center.',
        ]);
      }
      if (isCastling) {
        return _pickLine([
          'Tucking my king away nicely before the position opens up.',
          'Safety first — castling and activating the rook.',
        ]);
      }
      return _pickLine([
        'Going with $san to keep things flexible.',
        'Just quietly improving my position with $san.',
        'I like $san here — let us see what you come up with.',
      ]);
    }

    // 0. Forced / Miss explanations
    if (quality == _MoveQuality.forced) {
      return 'Only legal move — $san is forced.';
    }
    if (quality == _MoveQuality.miss) {
      if (bestMove != null && before.isLegal(bestMove) && bestSan != null) {
        final bestCap = before.board.pieceAt(bestMove.to);
        if (bestCap != null && bestCap.color == oppSide && bestCap.role != Role.pawn) {
          return 'Missed chance! $bestSan won the ${_roleName(bestCap.role)} on ${bestMove.to.name}.';
        }
        final bAfter = before.play(bestMove);
        final bDest = ChessReviewClassifier.visualMoveDestSquare(before, bestMove);
        if (bAfter.isCheckmate) {
          return 'Missed checkmate! $bestSan ended the game immediately.';
        }
        if (ChessReviewClassifier.forkTargetCount(bAfter, bDest) >= 2) {
          return 'Missed fork! $bestSan attacked multiple targets at once.';
        }
        if (ChessReviewClassifier.createsPinToKing(bAfter, bDest, mySide)) {
          return 'Missed pin! $bestSan pinned a piece against my king.';
        }
      }
      return _pickLine([
        'Missed chance! Something sharper was available against my last move.',
        'Ooh, you missed a strong opportunity there — still a playable game!',
      ]);
    }

    // 1. Bad moves (warm, human warning without leaking lines)
    if (quality == _MoveQuality.blunder || quality == _MoveQuality.mistake) {
      if (movedNowAttacked && !movedNowDefended && mover != null && mover.role != Role.pawn) {
        return _pickLine([
          'Careful, I see a chance to take your undefended ${_roleName(mover.role)} on ${move.to.name}.',
          'Hold on — your ${_roleName(mover.role)} on ${move.to.name} looks completely loose right now.',
        ]);
      }
      // Check if moved piece is attacked by a lower-value piece.
      if (movedNowAttacked && mover != null && mover.role != Role.pawn && mover.role != Role.king) {
        int minAtk = 999999;
        for (final asq in after.board.attacksTo(move.to, oppSide).squares) {
          final ap = after.board.pieceAt(asq);
          if (ap != null) minAtk = math.min(minAtk, ChessReviewClassifier.attackerValue(ap.role));
        }
        if (minAtk + 100 < ChessReviewClassifier.materialValue(mover.role)) {
          return _pickLine([
            'Watch out — your ${_roleName(mover.role)} on ${move.to.name} can be hit by a smaller piece.',
            'Careful with $san — a cheaper piece is eyeing your ${_roleName(mover.role)} on ${move.to.name}.',
          ]);
        }
      }
      // Check if another friendly piece was left hanging on the board.
      for (final sq in Square.values) {
        if (sq == move.to) continue;
        final ally = after.board.pieceAt(sq);
        if (ally == null || ally.color != mySide || ally.role == Role.pawn || ally.role == Role.king) continue;
        final atkAfter = after.board.attacksTo(sq, oppSide).squares;
        if (atkAfter.isEmpty) continue;
        final defAfter = after.board.attacksTo(sq, mySide).squares;
        final atkBefore = before.board.attacksTo(sq, oppSide).squares;
        final defBefore = before.board.attacksTo(sq, mySide).squares;
        int minAllyAtk = 999999;
        for (final asq in atkAfter) {
          final ap = after.board.pieceAt(asq);
          if (ap != null) minAllyAtk = math.min(minAllyAtk, ChessReviewClassifier.attackerValue(ap.role));
        }
        final losingAlly = defAfter.isEmpty || minAllyAtk + 100 < ChessReviewClassifier.materialValue(ally.role);
        if (losingAlly && (atkAfter.length > atkBefore.length || defAfter.length < defBefore.length)) {
          return _pickLine([
            'Careful — $san leaves your ${_roleName(ally.role)} on ${sq.name} vulnerable!',
            'Hold on, your ${_roleName(ally.role)} on ${sq.name} can be targeted now.',
          ]);
        }
      }
      if (after.board.attacksTo(after.board.kingOf(mySide) ?? move.to, oppSide).squares.isNotEmpty) {
        return _pickLine([
          'Careful! $san lets me stir up real trouble around your king.',
          'Whoa, that opens up lines toward your king. Want another look?',
        ]);
      }
      return _pickLine([
        'Hmm, $san gives me a real opening here. Want to try a safer idea?',
        'Careful with $san — something stronger was sitting there.',
      ]);
    }

    if (quality == _MoveQuality.inaccuracy) {
      if (defendedPiece.isEmpty && movedNowAttacked && !movedNowDefended) {
        return _pickLine([
          'Playable, though your piece on ${move.to.name} could turn into a target later.',
          '$san works, just keep an eye on ${move.to.name} so it does not get picked off.',
        ]);
      }
      return _pickLine([
        'Not bad, though there was a slightly more active way to keep the pressure on.',
        '$san is okay, I think you could grab a bit more control here though.',
      ]);
    }

    // 2. Brilliant / Great moves (genuinely earned via Stockfish!)
    if (quality == _MoveQuality.brilliant) {
      return _pickLine([
        'Oh, what a find! $san is a genuinely brilliant sacrifice that keeps everything working together.',
        'Brilliant! You really spotted something special with $san.',
      ]);
    }
    if (quality == _MoveQuality.great) {
      final wasLosing = (secondWp != null && secondWp <= 35.0) || (oppPrevWp != null && oppPrevWp < 40.0);
      if (wasLosing && (playedWpAfter == null || playedWpAfter < 62.0)) {
        return 'Great defensive find! $san was the only move saving your position.';
      }
      if (playedWpAfter != null && playedWpAfter >= 65.0) {
        return 'Great find! $san is the only move keeping a winning edge.';
      }
      if (highValueTargets >= 2) {
        return _pickLine([
          'Great move! $san catches two big targets at once.',
          'Sharp eye! $san hits multiple pieces and forces a tough reply.',
        ]);
      }
      return 'Great move! $san finds the exact critical idea.';
    }

    if (quality == _MoveQuality.tricky) {
      return ChessReviewClassifier.explainTrickyTag(trickyTag, san, oppSide == Side.white ? 'White' : 'Black');
    }

    // 3. Book Opening Move
    if (quality == _MoveQuality.book) {
      if (san == 'e4' && _history.isEmpty) return 'Best by test — controlling the center.';
      if (san == 'd4' && _history.isEmpty) return 'Classic opening move, fighting for the center right away.';
      final styleNote = _openingLabel != 'Starting position' ? ' in the $_openingLabel' : '';
      return _pickLine([
        'Solid theory with $san$styleNote.',
        'Right out of the book$styleNote — I like it.',
        'Clean developing theory$styleNote.',
      ]);
    }

    // 4. Good / Best / Excellent moves — natural, warm coaching reactions!
    if (highValueTargets >= 2) {
      return _pickLine([
        'Nice tactic! $san puts pressure on more than one target at once.',
        'Oh, smart move — that creates a double threat.',
      ]);
    }
    if (isCastling) {
      return _pickLine([
        'Good call getting the king tucked away and bringing the rook out.',
        'Nice and safe! Now your rook is ready to join the game.',
      ]);
    }
    if (steppedToSafety && mover != null) {
      return _pickLine([
        'You spotted the threat and stepped away. Very nice board awareness.',
        'Good eye pulling your ${_roleName(mover.role)} out of danger.',
      ]);
    }
    if (defendedPiece.isNotEmpty) {
      return _pickLine([
        'You are not letting me have anything, good defense! I like that.',
        'Smart defense — protecting $defendedPiece keeps your camp solid.',
      ]);
    }
    if (victim != null) {
      return _pickLine([
        'Clean capture on ${move.to.name}.',
        'Nice pickup — grabbing that ${_roleName(victim.role)} improves your position.',
      ]);
    }
    if (after.isCheck) {
      return _pickLine([
        'Nice check with $san — keeping the momentum on your side.',
        'Checking the king and staying active, good stuff.',
      ]);
    }
    if (firstTargetDesc.isNotEmpty && movedNowDefended) {
      return _pickLine([
        'Active play! Asking a question to the $firstTargetDesc from a safe spot.',
        'I like how active $san is, putting pressure on the $firstTargetDesc.',
      ]);
    }
    if (developed) {
      return _pickLine([
        'Nice developing move! Getting another piece into the action.',
        'Smooth development — your pieces are working nicely together.',
      ]);
    }
    if (mover?.role == Role.pawn && isCenter) {
      return _pickLine([
        'Claiming nice central space with $san.',
        'Good pawn push, opening lines for your pieces.',
      ]);
    }
    return _pickLine([
      'Steady move with $san — keeping things well connected.',
      'Nice quiet move, I like that patience.',
      'Good choice! Everything stays solid and flexible.',
    ]);
  }

  // ---- Move Handling & Opponent Turn ----

  Future<void> _onPlayerMove(Move rawMove) async {
    if (!_canPlayerMove || rawMove is! NormalMove) return;
    NormalMove candidate = rawMove;
    if (isPromotionPawnMove(_pos, candidate) && candidate.promotion == null) {
      candidate = NormalMove(from: rawMove.from, to: rawMove.to, promotion: Role.queen);
    }
    if (!_pos.isLegal(candidate)) {
      _syncBoard();
      return;
    }

    final seq = ++_moveSeq;
    final beforePos = _pos;
    final playedTuple = beforePos.makeSan(candidate);
    final nextPos = playedTuple.$1;
    final san = playedTuple.$2;
    final isBook = _bookBranches.any((b) => _stripSan(b.san) == _stripSan(san));
    final uciBefore = _uciMovesUpToHistory();
    final uciAfter = <UCIMove>[...uciBefore, candidate.uci];

    // Clear any caught blunder cleanly so retrying by dragging NEVER leaves the previous move flagged red!
    setState(() {
      _pendingBlunder = null;
      _lastQuality = _history.isNotEmpty ? _history.last.quality : null;
      _evaluating = true;
      _hintMove = null;
      _hintStage = 0;
    });

    // Real full-strength Stockfish MultiPV=2 evaluation (with clean fallback to local negamax)
    NormalMove? bestMv;
    int bestCp = 0;
    int playedCp = 0;
    int? secondCp;
    int? bestMate;
    int? playedMate;
    int? secondMate;
    NormalMove? threatMove;
    bool usedSf = false;

    if (_engineReady && _sfEngine != null) {
      final beforeEval = await _searchCoachStockfish(
        uciMoves: uciBefore,
        limit: const SearchLimit.movetime(Duration(milliseconds: 140)),
        multiPv: 2,
      );
      if (!mounted || seq != _moveSeq) return;
      if (beforeEval != null) {
        usedSf = true;
        bestMv = beforeEval.bestMove;
        bestCp = beforeEval.bestCp;
        secondCp = beforeEval.secondCp;
        bestMate = beforeEval.mate;
        secondMate = beforeEval.secondMate;
        final sameAsTop = bestMv != null &&
            ChessReviewClassifier.sameMove(beforePos, bestMv, candidate);
        if (sameAsTop) {
          playedCp = bestCp;
          playedMate = nextPos.isCheckmate ? 0 : (bestMate != null && bestMate > 0 ? (bestMate - 1).clamp(0, 99) : bestMate);
        } else {
          final afterEval = await _searchCoachStockfish(
            uciMoves: uciAfter,
            limit: const SearchLimit.movetime(Duration(milliseconds: 120)),
            multiPv: 1,
          );
          if (!mounted || seq != _moveSeq) return;
          if (afterEval != null) {
            playedCp = nextPos.isCheckmate ? 10000 : -afterEval.bestCp;
            playedMate = nextPos.isCheckmate ? 0 : (afterEval.mate != null ? -afterEval.mate! : null);
            threatMove = afterEval.bestMove;
          } else {
            playedCp = -_negamax(nextPos, 1, -40000, 40000);
          }
        }
      }
    }

    if (!usedSf) {
      final (fbBest, fbScore) = _findBestMove(beforePos, depth: 2);
      bestMv = fbBest;
      bestCp = fbScore;
      playedCp = -_negamax(nextPos, 1, -40000, 40000);
    }

    if (!mounted || seq != _moveSeq) return;
    final drop = math.max(0, bestCp - playedCp);
    final sameAsBest = bestMv != null &&
        ChessReviewClassifier.sameMove(beforePos, bestMv, candidate);

    final prevWasCaptureOnTarget = _history.length >= 2 &&
        _history.last.move.to == candidate.to &&
        _history[_history.length - 2].position.board.occupied.squares.length >
            _history.last.position.board.occupied.squares.length;
    final prevCaptureSq = (_history.length >= 2 &&
            _history[_history.length - 2].position.board.occupied.squares.length >
                _history.last.position.board.occupied.squares.length)
        ? _history.last.move.to
        : null;
    final isRecapMove = beforePos.board.pieceAt(candidate.to) != null && prevWasCaptureOnTarget;
    final isEndgameNow = ChessReviewClassifier.isEndgamePosition(beforePos);
    final oppPrevWp = _history.length >= 2
        ? ChessReviewClassifier.expectedPointsPct(
            beforePos.turn == Side.white
                ? _history[_history.length - 2].evalWhiteCp
                : -_history[_history.length - 2].evalWhiteCp,
            elo: _level.elo,
            isEndgame: isEndgameNow,
          )
        : null;
    final quality = _classifyMove(
      before: beforePos,
      move: candidate,
      bestMove: bestMv,
      bestCp: bestCp,
      playedCp: playedCp,
      secondCp: secondCp,
      bestMate: bestMate,
      playedMate: playedMate,
      secondMate: secondMate,
      prevCaptureSq: prevCaptureSq,
      showForcedBadge: _showForcedBadge,
      isBook: isBook,
      isTopMove: sameAsBest,
      usedStockfish: usedSf,
      isRecapture: isRecapMove,
      oppPrevWpOverride: oppPrevWp,
      playerElo: _level.elo,
    );
    final bestSanStr = (bestMv != null && beforePos.isLegal(bestMv))
        ? beforePos.makeSan(bestMv).$2
        : null;
    final trickyTagStr = quality == _MoveQuality.tricky
        ? ChessReviewClassifier.detectTrickyMove(
            beforePos,
            nextPos,
            candidate,
            bestMove: bestMv,
            prevCaptureSq: prevCaptureSq,
            isRecapture: isRecapMove,
          )
        : '';
    final wpBeforeCoach = ChessReviewClassifier.expectedPointsPct(bestCp, mate: bestMate, elo: _level.elo, isEndgame: isEndgameNow);
    final wpAfterCoach = ChessReviewClassifier.expectedPointsPct(playedCp, mate: playedMate, elo: _level.elo, isEndgame: ChessReviewClassifier.isEndgamePosition(nextPos));
    final secondWpCoach = secondCp != null
        ? ChessReviewClassifier.expectedPointsPct(secondCp, mate: secondMate, elo: _level.elo, isEndgame: isEndgameNow)
        : null;
    final explanation = _explainMoveOutcome(
      before: beforePos,
      after: nextPos,
      move: candidate,
      san: san,
      quality: quality,
      dropCp: drop,
      isPlayer: true,
      bestMove: bestMv,
      bestSan: bestSanStr,
      trickyTag: trickyTagStr,
      secondWp: secondWpCoach,
      oppPrevWp: oppPrevWp ?? wpBeforeCoach,
      playedWpAfter: wpAfterCoach,
    );
    final evalWhiteAfter = beforePos.turn == Side.white ? playedCp : -playedCp;

    setState(() => _evaluating = false);

    if (_interceptBlunders &&
        (quality == _MoveQuality.blunder || (quality == _MoveQuality.mistake && drop >= 210))) {
      _hadOpeningMistake = true;
      setState(() {
        _pendingBlunder = _PendingBlunder(
          playerMove: candidate,
          playerSan: san,
          afterPlayer: nextPos,
          bestMove: bestMv,
          threatMove: threatMove,
          dropCp: drop,
          explanation: explanation,
          quality: quality,
        );
        _hintMove = bestMv;
        // Do NOT overwrite _lastQuality here — _pendingBlunder.quality renders the blunder badge,
        // keeping _lastQuality safely tied to _history.last so Retry/Undo NEVER mislabels the prior move!
      });
      _say(explanation, interrupt: true);
      _syncBoard();
      return;
    }

    _commitMove(
      move: candidate,
      san: san,
      nextPos: nextPos,
      quality: quality,
      reason: explanation,
      isPlayer: true,
      evalWhiteOverride: evalWhiteAfter,
    );
  }

  void _commitMove({
    required NormalMove move,
    required String san,
    required Position nextPos,
    required _MoveQuality quality,
    required String reason,
    required bool isPlayer,
    int? evalWhiteOverride,
  }) {
    if (isPlayer) {
      ref.read(moveFeedbackServiceProvider).playedMove(SanMove(san, move));
      final feedbackSound = !_feedbackSfxOn
          ? null
          : switch (quality) {
              _MoveQuality.brilliant => Sound.reviewBrilliant,
              _MoveQuality.tricky => Sound.reviewGreat,
              _ => null,
            };
      if (feedbackSound != null) {
        Future<void>.delayed(const Duration(milliseconds: 65), () {
          if (mounted) {
            ref.read(soundServiceProvider).play(feedbackSound, volume: 0.85);
          }
        });
      }
    } else {
      ref.read(moveFeedbackServiceProvider).replayedMove(SanMove(san, move));
    }
    final evalNow = evalWhiteOverride ??
        (nextPos.turn == Side.white ? _negamax(nextPos, 0, -40000, 40000) : -_negamax(nextPos, 0, -40000, 40000));
    final cShapes = _buildControlHighlights(before: _pos, after: nextPos, move: move, quality: quality);
    setState(() {
      _reviewCursor = null;
      _controlShapes = isPlayer ? cShapes : const {};
      _history.add(
        _HistoryEntry(
          position: _pos,
          san: san,
          move: move,
          quality: quality,
          evalWhiteCp: evalNow,
          reason: reason,
        ),
      );
      _sanLine.add(san);
      _pos = nextPos;
      _evalWhiteCp = evalNow;
      _lastMove = move;
      _lastQuality = quality;
      _hintMove = null;
      _hintStage = 0;
      _pendingBlunder = null;
    });
    _syncBoard();
    _refreshOpeningAndBook();
    _scrollTickerToEnd();

    // Record practice progress back into Roadmap after playing 8 plies in opening guide!
    if (isPlayer && _openingGuide && _sanLine.length == 8 && _openingKey.isNotEmpty) {
      StudioStore.recordOpeningPractice(_openingKey, struggled: _hadOpeningMistake);
    }

    // By default, voice ONLY explains YOUR move — never talks over opponent turn!
    _say(reason, interrupt: false, speakVoice: isPlayer || _speakOpponent);
    if (_checkGameOver()) return;
    if (isPlayer) {
      _scheduleBotMove();
    }
  }

  void _takeBackPendingBlunder() {
    ref.read(soundServiceProvider).play(Sound.confirmation);
    final best = _pendingBlunder?.bestMove;
    setState(() {
      _pendingBlunder = null;
      _lastQuality = _history.isNotEmpty ? _history.last.quality : null;
      _hintMove = best;
      _hintStage = best != null ? 2 : 0;
    });
    _say(
      _pickLine([
        'Let us take another look — see what is undefended or check the arrow.',
        'Good instinct retrying! Try finding a safer, more active move.',
      ]),
      interrupt: true,
    );
    _syncBoard();
  }

  void _keepPendingBlunder() {
    final pending = _pendingBlunder;
    if (pending == null) return;
    _commitMove(
      move: pending.playerMove,
      san: pending.playerSan,
      nextPos: pending.afterPlayer,
      quality: pending.quality,
      reason: pending.explanation,
      isPlayer: true,
    );
  }

  void _scheduleBotMove() {
    _botTimer?.cancel();
    final seq = ++_moveSeq;
    setState(() => _thinking = true);
    _syncBoard();
    _botTimer = Timer(const Duration(milliseconds: 520), () async {
      if (!mounted || seq != _moveSeq || _pos.isGameOver || _pos.turn == _playerSide) {
        if (mounted && seq == _moveSeq) setState(() => _thinking = false);
        return;
      }

      final beforePos = _pos;
      NormalMove? chosenMove;
      bool isBookMove = false;
      int? sfEvalWhite;

      // In Opening Guide mode, steer the opponent along real book lines during early moves!
      if (_openingGuide && _history.length < 10 && _bookBranches.isNotEmpty) {
        final filtered = _filteredBookBranches();
        if (filtered.isNotEmpty) {
          final pick = filtered[_rng.nextInt(math.min(3, filtered.length))];
          final parsed = beforePos.parseSan(pick.san);
          if (parsed is NormalMove && beforePos.isLegal(parsed)) {
            chosenMove = parsed;
            isBookMove = true;
          }
        }
      }

      // Strength-adjusted Stockfish reply using official UCI Skill Level (0..20)
      if (chosenMove == null && _engineReady && _sfEngine != null) {
        final SearchLimit limit = _level.skillLevel <= 6
            ? SearchLimit.depth(_level.depth)
            : SearchLimit.movetime(Duration(milliseconds: _level.movetimeMs));
        final sfReply = await _searchCoachStockfish(
          uciMoves: _uciMovesUpToHistory(),
          limit: limit,
          multiPv: 1,
          options: IMap({'Skill Level': '${_level.skillLevel}'}),
        );
        if (!mounted || seq != _moveSeq) return;
        if (sfReply?.bestMove != null && beforePos.isLegal(sfReply!.bestMove!)) {
          chosenMove = sfReply.bestMove;
          sfEvalWhite = beforePos.turn == Side.white ? sfReply.bestCp : -sfReply.bestCp;
        }
      }

      if (chosenMove == null) {
        final (fbBest, _) = _findBestMove(
          beforePos,
          depth: math.min(2, _level.depth),
          noiseCp: _level.noiseCp,
        );
        chosenMove = fbBest;
      }

      if (chosenMove == null) {
        if (mounted && seq == _moveSeq) setState(() => _thinking = false);
        _checkGameOver();
        return;
      }

      final played = beforePos.makeSan(chosenMove);
      final quality = isBookMove ? _MoveQuality.book : _MoveQuality.good;
      final reason = _explainMoveOutcome(
        before: beforePos,
        after: played.$1,
        move: chosenMove,
        san: played.$2,
        quality: quality,
        dropCp: 0,
        isPlayer: false,
      );

      if (!mounted || seq != _moveSeq) return;
      setState(() => _thinking = false);
      _commitMove(
        move: chosenMove,
        san: played.$2,
        nextPos: played.$1,
        quality: quality,
        reason: reason,
        isPlayer: false,
        evalWhiteOverride: sfEvalWhite,
      );
    });
  }

  bool _checkGameOver() {
    if (!_pos.isGameOver) return false;
    ref.read(soundServiceProvider).play(Sound.confirmation);
    if (_openingGuide && _openingKey.isNotEmpty) {
      StudioStore.recordOpeningPractice(_openingKey, struggled: _hadOpeningMistake);
    }
    String msg;
    final bool playerWon;
    if (_pos.isCheckmate) {
      final winner = _pos.turn == Side.white ? Side.black : Side.white;
      playerWon = winner == _playerSide;
      msg = playerWon
          ? _pickLine([
              'You win, nice one! Shall we have another go?',
              'Checkmate! Really well played — ready for a rematch?',
            ])
          : _pickLine([
              'Checkmate! Good fight though — let us review the turning point together.',
              'Got you that time! Ready for another round?',
            ]);
    } else if (_pos.isStalemate) {
      playerWon = false;
      msg = 'Stalemate — that ends in a draw.';
    } else {
      playerWon = false;
      msg = 'Draw by insufficient material — nice fight.';
    }
    _say(msg, interrupt: false);
    Future<void>.delayed(const Duration(milliseconds: 550), () {
      if (mounted && _pos.isGameOver) _showGameOverSummary(msg);
    });
    return true;
  }

  Future<void> _showGameOverSummary(String headline) async {
    int countQ(_MoveQuality q) {
      int c = 0;
      for (int i = 0; i < _history.length; i++) {
        final isUserPly = _playerSide == Side.white ? i.isEven : i.isOdd;
        if (isUserPly && _history[i].quality == q) c++;
      }
      return c;
    }

    final brilliant = countQ(_MoveQuality.brilliant);
    final great = countQ(_MoveQuality.great);
    final best = countQ(_MoveQuality.best);
    final tricky = countQ(_MoveQuality.tricky);
    final inaccuracy = countQ(_MoveQuality.inaccuracy);
    final mistake = countQ(_MoveQuality.mistake);
    final miss = countQ(_MoveQuality.miss);
    final blunder = countQ(_MoveQuality.blunder);
    final winner = _pos.isCheckmate ? (_pos.turn == Side.white ? Side.black : Side.white) : null;
    final titleText = winner == _playerSide
        ? 'You Beat Coach!'
        : (winner == null ? 'Game Drawn!' : 'Good Game!');
    final subText = _pos.isCheckmate
        ? 'by Checkmate'
        : (_pos.isStalemate ? 'by Stalemate' : 'by Draw');

    await showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => Dialog(
        backgroundColor: const Color(0xFF302E2B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 26),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.share_rounded, color: Colors.white70, size: 20),
                    onPressed: _shareCoachPgn,
                  ),
                  IconButton(
                    icon: const Icon(Icons.volume_up_rounded, color: Colors.white70, size: 20),
                    onPressed: () => VoiceCoach.speak(headline, rate: _persona.visual.voiceRateFactor, pitch: _persona.visual.voicePitch, coachId: _persona.id, force: true, interrupt: true),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 22),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              Text(
                titleText,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 2),
              Text(
                subText,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white60, fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  CoachAvatarWidget(persona: _persona.visual, size: 46, bustOnly: true),
                  const CustomPaint(
                    size: Size(9, 14),
                    painter: _Video2TailPainter(color: Colors.white),
                  ),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        "A nice game! Let's see what we can learn.",
                        style: TextStyle(color: Color(0xFF262421), fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _video2EndCount(_MoveQuality.brilliant, brilliant, 'Brilliant'),
                  _video2EndCount(_MoveQuality.great, great, 'Great'),
                  _video2EndCount(_MoveQuality.best, best, 'Best'),
                  _video2EndCount(_MoveQuality.tricky, tricky, 'Tricky'),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _video2EndCount(_MoveQuality.inaccuracy, inaccuracy, 'Inacc.'),
                  _video2EndCount(_MoveQuality.mistake, mistake, 'Mistake'),
                  _video2EndCount(_MoveQuality.miss, miss, 'Miss'),
                  _video2EndCount(_MoveQuality.blunder, blunder, 'Blunder'),
                ],
              ),
              const SizedBox(height: 18),
              SizedBox(
                height: 48,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF81B64C),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: const Icon(Icons.star_rounded, size: 20),
                  label: const Text('Game Review', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _reviewCoachMatch();
                  },
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 42,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF3D3B37),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          setState(() {
                            _inSetupMode = true;
                            _prevCoachMessage = '';
                            _coachMessage =
                                "Welcome! Let's play a game and I'll teach you strategy along the way. When you're ready, pick a color and let's begin.";
                          });
                        },
                        child: const Text('New Game', style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SizedBox(
                      height: 42,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF3D3B37),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _newGame(side: _playerSide, level: _level);
                        },
                        child: const Text('Rematch', style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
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

  Widget _video2EndCount(_MoveQuality q, int count, String label) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            FlatReviewBadge(kind: q.badgeKind, size: 22),
            const SizedBox(width: 5),
            Text(
              '$count',
              style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(color: Colors.white60, fontSize: 11.5, fontWeight: FontWeight.w600)),
      ],
    );
  }

  Future<void> _askCoachForIdea() async {
    if (!_canPlayerMove) return;
    // Stage 1 & 2: warm Video 2 progressive no-spoiler nudges before revealing the arrow!
    if (_hintStage == 0) {
      final mySide = _pos.turn;
      final oppSide = mySide.opposite;
      final hasExposed = Square.values.any((sq) {
        final p = _pos.board.pieceAt(sq);
        return p != null &&
            p.color == mySide &&
            p.role != Role.king &&
            _countAttackersOn(_pos, sq, oppSide) > 0 &&
            _countAttackersOn(_pos, sq, mySide) == 0;
      });
      setState(() => _hintStage = 1);
      _say(
        hasExposed
            ? "Hmm, one of your pieces is feeling a bit exposed. What's the plan?"
            : "Take a moment to scan for checks, captures, and undefended pieces.",
        forceVoice: true,
        interrupt: true,
      );
      return;
    }
    if (_hintStage == 1) {
      setState(() => _hintStage = 2);
      _say(
        "Is there a way to bolster the position of your threatened piece or create a threat?",
        forceVoice: true,
        interrupt: true,
      );
      return;
    }

    // Stage 3: Full Stockfish best move green arrow!
    final seq = _moveSeq;
    NormalMove? bestMv;
    if (_engineReady && _sfEngine != null) {
      final res = await _searchCoachStockfish(
        uciMoves: _uciMovesUpToHistory(),
        limit: const SearchLimit.movetime(Duration(milliseconds: 220)),
        multiPv: 1,
      );
      if (!mounted || seq != _moveSeq) return;
      bestMv = res?.bestMove;
    }
    bestMv ??= _findBestMove(_pos, depth: 2).$1;
    if (bestMv == null || !_pos.isLegal(bestMv)) return;
    final after = _pos.play(bestMv);
    final san = _pos.makeSan(bestMv).$2;
    final explanation = _explainMoveOutcome(
      before: _pos,
      after: after,
      move: bestMv,
      san: san,
      quality: _MoveQuality.best,
      dropCp: 0,
      isPlayer: true,
    );
    setState(() {
      _hintMove = bestMv;
      _hintStage = 3;
    });
    _say(explanation.isNotEmpty ? "$explanation Try $san." : "Try $san to keep up the pressure.", forceVoice: true, interrupt: true);
    _syncBoard();
  }

  void _playBookBranch(_BookBranch branch) {
    if (!_canPlayerMove) return;
    final parsed = _pos.parseSan(branch.san);
    if (parsed is NormalMove && _pos.isLegal(parsed)) {
      _onPlayerMove(parsed);
    }
  }

  List<_BookBranch> _filteredBookBranches() {
    if (_bookStyle == 'solid') {
      final f = _bookBranches.where((b) => !b.isSharp).toList();
      return f.isNotEmpty ? f : _bookBranches;
    }
    if (_bookStyle == 'sharp') {
      final f = _bookBranches.where((b) => b.isSharp).toList();
      return f.isNotEmpty ? f : _bookBranches;
    }
    return _bookBranches;
  }

  void _undoPair() {
    if (_history.isEmpty || _thinking) return;
    _botTimer?.cancel();
    setState(() {
      _pendingBlunder = null;
      _hintMove = null;
      _reviewCursor = null;
      final target = _history.length >= 2 && _pos.turn == _playerSide
          ? _history.length - 2
          : _history.length - 1;
      final restored = _history[target];
      _history.removeRange(target, _history.length);
      if (_sanLine.length > target) {
        _sanLine.removeRange(target, _sanLine.length);
      }
      _pos = restored.position;
      _evalWhiteCp = _pos.turn == Side.white ? _negamax(_pos, 0, -40000, 40000) : -_negamax(_pos, 0, -40000, 40000);
      _lastMove = _history.isNotEmpty ? _history.last.move : null;
      _lastQuality = _history.isNotEmpty ? _history.last.quality : null;
    });
    _syncBoard();
    _refreshOpeningAndBook();
    _moveSeq++;
    try {
      _activeSearch?.stop();
    } catch (_) {}
    _say('Okay, let us go back.', interrupt: true);
  }

  void _newGame({Side? side, _BotLevel? level}) {
    _moveSeq++;
    _botTimer?.cancel();
    try {
      _activeSearch?.stop();
    } catch (_) {}
    VoiceCoach.stop();
    final nextSide = side ?? _playerSide;
    final nextLevel = level ?? _level;
    unawaited(StudioStore.setCoachLevelId(nextLevel.id));
    setState(() {
      _playerSide = nextSide;
      _orientation = nextSide;
      _level = nextLevel;
      _pos = Chess.initial;
      _evalWhiteCp = _evaluate(_pos);
      _lastMove = null;
      _lastQuality = null;
      _hintMove = null;
      _hintStage = 0;
      _pendingBlunder = null;
      _thinking = false;
      _evaluating = false;
      _hadOpeningMistake = false;
      _reviewCursor = null;
      _controlShapes = const {};
      _history.clear();
      _sanLine.clear();
      _openingLabel = 'Starting position';
      _openingKey = '';
      _inSetupMode = false;
      _prevCoachMessage = '';
      _coachMessage = 'Okay, have fun, and hopefully we can learn something here.';
    });
    _syncBoard();
    _refreshOpeningAndBook();
    if (nextSide == Side.black) _scheduleBotMove();
  }

  static String _stripSan(String s) => s.replaceAll(RegExp(r'[+#!?]'), '');

  String _formatEval(int cp) {
    if (cp.abs() >= 29000) return cp > 0 ? 'M' : '-M';
    final v = cp / 100.0;
    return v >= 0 ? '+${v.toStringAsFixed(1)}' : v.toStringAsFixed(1);
  }

  double _evalWhiteFraction(int cp) {
    // Smooth sigmoid-like mapping into [0.05..0.95]
    final clamped = cp.clamp(-900, 900);
    return (0.5 + (clamped / 1800.0)).clamp(0.05, 0.95);
  }

  Set<Shape> _shapes() {
    final shapes = <Shape>{};
    final pending = _pendingBlunder;
    if (pending != null) {
      if (pending.threatMove != null) {
        shapes.add(Arrow(color: const Color(0xFFF5A623), orig: pending.threatMove!.from, dest: pending.threatMove!.to));
      } else {
        shapes.add(Arrow(color: ShapeColor.red.color, orig: pending.playerMove.from, dest: pending.playerMove.to));
      }
      if (pending.bestMove != null) {
        shapes.add(Arrow(color: const Color(0xFF81B64C), orig: pending.bestMove!.from, dest: pending.bestMove!.to));
      }
      return shapes;
    }
    if (_hintMove != null) {
      shapes.add(Arrow(color: ShapeColor.green.color, orig: _hintMove!.from, dest: _hintMove!.to));
      return shapes;
    }
    // Chessbook / Lotus Chess style: show green arrow for top book move when Opening Guide is on!
    if (_openingGuide && _pos.turn == _playerSide) {
      final branches = _filteredBookBranches();
      if (branches.isNotEmpty) {
        final topBook = _pos.parseSan(branches.first.san);
        if (topBook is NormalMove) {
          shapes.add(Arrow(color: ShapeColor.green.color, orig: topBook.from, dest: topBook.to));
        }
      }
    }
    shapes.addAll(_controlShapes);
    return shapes;
  }

  String _coachResultTag() {
    if (_pos.isCheckmate) return _pos.turn == Side.white ? '0-1' : '1-0';
    if (_pos.isStalemate || _pos.isInsufficientMaterial) return '1/2-1/2';
    return '*';
  }

  String _buildCoachPgn() {
    final now = DateTime.now();
    final dateStr =
        '${now.year}.${now.month.toString().padLeft(2, '0')}.${now.day.toString().padLeft(2, '0')}';
    final white = _playerSide == Side.white ? 'You' : 'ChessMate Coach (${_persona.label})';
    final black = _playerSide == Side.black ? 'You' : 'ChessMate Coach (${_persona.label})';
    final result = _coachResultTag();
    final opening = _openingLabel.isNotEmpty ? _openingLabel : 'Coach Match';
    final buf = StringBuffer()
      ..writeln('[Event "ChessMate Coach Match"]')
      ..writeln('[Site "ChessMate"]')
      ..writeln('[Date "$dateStr"]')
      ..writeln('[White "$white"]')
      ..writeln('[Black "$black"]')
      ..writeln('[Result "$result"]')
      ..writeln('[Opening "$opening"]')
      ..writeln();
    for (int i = 0; i < _history.length; i++) {
      if (i.isEven) buf.write('${(i ~/ 2) + 1}. ');
      buf.write('${_history[i].san} ');
    }
    buf.write(result);
    return buf.toString().trim();
  }

  void _shareCoachPgn() {
    if (_history.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Play at least one move to share the PGN!')),
      );
      return;
    }
    launchShareDialog(context, ShareParams(text: _buildCoachPgn()));
  }

  void _reviewCoachMatch() {
    if (_history.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Play at least one move to review your match!')),
      );
      return;
    }
    final sans = _history.map((e) => e.san).toList();
    final white = _playerSide == Side.white ? 'You' : 'Coach (${_persona.label})';
    final black = _playerSide == Side.black ? 'You' : 'Coach (${_persona.label})';
    VoiceCoach.stop();
    Navigator.of(context).push(
      ChessReviewBoardScreen.buildRoute(
        whiteName: white,
        blackName: black,
        resultLabel: _coachResultTag(),
        openingName: _openingLabel.isNotEmpty ? _openingLabel : 'Coach Match',
        userSide: _playerSide,
        sanMoves: sans,
        platformLabel: 'Coach Match',
        initialFen: widget.initialFen,
        whiteElo: _playerSide == Side.white ? null : _level.elo,
        blackElo: _playerSide == Side.black ? null : _level.elo,
      ),
    );
  }

  Future<void> _showCoachPreferencesSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          return ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              const Text('Coach Mode Preferences', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              const Text(
                'These display toggles apply to Coach Mode & Game Review only.',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 10),
              SwitchListTile(
                title: const Text('Auto-Voice Every Move'),
                subtitle: const Text('Queued playback so explanations never cut off'),
                value: _autoVoice,
                onChanged: (v) async {
                  await StudioStore.setCoachAutoVoice(v);
                  await VoiceCoach.setEnabled(v);
                  if (!v) VoiceCoach.stop();
                  if (mounted) setState(() => _autoVoice = v);
                  setSheet(() {});
                },
              ),
              SwitchListTile(
                title: const Text('Speak Opponent Moves Too'),
                subtitle: const Text('Off by default so Coach only explains your moves'),
                value: _speakOpponent,
                onChanged: (v) async {
                  await StudioStore.setCoachSpeakOpponent(v);
                  if (mounted) setState(() => _speakOpponent = v);
                  setSheet(() {});
                },
              ),
              SwitchListTile(
                title: const Text('Live Evaluation Bar'),
                subtitle: const Text('Show real-time advantage bar next to the board'),
                value: _showEvalBar,
                onChanged: (v) async {
                  await StudioStore.setCoachShowEvalBar(v);
                  await StudioStore.setReviewShowEvalBar(v);
                  if (mounted) setState(() => _showEvalBar = v);
                  setSheet(() {});
                },
              ),
              SwitchListTile(
                title: const Text('Live Move Review Badges'),
                subtitle: const Text('Show Brilliant, Great, Book, Mistake & Blunder tags'),
                value: _showLiveReview,
                onChanged: (v) async {
                  await StudioStore.setCoachShowLiveReview(v);
                  await StudioStore.setReviewShowMoveBadges(v);
                  if (mounted) setState(() => _showLiveReview = v);
                  setSheet(() {});
                },
              ),
              SwitchListTile(
                title: const Text('Opening Guide Mode'),
                subtitle: const Text('Show book styles, problems ahead & train your Roadmap'),
                value: _openingGuide,
                onChanged: (v) async {
                  await StudioStore.setCoachOpeningGuide(v);
                  if (mounted) setState(() => _openingGuide = v);
                  setSheet(() {});
                  _refreshOpeningAndBook();
                },
              ),
              SwitchListTile(
                title: const Text('Blunder Interceptor'),
                subtitle: const Text('Pause & offer take-back before major mistakes'),
                value: _interceptBlunders,
                onChanged: (v) {
                  if (mounted) setState(() => _interceptBlunders = v);
                  setSheet(() {});
                },
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showNewGameSheet() async {
    String pickColor = _playerSide == Side.white ? 'white' : 'black';
    _BotLevel pickLevel = _level;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text('Play Coach', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                      ),
                      Text(
                        '${pickLevel.label} (${pickLevel.elo})',
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF81B64C)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${pickLevel.tagline} · $_engineBadge (Skill ${pickLevel.skillLevel}/20)',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 14),
                  const Text('Coach Strength', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final lvl in _BotLevel.values)
                        ChoiceChip(
                          label: Text('${lvl.label} (${lvl.elo})', style: const TextStyle(fontSize: 12)),
                          selected: pickLevel == lvl,
                          onSelected: (_) => setSheetState(() => pickLevel = lvl),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text('Play as', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  const SizedBox(height: 8),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'white', label: Text('White')),
                      ButtonSegment(value: 'random', label: Text('Random')),
                      ButtonSegment(value: 'black', label: Text('Black')),
                    ],
                    selected: {pickColor},
                    onSelectionChanged: (s) => setSheetState(() => pickColor = s.first),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF81B64C),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Play', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      final side = pickColor == 'random'
                          ? (_rng.nextBool() ? Side.white : Side.black)
                          : (pickColor == 'white' ? Side.white : Side.black);
                      _newGame(side: side, level: pickLevel);
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  String _materialDiffLabel(Side side) {
    int score(Side s) {
      int sum = 0;
      for (final sq in Square.values) {
        final p = _pos.board.pieceAt(sq);
        if (p != null && p.color == s) {
          switch (p.role) {
            case Role.pawn:
              sum += 1;
            case Role.knight:
            case Role.bishop:
              sum += 3;
            case Role.rook:
              sum += 5;
            case Role.queen:
              sum += 9;
            case Role.king:
              break;
          }
        }
      }
      return sum;
    }
    final diff = score(side) - score(side.opposite);
    return diff > 0 ? '+$diff' : '';
  }

  Future<void> _openVideo2OptionsSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF262421),
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: const Icon(Icons.assessment_outlined, color: Color(0xFF81B64C)),
              title: const Text('Review Match', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              onTap: () {
                Navigator.of(ctx).pop();
                _reviewCoachMatch();
              },
            ),
            ListTile(
              leading: const Icon(Icons.share_outlined, color: Colors.white),
              title: const Text('Share PGN', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.of(ctx).pop();
                _shareCoachPgn();
              },
            ),
            ListTile(
              leading: const Icon(Icons.flip_camera_android_outlined, color: Colors.white),
              title: const Text('Flip Board', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.of(ctx).pop();
                setState(() => _orientation = _orientation.opposite);
              },
            ),
            ListTile(
              leading: const Icon(Icons.tune_rounded, color: Colors.white),
              title: const Text('Coach Preferences (Voice / Guide / Eval)', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.of(ctx).pop();
                _showCoachPreferencesSheet();
              },
            ),
            ListTile(
              leading: const Icon(Icons.record_voice_over_outlined, color: Colors.white),
              title: const Text('Voice Studio Settings', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.of(ctx).pop();
                Navigator.of(context).push(VoiceCoachSettingsScreen.buildRoute());
              },
            ),
            ListTile(
              leading: const Icon(Icons.extension_outlined, color: Colors.white),
              title: const Text('Board & Piece Style', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.of(ctx).pop();
                showBoardStyleQuickSheet(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.refresh_rounded, color: Colors.white),
              title: const Text('New Coaching Game', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.of(ctx).pop();
                setState(() {
                  _inSetupMode = true;
                  _pendingBlunder = null;
                  _prevCoachMessage = '';
                  _coachMessage =
                      "Welcome! Let's play a game and I'll teach you strategy along the way. When you're ready, pick a color and let's begin.";
                });
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(boardPreferencesProvider);
    final controller = _controller;
    final evalFrac = _evalWhiteFraction(_evalWhiteCp);
    final topSide = _orientation.opposite;
    final botSide = _orientation;
    final topDiff = _materialDiffLabel(topSide);
    final botDiff = _materialDiffLabel(botSide);

    final darkTheme = ThemeData.dark().copyWith(
      scaffoldBackgroundColor: const Color(0xFF302E2B),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF262421),
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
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
        appBar: _pendingBlunder != null
            ? PreferredSize(
                preferredSize: const Size.fromHeight(56),
                child: SafeArea(
                  bottom: false,
                  child: Container(
                    height: 56,
                    color: const Color(0xFF262421),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 40,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF3D3B37),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              icon: const Icon(Icons.play_arrow_rounded, size: 18),
                              label: const Text('Continue', style: TextStyle(fontWeight: FontWeight.w800)),
                              onPressed: _keepPendingBlunder,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: SizedBox(
                            height: 40,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF81B64C),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              icon: const Icon(Icons.undo_rounded, size: 18),
                              label: const Text('Retry', style: TextStyle(fontWeight: FontWeight.w800)),
                              onPressed: _takeBackPendingBlunder,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            : AppBar(
                leading: IconButton(
                  icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                  onPressed: () => Navigator.of(context).pop(),
                ),
                title: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_inSetupMode) ...[
                      CoachAvatarWidget(persona: _persona.visual, size: 26),
                      const SizedBox(width: 8),
                      const Text('Play Coach'),
                    ] else ...[
                      CoachAvatarWidget(persona: _persona.visual, size: 26),
                      const SizedBox(width: 8),
                      Text(_persona.visual.name),
                    ],
                  ],
                ),
                actions: [
                  IconButton(
                    tooltip: 'Coach Settings',
                    icon: const Icon(Icons.settings_rounded, color: Colors.white),
                    onPressed: _showCoachPreferencesSheet,
                  ),
                ],
              ),
        body: LayoutBuilder(
          builder: (context, constraints) {
            final boardSize = math.min(constraints.maxWidth, constraints.maxHeight * 0.56);
            final cell = boardSize / 8.0;
            final NormalMove? boxMove = _pendingBlunder?.playerMove ??
                (_reviewCursor != null && _reviewCursor! >= 0 && _reviewCursor! < _history.length
                    ? _history[_reviewCursor!].move
                    : (_lastMove is NormalMove ? _lastMove as NormalMove : null));
            final _MoveQuality? boxQuality = _pendingBlunder?.quality ??
                (_reviewCursor != null && _reviewCursor! >= 0 && _reviewCursor! < _history.length
                    ? _history[_reviewCursor!].quality
                    : (_history.isNotEmpty ? _history.last.quality : null));
            (double, double) originOf(Square sq) {
              final f = _fileOf(sq);
              final r = _rankOf(sq);
              final col = _orientation == Side.white ? f : (7 - f);
              final row = _orientation == Side.white ? (7 - r) : r;
              return (col * cell, row * cell);
            }
            final fromPt = boxMove != null ? originOf(boxMove.from) : null;
            final Position boxBeforePos = _pendingBlunder != null
        ? _pos
        : (_reviewCursor != null && _reviewCursor! >= 0 && _reviewCursor! < _history.length
            ? _history[_reviewCursor!].position
            : (_history.isNotEmpty ? _history.last.position : _pos));
    final toPt = boxMove != null ? originOf(visualMoveDestSquare(boxBeforePos, boxMove)) : null;

            return Column(
              children: [
                // Horizontal slim full-width Eval Bar (matches Video 2 exactly!)
                if (!_inSetupMode && _showEvalBar)
                  Container(
                    height: 22,
                    width: double.infinity,
                    color: const Color(0xFF211F1C),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    child: Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: Container(
                            height: 12,
                            color: const Color(0xFF42403C),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: FractionallySizedBox(
                                widthFactor: evalFrac.clamp(0.05, 0.95),
                                child: Container(color: Colors.white),
                              ),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Text(
                            _formatEval(_evalWhiteCp),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: evalFrac > 0.25 ? const Color(0xFF262421) : Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                // Coach Avatar + 2 STACKED Speech Bubbles (previous faded grey + newest crisp white!)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      SizedBox(
                        width: 54,
                        height: 54,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            CoachAvatarWidget(persona: _persona.visual, size: 54, bustOnly: true),
                            if (_thinking || _evaluating)
                              Positioned(
                                right: 0,
                                bottom: 0,
                                child: Container(
                                  width: 18,
                                  height: 18,
                                  padding: const EdgeInsets.all(3),
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF262421),
                                    shape: BoxShape.circle,
                                  ),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: _persona.visual.accentColor,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 2),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!_inSetupMode && _prevCoachMessage.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(left: 9, bottom: 5),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF6B6965),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    _prevCoachMessage,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Color(0xFFECEAE6), fontSize: 12, height: 1.25),
                                  ),
                                ),
                              ),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                const CustomPaint(
                                  size: Size(9, 14),
                                  painter: _Video2TailPainter(color: Colors.white),
                                ),
                                Expanded(
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: () => VoiceCoach.speak(_coachMessage, rate: _persona.visual.voiceRateFactor, pitch: _persona.visual.voicePitch, coachId: _persona.id, force: true, interrupt: true),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        _coachMessage,
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Color(0xFF262421),
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                          height: 1.3,
                                        ),
                                      ),
                                    ),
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

                // FULL-WIDTH Edge-to-Edge Chessboard + Flat Square Highlights + Borderless Flopper Badge
                Expanded(
                  child: Center(
                    child: controller != null
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!_inSetupMode && topDiff.isNotEmpty)
                                SizedBox(
                                  width: boardSize,
                                  child: Padding(
                                    padding: const EdgeInsets.only(right: 8, bottom: 2),
                                    child: Align(
                                      alignment: Alignment.centerRight,
                                      child: Text(topDiff, style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w700)),
                                    ),
                                  ),
                                ),
                              SizedBox(
                                width: boardSize,
                                height: boardSize,
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Opacity(
                                      opacity: _inSetupMode ? 0.55 : 1.0,
                                      child: BoardWidget(
                                        size: boardSize,
                                        orientation: _orientation,
                                        controller: controller,
                                        shapes: _inSetupMode ? const {} : _shapes(),
                                        settings: prefs
                                            .toBoardSettings(Variant.standard, appBrightness: Brightness.dark)
                                            .copyWith(enablePremoves: false, borderRadius: BorderRadius.zero),
                                        onMove: (move, {viaDragAndDrop}) => _onPlayerMove(move),
                                      ),
                                    ),
                                    if (!_inSetupMode && _showLiveReview && boxQuality != null && fromPt != null)
                                      Positioned(
                                        left: fromPt.$1,
                                        top: fromPt.$2,
                                        width: cell,
                                        height: cell,
                                        child: IgnorePointer(
                                          child: Container(color: boxQuality.color.withValues(alpha: 0.28)),
                                        ),
                                      ),
                                    if (!_inSetupMode && _showLiveReview && boxQuality != null && toPt != null)
                                      Positioned(
                                        left: toPt.$1,
                                        top: toPt.$2,
                                        width: cell,
                                        height: cell,
                                        child: IgnorePointer(
                                          child: Container(color: boxQuality.color.withValues(alpha: 0.38)),
                                        ),
                                      ),
                                    if (!_inSetupMode && _showLiveReview && boxQuality != null && toPt != null)
                                      Positioned(
                                        left: (toPt.$1 + cell - 21).clamp(0.0, boardSize - 25),
                                        top: (toPt.$2 - 4).clamp(0.0, boardSize - 25),
                                        child: IgnorePointer(
                                          child: FlatReviewBadge(kind: boxQuality.badgeKind, size: 25, shadow: true),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              if (!_inSetupMode && botDiff.isNotEmpty)
                                SizedBox(
                                  width: boardSize,
                                  child: Padding(
                                    padding: const EdgeInsets.only(right: 8, top: 2),
                                    child: Align(
                                      alignment: Alignment.centerRight,
                                      child: Text(botDiff, style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w700)),
                                    ),
                                  ),
                                ),
                            ],
                          )
                        : const SizedBox.shrink(),
                  ),
                ),

                // Inline Video 2 Play Coach Setup Panel OR Move Ticker + 4-Button Bottom Bar!
                if (_inSetupMode)
                  SafeArea(
                    top: false,
                    child: Container(
                      color: const Color(0xFF262421),
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              children: [
                                for (final p in _CoachPersona.values)
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 3),
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(10),
                                        onTap: () {
                                          setState(() {
                                            _persona = p;
                                            _coachMessage = p.visual.greetings.first;
                                          });
                                          unawaited(StudioStore.setCoachStyle(p.id));
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                                          decoration: BoxDecoration(
                                            color: _persona == p
                                                ? p.visual.accentColor.withValues(alpha: 0.20)
                                                : const Color(0xFF33312D),
                                            borderRadius: BorderRadius.circular(10),
                                            border: _persona == p
                                                ? Border.all(color: p.visual.accentColor, width: 1.8)
                                                : null,
                                          ),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              CoachAvatarWidget(persona: p.visual, size: 42),
                                              const SizedBox(height: 3),
                                              Text(
                                                p.visual.name.replaceFirst('Coach ', ''),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: _persona == p ? Colors.white : Colors.white70,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Row(
                            children: [
                              Expanded(
                                child: Container(
                                  height: 44,
                                  padding: const EdgeInsets.symmetric(horizontal: 12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF3D3B37),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: DropdownButtonHideUnderline(
                                    child: DropdownButton<_BotLevel>(
                                      value: _level,
                                      isExpanded: true,
                                      dropdownColor: const Color(0xFF302E2B),
                                      iconEnabledColor: Colors.white70,
                                      style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700),
                                      items: [
                                        for (final lvl in _BotLevel.values)
                                          DropdownMenuItem(
                                            value: lvl,
                                            child: Row(
                                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                              children: [
                                                Text(lvl.label),
                                                Text('(${lvl.elo})', style: const TextStyle(color: Colors.white54, fontSize: 12.5)),
                                              ],
                                            ),
                                          ),
                                      ],
                                      onChanged: (v) {
                                        if (v != null) {
                                          setState(() => _level = v);
                                          unawaited(StudioStore.setCoachLevelId(v.id));
                                        }
                                      },
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              for (final opt in const [
                                ('white', Icons.shield_outlined, Colors.white, Color(0xFF262421)),
                                ('random', Icons.help_outline_rounded, Color(0xFFB5B2AC), Color(0xFF3D3B37)),
                                ('black', Icons.shield_rounded, Color(0xFF262421), Color(0xFF706D67)),
                              ])
                                Padding(
                                  padding: const EdgeInsets.only(left: 4),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () => setState(() => _setupColor = opt.$1),
                                    child: Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: opt.$1 == 'white'
                                            ? Colors.white
                                            : (opt.$1 == 'black' ? const Color(0xFF1A1917) : const Color(0xFF5A5752)),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: _setupColor == opt.$1 ? const Color(0xFF81B64C) : Colors.transparent,
                                          width: 2.5,
                                        ),
                                      ),
                                      child: Icon(opt.$2, size: 22, color: opt.$4),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF81B64C),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                              onPressed: () {
                                final side = _setupColor == 'random'
                                    ? (_rng.nextBool() ? Side.white : Side.black)
                                    : (_setupColor == 'white' ? Side.white : Side.black);
                                _newGame(side: side, level: _level);
                              },
                              child: const Text('Play', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else ...[
                  // Single-line horizontal Move Ticker with < and > arrows
                  Container(
                    height: 38,
                    color: const Color(0xFF262421),
                    child: Row(
                      children: [
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 32, minHeight: 36),
                          icon: const Icon(Icons.chevron_left_rounded, color: Colors.white70, size: 20),
                          onPressed: _history.isEmpty || _reviewCursor == -1
                              ? null
                              : () {
                                  final nextIdx = ((_reviewCursor ?? (_history.length - 1)) - 1).clamp(-1, _history.length - 1);
                                  setState(() {
                                    _reviewCursor = nextIdx;
                                    _controlShapes = const {};
                                    if (nextIdx >= 0) {
                                      _coachMessage = _history[nextIdx].reason;
                                      _evalWhiteCp = _history[nextIdx].evalWhiteCp;
                                      _lastQuality = _history[nextIdx].quality;
                                    }
                                  });
                                  _syncBoard();
                                },
                        ),
                        Expanded(
                          child: ListView.builder(
                            controller: _moveTickerScroll,
                            scrollDirection: Axis.horizontal,
                            itemCount: _history.length,
                            itemBuilder: (context, i) {
                              final active = (_reviewCursor ?? _history.length - 1) == i;
                              return InkWell(
                                onTap: () {
                                  setState(() {
                                    _reviewCursor = (i == _history.length - 1) ? null : i;
                                    _coachMessage = _history[i].reason;
                                    _evalWhiteCp = _history[i].evalWhiteCp;
                                    _lastQuality = _history[i].quality;
                                  });
                                  _syncBoard();
                                },
                                child: Container(
                                  alignment: Alignment.center,
                                  padding: const EdgeInsets.symmetric(horizontal: 7),
                                  decoration: BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(
                                        color: active ? Colors.white : Colors.transparent,
                                        width: 2.2,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    '${i.isEven ? '${(i ~/ 2) + 1}. ' : ''}${_history[i].san}',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                                      color: active ? Colors.white : Colors.white70,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 32, minHeight: 36),
                          icon: const Icon(Icons.chevron_right_rounded, color: Colors.white70, size: 20),
                          onPressed: _history.isEmpty || _reviewCursor == null
                              ? null
                              : () {
                                  final nextIdx = _reviewCursor! + 1;
                                  setState(() {
                                    if (nextIdx >= _history.length - 1) {
                                      _reviewCursor = null;
                                      _coachMessage = _history.last.reason;
                                      _evalWhiteCp = _history.last.evalWhiteCp;
                                      _lastQuality = _history.last.quality;
                                    } else {
                                      _reviewCursor = nextIdx;
                                      _coachMessage = _history[nextIdx].reason;
                                      _evalWhiteCp = _history[nextIdx].evalWhiteCp;
                                      _lastQuality = _history[nextIdx].quality;
                                    }
                                  });
                                  _syncBoard();
                                },
                        ),
                      ],
                    ),
                  ),

                  // Fixed 4-button Video 2 Bottom Bar: Options | Abort/Resign | Hint | Undo
                  SafeArea(
                    top: false,
                    child: Container(
                      height: 58,
                      color: const Color(0xFF211F1C),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _CoachToolbarBtn(
                            icon: Icons.format_list_bulleted_rounded,
                            label: 'Options',
                            onTap: _openVideo2OptionsSheet,
                          ),
                          _CoachToolbarBtn(
                            icon: Icons.flag_outlined,
                            label: _history.length < 2 ? 'Abort' : 'Resign',
                            onTap: _history.length < 2
                                ? () => setState(() {
                                      _inSetupMode = true;
                                      _pendingBlunder = null;
                                    })
                                : _reviewCoachMatch,
                          ),
                          _CoachToolbarBtn(
                            icon: Icons.lightbulb_outline_rounded,
                            label: 'Hint',
                            active: _hintStage > 0,
                            onTap: _canPlayerMove ? _askCoachForIdea : null,
                          ),
                          _CoachToolbarBtn(
                            icon: Icons.undo_rounded,
                            label: 'Undo',
                            onTap: _history.isNotEmpty && !_thinking ? _undoPair : null,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Video2TailPainter extends CustomPainter {
  const _Video2TailPainter({required this.color});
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
  bool shouldRepaint(covariant _Video2TailPainter oldDelegate) => oldDelegate.color != color;
}

class _CoachToolbarBtn extends StatelessWidget {
  const _CoachToolbarBtn({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = onTap == null
        ? Colors.white30
        : (active ? const Color(0xFF81B64C) : Colors.white70);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: color),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
          ],
        ),
      ),
    );
  }
}

class _LiveEvalBar extends StatelessWidget {
  const _LiveEvalBar({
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
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 280),
                        height: whiteHeight,
                        width: 22,
                        color: const Color(0xFFF1F1F1),
                      ),
                      Expanded(child: Container(width: 22, color: const Color(0xFF2B2B2B))),
                    ]
                  : [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 280),
                        height: blackHeight,
                        width: 22,
                        color: const Color(0xFF2B2B2B),
                      ),
                      Expanded(child: Container(width: 22, color: const Color(0xFFF1F1F1))),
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
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      color: whiteAdv ? const Color(0xFF1F1F1F) : Colors.white,
                    ),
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
