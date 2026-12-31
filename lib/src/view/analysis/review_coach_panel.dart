import 'package:fast_immutable_collections/fast_immutable_collections.dart';
import 'package:lichess_mobile/src/model/analysis/move_classification.dart';
import 'package:lichess_mobile/src/model/game/player.dart';
import 'package:lichess_mobile/src/utils/studio_store.dart';
import 'package:lichess_mobile/src/utils/voice_coach.dart';
import 'package:lichess_mobile/src/view/drills/coach_mode_screen.dart';
import 'package:lichess_mobile/src/view/drills/coach_personas.dart';
import 'package:lichess_mobile/src/view/drills/game_import_roadmap_screen.dart';
import 'package:lichess_mobile/src/view/more/all_in_one_tools_screen.dart';
import 'package:lichess_mobile/src/view/settings/review_system_support_screen.dart';
import 'package:material_ui/material_ui.dart';

/// Unified ChessMate Coach summary & 12-type move classification guide.
class ReviewCoachPanel extends StatefulWidget {
  const ReviewCoachPanel({
    required this.playersAnalysis,
    required this.pgnHeaders,
    super.key,
  });

  final PlayersAnalysis playersAnalysis;
  final IMap<String, String> pgnHeaders;

  @override
  State<ReviewCoachPanel> createState() => _ReviewCoachPanelState();
}

class _ReviewCoachPanelState extends State<ReviewCoachPanel> {
  bool _speaking = false;
  bool _saved = false;
  double _rate = 1.0;
  String _engineLabel = 'Auto HD Neural Voice';
  String _error = '';
  bool _showEval = true;
  bool _showMoveBadges = true;

  @override
  void initState() {
    super.initState();
    _refreshVoiceMeta();
    VoiceCoach.setListeners(
      owner: 'server_analysis',
      onStart: () {
        if (mounted) {
          setState(() {
            _speaking = true;
            _error = '';
          });
        }
      },
      onDone: () {
        if (mounted) setState(() => _speaking = false);
      },
      onError: (msg) {
        if (mounted) {
          setState(() {
            _speaking = false;
            _error = msg;
          });
        }
      },
    );
  }

  Future<void> _refreshVoiceMeta() async {
    final r = await VoiceCoach.getRate();
    final label = await VoiceCoach.activeEngineLabel();
    final showEval = await StudioStore.getReviewShowEvalBar();
    final showBadges = await StudioStore.getReviewShowMoveBadges();
    if (mounted) {
      setState(() {
        _rate = r;
        _engineLabel = label;
        _showEval = showEval;
        _showMoveBadges = showBadges;
      });
    }
  }

  @override
  void dispose() {
    VoiceCoach.clearListeners(owner: 'server_analysis');
    super.dispose();
  }

  String _buildCoachReport() {
    final w = widget.playersAnalysis.white;
    final b = widget.playersAnalysis.black;
    final whiteName = widget.pgnHeaders.get('White') ?? 'White';
    final blackName = widget.pgnHeaders.get('Black') ?? 'Black';
    final result = widget.pgnHeaders.get('Result') ?? '';
    final parts = <String>[
      'Game review complete. Result: $result.',
      if (w.accuracy != null && b.accuracy != null)
        '$whiteName scored ${w.accuracy} percent accuracy, and $blackName scored ${b.accuracy} percent accuracy.',
      '$whiteName had ${w.blunders} blunders, ${w.mistakes} mistakes, and ${w.inaccuracies} inaccuracies.',
      '$blackName had ${b.blunders} blunders, ${b.mistakes} mistakes, and ${b.inaccuracies} inaccuracies.',
    ];
    if (w.phases?.opening != null && b.phases?.opening != null) {
      parts.add(
        'Opening accuracy: $whiteName ${w.phases!.opening} percent versus $blackName ${b.phases!.opening} percent.',
      );
    }
    if (w.phases?.endgame != null && b.phases?.endgame != null) {
      parts.add(
        'Endgame accuracy: $whiteName ${w.phases!.endgame} percent versus $blackName ${b.phases!.endgame} percent.',
      );
    }
    if (w.blunders + b.blunders == 0) {
      parts.add('Very clean game with zero blunders from either side.');
    } else {
      parts.add('Save this game to your Blunder Notebook to sharpen tactical accuracy.');
    }
    return parts.join(' ');
  }

  Future<void> _toggleSpeak() async {
    if (_speaking) {
      await VoiceCoach.stop();
      if (mounted) setState(() => _speaking = false);
      return;
    }
    setState(() {
      _speaking = true;
      _error = '';
    });
    await VoiceCoach.speak(
      _buildCoachReport(),
      rate: _rate,
      pitch: VoiceCoach.defaultCoachPitch,
      coachId: VoiceCoach.defaultCoachId,
      force: true,
      interrupt: true,
    );
  }

  Future<void> _saveToNotebook() async {
    final w = widget.playersAnalysis.white;
    final b = widget.playersAnalysis.black;
    final whiteName = widget.pgnHeaders.get('White') ?? 'White';
    final blackName = widget.pgnHeaders.get('Black') ?? 'Black';
    final opening = widget.pgnHeaders.get('Opening') ?? 'Reviewed Game';
    await StudioStore.addBlunderNote(
      StudioStore.buildUnifiedBlunderNote(
        title: '$whiteName vs $blackName',
        opening: opening,
        summary:
            'White: ${w.blunders} blunders, ${w.mistakes} mistakes · Black: ${b.blunders} blunders, ${b.mistakes} mistakes',
      ),
    );
    if (mounted) {
      setState(() => _saved = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saved to Blunder Notebook')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final w = widget.playersAnalysis.white;
    final b = widget.playersAnalysis.black;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: theme.dividerColor.withValues(alpha: 0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.record_voice_over_outlined, size: 20, color: Color(0xFF3692E7)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'ChessMate Coach',
                            style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            _engineLabel,
                            style: TextStyle(fontSize: 11, color: theme.colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Voice Studio Settings',
                      icon: const Icon(Icons.tune_rounded, size: 20),
                      onPressed: () {
                        Navigator.of(context)
                            .push(VoiceCoachSettingsScreen.buildRoute())
                            .then((_) => _refreshVoiceMeta());
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  _buildCoachReport(),
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
                ),
                if (_error.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _error,
                      style: const TextStyle(fontSize: 11.5, color: Color(0xFFCA3431)),
                    ),
                  ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilledButton.icon(
                      onPressed: _toggleSpeak,
                      icon: Icon(_speaking ? Icons.stop_rounded : Icons.volume_up_rounded, size: 18),
                      label: Text(_speaking ? 'Stop Coach' : 'Listen to Coach'),
                    ),
                    DropdownButton<double>(
                      value: const [0.85, 1.0, 1.2, 1.4].contains(_rate) ? _rate : 1.0,
                      underline: const SizedBox.shrink(),
                      isDense: true,
                      items: const [
                        DropdownMenuItem(value: 0.85, child: Text('0.85x')),
                        DropdownMenuItem(value: 1.0, child: Text('1.0x')),
                        DropdownMenuItem(value: 1.2, child: Text('1.2x')),
                        DropdownMenuItem(value: 1.4, child: Text('1.4x')),
                      ],
                      onChanged: (v) async {
                        if (v == null) return;
                        setState(() => _rate = v);
                        await VoiceCoach.setRate(v);
                      },
                    ),
                    OutlinedButton.icon(
                      onPressed: _saved ? null : _saveToNotebook,
                      icon: Icon(_saved ? Icons.check : Icons.bookmark_add_outlined, size: 18),
                      label: Text(_saved ? 'Saved' : 'Save to Notebook'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).push(CoachModeScreen.buildRoute()),
                      icon: const Icon(Icons.psychology_alt_outlined, size: 18),
                      label: const Text('Coach Mode'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).push(GameImportRoadmapScreen.buildRoute()),
                      icon: const Icon(Icons.cloud_download_outlined, size: 18),
                      label: const Text('Game Review'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    FilterChip(
                      visualDensity: VisualDensity.compact,
                      label: const Text('Eval Bar (Review/Coach)', style: TextStyle(fontSize: 11.5)),
                      selected: _showEval,
                      onSelected: (v) async {
                        await StudioStore.setReviewShowEvalBar(v);
                        await StudioStore.setCoachShowEvalBar(v);
                        if (mounted) setState(() => _showEval = v);
                      },
                    ),
                    FilterChip(
                      visualDensity: VisualDensity.compact,
                      label: const Text('Badges (Review/Coach)', style: TextStyle(fontSize: 11.5)),
                      selected: _showMoveBadges,
                      onSelected: (v) async {
                        await StudioStore.setReviewShowMoveBadges(v);
                        await StudioStore.setCoachShowLiveReview(v);
                        if (mounted) setState(() => _showMoveBadges = v);
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: theme.dividerColor.withValues(alpha: 0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Move Classification Guide (12 Types)',
                        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => Navigator.of(context).push(ReviewSystemSupportScreen.buildRoute()),
                      child: const Text('Support', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: MoveClassification.values.map((c) {
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                      decoration: BoxDecoration(
                        color: c.color.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: c.color.withValues(alpha: 0.42)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FlatReviewBadge(kind: _badgeKindFor(c), size: 15),
                          const SizedBox(width: 5),
                          Text(
                            c.label,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: c.color,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                _ErrorRow('Inaccuracies (?!)', w.inaccuracies, b.inaccuracies, const Color(0xFFF7C045)),
                _ErrorRow('Mistakes (?)', w.mistakes, b.mistakes, const Color(0xFFE58F2A)),
                _ErrorRow('Blunders (??)', w.blunders, b.blunders, const Color(0xFFCA3431)),
                const SizedBox(height: 6),
                Text(
                  'Tap Game Review above for full 11/12-badge Stockfish analysis (Brilliant, Great, Tricky, Miss & phases).',
                  style: TextStyle(fontSize: 11, color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

ReviewBadgeKind _badgeKindFor(MoveClassification c) => switch (c) {
      MoveClassification.brilliant => ReviewBadgeKind.brilliant,
      MoveClassification.great => ReviewBadgeKind.great,
      MoveClassification.best => ReviewBadgeKind.best,
      MoveClassification.excellent => ReviewBadgeKind.excellent,
      MoveClassification.good => ReviewBadgeKind.good,
      MoveClassification.book => ReviewBadgeKind.book,
      MoveClassification.forced => ReviewBadgeKind.forced,
      MoveClassification.tricky => ReviewBadgeKind.tricky,
      MoveClassification.inaccuracy => ReviewBadgeKind.inaccuracy,
      MoveClassification.mistake => ReviewBadgeKind.mistake,
      MoveClassification.miss => ReviewBadgeKind.miss,
      MoveClassification.blunder => ReviewBadgeKind.blunder,
    };

class _ErrorRow extends StatelessWidget {
  const _ErrorRow(this.label, this.whiteCount, this.blackCount, this.color);

  final String label;
  final int whiteCount;
  final int blackCount;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 36,
            child: Text(
              '$whiteCount',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.bold, color: color),
            ),
          ),
          Expanded(
            child: Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
          ),
          SizedBox(
            width: 36,
            child: Text(
              '$blackCount',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.bold, color: color),
            ),
          ),
        ],
      ),
    );
  }
}
