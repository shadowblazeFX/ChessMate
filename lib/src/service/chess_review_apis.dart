import 'dart:convert';
import 'package:http/http.dart' as http;

class TablebaseResult {
  const TablebaseResult({
    required this.category,
    this.dtm,
    this.dtz,
    this.bestSan,
    this.bestUci,
  });

  /// 'win' | 'draw' | 'loss' | 'cursed-win' | 'blessed-loss' | 'maybe-win' | 'maybe-loss' | 'unknown'
  final String category;
  final int? dtm;
  final int? dtz;
  final String? bestSan;
  final String? bestUci;

  String get displayLabel {
    final c = category.toLowerCase();
    if (c == 'win') {
      if (dtm != null && dtm != 0) return 'TB Win (M${(dtm!.abs() / 2).ceil()})';
      if (dtz != null && dtz != 0) return 'TB Win (DTZ ${dtz!.abs()})';
      return 'TB Win';
    }
    if (c == 'loss') {
      if (dtm != null && dtm != 0) return 'TB Loss (M${(dtm!.abs() / 2).ceil()})';
      if (dtz != null && dtz != 0) return 'TB Loss (DTZ ${dtz!.abs()})';
      return 'TB Loss';
    }
    if (c.contains('draw') || c.contains('cursed') || c.contains('blessed')) return 'TB Draw';
    return 'TB $category';
  }
}

class ExplorerMoveStat {
  const ExplorerMoveStat({
    required this.san,
    required this.uci,
    required this.white,
    required this.draws,
    required this.black,
    this.averageRating,
  });

  final String san;
  final String uci;
  final int white;
  final int draws;
  final int black;
  final int? averageRating;

  int get total => white + draws + black;
  double get whitePct => total == 0 ? 0 : (white * 100.0 / total);
  double get drawPct => total == 0 ? 0 : (draws * 100.0 / total);
  double get blackPct => total == 0 ? 0 : (black * 100.0 / total);
}

class ExplorerResponse {
  const ExplorerResponse({
    required this.source,
    required this.moves,
    this.openingName,
    this.eco,
  });
  final String source; // 'Masters' | 'Lichess'
  final List<ExplorerMoveStat> moves;
  final String? openingName;
  final String? eco;
}

/// Free zero-key Lichess 7-piece Syzygy Tablebase & Opening Explorer lookups
/// with in-memory FEN caching and graceful offline fallback.
class ChessReviewApis {
  ChessReviewApis._();

  static final Map<String, TablebaseResult> _tbCache = {};
  static final Map<String, ExplorerResponse> _explorerCache = {};
  static DateTime? _offlineUntil;

  static bool get isTemporarilyOffline =>
      _offlineUntil != null && DateTime.now().isBefore(_offlineUntil!);

  static void markOfflineHint() {
    _offlineUntil = DateTime.now().add(const Duration(seconds: 20));
  }

  static Future<TablebaseResult?> fetchTablebase(String fen) async {
    final key = fen.trim();
    if (_tbCache.containsKey(key)) return _tbCache[key];
    if (isTemporarilyOffline) return null;
    try {
      final uri = Uri.parse(
        'https://tablebase.lichess.ovh/standard?fen=${Uri.encodeQueryComponent(key)}',
      );
      final res = await http
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(const Duration(milliseconds: 2500));
      if (res.statusCode != 200) return null;
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final cat = (data['category'] as String? ?? 'unknown').toLowerCase();
      final moves = data['moves'] as List<dynamic>? ?? const [];
      final first = moves.isNotEmpty ? moves.first as Map<String, dynamic> : null;
      final parsed = TablebaseResult(
        category: cat,
        dtm: (data['dtm'] as num?)?.toInt(),
        dtz: (data['dtz'] as num?)?.toInt(),
        bestSan: first?['san'] as String?,
        bestUci: first?['uci'] as String?,
      );
      _offlineUntil = null;
      _tbCache[key] = parsed;
      return parsed;
    } catch (_) {
      markOfflineHint();
      return null;
    }
  }

  static Future<ExplorerResponse?> fetchOpeningExplorer(
    String fen, {
    bool mastersFirst = true,
  }) async {
    final key = '${mastersFirst ? "m" : "l"}:${fen.trim()}';
    if (_explorerCache.containsKey(key)) return _explorerCache[key];
    if (isTemporarilyOffline) return null;

    Future<ExplorerResponse?> hit(String endpoint, String label) async {
      if (isTemporarilyOffline) return null;
      try {
        final uri = Uri.parse(
          'https://explorer.lichess.ovh/$endpoint?fen=${Uri.encodeQueryComponent(fen.trim())}&moves=8&topGames=0',
        );
        final res = await http
            .get(uri, headers: const {'Accept': 'application/json'})
            .timeout(const Duration(milliseconds: 2800));
        if (res.statusCode != 200) return null;
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final rawMoves = data['moves'] as List<dynamic>? ?? const [];
        final parsed = <ExplorerMoveStat>[];
        for (final rm in rawMoves) {
          final m = rm as Map<String, dynamic>;
          final san = m['san'] as String? ?? '';
          final uci = m['uci'] as String? ?? '';
          if (san.isEmpty || uci.isEmpty) continue;
          parsed.add(
            ExplorerMoveStat(
              san: san,
              uci: uci,
              white: (m['white'] as num?)?.toInt() ?? 0,
              draws: (m['draws'] as num?)?.toInt() ?? 0,
              black: (m['black'] as num?)?.toInt() ?? 0,
              averageRating: (m['averageRating'] as num?)?.toInt(),
            ),
          );
        }
        _offlineUntil = null;
        final opening = data['opening'] as Map<String, dynamic>?;
        return ExplorerResponse(
          source: label,
          moves: parsed,
          openingName: opening?['name'] as String?,
          eco: opening?['eco'] as String?,
        );
      } catch (_) {
        markOfflineHint();
        return null;
      }
    }

    if (mastersFirst) {
      final masters = await hit('masters', 'Masters');
      if (masters != null && masters.moves.isNotEmpty) {
        _explorerCache[key] = masters;
        return masters;
      }
    }
    final lichess = await hit('lichess', 'Lichess');
    if (lichess != null) _explorerCache[key] = lichess;
    return lichess;
  }
}
