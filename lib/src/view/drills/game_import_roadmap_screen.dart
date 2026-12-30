import 'dart:convert';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:lichess_mobile/src/service/opening_service.dart';
import 'package:lichess_mobile/src/utils/navigation.dart';
import 'package:lichess_mobile/src/utils/studio_store.dart';
import 'package:lichess_mobile/src/view/drills/chess_review_board_screen.dart';
import 'package:lichess_mobile/src/view/drills/coach_mode_screen.dart';
import 'package:lichess_mobile/src/view/drills/opening_roadmap_screen.dart';
import 'package:lichess_mobile/src/view/more/import_pgn_screen.dart';
import 'package:lichess_mobile/src/widgets/platform.dart';
import 'package:material_ui/material_ui.dart';

class _ImportedGame {
  const _ImportedGame({
    required this.id,
    required this.platform,
    required this.white,
    required this.black,
    required this.userSide,
    required this.result, // 'win' | 'loss' | 'draw'
    required this.speed,
    required this.openingName,
    required this.eco,
    required this.sanMoves,
    this.whiteElo,
    this.blackElo,
  });

  final String id;
  final String platform;
  final String white;
  final String black;
  final Side userSide;
  final String result;
  final String speed;
  final String openingName;
  final String eco;
  final List<String> sanMoves;
  final int? whiteElo;
  final int? blackElo;
}

class _OpeningMistakeFinding {
  const _OpeningMistakeFinding({
    required this.game,
    required this.plyIndex,
    required this.moveNumber,
    required this.playedSan,
    required this.dropCp,
    required this.openingLabel,
    required this.lineBefore,
    required this.reason,
  });

  final _ImportedGame game;
  final int plyIndex;
  final int moveNumber;
  final String playedSan;
  final int dropCp;
  final String openingLabel;
  final List<String> lineBefore;
  final String reason;
}

class _OpeningStat {
  const _OpeningStat({
    required this.name,
    required this.games,
    required this.wins,
    required this.losses,
    required this.sampleMoves,
    required this.sampleSide,
  });

  final String name;
  final int games;
  final int wins;
  final int losses;
  final List<String> sampleMoves;
  final Side sampleSide;

  int get winPct => games == 0 ? 0 : ((wins * 100) / games).round();
}

/// Fetches public games from Lichess or Chess.com (zero API keys needed!),
/// analyzes opening mistakes locally with dartchess + Lichess's ECO SQLite DB,
/// and adds weak lines straight into the user's Opening Roadmap & Drill Deck.
class GameImportRoadmapScreen extends ConsumerStatefulWidget {
  const GameImportRoadmapScreen({super.key});

  static Route<dynamic> buildRoute() {
    return buildScreenRoute(screen: const GameImportRoadmapScreen());
  }

  @override
  ConsumerState<GameImportRoadmapScreen> createState() => _GameImportRoadmapScreenState();
}

class _GameImportRoadmapScreenState extends ConsumerState<GameImportRoadmapScreen> {
  final TextEditingController _userCtrl = TextEditingController();
  String _platform = 'lichess'; // 'lichess' | 'chesscom'
  bool _loading = false;
  bool _analyzing = false;
  String _status = '';
  String _error = '';

  List<_ImportedGame> _games = const [];
  List<_OpeningStat> _openingStats = const [];
  List<_OpeningMistakeFinding> _mistakes = const [];
  final Set<String> _savedIds = {};

  @override
  void initState() {
    super.initState();
    _loadLastUsername();
  }

  @override
  void dispose() {
    _userCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadLastUsername() async {
    final saved = await StudioStore.getExternalUsername(_platform);
    if (mounted) _userCtrl.text = saved;
  }

  Future<void> _switchPlatform(String next) async {
    setState(() {
      _platform = next;
      _error = '';
      _games = const [];
      _openingStats = const [];
      _mistakes = const [];
    });
    final saved = await StudioStore.getExternalUsername(next);
    if (mounted) _userCtrl.text = saved;
  }

  Future<void> _fetchGames() async {
    final user = _userCtrl.text.trim();
    if (user.isEmpty) {
      setState(() => _error = 'Enter a username first.');
      return;
    }
    await StudioStore.setExternalUsername(_platform, user);
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = '';
      _status = _platform == 'lichess'
          ? 'Fetching recent games for $user from Lichess...'
          : 'Fetching recent games for $user from Chess.com...';
      _games = const [];
      _openingStats = const [];
      _mistakes = const [];
    });

    try {
      final fetched = _platform == 'lichess'
          ? await _fetchLichessGames(user)
          : await _fetchChessComGames(user);
      if (!mounted) return;
      setState(() {
        _games = fetched;
        _loading = false;
        _status = fetched.isEmpty
            ? 'No standard games found for "$user".'
            : 'Loaded ${fetched.length} recent games. Tap "Analyze Opening Mistakes" to build your Roadmap!';
      });
      _computeOpeningStats(fetched);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _status = '';
        _error = 'Could not load games: $e';
      });
    }
  }

  Future<List<_ImportedGame>> _fetchLichessGames(String username) async {
    final uri = Uri.parse(
      'https://lichess.org/api/games/user/${Uri.encodeComponent(username)}'
      '?max=30&opening=true&moves=true&pgnInJson=false&perfType=bullet,blitz,rapid,classical,correspondence',
    );
    final res = await http.get(
      uri,
      headers: const {'Accept': 'application/x-ndjson'},
    ).timeout(const Duration(seconds: 20));
    if (res.statusCode == 404) {
      throw Exception('Lichess user "$username" not found.');
    }
    if (res.statusCode != 200) {
      throw Exception('Lichess HTTP ${res.statusCode}');
    }
    final out = <_ImportedGame>[];
    final lowerUser = username.toLowerCase();
    for (final line in const LineSplitter().convert(res.body)) {
      if (line.trim().isEmpty) continue;
      final m = jsonDecode(line) as Map<String, dynamic>;
      final players = m['players'] as Map<String, dynamic>? ?? {};
      final wPlayer = players['white'] as Map?;
      final bPlayer = players['black'] as Map?;
      final wUser = (wPlayer?['user'] as Map?)?['name'] as String? ?? 'White';
      final bUser = (bPlayer?['user'] as Map?)?['name'] as String? ?? 'Black';
      final wElo = (wPlayer?['rating'] as num?)?.toInt();
      final bElo = (bPlayer?['rating'] as num?)?.toInt();
      final userSide = bUser.toLowerCase() == lowerUser ? Side.black : Side.white;
      final winner = m['winner'] as String?;
      final result = winner == null
          ? 'draw'
          : ((winner == 'white' && userSide == Side.white) ||
                  (winner == 'black' && userSide == Side.black))
              ? 'win'
              : 'loss';
      final opening = m['opening'] as Map<String, dynamic>?;
      final movesRaw = (m['moves'] as String? ?? '').trim();
      final sans = movesRaw.isEmpty ? <String>[] : movesRaw.split(RegExp(r'\s+'));
      if (sans.length < 4) continue;
      out.add(
        _ImportedGame(
          id: m['id'] as String? ?? '${out.length}',
          platform: 'Lichess',
          white: wUser,
          black: bUser,
          userSide: userSide,
          result: result,
          speed: m['speed'] as String? ?? 'game',
          openingName: opening?['name'] as String? ?? 'Opening',
          eco: opening?['eco'] as String? ?? '',
          sanMoves: sans,
          whiteElo: wElo,
          blackElo: bElo,
        ),
      );
    }
    return out;
  }

  Future<List<_ImportedGame>> _fetchChessComGames(String username) async {
    final lowerUser = username.toLowerCase();
    final archivesUri = Uri.parse(
      'https://api.chess.com/pub/player/${Uri.encodeComponent(lowerUser)}/games/archives',
    );
    final archRes = await http.get(
      archivesUri,
      headers: const {'Accept': 'application/json', 'User-Agent': 'ChessMate/1.1.0 (https://github.com/shadowblazeFX/ChessMate)'},
    ).timeout(const Duration(seconds: 20));
    if (archRes.statusCode == 404) {
      throw Exception('Chess.com user "$username" not found.');
    }
    if (archRes.statusCode == 429) {
      throw Exception('Chess.com rate limit reached. Wait a moment and retry.');
    }
    if (archRes.statusCode != 200) {
      throw Exception('Chess.com HTTP ${archRes.statusCode}');
    }
    final archJson = jsonDecode(archRes.body) as Map<String, dynamic>;
    final archives = (archJson['archives'] as List<dynamic>? ?? []).cast<String>();
    if (archives.isEmpty) return const [];

    final recentArchives = archives.length > 3 ? archives.sublist(archives.length - 3) : archives;
    final rawGames = <dynamic>[];
    for (final archUrl in recentArchives.reversed) {
      final gamesRes = await http.get(
        Uri.parse(archUrl),
        headers: const {'Accept': 'application/json', 'User-Agent': 'ChessMate/3.0.0 (https://github.com/shadowblazeFX/ChessMate)'},
      ).timeout(const Duration(seconds: 20));
      if (gamesRes.statusCode != 200) continue;
      final gamesJson = jsonDecode(gamesRes.body) as Map<String, dynamic>;
      final monthGames = (gamesJson['games'] as List<dynamic>? ?? []).reversed;
      rawGames.addAll(monthGames);
      if (rawGames.length >= 45) break;
    }
    final out = <_ImportedGame>[];
    for (final raw in rawGames) {
      if (out.length >= 30) break;
      final m = raw as Map<String, dynamic>;
      if ((m['rules'] as String? ?? 'chess') != 'chess') continue;
      final pgn = m['pgn'] as String? ?? '';
      final sans = _extractSansFromPgn(pgn);
      if (sans.length < 4) continue;
      final white = m['white'] as Map<String, dynamic>? ?? {};
      final black = m['black'] as Map<String, dynamic>? ?? {};
      final wName = white['username'] as String? ?? 'White';
      final bName = black['username'] as String? ?? 'Black';
      final wElo = (white['rating'] as num?)?.toInt();
      final bElo = (black['rating'] as num?)?.toInt();
      final userSide = bName.toLowerCase() == lowerUser ? Side.black : Side.white;
      final userResultRaw = (userSide == Side.white ? white['result'] : black['result']) as String? ?? '';
      final result = userResultRaw == 'win'
          ? 'win'
          : (userResultRaw == 'agreed' ||
                  userResultRaw == 'stalemate' ||
                  userResultRaw == 'repetition' ||
                  userResultRaw == 'insufficient' ||
                  userResultRaw == 'timevsinsufficient' ||
                  userResultRaw == 'threefold' ||
                  userResultRaw == '50move')
              ? 'draw'
              : 'loss';
      final ecoUrl = m['eco'] as String? ?? '';
      final openingName = ecoUrl.contains('/openings/')
          ? ecoUrl.split('/openings/').last.replaceAll('-', ' ')
          : 'Chess.com Game';
      out.add(
        _ImportedGame(
          id: m['uuid'] as String? ?? '${out.length}',
          platform: 'Chess.com',
          white: wName,
          black: bName,
          userSide: userSide,
          result: result,
          speed: m['time_class'] as String? ?? 'game',
          openingName: openingName,
          eco: _extractHeader(pgn, 'ECO'),
          sanMoves: sans,
          whiteElo: wElo,
          blackElo: bElo,
        ),
      );
    }
    return out;
  }

  static String _extractHeader(String pgn, String key) {
    final re = RegExp('\\[$key "([^"]*)"\\]');
    return re.firstMatch(pgn)?.group(1) ?? '';
  }

  static List<String> _extractSansFromPgn(String pgn) {
    // Strip headers and brace comments first.
    var body = pgn.replaceAll(RegExp(r'\[[^\]]*\]'), ' ');
    body = body.replaceAll(RegExp(r'\{[^}]*\}'), ' ');
    // Depth-aware stripping handles nested PGN variations cleanly!
    final buf = StringBuffer();
    int depth = 0;
    for (int i = 0; i < body.length; i++) {
      final ch = body[i];
      if (ch == '(') {
        depth++;
      } else if (ch == ')') {
        if (depth > 0) depth--;
      } else if (depth == 0) {
        buf.write(ch);
      }
    }
    // Split attached move numbers like "1.e4" or "12...Nf6".
    final cleaned = buf.toString().replaceAll(RegExp(r'\d+\.+'), ' ');
    final out = <String>[];
    for (final tok in cleaned.split(RegExp(r'\s+'))) {
      if (tok.isEmpty) continue;
      if (tok == '1-0' || tok == '0-1' || tok == '1/2-1/2' || tok == '*') continue;
      if (tok.startsWith('\$')) continue;
      out.add(tok);
    }
    return out;
  }

  void _computeOpeningStats(List<_ImportedGame> games) {
    final Map<String, ({int g, int w, int l, List<String> moves, Side side})> acc = {};
    for (final g in games) {
      final key = g.openingName.split(':').first.trim();
      final prev = acc[key];
      acc[key] = (
        g: (prev?.g ?? 0) + 1,
        w: (prev?.w ?? 0) + (g.result == 'win' ? 1 : 0),
        l: (prev?.l ?? 0) + (g.result == 'loss' ? 1 : 0),
        moves: prev?.moves ?? g.sanMoves.take(10).toList(),
        side: prev?.side ?? g.userSide,
      );
    }
    final list = acc.entries
        .map(
          (e) => _OpeningStat(
            name: e.key,
            games: e.value.g,
            wins: e.value.w,
            losses: e.value.l,
            sampleMoves: e.value.moves,
            sampleSide: e.value.side,
          ),
        )
        .toList()
      ..sort((a, b) => b.games.compareTo(a.games));
    setState(() => _openingStats = list);
  }

  // ---- Fast Local Opening Mistake Analyzer (NO spoilers!) ----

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

  static int _evalWhite(Position pos) {
    if (pos.isCheckmate) return pos.turn == Side.white ? -30000 : 30000;
    if (pos.isStalemate || pos.isInsufficientMaterial) return 0;
    int score = 0;
    for (final sq in Square.values) {
      final p = pos.board.pieceAt(sq);
      if (p == null) continue;
      final f = sq.name.codeUnitAt(0) - 97;
      final r = sq.name.codeUnitAt(1) - 49;
      final adv = p.color == Side.white ? r : 7 - r;
      final center = (f - 3.5).abs() + (r - 3.5).abs();
      int b = 0;
      if (p.role == Role.pawn) b = adv * 6 + ((f == 3 || f == 4) && adv >= 2 ? 12 : 0);
      if (p.role == Role.knight || p.role == Role.bishop) b = ((4.5 - center) * 8).round();
      if (p.role == Role.king && adv == 0 && (f <= 2 || f >= 6)) b = 22;
      final total = _roleValue(p.role) + b;
      score += p.color == Side.white ? total : -total;
    }
    return score;
  }

  static int _shallowBest(Position pos, int depth) {
    if (depth == 0 || pos.isGameOver) {
      final raw = _evalWhite(pos);
      return pos.turn == Side.white ? raw : -raw;
    }
    int best = -40000;
    int examined = 0;
    for (final entry in pos.legalMoves.entries) {
      for (final to in entry.value.squares) {
        final mv = NormalMove(from: entry.key, to: to);
        final next = pos.play(mv);
        final val = -_shallowBest(next, depth - 1);
        if (val > best) best = val;
        examined++;
        if (examined >= 22) break;
      }
      if (examined >= 22) break;
    }
    return best;
  }

  Future<void> _analyzeOpenings() async {
    if (_games.isEmpty || _analyzing) return;
    setState(() {
      _analyzing = true;
      _status = 'Analyzing the opening phase (first 14 plies) of ${_games.length} games...';
      _mistakes = const [];
    });

    final findings = <_OpeningMistakeFinding>[];
    final openingService = ref.read(openingServiceProvider);

    for (final g in _games) {
      Position pos = Chess.initial;
      String lastOpening = g.eco.isNotEmpty ? '${g.eco} · ${g.openingName}' : g.openingName;
      final maxPly = math.min(14, g.sanMoves.length);
      final playedSoFar = <String>[];

      for (int ply = 0; ply < maxPly; ply++) {
        final san = g.sanMoves[ply];
        final parsed = pos.parseSan(san);
        if (parsed is! NormalMove || !pos.isLegal(parsed)) break;

        final isUsersTurn = pos.turn == g.userSide;
        final nextPos = pos.play(parsed);
        final hit = await openingService.fetchFromFen(nextPos.fen);
        final inBook = hit != null;
        if (hit != null) {
          lastOpening = '${hit.eco} · ${hit.name}';
        }

        if (isUsersTurn && !inBook && ply >= 3) {
          final bestScore = _shallowBest(pos, 1);
          final playedScore = -_shallowBest(nextPos, 1);
          final drop = math.max(0, bestScore - playedScore);
          if (drop >= 140) {
            final dropPawns = (drop / 100.0).toStringAsFixed(1);
            final movedPiece = pos.board.pieceAt(parsed.from);
            final attacked = nextPos.board.attacksTo(parsed.to, pos.turn.opposite).squares.isNotEmpty;
            final defended = nextPos.board.attacksTo(parsed.to, pos.turn).squares.isNotEmpty;
            final reason = (attacked && !defended && movedPiece != null && movedPiece.role != Role.pawn)
                ? 'Left a piece undefended on ${parsed.to.name} right out of the opening (about -$dropPawns).'
                : 'Dropped about $dropPawns pawns in $lastOpening — piece safety or central control loosened.';
            findings.add(
              _OpeningMistakeFinding(
                game: g,
                plyIndex: ply,
                moveNumber: (ply ~/ 2) + 1,
                playedSan: san,
                dropCp: drop,
                openingLabel: lastOpening,
                lineBefore: List<String>.from(playedSoFar),
                reason: reason,
              ),
            );
            break; // Highlight the earliest critical opening mistake per game!
          }
        }

        playedSoFar.add(san);
        pos = nextPos;
      }
      // Yield to UI loop between games.
      await Future<void>.delayed(Duration.zero);
    }

    findings.sort((a, b) => b.dropCp.compareTo(a.dropCp));
    if (!mounted) return;
    setState(() {
      _analyzing = false;
      _mistakes = findings;
      _status = findings.isEmpty
          ? 'Solid openings! No major early mistakes detected in these ${_games.length} games.'
          : 'Found ${findings.length} opening mistake${findings.length == 1 ? '' : 's'} to add to your Roadmap & Coach practice.';
    });
  }

  Future<void> _addMistakeToDeck(_OpeningMistakeFinding f) async {
    final id = 'imp_${f.game.id}_${f.plyIndex}';
    await StudioStore.upsertOpeningDrill({
      'id': id,
      'title': '${f.openingLabel} (Move ${f.moveNumber})',
      'eco': f.game.eco,
      'side': f.game.userSide == Side.white ? 'white' : 'black',
      'line': f.lineBefore,
      'note': 'From your ${f.game.platform} game: ${f.playedSan} dropped material or control. Practice this position with Coach Mode!',
      'source': f.game.platform,
    });
    await StudioStore.recordOpeningPractice(f.openingLabel, struggled: true);
    if (!mounted) return;
    setState(() => _savedIds.add(id));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Added opening mistake to your Drill Deck & Roadmap')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PlatformScaffold(
      appBar: PlatformAppBar(
        title: const Text('Fetch Games & Review'),
        actions: [
          IconButton(
            tooltip: 'Paste or Import PGN',
            icon: const Icon(Icons.upload_file_outlined),
            onPressed: () => Navigator.of(context).push(ImportPgnScreen.buildRoute()),
          ),
          IconButton(
            tooltip: 'Open Opening Roadmap & Deck',
            icon: const Icon(Icons.route_outlined),
            onPressed: () => Navigator.of(context).push(OpeningRoadmapScreen.buildRoute(initialTab: 2)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
        children: [
          // Platform Selector + Username Fetch Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Fetch Your Real Games (No API Key Needed)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'lichess', label: Text('Lichess.org')),
                      ButtonSegment(value: 'chesscom', label: Text('Chess.com')),
                    ],
                    selected: {_platform},
                    onSelectionChanged: (s) => _switchPlatform(s.first),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _userCtrl,
                    decoration: InputDecoration(
                      labelText: _platform == 'lichess' ? 'Lichess username' : 'Chess.com username',
                      prefixIcon: const Icon(Icons.person_search_outlined),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _fetchGames(),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          icon: _loading
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.cloud_download_outlined, size: 18),
                          label: Text(_loading ? 'Fetching...' : 'Fetch Recent Games'),
                          onPressed: _loading ? null : _fetchGames,
                        ),
                      ),
                    ],
                  ),
                  if (_games.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    FilledButton.tonalIcon(
                      icon: _analyzing
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.analytics_outlined, size: 18),
                      label: Text(_analyzing ? 'Analyzing...' : 'Analyze Opening Mistakes'),
                      onPressed: _analyzing ? null : _analyzeOpenings,
                    ),
                  ],
                  if (_status.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(_status, style: const TextStyle(fontSize: 12, color: Color(0xFF629924))),
                  ],
                  if (_error.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(_error, style: const TextStyle(fontSize: 12, color: Color(0xFFCA3431))),
                  ],
                ],
              ),
            ),
          ),

          // Opening Mistakes Found
          if (_mistakes.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text('Opening Mistakes to Drill', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5)),
            const SizedBox(height: 6),
            for (final f in _mistakes)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFCA3431).withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Move ${f.moveNumber}: ${f.playedSan}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFFCA3431),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              f.openingLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(f.reason, style: const TextStyle(fontSize: 12.5, height: 1.35)),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              icon: const Icon(Icons.psychology_alt_outlined, size: 17),
                              label: const Text('Practice w/ Coach'),
                              onPressed: () {
                                Navigator.of(context).push(
                                  CoachModeScreen.buildRoute(
                                    initialMoves: f.lineBefore,
                                    initialSide: f.game.userSide,
                                    focusOpeningTitle: f.openingLabel,
                                    enableOpeningGuide: true,
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            icon: Icon(
                              _savedIds.contains('imp_${f.game.id}_${f.plyIndex}')
                                  ? Icons.check
                                  : Icons.bookmark_add_outlined,
                              size: 17,
                            ),
                            label: Text(
                              _savedIds.contains('imp_${f.game.id}_${f.plyIndex}') ? 'Saved' : 'Add to Deck',
                            ),
                            onPressed: _savedIds.contains('imp_${f.game.id}_${f.plyIndex}')
                                ? null
                                : () => _addMistakeToDeck(f),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],

          // Top Openings Faced Summary
          if (_openingStats.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text('Your Opening Breakdown', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5)),
            const SizedBox(height: 6),
            for (final s in _openingStats.take(8))
              Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  dense: true,
                  title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  subtitle: Text('${s.games} games · ${s.wins}W / ${s.losses}L (${s.winPct}% win rate)'),
                  trailing: IconButton(
                    tooltip: 'Train this opening with Coach Mode',
                    icon: const Icon(Icons.play_circle_outline, color: Color(0xFF629924)),
                    onPressed: () {
                      Navigator.of(context).push(
                        CoachModeScreen.buildRoute(
                          initialMoves: s.sampleMoves.take(6).toList(),
                          initialSide: s.sampleSide,
                          focusOpeningTitle: s.name,
                          enableOpeningGuide: true,
                        ),
                      );
                    },
                  ),
                ),
              ),
          ],

          // Fetched Games List
          if (_games.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text('Recent Games (${_games.length})', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5)),
            const SizedBox(height: 6),
            for (final g in _games)
              Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  dense: true,
                  leading: CircleAvatar(
                    radius: 15,
                    backgroundColor: (g.result == 'win'
                            ? const Color(0xFF629924)
                            : g.result == 'loss'
                                ? const Color(0xFFCA3431)
                                : Colors.grey)
                        .withValues(alpha: 0.18),
                    child: Text(
                      g.result == 'win' ? 'W' : g.result == 'loss' ? 'L' : 'D',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                        color: g.result == 'win'
                            ? const Color(0xFF629924)
                            : g.result == 'loss'
                                ? const Color(0xFFCA3431)
                                : Colors.grey,
                      ),
                    ),
                  ),
                  title: Text(
                    '${g.white} vs ${g.black}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  subtitle: Text('${g.openingName} · ${g.speed} · ${g.sanMoves.length} plies', maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: FilledButton.tonal(
                    onPressed: () {
                      Navigator.of(context).push(
                        ChessReviewBoardScreen.buildRoute(
                          whiteName: g.white,
                          blackName: g.black,
                          resultLabel: g.result == 'draw' ? '1/2-1/2' : ((g.result == 'win') == (g.userSide == Side.white) ? '1-0' : '0-1'),
                          openingName: g.eco.isNotEmpty ? '${g.eco} · ${g.openingName}' : g.openingName,
                          userSide: g.userSide,
                          sanMoves: g.sanMoves,
                          platformLabel: g.platform,
                          whiteElo: g.whiteElo,
                          blackElo: g.blackElo,
                        ),
                      );
                    },
                    child: const Text('Review', style: TextStyle(fontSize: 12)),
                  ),
                  onTap: () {
                    Navigator.of(context).push(
                      ChessReviewBoardScreen.buildRoute(
                        whiteName: g.white,
                        blackName: g.black,
                        resultLabel: g.result == 'draw' ? '1/2-1/2' : ((g.result == 'win') == (g.userSide == Side.white) ? '1-0' : '0-1'),
                        openingName: g.eco.isNotEmpty ? '${g.eco} · ${g.openingName}' : g.openingName,
                        userSide: g.userSide,
                        sanMoves: g.sanMoves,
                        platformLabel: g.platform,
                        whiteElo: g.whiteElo,
                        blackElo: g.blackElo,
                      ),
                    );
                  },
                ),
              ),
          ],
        ],
      ),
    );
  }
}
