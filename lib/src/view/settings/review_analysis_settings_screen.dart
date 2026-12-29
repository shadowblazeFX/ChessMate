import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lichess_mobile/src/model/settings/board_preferences.dart';
import 'package:lichess_mobile/src/utils/navigation.dart';
import 'package:lichess_mobile/src/utils/studio_store.dart';
import 'package:lichess_mobile/src/utils/voice_coach.dart';
import 'package:lichess_mobile/src/view/drills/coach_personas.dart';
import 'package:lichess_mobile/src/view/more/all_in_one_tools_screen.dart';
import 'package:lichess_mobile/src/view/settings/board_choice_screen.dart';
import 'package:lichess_mobile/src/view/settings/engine_settings_screen.dart';
import 'package:lichess_mobile/src/view/settings/piece_set_screen.dart';
import 'package:lichess_mobile/src/view/settings/sound_settings_screen.dart';
import 'package:lichess_mobile/src/widgets/list.dart';
import 'package:lichess_mobile/src/widgets/platform.dart';
import 'package:material_ui/material_ui.dart';

/// Unified ChessMate Settings: Coach Personality, Board Color & Pieces,
/// Stockfish Review Engine, Speed/Depth, MultiPV Lines, Display & Audio.
/// Returns `true` when popped if the caller wants to re-analyze.
class ReviewAnalysisSettingsScreen extends ConsumerStatefulWidget {
  const ReviewAnalysisSettingsScreen({this.fromReview = false, super.key});

  final bool fromReview;

  static Route<bool> buildRoute({bool fromReview = false}) {
    return buildScreenRoute<bool>(
      screen: ReviewAnalysisSettingsScreen(fromReview: fromReview),
    );
  }

  @override
  ConsumerState<ReviewAnalysisSettingsScreen> createState() =>
      _ReviewAnalysisSettingsScreenState();
}

class _ReviewAnalysisSettingsScreenState
    extends ConsumerState<ReviewAnalysisSettingsScreen> {
  static const List<BoardTheme> _kBoardPresets = [
    BoardTheme.green,
    BoardTheme.brown,
    BoardTheme.blue,
    BoardTheme.grey,
    BoardTheme.olive,
    BoardTheme.purple,
    BoardTheme.wood,
    BoardTheme.maple,
  ];

  String _coachId = 'tactical';
  String _engine = 'auto';
  String _depthMode = 'balanced';
  int _fixedDepth = 12;
  int _multiPv = 2;
  bool _useBook = true;
  bool _showEvalBar = true;
  bool _showBadges = true;
  bool _showGreenArrow = true;
  bool _voiceEnabled = true;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final coachId = await StudioStore.getCoachStyle();
    final engine = await StudioStore.getReviewEngine();
    final depthMode = await StudioStore.getReviewDepthMode();
    final fixedDepth = await StudioStore.getReviewFixedDepth();
    final multiPv = await StudioStore.getReviewMultiPv();
    final useBook = await StudioStore.getReviewUseBook();
    final evalBar = await StudioStore.getReviewShowEvalBar();
    final badges = await StudioStore.getReviewShowMoveBadges();
    final arrow = await StudioStore.getReviewShowGreenArrow();
    final voice = await VoiceCoach.isEnabled();
    if (!mounted) return;
    setState(() {
      _coachId = coachId;
      _engine = engine;
      _depthMode = depthMode;
      _fixedDepth = fixedDepth;
      _multiPv = multiPv;
      _useBook = useBook;
      _showEvalBar = evalBar;
      _showBadges = badges;
      _showGreenArrow = arrow;
      _voiceEnabled = voice;
    });
  }

  void _markChanged() {
    if (!_changed) _changed = true;
  }

  @override
  Widget build(BuildContext context) {
    final boardPrefs = ref.watch(boardPreferencesProvider);
    final activeTheme = boardPrefs.boardTheme;

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {},
      child: PlatformScaffold(
        appBar: PlatformAppBar(
          title: const Text('Review, Coach & Board'),
          actions: [
            if (widget.fromReview)
              TextButton.icon(
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Apply'),
                onPressed: () => Navigator.of(context).pop(_changed || true),
              ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            ListSection(
              header: const Text('Coach Personality'),
              hasLeading: false,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  child: Row(
                    children: [
                      for (final persona in kCoachPersonalities)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () async {
                                setState(() => _coachId = persona.id);
                                await StudioStore.setCoachStyle(persona.id);
                                _markChanged();
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                                decoration: BoxDecoration(
                                  color: _coachId == persona.id
                                      ? persona.accentColor.withValues(alpha: 0.16)
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: _coachId == persona.id
                                        ? persona.accentColor
                                        : Colors.grey.withValues(alpha: 0.25),
                                    width: _coachId == persona.id ? 2 : 1,
                                  ),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    CoachAvatarWidget(persona: persona, size: 46),
                                    const SizedBox(height: 5),
                                    Text(
                                      persona.name.replaceFirst('Coach ', ''),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      persona.role.split(' ').first,
                                      maxLines: 1,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        color: Colors.grey,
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
              ],
            ),
            ListSection(
              header: const Text('Board Color & Pieces'),
              hasLeading: false,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final theme in _kBoardPresets)
                        InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () async {
                            await ref
                                .read(boardPreferencesProvider.notifier)
                                .setBoardTheme(theme);
                          },
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 48,
                                height: 48,
                                clipBehavior: Clip.antiAlias,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(9),
                                  border: Border.all(
                                    color: activeTheme == theme
                                        ? const Color(0xFF81B64C)
                                        : Colors.grey.withValues(alpha: 0.35),
                                    width: activeTheme == theme ? 2.6 : 1,
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Expanded(
                                      child: Row(
                                        children: [
                                          Expanded(child: Container(color: theme.colors.lightSquare)),
                                          Expanded(child: Container(color: theme.colors.darkSquare)),
                                        ],
                                      ),
                                    ),
                                    Expanded(
                                      child: Row(
                                        children: [
                                          Expanded(child: Container(color: theme.colors.darkSquare)),
                                          Expanded(child: Container(color: theme.colors.lightSquare)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                theme.label,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: activeTheme == theme
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.grid_view_rounded),
                  title: const Text('All Board Themes'),
                  trailing: Text(
                    activeTheme.label,
                    style: const TextStyle(fontSize: 12.5, color: Colors.grey),
                  ),
                  onTap: () => Navigator.of(context).push(BoardChoiceScreen.buildRoute()),
                ),
                ListTile(
                  leading: const Icon(Icons.extension_outlined),
                  title: const Text('Piece Style'),
                  trailing: Text(
                    boardPrefs.pieceSet.label,
                    style: const TextStyle(fontSize: 12.5, color: Colors.grey),
                  ),
                  onTap: () => Navigator.of(context).push(PieceSetScreen.buildRoute()),
                ),
              ],
            ),
            ListSection(
              header: const Text('Stockfish Review Engine & Depth'),
              hasLeading: false,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _engineChip('auto', 'Auto (Best)'),
                          _engineChip('sf_latest', 'Stockfish Latest'),
                          _engineChip('sf_light', 'Stockfish Light'),
                          _engineChip('fast_local', 'Fast Local'),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Analysis Speed & Accuracy',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _depthChip('fast', 'Fast (~260ms)'),
                          _depthChip('balanced', 'Balanced (~550ms)'),
                          _depthChip('deep', 'Deep (Depth 16)'),
                          _depthChip('ultra', 'Ultra (Depth 18)'),
                          _depthChip('depth', 'Fixed Depth'),
                        ],
                      ),
                      if (_depthMode == 'depth') ...[
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            const Text('Target Depth', style: TextStyle(fontWeight: FontWeight.w600)),
                            const Spacer(),
                            Text(
                              'Depth $_fixedDepth',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF81B64C),
                              ),
                            ),
                          ],
                        ),
                        Slider(
                          value: _fixedDepth.toDouble(),
                          min: 8,
                          max: 18,
                          divisions: 10,
                          label: 'Depth $_fixedDepth',
                          onChanged: (v) async {
                            final d = v.round();
                            setState(() => _fixedDepth = d);
                            await StudioStore.setReviewFixedDepth(d);
                            _markChanged();
                          },
                        ),
                      ],
                      const SizedBox(height: 12),
                      const Text(
                        'Candidate Lines (MultiPV)',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      SegmentedButton<int>(
                        segments: const [
                          ButtonSegment(value: 1, label: Text('1 Line')),
                          ButtonSegment(value: 2, label: Text('2 Lines')),
                          ButtonSegment(value: 3, label: Text('3 Lines')),
                        ],
                        selected: {_multiPv},
                        onSelectionChanged: (s) async {
                          final v = s.first;
                          setState(() => _multiPv = v);
                          await StudioStore.setReviewMultiPv(v);
                          _markChanged();
                        },
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _multiPv == 1
                            ? 'Brilliant & Great need 2+ lines — Game Review automatically upgrades key moves to 2 lines so nothing is missed.'
                            : '2+ lines power Chess.com-style Brilliant / Great Move accuracy and comparison arrows.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: _multiPv == 1 ? const Color(0xFFE6A23C) : Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            ListSection(
              header: const Text('Review Display & Audio'),
              hasLeading: true,
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.menu_book_rounded),
                  title: const Text('Use Opening Book'),
                  value: _useBook,
                  onChanged: (v) async {
                    setState(() => _useBook = v);
                    await StudioStore.setReviewUseBook(v);
                    _markChanged();
                  },
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.vertical_align_center_rounded),
                  title: const Text('Show Evaluation Bar'),
                  value: _showEvalBar,
                  onChanged: (v) async {
                    setState(() => _showEvalBar = v);
                    await StudioStore.setReviewShowEvalBar(v);
                    _markChanged();
                  },
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.verified_outlined),
                  title: const Text('Show Move Badges'),
                  value: _showBadges,
                  onChanged: (v) async {
                    setState(() => _showBadges = v);
                    await StudioStore.setReviewShowMoveBadges(v);
                    _markChanged();
                  },
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.assistant_direction_rounded),
                  title: const Text('Show Best Move Arrow'),
                  value: _showGreenArrow,
                  onChanged: (v) async {
                    setState(() => _showGreenArrow = v);
                    await StudioStore.setReviewShowGreenArrow(v);
                    _markChanged();
                  },
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.volume_up_rounded),
                  title: const Text('Auto-Speak Coach Explanations'),
                  value: _voiceEnabled,
                  onChanged: (v) async {
                    setState(() => _voiceEnabled = v);
                    await VoiceCoach.setEnabled(v);
                    _markChanged();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.record_voice_over_outlined),
                  title: const Text('Voice Coach Studio'),
                  onTap: () => Navigator.of(context).push(VoiceCoachSettingsScreen.buildRoute()),
                ),
                ListTile(
                  leading: const Icon(Icons.memory_outlined),
                  title: const Text('Download Latest NNUE Engine'),
                  onTap: () => Navigator.of(context).push(EngineSettingsScreen.buildRoute()),
                ),
                ListTile(
                  leading: const Icon(Icons.music_note_outlined),
                  title: const Text('Sound & Move Volume'),
                  onTap: () => Navigator.of(context).push(SoundSettingsScreen.buildRoute()),
                ),
              ],
            ),
            if (widget.fromReview)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF81B64C),
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Re-Analyze Game Now', style: TextStyle(fontWeight: FontWeight.w800)),
                  onPressed: () => Navigator.of(context).pop(true),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _engineChip(String value, String label) {
    return ChoiceChip(
      label: Text(label),
      selected: _engine == value,
      selectedColor: const Color(0xFF81B64C).withValues(alpha: 0.35),
      onSelected: (_) async {
        setState(() => _engine = value);
        await StudioStore.setReviewEngine(value);
        _markChanged();
      },
    );
  }

  Widget _depthChip(String value, String label) {
    return ChoiceChip(
      label: Text(label),
      selected: _depthMode == value,
      selectedColor: const Color(0xFF81B64C).withValues(alpha: 0.35),
      onSelected: (_) async {
        setState(() => _depthMode = value);
        await StudioStore.setReviewDepthMode(value);
        _markChanged();
      },
    );
  }
}
