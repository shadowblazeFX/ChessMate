import 'dart:convert';

import 'package:dartchess/dartchess.dart';
import 'package:fast_immutable_collections/fast_immutable_collections.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lichess_mobile/src/model/analysis/analysis_controller.dart';
import 'package:lichess_mobile/src/model/common/chess.dart';
import 'package:lichess_mobile/src/model/common/id.dart';
import 'package:lichess_mobile/src/styles/styles.dart';
import 'package:lichess_mobile/src/tab_navigation.dart';
import 'package:lichess_mobile/src/utils/l10n_context.dart';
import 'package:lichess_mobile/src/utils/navigation.dart';
import 'package:lichess_mobile/src/view/analysis/analysis_screen.dart';
import 'package:lichess_mobile/src/view/analysis/pgn_games_list_screen.dart';
import 'package:lichess_mobile/src/view/drills/chess_review_board_screen.dart';
import 'package:lichess_mobile/src/widgets/feedback.dart';
import 'package:lichess_mobile/src/widgets/platform.dart';
import 'package:material_ui/material_ui.dart';

/// A provider for picking PGN files. Can be overridden in tests.
final pickPgnFileProvider = Provider<Future<PlatformFile?> Function()>((ref) {
  return () => FilePicker.pickFile(type: .custom, allowedExtensions: ['pgn']);
});

class ImportPgnScreen extends StatelessWidget {
  const ImportPgnScreen({super.key});

  static Route<dynamic> buildRoute() {
    return buildScreenRoute(screen: const ImportPgnScreen());
  }

    static String _normalizeSan(String raw) {
    var s = raw.trim();
    // Convert zero castling (0-0 / 0-0-0) to standard O-O / O-O-O
    s = s.replaceAll('0-0-0', 'O-O-O').replaceAll('0-0', 'O-O');
    // Strip trailing PGN annotation marks (!, ?, !?, ?!, !!, ??)
    s = s.replaceAll(RegExp(r'[!?]+$'), '');
    // Strip leading move numbers stuck to a move (e.g. "1.e4" or "12...Nf6")
    s = s.replaceAll(RegExp(r'^\d+\.+'), '');
    return s.trim();
  }

  static List<String> _extractSans(String pgn) {
    // 1. Primary: use dartchess's full spec-compliant PgnGame parser!
    try {
      final game = PgnGame.parsePgn(pgn);
      final out = <String>[];
      PgnNode<PgnNodeData> node = game.moves;
      while (node.children.isNotEmpty) {
        final child = node.children.first;
        final san = _normalizeSan(child.data.san);
        if (san.isNotEmpty) out.add(san);
        node = child;
      }
      if (out.isNotEmpty) return out;
    } catch (_) {}

    // 2. Hardened fallback for messy/headerless/partial PGNs
    var body = pgn
        .replaceAll('\uFEFF', '')
        .replaceAll('\u00A0', ' ')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');
    body = body.replaceAll(RegExp(r'^\[.*\]$', multiLine: true), ' ');
    body = body.replaceAll(RegExp(r';[^\n]*'), ' ');
    var prev = '';
    while (prev != body) {
      prev = body;
      body = body.replaceAll(RegExp(r'\{[^{}]*\}'), ' ');
    }
    prev = '';
    while (prev != body) {
      prev = body;
      body = body.replaceAll(RegExp(r'\([^()]*\)'), ' ');
    }
    body = body.replaceAll(RegExp(r'\$\d+'), ' ');
    body = body.replaceAll(RegExp(r'\d+\.+'), ' ');
    final tokens = body.split(RegExp(r'\s+'));
    const results = {'1-0', '0-1', '1/2-1/2', '*', '½-½'};
    final out = <String>[];
    for (final raw in tokens) {
      if (raw.isEmpty || results.contains(raw)) continue;
      final san = _normalizeSan(raw);
      if (san.isEmpty || results.contains(san)) continue;
      out.add(san);
    }
    return out;
  }

  static String _header(String pgn, String key, String fallback) {
    final re = RegExp('\\[$key\\s+"([^"]*)"\\]', caseSensitive: false);
    final m = re.firstMatch(pgn)?.group(1)?.trim();
    return (m != null && m.isNotEmpty) ? m : fallback;
  }

  static Future<void> reviewPgnText(BuildContext context, String text, {Side userSide = Side.white}) async {
    final trimmed = text.replaceAll('\uFEFF', '').trim();
    if (trimmed.isEmpty) {
      showSnackBar(context, context.l10n.invalidPgn, type: .error);
      return;
    }
    String white = _header(trimmed, 'White', 'White');
    String black = _header(trimmed, 'Black', 'Black');
    String result = _header(trimmed, 'Result', '*');
    String eco = _header(trimmed, 'ECO', '');
    String opening = _header(trimmed, 'Opening', eco.isNotEmpty ? eco : 'Imported Game');
    int? parseElo(String raw) {
      final v = int.tryParse(raw.trim());
      return (v != null && v >= 100 && v <= 3500) ? v : null;
    }
    int? whiteElo = parseElo(_header(trimmed, 'WhiteElo', ''));
    int? blackElo = parseElo(_header(trimmed, 'BlackElo', ''));
    String? initialFen;
    try {
      final games = PgnGame.parseMultiGameLazy(trimmed);
      if (games.length > 1) {
        final picked = await showModalBottomSheet<int>(
          context: context,
          showDragHandle: true,
          builder: (ctx) => SafeArea(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: games.length,
              itemBuilder: (_, idx) {
                final h = games[idx].headers;
                final wn = h['White'] ?? 'White';
                final bn = h['Black'] ?? 'Black';
                final rs = h['Result'] ?? '*';
                return ListTile(
                  leading: CircleAvatar(child: Text('${idx + 1}')),
                  title: Text('$wn vs $bn'),
                  subtitle: Text(rs),
                  onTap: () => Navigator.of(ctx).pop(idx),
                );
              },
            ),
          ),
        );
        if (picked == null || !context.mounted) return;
        final selGame = games[picked];
        final h = selGame.headers;
        final variantHdr = h['Variant']?.trim() ?? '';
        if (variantHdr.isNotEmpty && variantHdr.toLowerCase() != 'standard') {
          showSnackBar(context, 'Warning: "$variantHdr" variant reviewed with standard rules.', type: .info);
        }
        final out = <String>[];
        PgnNode<PgnNodeData> node = selGame.toPgnGame().moves;
        while (node.children.isNotEmpty) {
          final child = node.children.first;
          final san = _normalizeSan(child.data.san);
          if (san.isNotEmpty) out.add(san);
          node = child;
        }
        if (out.isEmpty) {
          showSnackBar(context, context.l10n.invalidPgn, type: .error);
          return;
        }
        final rawFen = h['FEN']?.trim();
        Navigator.of(context).pushHidingTabBar(
          ChessReviewBoardScreen.buildRoute(
            whiteName: h['White']?.trim().isNotEmpty == true ? h['White']!.trim() : white,
            blackName: h['Black']?.trim().isNotEmpty == true ? h['Black']!.trim() : black,
            resultLabel: h['Result']?.trim().isNotEmpty == true ? h['Result']!.trim() : result,
            openingName: h['Opening']?.trim().isNotEmpty == true ? h['Opening']!.trim() : opening,
            userSide: userSide,
            sanMoves: out,
            platformLabel: 'PGN Import',
            initialFen: (rawFen != null && rawFen.isNotEmpty && rawFen != Chess.initial.fen) ? rawFen : null,
            whiteElo: parseElo(h['WhiteElo'] ?? ''),
            blackElo: parseElo(h['BlackElo'] ?? ''),
          ),
        );
        return;
      }
      if (games.isNotEmpty) {
        final h = games.first.headers;
        final variantHdr = h['Variant']?.trim() ?? '';
        if (variantHdr.isNotEmpty && variantHdr.toLowerCase() != 'standard') {
          showSnackBar(context, 'Note: "$variantHdr" PGNs use standard rules in Game Review.', type: .info);
        }
        white = h['White']?.trim().isNotEmpty == true ? h['White']!.trim() : white;
        black = h['Black']?.trim().isNotEmpty == true ? h['Black']!.trim() : black;
        result = h['Result']?.trim().isNotEmpty == true ? h['Result']!.trim() : result;
        eco = h['ECO']?.trim() ?? eco;
        opening = h['Opening']?.trim().isNotEmpty == true ? h['Opening']!.trim() : opening;
        whiteElo = parseElo(h['WhiteElo'] ?? '') ?? whiteElo;
        blackElo = parseElo(h['BlackElo'] ?? '') ?? blackElo;
        final rawFen = h['FEN']?.trim();
        if (rawFen != null && rawFen.isNotEmpty && rawFen != Chess.initial.fen) {
          initialFen = rawFen;
        }
      }
    } catch (_) {
      final rawFen = _header(trimmed, 'FEN', '');
      if (rawFen.isNotEmpty && rawFen != Chess.initial.fen) {
        initialFen = rawFen;
      }
    }
    final sans = _extractSans(trimmed);
    if (sans.isEmpty) {
      showSnackBar(context, context.l10n.invalidPgn, type: .error);
      return;
    }
    Navigator.of(context).pushHidingTabBar(
      ChessReviewBoardScreen.buildRoute(
        whiteName: white,
        blackName: black,
        resultLabel: result,
        openingName: eco.isNotEmpty && !opening.contains(eco) ? '$eco · $opening' : opening,
        userSide: userSide,
        sanMoves: sans,
        platformLabel: 'PGN Import',
        initialFen: initialFen,
        whiteElo: whiteElo,
        blackElo: blackElo,
      ),
    );
  }

  static void handlePgnText(BuildContext context, String text, {Side orientation = Side.white}) {
    try {
      final games = PgnGame.parseMultiGameLazy(text);
      if (games.isEmpty) {
        showSnackBar(context, context.l10n.invalidPgn, type: .error);
        return;
      }
      if (games.length == 1) {
        final game = games.first;
        final rule = Rule.fromPgn(game.headers['Variant']);
        Navigator.of(context).pushHidingTabBar(
          AnalysisScreen.buildRoute(
            AnalysisOptions.pgn(
              id: const StringId('pgn_import_single_game'),
              orientation: orientation,
              pgn: text,
              isComputerAnalysisAllowed: true,
              initialMoveCursor: 1,
              variant: rule != null ? Variant.fromRule(rule) : .standard,
            ),
          ),
        );
      } else {
        Navigator.of(context).pushHidingTabBar(PgnGamesListScreen.buildRoute(games.lock));
      }
    } catch (_) {
      showSnackBar(context, context.l10n.invalidPgn, type: .error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PlatformScaffold(
      appBar: PlatformAppBar(title: Text(context.l10n.importPgn)),
      body: const _Body(),
    );
  }
}

class _Body extends ConsumerStatefulWidget {
  const _Body();

  @override
  ConsumerState<_Body> createState() => _BodyState();
}

class _BodyState extends ConsumerState<_Body> {
  final TextEditingController _ctrl = TextEditingController();
  Side _side = Side.white;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: SegmentedButton<Side>(
              segments: const [
                ButtonSegment(value: Side.white, label: Text('Review as White')),
                ButtonSegment(value: Side.black, label: Text('Review as Black')),
              ],
              selected: {_side},
              onSelectionChanged: (s) => setState(() => _side = s.first),
            ),
          ),
          Expanded(
            child: Padding(
              padding: Styles.bodySectionPadding,
              child: TextField(
                controller: _ctrl,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                decoration: InputDecoration(
                  hintText: context.l10n.pasteThePgnStringHere,
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.paste),
                    onPressed: _pasteFromClipboard,
                    tooltip: 'Paste from clipboard',
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF81B64C),
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(48),
              ),
              icon: const Icon(Icons.assessment_outlined),
              label: const Text('Review with Coach (Game Review)', style: TextStyle(fontWeight: FontWeight.w800)),
              onPressed: () {
                if (_ctrl.text.trim().isEmpty) {
                  _pasteFromClipboard(openReview: true);
                } else {
                  ImportPgnScreen.reviewPgnText(context, _ctrl.text, userSide: _side);
                }
              },
            ),
          ),
          Padding(
            padding: Styles.bodySectionBottomPadding,
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.analytics_outlined, size: 18),
                    label: const Text('Analysis Board'),
                    onPressed: () {
                      if (_ctrl.text.trim().isEmpty) {
                        _pasteFromClipboard(openAnalysis: true);
                      } else {
                        ImportPgnScreen.handlePgnText(context, _ctrl.text, orientation: _side);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.folder_open_outlined, size: 18),
                    label: const Text('Pick .pgn File'),
                    onPressed: _pickPgnFile,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pasteFromClipboard({bool openReview = false, bool openAnalysis = false}) async {
    final ClipboardData? data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text == null || !mounted) return;
    final text = data!.text!.trim();
    if (text.isEmpty) return;
    _ctrl.text = text;
    if (openReview) {
      ImportPgnScreen.reviewPgnText(context, text, userSide: _side);
    } else if (openAnalysis) {
      ImportPgnScreen.handlePgnText(context, text, orientation: _side);
    }
  }

  Future<void> _pickPgnFile() async {
    try {
      final file = await ref.read(pickPgnFileProvider)();
      if (file != null) {
        final content = await const Utf8Decoder(allowMalformed: true)
            .bind(file.readAsByteStream())
            .join();
        if (mounted) {
          _ctrl.text = content;
          ImportPgnScreen.reviewPgnText(context, content, userSide: _side);
        }
      }
    } catch (e) {
      if (mounted) {
        showSnackBar(context, 'Error loading file: $e', type: SnackBarType.error);
      }
    }
  }
}
