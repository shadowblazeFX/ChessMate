import 'package:chessground/chessground.dart';
import 'package:collection/collection.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lichess_mobile/src/model/common/chess.dart';
import 'package:lichess_mobile/src/model/settings/board_preferences.dart';
import 'package:lichess_mobile/src/service/move_feedback.dart';
import 'package:lichess_mobile/src/service/sound_service.dart';
import 'package:lichess_mobile/src/styles/styles.dart';
import 'package:lichess_mobile/src/utils/navigation.dart';
import 'package:lichess_mobile/src/utils/studio_store.dart';
import 'package:lichess_mobile/src/utils/voice_coach.dart';
import 'package:lichess_mobile/src/view/drills/drills_data.dart';
import 'package:lichess_mobile/src/view/settings/board_style_sheet.dart';
import 'package:lichess_mobile/src/widgets/board.dart';
import 'package:lichess_mobile/src/widgets/board_thumbnail.dart';
import 'package:lichess_mobile/src/widgets/platform.dart';
import 'package:material_ui/material_ui.dart';

String _stripSan(String s) => s.replaceAll(RegExp(r'[+#!?]'), '');

/// Chessly-style Opening, Middlegame, and Endgame Mates Hub (outside Learn).
/// Powered by Lichess's official chessground BoardWidget, real vector PieceSet, BoardTheme, and sounds.
class DrillsHubScreen extends ConsumerStatefulWidget {
  const DrillsHubScreen({
    this.initialCategory = DrillCategory.opening,
    this.initialDrillId,
    super.key,
  });

  final DrillCategory initialCategory;
  final String? initialDrillId;

  static Route<dynamic> buildRoute({
    DrillCategory initialCategory = DrillCategory.opening,
    String? initialDrillId,
  }) {
    return buildScreenRoute(
      screen: DrillsHubScreen(
        initialCategory: initialCategory,
        initialDrillId: initialDrillId,
      ),
    );
  }

  @override
  ConsumerState<DrillsHubScreen> createState() => _DrillsHubScreenState();
}

class _DrillsHubScreenState extends ConsumerState<DrillsHubScreen> {
  late DrillCategory _category = widget.initialCategory;
  List<String> _mastered = const [];
  DrillDefinition? _active;
  Position? _pos;
  ChessboardController? _controller;
  Side _orientation = Side.white;
  int _stepIdx = 0;
  Move? _lastMove;
  int _hintTier = 0;
  int _streak = 0;
  bool _done = false;
  String _feedback = '';
  bool _isError = false;
  String _voiceStatus = '';

  @override
  void initState() {
    super.initState();
    StudioStore.getMasteredDrills().then((list) {
      if (mounted) setState(() => _mastered = list);
    });
    if (widget.initialDrillId != null) {
      final found = kAllDrills.where((d) => d.id == widget.initialDrillId).firstOrNull;
      if (found != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _startDrill(found));
      }
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    VoiceCoach.clearListeners(owner: 'drills_hub');
    VoiceCoach.stop();
    super.dispose();
  }

  GameData _buildBoardData(Position pos, DrillDefinition drill, {required bool allowPlay, Move? lastMove}) {
    final boardPrefs = ref.read(boardPreferencesProvider);
    final side = allowPlay
        ? (pos.turn == Side.white ? PlayerSide.white : PlayerSide.black)
        : PlayerSide.none;
    return buildGameData(
      fen: pos.fen,
      variant: Variant.standard,
      position: pos,
      playerSide: side,
      lastMove: lastMove,
      castlingMethod: boardPrefs.castlingMethod,
      boardHighlights: boardPrefs.boardHighlights,
    );
  }

  void _syncController(Position pos, DrillDefinition drill, {required bool allowPlay, Move? lastMove}) {
    final data = _buildBoardData(pos, drill, allowPlay: allowPlay, lastMove: lastMove);
    if (_controller == null) {
      _controller = ChessboardController(game: data);
    } else {
      _controller!.updatePosition(data, resetPremove: true);
    }
  }

  void _startDrill(DrillDefinition drill) {
    final setup = Setup.parseFen(drill.startFen);
    Position pos = Chess.fromSetup(setup);
    int idx = 0;
    Move? last;
    String msg = 'Your turn! ${drill.concept}';

    if (pos.turn != drill.side && drill.line.isNotEmpty) {
      final mv = pos.parseSan(drill.line.first);
      if (mv is NormalMove) {
        last = mv;
        pos = pos.play(mv);
        idx = 1;
        msg = 'Opponent played ${drill.line.first}. Find your best reply!';
      }
    }

    _syncController(pos, drill, allowPlay: true, lastMove: last);
    setState(() {
      _active = drill;
      _category = drill.category;
      _orientation = drill.side;
      _pos = pos;
      _stepIdx = idx;
      _lastMove = last;
      _hintTier = 0;
      _done = false;
      _isError = false;
      _voiceStatus = '';
      _feedback = msg;
    });
  }

  Set<Shape> _hintShapes() {
    final drill = _active;
    final pos = _pos;
    if (drill == null || pos == null || _done || _hintTier < 2 || _stepIdx >= drill.line.length) {
      return const {};
    }
    final expectedSan = drill.line[_stepIdx];
    final mv = pos.parseSan(expectedSan);
    if (mv is NormalMove) {
      if (_hintTier == 2) {
        return {Circle(color: ShapeColor.yellow.color, orig: mv.from)};
      }
      return {Arrow(color: ShapeColor.green.color, orig: mv.from, dest: mv.to)};
    }
    return const {};
  }

  Future<void> _handleMove(Move rawMove) async {
    final drill = _active;
    final pos = _pos;
    if (drill == null || pos == null || _done || _stepIdx >= drill.line.length || rawMove is! NormalMove) return;

    NormalMove candidate = rawMove;
    final piece = pos.board.pieceAt(rawMove.from);
    if (piece?.role == Role.pawn &&
        candidate.promotion == null &&
        (rawMove.to.rank == Rank.eighth || rawMove.to.rank == Rank.first)) {
      candidate = NormalMove(from: rawMove.from, to: rawMove.to, promotion: Role.queen);
    }

    if (!pos.isLegal(candidate)) {
      _syncController(pos, drill, allowPlay: true, lastMove: _lastMove);
      return;
    }

    final playedTuple = pos.makeSan(candidate);
    final playedSan = playedTuple.$2;
    final expectedSan = drill.line[_stepIdx];

    if (_stripSan(playedSan) == _stripSan(expectedSan)) {
      var nextPos = playedTuple.$1;
      var nextIdx = _stepIdx + 1;
      final sanMove = SanMove(playedSan, candidate);
      ref.read(moveFeedbackServiceProvider).playedMove(sanMove);

      final isComplete = nextIdx >= drill.line.length;
      _syncController(nextPos, drill, allowPlay: false, lastMove: candidate);

      setState(() {
        _pos = nextPos;
        _stepIdx = nextIdx;
        _lastMove = candidate;
        _hintTier = 0;
        _streak++;
        _isError = false;
        _feedback = isComplete ? 'Drill mastered! ${drill.concept}' : 'Great move: $playedSan!';
      });

      if (isComplete) {
        ref.read(soundServiceProvider).play(Sound.confirmation);
        await StudioStore.markDrillMastered(drill.id);
        final refreshed = await StudioStore.getMasteredDrills();
        if (mounted) {
          setState(() {
            _done = true;
            _mastered = refreshed;
          });
        }
        VoiceCoach.speak(
          'Well done! You completed ${drill.title}.',
          coachId: VoiceCoach.defaultCoachId,
          rate: VoiceCoach.defaultCoachRate,
          pitch: VoiceCoach.defaultCoachPitch,
        );
        return;
      }

      // Schedule automatic opponent reply
      await Future<void>.delayed(const Duration(milliseconds: 420));
      if (!mounted || _active?.id != drill.id) return;
      final replySan = drill.line[nextIdx];
      final replyMove = nextPos.parseSan(replySan);
      if (replyMove is NormalMove) {
        final afterReply = nextPos.makeSan(replyMove);
        nextPos = afterReply.$1;
        nextIdx++;
        ref.read(moveFeedbackServiceProvider).replayedMove(SanMove(afterReply.$2, replyMove));
        final finishedAfterReply = nextIdx >= drill.line.length;
        _syncController(nextPos, drill, allowPlay: !finishedAfterReply, lastMove: replyMove);
        setState(() {
          _pos = nextPos;
          _stepIdx = nextIdx;
          _lastMove = replyMove;
          _isError = false;
          _feedback = finishedAfterReply
              ? 'Line complete! ${drill.concept}'
              : 'Opponent replied $replySan. Keep going!';
        });
        if (finishedAfterReply) {
          ref.read(soundServiceProvider).play(Sound.confirmation);
          await StudioStore.markDrillMastered(drill.id);
          final refreshed = await StudioStore.getMasteredDrills();
          if (mounted) {
            setState(() {
              _done = true;
              _mastered = refreshed;
            });
          }
          VoiceCoach.speak(
            'Line complete! Great work on ${drill.title}.',
            coachId: VoiceCoach.defaultCoachId,
            rate: VoiceCoach.defaultCoachRate,
            pitch: VoiceCoach.defaultCoachPitch,
          );
        }
      }
    } else {
      // Snap piece back smoothly on real board and play error cue
      ref.read(soundServiceProvider).play(Sound.error);
      _syncController(pos, drill, allowPlay: true, lastMove: _lastMove);
      setState(() {
        _streak = 0;
        _isError = true;
        _feedback = '$playedSan is not the drill move. Try again or tap Hint.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = _active;
    final pos = _pos;
    final controller = _controller;
    final boardPrefs = ref.watch(boardPreferencesProvider);

    if (active != null && pos != null && controller != null) {
      final filtered = kAllDrills.where((d) => d.category == active.category).toList();
      final totalMoves = active.line.length;
      final pct = ((_stepIdx / (totalMoves > 0 ? totalMoves : 1)) * 100).round().clamp(0, 100);

      return PlatformScaffold(
        appBar: PlatformAppBar(
          title: Text(active.title),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () {
              VoiceCoach.stop();
              setState(() => _active = null);
            },
          ),
          actions: [
            IconButton(
              tooltip: 'Flip board',
              icon: const Icon(Icons.swap_vert_rounded),
              onPressed: () => setState(
                () => _orientation = _orientation == Side.white ? Side.black : Side.white,
              ),
            ),
            IconButton(
              tooltip: 'Board Color & Piece Style',
              icon: const Icon(Icons.palette_outlined),
              onPressed: () => showBoardStyleQuickSheet(context),
            ),
          ],
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final boardSize = (constraints.maxWidth - 16).clamp(240.0, 520.0);
              return ListView(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            '${active.subtitle} · ${active.difficulty}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        Text(
                          'Streak: $_streak',
                          style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFD89B2B)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: pct / 100.0,
                        minHeight: 6,
                        color: const Color(0xFF629924),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Center(
                    child: BoardWidget(
                      size: boardSize,
                      orientation: _orientation,
                      controller: controller,
                      shapes: _hintShapes(),
                      settings: boardPrefs
                          .toBoardSettings(
                            Variant.standard,
                            appBrightness: Theme.of(context).brightness,
                          )
                          .copyWith(
                            enablePremoves: false,
                            borderRadius: Styles.boardBorderRadius,
                          ),
                      onMove: (move, {viaDragAndDrop}) {
                        _handleMove(move);
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _done
                            ? const Color(0xFF629924).withValues(alpha: 0.16)
                            : _isError
                                ? const Color(0xFFCA3431).withValues(alpha: 0.16)
                                : Theme.of(context).colorScheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: _done
                              ? const Color(0xFF629924).withValues(alpha: 0.5)
                              : _isError
                                  ? const Color(0xFFCA3431).withValues(alpha: 0.5)
                                  : Colors.transparent,
                        ),
                      ),
                      child: Text(_feedback, style: const TextStyle(fontSize: 13.5)),
                    ),
                  ),
                  if (_hintTier > 0) ...[
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFD89B2B).withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Hint 1: ${active.hintTier1}', style: const TextStyle(fontSize: 12.5)),
                            if (_hintTier >= 2)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  'Hint 2: ${active.hintTier2} (piece circled on board)',
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ),
                            if (_hintTier >= 3 && _stepIdx < active.line.length)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  'Exact move: ${active.line[_stepIdx]} (arrow shown)',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF81B64C),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (!_done)
                          OutlinedButton.icon(
                            icon: const Icon(Icons.lightbulb_outline, size: 18),
                            label: Text(_hintTier == 0 ? 'Hint' : 'Hint ($_hintTier/3)'),
                            onPressed: () => setState(() => _hintTier = (_hintTier + 1).clamp(0, 3)),
                          ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.refresh, size: 18),
                          label: const Text('Retry'),
                          onPressed: () => _startDrill(active),
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.volume_up_outlined, size: 18),
                          label: const Text('Read Concept'),
                          onPressed: () async {
                            final label = await VoiceCoach.activeEngineLabel();
                            if (mounted) setState(() => _voiceStatus = 'Speaking via $label');
                            await VoiceCoach.speak(
                              '${active.title}. ${active.concept}',
                              coachId: VoiceCoach.defaultCoachId,
                              rate: VoiceCoach.defaultCoachRate,
                              pitch: VoiceCoach.defaultCoachPitch,
                              force: true,
                            );
                          },
                        ),
                        if (_done)
                          FilledButton.icon(
                            icon: const Icon(Icons.arrow_forward, size: 18),
                            label: const Text('Next Drill'),
                            onPressed: () {
                              final cur = filtered.indexWhere((d) => d.id == active.id);
                              _startDrill(filtered[(cur + 1) % filtered.length]);
                            },
                          ),
                      ],
                    ),
                  ),
                  if (_voiceStatus.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
                      child: Text(
                        _voiceStatus,
                        style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: List.generate(active.line.length, (i) {
                        final revealed = i < _stepIdx || (i == _stepIdx && _hintTier >= 3);
                        final isNext = i == _stepIdx && !_done;
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: i < _stepIdx
                                ? const Color(0xFF629924).withValues(alpha: 0.22)
                                : isNext
                                    ? const Color(0xFF3692E7).withValues(alpha: 0.22)
                                    : Theme.of(context).colorScheme.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            revealed ? active.line[i] : '•••',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        );
                      }),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      );
    }

    final list = kAllDrills.where((d) => d.category == _category).toList();
    return PlatformScaffold(
      appBar: PlatformAppBar(
        title: const Text('Drills Hub'),
        actions: [
          IconButton(
            tooltip: 'Board Color & Piece Style',
            icon: const Icon(Icons.palette_outlined),
            onPressed: () => showBoardStyleQuickSheet(context),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Piece set: ${boardPrefs.pieceSet.label}',
                  style: const TextStyle(fontSize: 12),
                ),
                Text(
                  '${_mastered.length}/${kAllDrills.length} mastered',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF81B64C),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: DrillCategory.values.map((cat) {
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: ChoiceChip(
                      label: Text(cat.label, style: const TextStyle(fontSize: 11)),
                      selected: _category == cat,
                      onSelected: (_) => setState(() => _category = cat),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
              itemCount: list.length,
              itemBuilder: (context, idx) {
                final d = list[idx];
                final done = _mastered.contains(d.id);
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _startDrill(d),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        children: [
                          BoardThumbnail(
                            size: 68,
                            orientation: d.side,
                            fen: d.startFen,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        d.title,
                                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                      ),
                                    ),
                                    if (done)
                                      const Icon(Icons.check_circle, color: Color(0xFF629924), size: 20),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${d.subtitle} · ${d.difficulty}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  d.concept,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
