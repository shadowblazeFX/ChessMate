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

  static List<String> _extractSans(String pgn) {
    var body = pgn.replaceAll(RegExp(r'\[[^\]]*\]'), ' ');
    // Strip nested {...} comments safely
    var prev = '';
    while (prev != body) {
      prev = body;
      body = body.replaceAll(RegExp(r'\{[^{}]*\}'), ' ');
    }
    // Strip (...) variations
    prev = '';
    while (prev != body) {
      prev = body;
      body = body.replaceAll(RegExp(r'\([^()]*\)'), ' ');
    }
    body = body.replaceAll(RegExp(r'\$\d+'), ' ');
    body = body.replaceAll(RegExp(r'\d+\.+'), ' ');
    final tokens = body.split(RegExp(r'\s+'));
    const results = {'1-0', '0-1', '1/2-1/2', '*'};
    return tokens.where((t) => t.isNotEmpty && !results.contains(t)).toList();
  }

  static String _header(String pgn, String key, String fallback) {
    final re = RegExp('\\[$key\\s+"([^"]*)"\\]');
    final m = re.firstMatch(pgn)?.group(1)?.trim();
    return (m != null && m.isNotEmpty) ? m : fallback;
  }

  static void reviewPgnText(BuildContext context, String text, {Side userSide = Side.white}) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      showSnackBar(context, context.l10n.invalidPgn, type: .error);
      return;
    }
    final sans = _extractSans(trimmed);
    if (sans.isEmpty) {
      showSnackBar(context, context.l10n.invalidPgn, type: .error);
      return;
    }
    final white = _header(trimmed, 'White', 'White');
    final black = _header(trimmed, 'Black', 'Black');
    final result = _header(trimmed, 'Result', '*');
    final eco = _header(trimmed, 'ECO', '');
    final opening = _header(trimmed, 'Opening', eco.isNotEmpty ? eco : 'Imported Game');
    Navigator.of(context).pushHidingTabBar(
      ChessReviewBoardScreen.buildRoute(
        whiteName: white,
        blackName: black,
        resultLabel: result,
        openingName: eco.isNotEmpty && !opening.contains(eco) ? '$eco · $opening' : opening,
        userSide: userSide,
        sanMoves: sans,
        platformLabel: 'PGN Import',
      ),
    );
  }

  static void handlePgnText(BuildContext context, String text) {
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
              orientation: .white,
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
                        ImportPgnScreen.handlePgnText(context, _ctrl.text);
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
      ImportPgnScreen.handlePgnText(context, text);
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
