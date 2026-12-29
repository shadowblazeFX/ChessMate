import 'dart:async';
import 'dart:math' as math;

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lichess_mobile/src/db/openings_database.dart';
import 'package:lichess_mobile/src/model/common/chess.dart';
import 'package:lichess_mobile/src/model/settings/board_preferences.dart';
import 'package:lichess_mobile/src/service/move_feedback.dart';
import 'package:lichess_mobile/src/service/opening_service.dart';
import 'package:lichess_mobile/src/service/sound_service.dart';
import 'package:lichess_mobile/src/styles/styles.dart';
import 'package:lichess_mobile/src/utils/navigation.dart';
import 'package:lichess_mobile/src/utils/studio_store.dart';
import 'package:lichess_mobile/src/utils/voice_coach.dart';
import 'package:lichess_mobile/src/utils/share.dart';
import 'package:lichess_mobile/src/view/drills/chess_review_board_screen.dart';
import 'package:lichess_mobile/src/view/more/all_in_one_tools_screen.dart';
import 'package:share_plus/share_plus.dart';
import 'package:lichess_mobile/src/view/settings/piece_set_screen.dart';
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

  static _CoachPersona fromId(String id) {
    for (final p in _CoachPersona.values) {
      if (p.id == id) return p;
    }
    return _CoachPersona.mentor;
  }
}

enum _BotLevel {
  beginner('Beginner', 1, 240),
  club('Club', 2, 70),
  strong('Strong', 2, 0);

  const _BotLevel(this.label, this.depth, this.noiseCp);
  final String label;
  final int depth;
  final int noiseCp;
}

enum _MoveQuality {
  brilliant('Brilliant', '!!', Color(0xFF1BADA6)),
  great('Great', '!', Color(0xFF5B8BBF)),
  tricky('Tricky', '!?', Color(0xFF9B51E0)),
  book('Book', 'B', Color(0xFFA88865)),
  best('Best', '★', Color(0xFF629924)),
  good('Good', '✓', Color(0xFF81B64C)),
  inaccuracy('Inaccuracy', '?!', Color(0xFFE5A93B)),
  mistake('Mistake', '?', Color(0xFFE58F2A)),
  blunder('Blunder', '??', Color(0xFFCA3431));

  const _MoveQuality(this.label, this.symbol, this.color);
  final String label;
  final String symbol;
  final Color color;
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
    required this.dropCp,
    required this.explanation,
    required this.quality,
  });

  final NormalMove playerMove;
  final String playerSan;
  final Position afterPlayer;
  final NormalMove? bestMove;
  final int dropCp;
  final String explanation;
  final _MoveQuality quality;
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
    super.key,
  });

  final List<String> initialMoves;
  final Side initialSide;
  final String? focusOpeningTitle;
  final bool? enableOpeningGuide;

  static Route<dynamic> buildRoute({
    List<String> initialMoves = const [],
    Side initialSide = Side.white,
    String? focusOpeningTitle,
    bool? enableOpeningGuide,
  }) {
    return buildScreenRoute(
      screen: CoachModeScreen(
        initialMoves: initialMoves,
        initialSide: initialSide,
        focusOpeningTitle: focusOpeningTitle,
        enableOpeningGuide: enableOpeningGuide,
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
  _CoachPersona _persona = _CoachPersona.mentor;
  _BotLevel _level = _BotLevel.club;

  bool _autoVoice = true;
  bool _speakOpponent = false;
  int? _reviewCursor; // null = live game, 0..history.length-1 = inspecting previous move
  Set<Shape> _controlShapes = const {};
  bool _showEvalBar = true;
  bool _showLiveReview = true;
  bool _openingGuide = true;
  bool _interceptBlunders = true;
  String _bookStyle = 'all'; // 'all' | 'solid' | 'sharp'

  bool _thinking = false;
  int _evalWhiteCp = 20;
  _MoveQuality? _lastQuality;
  Move? _lastMove;
  NormalMove? _hintMove;
  _PendingBlunder? _pendingBlunder;

  String _openingLabel = 'Starting position';
  String _openingKey = '';
  int _openingProblemsAhead = 0;
  List<_BookBranch> _bookBranches = const [];
  final List<String> _sanLine = [];
  final List<_HistoryEntry> _history = [];
  String _coachMessage =
      'Ready to play! I will explain why each move helps or hurts your position after you play.';
  Timer? _botTimer;
  bool _hadOpeningMistake = false;

  @override
  void initState() {
    super.initState();
    _playerSide = widget.initialSide;
    _orientation = widget.initialSide;
    _applyInitialMoves();
    _loadPrefs();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncBoard();
      _refreshOpeningAndBook();
      if (_pos.turn != _playerSide && !_pos.isGameOver) {
        _scheduleBotMove();
      }
    });
  }

  @override
  void dispose() {
    _botTimer?.cancel();
    VoiceCoach.stop();
    _controller?.dispose();
    super.dispose();
  }

  void _applyInitialMoves() {
    Position p = Chess.initial;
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
    final autoVoice = await StudioStore.getCoachAutoVoice();
    final speakOpp = await StudioStore.getCoachSpeakOpponent();
    final evalBar = await StudioStore.getCoachShowEvalBar();
    final liveReview = await StudioStore.getCoachShowLiveReview();
    final openingGuide = widget.enableOpeningGuide ?? await StudioStore.getCoachOpeningGuide();
    if (!mounted) return;
    setState(() {
      _persona = _CoachPersona.fromId(styleId);
      _autoVoice = autoVoice;
      _speakOpponent = speakOpp;
      _showEvalBar = evalBar;
      _showLiveReview = liveReview;
      _openingGuide = openingGuide;
    });
    _refreshOpeningAndBook();
  }

  bool get _isViewingPast => _reviewCursor != null && _reviewCursor! < _history.length - 1;

  bool get _canPlayerMove =>
      !_isViewingPast &&
      !_pos.isGameOver &&
      !_thinking &&
      _pendingBlunder == null &&
      _pos.turn == _playerSide;

  GameData _makeGameData() {
    final prefs = ref.read(boardPreferencesProvider);
    final Position shownPos;
    final Move? shownLast;
    if (_reviewCursor != null && _reviewCursor! >= 0 && _reviewCursor! < _history.length) {
      final entry = _history[_reviewCursor!];
      shownPos = entry.position.play(entry.move);
      shownLast = entry.move;
    } else if (_reviewCursor == -1) {
      shownPos = Chess.initial;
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
    setState(() => _coachMessage = text);
    if (forceVoice || (_autoVoice && speakVoice)) {
      VoiceCoach.speak(text, force: forceVoice, interrupt: interrupt);
    }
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
      shapes.add(Circle(color: quality.color, orig: move.to));
      return shapes;
    }

    // Highlight squares this move now CONTROLS (green = center control, yellow = enemy target).
    if (movedNow != null) {
      int n = 0;
      for (final sq in attacks(movedNow, move.to, after.board.occupied).squares) {
        final target = after.board.pieceAt(sq);
        final f = _fileOf(sq);
        final r = _rankOf(sq);
        if (target != null && target.color == oppSide) {
          shapes.add(Circle(color: ShapeColor.yellow.color, orig: sq));
          n++;
        } else if (f >= 2 && f <= 5 && r >= 2 && r <= 5 && n < 3) {
          shapes.add(Circle(color: ShapeColor.green.color, orig: sq));
          n++;
        }
        if (n >= 4) break;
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
    required int dropCp,
    required bool isBook,
    required bool isTopMove,
  }) {
    final victim = before.board.pieceAt(move.to);
    final mover = before.board.pieceAt(move.from);
    final isSacrifice = mover != null &&
        mover.role != Role.pawn &&
        (victim == null || _roleValue(victim.role) + 120 < _roleValue(mover.role));
    final after = before.play(move);
    final enemyTakesMover = after.board.attacksTo(move.to, before.turn.opposite).squares.isNotEmpty;

    if (isBook && dropCp < 70) return _MoveQuality.book;
    if (dropCp <= 10 && isTopMove && isSacrifice && enemyTakesMover) {
      return _MoveQuality.brilliant;
    }
    if (dropCp <= 18 && isTopMove && (after.isCheck || victim != null)) {
      return _MoveQuality.great;
    }
    final movedNow = after.board.pieceAt(move.to);
    final createsThreat = movedNow != null &&
        movedNow.role != Role.pawn &&
        (after.isCheck ||
            attacks(movedNow, move.to, after.board.occupied).squares.any((sq) {
              final t = after.board.pieceAt(sq);
              return t != null && t.color == before.turn.opposite && _roleValue(t.role) >= 320;
            }));
    if (!isBook && !isTopMove && dropCp >= 30 && dropCp <= 130 && createsThreat) {
      return _MoveQuality.tricky;
    }
    if (dropCp <= 20 && isTopMove) return _MoveQuality.best;
    if (dropCp <= 55) return _MoveQuality.good;
    if (dropCp <= 120) return _MoveQuality.inaccuracy;
    if (dropCp <= 240) return _MoveQuality.mistake;
    return _MoveQuality.blunder;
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
  }) {
    final mover = before.board.pieceAt(move.from);
    final victim = before.board.pieceAt(move.to);
    final actor = isPlayer ? 'Your' : 'Opponent\'s';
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

    // 1. Bad moves (explain WHY without spoiling exact reply line!)
    if (quality == _MoveQuality.blunder || quality == _MoveQuality.mistake) {
      final dropText = (dropCp / 100.0).toStringAsFixed(1);
      if (movedNowAttacked && !movedNowDefended && mover != null && mover.role != Role.pawn) {
        return 'Gentle heads-up: $san leaves ${actor.toLowerCase()} ${_roleName(mover.role)} on ${move.to.name} without a defender. Take a look at the highlighted square.';
      }
      if (after.board.attacksTo(after.board.kingOf(mySide) ?? move.to, oppSide).squares.isNotEmpty) {
        return '${quality.label}! $san exposes the king to dangerous pressure.';
      }
      return 'Careful — $san softens your grip slightly (about $dropText pawns). Let us keep your pieces working together.';
    }

    if (quality == _MoveQuality.inaccuracy) {
      if (defendedPiece.isEmpty && movedNowAttacked && !movedNowDefended) {
        return 'Inaccuracy. $san creates an unprotected target on ${move.to.name} that could become awkward.';
      }
      return 'Inaccuracy. $san is playable, though a more active or safer square keeps stronger control.';
    }

    // 2. Brilliant / Great moves (celebrate & describe theme — NO spoilers!)
    if (quality == _MoveQuality.brilliant) {
      return 'Brilliant move! $san is a bold, calculated resource that rips open pressure and seizes the initiative.';
    }
    if (quality == _MoveQuality.great) {
      if (highValueTargets >= 2) {
        return 'Great move! $san launches a surprise double attack creating immediate tactical danger.';
      }
      if (after.isCheck) {
        return 'Great move! $san keeps forcing pressure with check while staying well-coordinated.';
      }
      return 'Great move! $san spots a sharp advantage at the exact right moment.';
    }

    if (quality == _MoveQuality.tricky) {
      return 'Tricky move! $san poses a sharp practical threat — remember: ask what your opponent wants before replying.';
    }
    // 3. Book Opening Move
    if (quality == _MoveQuality.book) {
      final styleNote = _openingLabel != 'Starting position' ? ' in $_openingLabel' : '';
      return 'Book move $san$styleNote. Solid theory fighting for space and harmony.';
    }

    // 4. Good / Best moves — rich positional/tactical reason!
    if (highValueTargets >= 2) {
      return 'Strong surprise attack! $san hits multiple high-value targets at once.';
    }
    if (isCastling) {
      return 'Smart move! $san tucks the king to safety and brings the rook into play.';
    }
    if (victim != null) {
      return '$san captures the ${_roleName(victim.role)} on ${move.to.name} cleanly and improves the material balance.';
    }
    if (defendedPiece.isNotEmpty) {
      return 'Solid defense! $san steps in to protect $defendedPiece.';
    }
    if (after.isCheck) {
      return '$san checks the king and grabs the tempo.';
    }
    if (firstTargetDesc.isNotEmpty && movedNowDefended) {
      return 'Active move! $san puts fresh pressure on the $firstTargetDesc from a safe square.';
    }
    if (developed) {
      return 'Nice developing move! $san controls key highlighted center squares and prepares smooth play.';
    }
    if (mover?.role == Role.pawn && isCenter) {
      return '$san stakes out central space and opens useful diagonals.';
    }
    return 'Steady play with $san — your pieces stay connected and the highlighted squares are under your control.';
  }

  // ---- Move Handling & Opponent Turn ----

  void _onPlayerMove(Move rawMove) {
    if (!_canPlayerMove || rawMove is! NormalMove) return;
    NormalMove candidate = rawMove;
    if (isPromotionPawnMove(_pos, candidate) && candidate.promotion == null) {
      candidate = NormalMove(from: rawMove.from, to: rawMove.to, promotion: Role.queen);
    }
    if (!_pos.isLegal(candidate)) {
      _syncBoard();
      return;
    }

    final playedTuple = _pos.makeSan(candidate);
    final nextPos = playedTuple.$1;
    final san = playedTuple.$2;
    final isBook = _bookBranches.any((b) => _stripSan(b.san) == _stripSan(san));

    final (bestMv, bestScoreForMover) = _findBestMove(_pos, depth: 2);
    final playedEvalForMover = -_negamax(nextPos, 1, -40000, 40000);
    final drop = math.max(0, bestScoreForMover - playedEvalForMover);
    final sameAsBest = bestMv != null &&
        bestMv.from == candidate.from &&
        bestMv.to == candidate.to &&
        bestMv.promotion == candidate.promotion;

    final quality = _classifyMove(
      before: _pos,
      move: candidate,
      dropCp: drop,
      isBook: isBook,
      isTopMove: sameAsBest,
    );
    final explanation = _explainMoveOutcome(
      before: _pos,
      after: nextPos,
      move: candidate,
      san: san,
      quality: quality,
      dropCp: drop,
      isPlayer: true,
    );

    if (_interceptBlunders &&
        (quality == _MoveQuality.blunder || (quality == _MoveQuality.mistake && drop >= 210))) {
      _hadOpeningMistake = true;
      ref.read(soundServiceProvider).play(Sound.error);
      setState(() {
        _pendingBlunder = _PendingBlunder(
          playerMove: candidate,
          playerSan: san,
          afterPlayer: nextPos,
          bestMove: bestMv,
          dropCp: drop,
          explanation: explanation,
          quality: quality,
        );
        _hintMove = bestMv;
        _lastQuality = quality;
      });
      _say('$explanation Want to take it back and try a safer idea?', interrupt: true);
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
    );
  }

  void _commitMove({
    required NormalMove move,
    required String san,
    required Position nextPos,
    required _MoveQuality quality,
    required String reason,
    required bool isPlayer,
  }) {
    if (isPlayer) {
      ref.read(moveFeedbackServiceProvider).playedMove(SanMove(san, move));
    } else {
      ref.read(moveFeedbackServiceProvider).replayedMove(SanMove(san, move));
    }
    final evalNow = nextPos.turn == Side.white ? _negamax(nextPos, 0, -40000, 40000) : -_negamax(nextPos, 0, -40000, 40000);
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
      _pendingBlunder = null;
    });
    _syncBoard();
    _refreshOpeningAndBook();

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
      _hintMove = best;
    });
    _say(
      'Good instinct taking that back. Take a fresh look — focus on what is undefended.',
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
    setState(() => _thinking = true);
    _syncBoard();
    _botTimer = Timer(const Duration(milliseconds: 650), () {
      if (!mounted || _pos.isGameOver || _pos.turn == _playerSide) {
        if (mounted) setState(() => _thinking = false);
        return;
      }

      NormalMove? chosenMove;
      bool isBookMove = false;
      // In Opening Guide mode, steer the opponent along real book lines so user drills real openings!
      if (_openingGuide && _bookBranches.isNotEmpty) {
        final filtered = _filteredBookBranches();
        if (filtered.isNotEmpty) {
          final pick = filtered[_rng.nextInt(math.min(3, filtered.length))];
          final parsed = _pos.parseSan(pick.san);
          if (parsed is NormalMove && _pos.isLegal(parsed)) {
            chosenMove = parsed;
            isBookMove = true;
          }
        }
      }

      final (bestMv, bestScoreForMover) = _findBestMove(
        _pos,
        depth: _level.depth,
        noiseCp: _level.noiseCp,
      );
      chosenMove ??= bestMv;
      if (chosenMove == null) {
        if (mounted) setState(() => _thinking = false);
        _checkGameOver();
        return;
      }

      final played = _pos.makeSan(chosenMove);
      final afterEval = -_negamax(played.$1, 1, -40000, 40000);
      final drop = math.max(0, bestScoreForMover - afterEval);
      final quality = _classifyMove(
        before: _pos,
        move: chosenMove,
        dropCp: drop,
        isBook: isBookMove,
        isTopMove: bestMv != null &&
            bestMv.from == chosenMove.from &&
            bestMv.to == chosenMove.to &&
            bestMv.promotion == chosenMove.promotion,
      );
      final reason = _explainMoveOutcome(
        before: _pos,
        after: played.$1,
        move: chosenMove,
        san: played.$2,
        quality: quality,
        dropCp: drop,
        isPlayer: false,
      );

      setState(() => _thinking = false);
      _commitMove(
        move: chosenMove,
        san: played.$2,
        nextPos: played.$1,
        quality: quality,
        reason: reason,
        isPlayer: false,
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
    if (_pos.isCheckmate) {
      final winner = _pos.turn == Side.white ? Side.black : Side.white;
      msg = winner == _playerSide
          ? 'Checkmate! Well played — you converted your coaching game cleanly.'
          : 'Checkmate! Great learning game — tap New Game to try again.';
    } else if (_pos.isStalemate) {
      msg = 'Stalemate — the game ends in a draw.';
    } else {
      msg = 'Draw by insufficient material.';
    }
    _say(msg, interrupt: false);
    return true;
  }

  void _askCoachForIdea() {
    if (!_canPlayerMove) return;
    final (bestMv, _) = _findBestMove(_pos, depth: 2);
    if (bestMv == null) return;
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
    setState(() => _hintMove = bestMv);
    _say('Coach idea: $explanation', forceVoice: true, interrupt: true);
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
    _say('Stepped back so you can rethink the position.', interrupt: true);
  }

  void _newGame({Side? side, _BotLevel? level}) {
    _botTimer?.cancel();
    VoiceCoach.stop();
    final nextSide = side ?? _playerSide;
    final nextLevel = level ?? _level;
    setState(() {
      _playerSide = nextSide;
      _orientation = nextSide;
      _level = nextLevel;
      _pos = Chess.initial;
      _evalWhiteCp = _evaluate(_pos);
      _lastMove = null;
      _lastQuality = null;
      _hintMove = null;
      _pendingBlunder = null;
      _thinking = false;
      _hadOpeningMistake = false;
      _reviewCursor = null;
      _controlShapes = const {};
      _history.clear();
      _sanLine.clear();
      _openingLabel = 'Starting position';
      _openingKey = '';
      _coachMessage =
          'New coaching game as ${nextSide == Side.white ? 'White' : 'Black'} vs ${nextLevel.label}. Ready!';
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
      shapes.add(Arrow(color: ShapeColor.red.color, orig: pending.playerMove.from, dest: pending.playerMove.to));
      if (pending.bestMove != null) {
        shapes.add(Arrow(color: ShapeColor.green.color, orig: pending.bestMove!.from, dest: pending.bestMove!.to));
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
    Side pickSide = _playerSide;
    _BotLevel pickLevel = _level;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('New Coaching Game', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 14),
                const Text('Play as', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                const SizedBox(height: 8),
                SegmentedButton<Side>(
                  segments: const [
                    ButtonSegment(value: Side.white, label: Text('White')),
                    ButtonSegment(value: Side.black, label: Text('Black')),
                  ],
                  selected: {pickSide},
                  onSelectionChanged: (s) => setSheetState(() => pickSide = s.first),
                ),
                const SizedBox(height: 14),
                const Text('Opponent level', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                const SizedBox(height: 8),
                SegmentedButton<_BotLevel>(
                  segments: [
                    for (final lvl in _BotLevel.values) ButtonSegment(value: lvl, label: Text(lvl.label)),
                  ],
                  selected: {pickLevel},
                  onSelectionChanged: (s) => setSheetState(() => pickLevel = s.first),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Start Game'),
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _newGame(side: pickSide, level: pickLevel);
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(boardPreferencesProvider);
    final controller = _controller;
    final evalFrac = _evalWhiteFraction(_evalWhiteCp);
    final whiteBottom = _orientation == Side.white;
    final branches = _filteredBookBranches();

    return PlatformScaffold(
      appBar: PlatformAppBar(
        title: const Text('Coach Mode'),
        actions: [
          IconButton(
            tooltip: 'Review Match',
            icon: const Icon(Icons.assessment_outlined),
            onPressed: _reviewCoachMatch,
          ),
          IconButton(
            tooltip: 'Share PGN',
            icon: const Icon(Icons.share_outlined),
            onPressed: _shareCoachPgn,
          ),
          IconButton(
            tooltip: _autoVoice ? 'Mute Auto-Voice' : 'Enable Auto-Voice',
            icon: Icon(_autoVoice ? Icons.volume_up_outlined : Icons.volume_off_outlined),
            onPressed: () async {
              final next = !_autoVoice;
              await StudioStore.setCoachAutoVoice(next);
              if (!next) VoiceCoach.stop();
              if (mounted) setState(() => _autoVoice = next);
            },
          ),
          IconButton(
            tooltip: 'Coach Preferences (Eval Bar / Review / Opening Guide)',
            icon: const Icon(Icons.tune_rounded),
            onPressed: _showCoachPreferencesSheet,
          ),
          IconButton(
            tooltip: 'Voice Studio Settings',
            icon: const Icon(Icons.record_voice_over_outlined),
            onPressed: () => Navigator.of(context).push(VoiceCoachSettingsScreen.buildRoute()),
          ),
          IconButton(
            tooltip: 'Piece & Board Style',
            icon: const Icon(Icons.extension_outlined),
            onPressed: () => Navigator.of(context).push(PieceSetScreen.buildRoute()),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final evalBarWidth = _showEvalBar ? 22.0 : 0.0;
          final boardSize = math.min(constraints.maxWidth - 22 - evalBarWidth, 430.0);

          return ListView(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 28),
            children: [
              // Coach Personality Strip
              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final p in _CoachPersona.values)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          avatar: Icon(p.icon, size: 15),
                          label: Text(p.label, style: const TextStyle(fontSize: 11.5)),
                          selected: _persona == p,
                          onSelected: (_) async {
                            await StudioStore.setCoachStyle(p.id);
                            if (!mounted) return;
                            setState(() => _persona = p);
                          },
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),

              // Opening & Evaluation Strip
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _openingLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (_openingGuide && _openingProblemsAhead > 0) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF629924).withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$_openingProblemsAhead vars',
                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF629924)),
                        ),
                      ),
                    ],
                    if (_showLiveReview && _lastQuality != null) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: _lastQuality!.color,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.white, width: 1.4),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_lastQuality == _MoveQuality.book) ...[
                              const Icon(Icons.menu_book_rounded, size: 11.5, color: Colors.white),
                              const SizedBox(width: 3),
                            ] else ...[
                              Text(
                                '${_lastQuality!.symbol} ',
                                style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: Colors.white),
                              ),
                            ],
                            Text(
                              _lastQuality!.label,
                              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 6),

              // Live Evaluation Bar + Official Chessground Board
              if (controller != null)
                Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_showEvalBar) ...[
                        _LiveEvalBar(
                          height: boardSize,
                          whiteFraction: evalFrac,
                          label: _formatEval(_evalWhiteCp),
                          whiteBottom: whiteBottom,
                        ),
                        const SizedBox(width: 6),
                      ],
                      BoardWidget(
                        size: boardSize,
                        orientation: _orientation,
                        controller: controller,
                        shapes: _shapes(),
                        settings: prefs
                            .toBoardSettings(Variant.standard, appBrightness: Theme.of(context).brightness)
                            .copyWith(enablePremoves: false, borderRadius: Styles.boardBorderRadius),
                        onMove: (move, {viaDragAndDrop}) => _onPlayerMove(move),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 10),

              // Blunder Interceptor Banner OR Coach Live Bubble
              if (_pendingBlunder != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _pendingBlunder!.quality.color.withValues(alpha: 0.14),
                    border: Border.all(color: _pendingBlunder!.quality.color.withValues(alpha: 0.65)),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.warning_amber_rounded, color: _pendingBlunder!.quality.color, size: 20),
                          const SizedBox(width: 6),
                          Text(
                            'Coach Pause — ${_pendingBlunder!.quality.label}',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(_pendingBlunder!.explanation, style: const TextStyle(fontSize: 13, height: 1.35)),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              icon: const Icon(Icons.undo_rounded, size: 17),
                              label: const Text('Take Back'),
                              onPressed: _takeBackPendingBlunder,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _keepPendingBlunder,
                              child: const Text('Keep Move'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        radius: 17,
                        backgroundColor: (_showLiveReview && _lastQuality != null
                                ? _lastQuality!.color
                                : Theme.of(context).colorScheme.primary)
                            .withValues(alpha: 0.16),
                        child: Icon(
                          _persona.icon,
                          size: 19,
                          color: _showLiveReview && _lastQuality != null
                              ? _lastQuality!.color
                              : Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(_persona.label, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                                if (_thinking) ...[
                                  const SizedBox(width: 8),
                                  const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2)),
                                ],
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(_coachMessage, style: const TextStyle(fontSize: 13, height: 1.35)),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Replay voice explanation',
                        icon: const Icon(Icons.volume_up_outlined, size: 19),
                        onPressed: () => VoiceCoach.speak(_coachMessage, force: true, interrupt: true),
                      ),
                    ],
                  ),
                ),

              // Opening Guide Book Moves Strip (Solid & Sharp styles!)
              if (_openingGuide && branches.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.menu_book_outlined, size: 16, color: Color(0xFF629924)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Opening Guide · $_openingProblemsAhead variations ahead',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          ),
                          for (final st in [('all', 'All'), ('solid', 'Solid'), ('sharp', 'Sharp')])
                            Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: ChoiceChip(
                                visualDensity: VisualDensity.compact,
                                label: Text(st.$2, style: const TextStyle(fontSize: 10.5)),
                                selected: _bookStyle == st.$1,
                                onSelected: (_) => setState(() => _bookStyle = st.$1),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final b in branches.take(6))
                            ActionChip(
                              avatar: Icon(
                                b.isSharp ? Icons.local_fire_department_outlined : Icons.shield_outlined,
                                size: 14,
                                color: b.isSharp ? const Color(0xFFE58F2A) : const Color(0xFF3692E7),
                              ),
                              label: Text(
                                '${b.san} (${b.count})',
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                              ),
                              onPressed: _canPlayerMove ? () => _playBookBranch(b) : null,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 8),
              // Previous / Next / Start / Live Move Navigation!
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton.filledTonal(
                    tooltip: 'First position',
                    icon: const Icon(Icons.first_page_rounded, size: 20),
                    onPressed: _history.isEmpty ? null : () {
                      setState(() {
                        _reviewCursor = -1;
                        _controlShapes = const {};
                        _coachMessage = 'Starting position. Tap Next or Live to walk forward.';
                      });
                      _syncBoard();
                    },
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Previous move',
                    icon: const Icon(Icons.chevron_left_rounded, size: 22),
                    onPressed: _history.isEmpty || _reviewCursor == -1 ? null : () {
                      final nextIdx = (_reviewCursor ?? (_history.length - 1)) - 1;
                      setState(() {
                        _reviewCursor = nextIdx.clamp(-1, _history.length - 1);
                        _controlShapes = const {};
                        if (_reviewCursor! >= 0) {
                          final h = _history[_reviewCursor!];
                          _coachMessage = h.reason;
                          _evalWhiteCp = h.evalWhiteCp;
                          _lastQuality = h.quality;
                        } else {
                          _coachMessage = 'Starting position.';
                        }
                      });
                      _syncBoard();
                    },
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Next move',
                    icon: const Icon(Icons.chevron_right_rounded, size: 22),
                    onPressed: _history.isEmpty || _reviewCursor == null ? null : () {
                      final nextIdx = _reviewCursor! + 1;
                      setState(() {
                        if (nextIdx >= _history.length - 1) {
                          _reviewCursor = null;
                          final h = _history.last;
                          _coachMessage = h.reason;
                          _evalWhiteCp = h.evalWhiteCp;
                          _lastQuality = h.quality;
                        } else {
                          _reviewCursor = nextIdx;
                          final h = _history[nextIdx];
                          _coachMessage = h.reason;
                          _evalWhiteCp = h.evalWhiteCp;
                          _lastQuality = h.quality;
                        }
                      });
                      _syncBoard();
                    },
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Back to live game',
                    icon: const Icon(Icons.last_page_rounded, size: 20),
                    onPressed: _reviewCursor == null ? null : () {
                      setState(() {
                        _reviewCursor = null;
                        if (_history.isNotEmpty) {
                          final h = _history.last;
                          _coachMessage = h.reason;
                          _evalWhiteCp = h.evalWhiteCp;
                          _lastQuality = h.quality;
                        }
                      });
                      _syncBoard();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Primary Coaching Controls
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.lightbulb_outline, size: 18),
                      label: const Text('Ask Coach'),
                      onPressed: _canPlayerMove ? _askCoachForIdea : null,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.undo_rounded, size: 18),
                      label: const Text('Undo'),
                      onPressed: _history.isNotEmpty && !_thinking ? _undoPair : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.flip_camera_android_outlined, size: 17),
                      label: const Text('Flip'),
                      onPressed: () => setState(() => _orientation = _orientation.opposite),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.refresh_rounded, size: 17),
                      label: const Text('New Game'),
                      onPressed: _showNewGameSheet,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Compact Move Review Strip
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: _history.isEmpty
                    ? const Text('Moves will appear here with live classification badges.', style: TextStyle(fontSize: 12))
                    : Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (int i = 0; i < _history.length; i++)
                            InkWell(
                              borderRadius: BorderRadius.circular(6),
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
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: (_showLiveReview ? _history[i].quality.color : Colors.grey)
                                      .withValues(alpha: (_reviewCursor ?? _history.length - 1) == i ? 0.28 : 0.14),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '${i.isEven ? '${(i ~/ 2) + 1}. ' : ''}${_history[i].san}${_showLiveReview ? ' ${_history[i].quality.symbol}' : ''}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: _showLiveReview ? _history[i].quality.color : null,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
            ],
          );
        },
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
