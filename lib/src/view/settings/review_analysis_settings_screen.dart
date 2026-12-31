import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lichess_mobile/src/model/settings/board_preferences.dart';
import 'package:lichess_mobile/src/service/weights_service.dart';
import 'package:lichess_mobile/src/utils/navigation.dart';
import 'package:lichess_mobile/src/utils/studio_store.dart';
import 'package:lichess_mobile/src/utils/voice_coach.dart';
import 'package:lichess_mobile/src/view/drills/coach_personas.dart';
import 'package:lichess_mobile/src/view/more/all_in_one_tools_screen.dart';
import 'package:lichess_mobile/src/view/settings/board_choice_screen.dart';
import 'package:lichess_mobile/src/view/settings/board_style_sheet.dart';
import 'package:lichess_mobile/src/view/settings/engine_settings_screen.dart';
import 'package:lichess_mobile/src/view/settings/piece_set_screen.dart';
import 'package:lichess_mobile/src/view/settings/review_system_support_screen.dart';
import 'package:lichess_mobile/src/view/settings/sound_settings_screen.dart';
import 'package:lichess_mobile/src/widgets/list.dart';
import 'package:lichess_mobile/src/widgets/platform.dart';
import 'package:material_ui/material_ui.dart';

/// Unified, organized ChessMate settings for Game Review, Coach, Engine & Board Style.
/// Returns `true` when popped if the caller should re-analyze the game.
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
  String _coachId = 'tactical';
  String _engine = 'auto';
  String _depthMode = 'balanced';
  int _fixedDepth = 12;
  int _multiPv = 2;
  int _maxPlies = 0; // 0 = Full Game
  bool _strictChessCom = false;
  bool _showForcedBadge = false;
  bool _useBook = true;
  bool _useTablebase = true;
  bool _showEvalBar = true;
  bool _showEvalGraph = false;
  bool _showBadges = true;
  bool _showGreenArrow = true;
  bool _showThreatArrow = true;
  bool _feedbackSfx = true;
  int _autoDelayMs = 2200;
  bool _voiceEnabled = true;
  bool _speakOpponent = false;
  bool _coachOpeningGuide = true;
  bool _lowRamMode = false;
  bool _nnueInstalled = false;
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
    final maxPlies = await StudioStore.getReviewMaxPlies();
    final strictCc = await StudioStore.getReviewStrictChessCom();
    final showForced = await StudioStore.getReviewShowForcedBadge();
    final useBook = await StudioStore.getReviewUseBook();
    final useTb = await StudioStore.getReviewUseTablebase();
    final evalBar = await StudioStore.getReviewShowEvalBar();
    final evalGraph = await StudioStore.getReviewShowEvalGraph();
    final badges = await StudioStore.getReviewShowMoveBadges();
    final arrow = await StudioStore.getReviewShowGreenArrow();
    final threatArrow = await StudioStore.getReviewShowThreatArrow();
    final sfx = await StudioStore.getReviewFeedbackSfx();
    final autoMs = await StudioStore.getReviewAutoDelayMs();
    final voice = await VoiceCoach.isEnabled();
    final speakOpp = await StudioStore.getCoachSpeakOpponent();
    final openingGuide = await StudioStore.getCoachOpeningGuide();
    final lowRamMode = await StudioStore.getLowRamMode();
    bool nnueOk = false;
    try {
      nnueOk = await ref.read(stockfishNnueServiceProvider).checkNNUEFile();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _coachId = coachId;
      _engine = engine;
      _depthMode = depthMode;
      _fixedDepth = fixedDepth;
      _multiPv = multiPv;
      _maxPlies = maxPlies;
      _strictChessCom = strictCc;
      _showForcedBadge = showForced;
      _useBook = useBook;
      _useTablebase = useTb;
      _showEvalBar = evalBar;
      _showEvalGraph = evalGraph;
      _showBadges = badges;
      _showGreenArrow = arrow;
      _showThreatArrow = threatArrow;
      _feedbackSfx = sfx;
      _autoDelayMs = autoMs;
      _voiceEnabled = voice;
      _speakOpponent = speakOpp;
      _coachOpeningGuide = openingGuide;
      _lowRamMode = lowRamMode;
      _nnueInstalled = nnueOk;
    });
  }

  void _markChanged() {
    if (!_changed) _changed = true;
  }

  @override
  Widget build(BuildContext context) {
    final boardPrefs = ref.watch(boardPreferencesProvider);
    final activeTheme = boardPrefs.boardTheme;

    return PlatformScaffold(
      appBar: PlatformAppBar(
        title: const Text('Review, Coach & Board'),
        actions: [
          if (widget.fromReview)
            TextButton.icon(
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Apply'),
              onPressed: () => Navigator.of(context).pop(_changed),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          // 1. Coach Personality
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
                                  CoachAvatarWidget(persona: persona, size: 44),
                                  const SizedBox(height: 5),
                                  Text(
                                    persona.name.replaceFirst('Coach ', ''),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                                  ),
                                  Text(
                                    persona.role.split(' ').first,
                                    maxLines: 1,
                                    style: const TextStyle(fontSize: 10.5, color: Colors.grey),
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

          // 2. Board Color & Pieces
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
                    for (final theme in kQuickBoardThemes)
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () async {
                          await ref.read(boardPreferencesProvider.notifier).setBoardTheme(theme);
                        },
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 46,
                              height: 46,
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
                                fontSize: 10,
                                fontWeight: activeTheme == theme ? FontWeight.w800 : FontWeight.w500,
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
                title: const Text('All 26 Board Colors'),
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
              SwitchListTile(
                secondary: const Icon(Icons.dark_mode_outlined),
                title: const Text('Dim board in dark mode'),
                value: boardPrefs.dimInDarkMode,
                onChanged: (_) => ref.read(boardPreferencesProvider.notifier).toggleDimInDarkMode(),
              ),
            ],
          ),

          // 3. Engine, Depth & MultiPV
          ListSection(
            header: const Text('Engine & Accuracy'),
            hasLeading: false,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          _nnueInstalled ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                          size: 16,
                          color: _nnueInstalled ? const Color(0xFF81B64C) : const Color(0xFFE6A23C),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _nnueInstalled
                                ? 'Full Stockfish NNUE installed & ready'
                                : 'Full NNUE not downloaded yet (uses bundled Light engine)',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: _nnueInstalled ? const Color(0xFF81B64C) : const Color(0xFFE6A23C),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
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
                      'Analysis Speed & Target Depth',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _depthChip('fast', 'Fast (~260ms)'),
                        _depthChip('balanced', 'Balanced (~850ms)'),
                        _depthChip('deep', 'Deep (D16)'),
                        _depthChip('ultra', 'Ultra (D18)'),
                        _depthChip('depth', 'Fixed Depth'),
                      ],
                    ),
                    if (_depthMode == 'depth') ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          const Text('Target Depth', style: TextStyle(fontWeight: FontWeight.w600)),
                          const Spacer(),
                          Text(
                            'Depth $_fixedDepth',
                            style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF81B64C)),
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
                        setState(() => _multiPv = s.first);
                        await StudioStore.setReviewMultiPv(s.first);
                        _markChanged();
                      },
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Max Game Length',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(value: 0, label: Text('Full Game')),
                        ButtonSegment(value: 120, label: Text('120 plies')),
                        ButtonSegment(value: 90, label: Text('90 plies')),
                      ],
                      selected: {const [0, 120, 90].contains(_maxPlies) ? _maxPlies : 0},
                      onSelectionChanged: (s) async {
                        setState(() => _maxPlies = s.first);
                        await StudioStore.setReviewMaxPlies(s.first);
                        _markChanged();
                      },
                    ),
                  ],
                ),
              ),
              if (!_nnueInstalled || widget.fromReview)
                ListTile(
                  leading: const Icon(Icons.memory_outlined),
                  title: const Text('Download / Manage Full NNUE'),
                  onTap: () => Navigator.of(context)
                      .push(EngineSettingsScreen.buildRoute())
                      .then((_) => _load()),
                ),
            ],
          ),

          // 4. Classification & Analysis Rules
          ListSection(
            header: const Text('Classification & Online Tools'),
            hasLeading: true,
            children: [
              SwitchListTile(
                secondary: const Icon(Icons.verified_rounded),
                title: const Text('Hide Tricky (!?) Badge'),
                subtitle: const Text('Classic 11-badge mode (turn off to include Chess.com Tricky !? moves)'),
                value: _strictChessCom,
                onChanged: (v) async {
                  setState(() => _strictChessCom = v);
                  await StudioStore.setReviewStrictChessCom(v);
                  _markChanged();
                },
              ),
              SwitchListTile(
                secondary: const Icon(Icons.east_rounded),
                title: const Text('Show Forced (→) Badge'),
                subtitle: const Text('Off = Chess.com 11-badge mode (single legal moves count as Best)'),
                value: _showForcedBadge,
                onChanged: (v) async {
                  setState(() => _showForcedBadge = v);
                  await StudioStore.setReviewShowForcedBadge(v);
                  _markChanged();
                },
              ),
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
                secondary: const Icon(Icons.table_chart_outlined),
                title: const Text('7-Piece Syzygy Tablebase'),
                subtitle: const Text('Exact Win/Draw/Loss & DTM in endgames (skipped automatically offline)'),
                value: _useTablebase,
                onChanged: (v) async {
                  setState(() => _useTablebase = v);
                  await StudioStore.setReviewUseTablebase(v);
                  _markChanged();
                },
              ),
              ListTile(
                leading: const Icon(Icons.help_outline_rounded),
                title: const Text('Review System Support'),
                subtitle: const Text('Badge meanings, Expected Points rules & offline review guide'),
                onTap: () => Navigator.of(context).push(ReviewSystemSupportScreen.buildRoute()),
              ),
            ],
          ),

          // 5. Display, Arrows & Playback
          ListSection(
            header: const Text('Shared Review & Coach Display'),
            hasLeading: true,
            children: [
              SwitchListTile(
                secondary: const Icon(Icons.vertical_align_center_rounded),
                title: const Text('Show Evaluation Bar'),
                value: _showEvalBar,
                onChanged: (v) async {
                  setState(() => _showEvalBar = v);
                  await StudioStore.setReviewShowEvalBar(v);
                  await StudioStore.setCoachShowEvalBar(v);
                },
              ),
              SwitchListTile(
                secondary: const Icon(Icons.show_chart_rounded),
                title: const Text('Show Inline Eval Graph'),
                value: _showEvalGraph,
                onChanged: (v) async {
                  setState(() => _showEvalGraph = v);
                  await StudioStore.setReviewShowEvalGraph(v);
                },
              ),
              SwitchListTile(
                secondary: const Icon(Icons.verified_outlined),
                title: const Text('Show Move Badges'),
                value: _showBadges,
                onChanged: (v) async {
                  setState(() => _showBadges = v);
                  await StudioStore.setReviewShowMoveBadges(v);
                  await StudioStore.setCoachShowLiveReview(v);
                },
              ),
              SwitchListTile(
                secondary: const Icon(Icons.assistant_direction_rounded),
                title: const Text('Show Best Move Arrow (Green)'),
                value: _showGreenArrow,
                onChanged: (v) async {
                  setState(() => _showGreenArrow = v);
                  await StudioStore.setReviewShowGreenArrow(v);
                },
              ),
              SwitchListTile(
                secondary: const Icon(Icons.warning_amber_rounded),
                title: const Text('Show Threat Arrow (Red/Orange)'),
                value: _showThreatArrow,
                onChanged: (v) async {
                  setState(() => _showThreatArrow = v);
                  await StudioStore.setReviewShowThreatArrow(v);
                },
              ),
              SwitchListTile(
                secondary: const Icon(Icons.music_note_rounded),
                title: const Text('Feedback Sound Effects (Brilliant & Tricky)'),
                subtitle: const Text('Shared across Game Review & Coach Mode'),
                value: _feedbackSfx,
                onChanged: (v) async {
                  setState(() => _feedbackSfx = v);
                  await StudioStore.setReviewFeedbackSfx(v);
                },
              ),
              SwitchListTile(
                secondary: const Icon(Icons.volume_up_rounded),
                title: const Text('Auto-Speak Coach Explanations'),
                subtitle: const Text('Shared across Game Review & Coach Mode'),
                value: _voiceEnabled,
                onChanged: (v) async {
                  setState(() => _voiceEnabled = v);
                  await VoiceCoach.setEnabled(v);
                  await StudioStore.setCoachAutoVoice(v);
                  if (!v) VoiceCoach.stop();
                },
              ),
              SwitchListTile(
                secondary: const Icon(Icons.forum_outlined),
                title: const Text('Speak Opponent Moves (Coach)'),
                subtitle: const Text('Off by default so Coach focuses on your moves'),
                value: _speakOpponent,
                onChanged: (v) async {
                  setState(() => _speakOpponent = v);
                  await StudioStore.setCoachSpeakOpponent(v);
                },
              ),
              SwitchListTile(
                secondary: const Icon(Icons.explore_outlined),
                title: const Text('Opening Guide (Coach)'),
                subtitle: const Text('Show opening ideas & book guidance during Coach play'),
                value: _coachOpeningGuide,
                onChanged: (v) async {
                  setState(() => _coachOpeningGuide = v);
                  await StudioStore.setCoachOpeningGuide(v);
                },
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Auto-Play Speed',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(value: 3200, label: Text('Slow')),
                        ButtonSegment(value: 2200, label: Text('Normal')),
                        ButtonSegment(value: 1300, label: Text('Fast')),
                      ],
                      selected: {const [3200, 2200, 1300].contains(_autoDelayMs) ? _autoDelayMs : 2200},
                      onSelectionChanged: (s) async {
                        setState(() => _autoDelayMs = s.first);
                        await StudioStore.setReviewAutoDelayMs(s.first);
                      },
                    ),
                  ],
                ),
              ),
              SwitchListTile(
                secondary: const Icon(Icons.speed_rounded),
                title: const Text('Low-RAM / Smooth Board Mode'),
                subtitle: const Text('Limits Stockfish to 2 threads & reduces badge glow animations'),
                value: _lowRamMode,
                onChanged: (v) async {
                  setState(() => _lowRamMode = v);
                  await StudioStore.setLowRamMode(v);
                  _markChanged();
                },
              ),
              ListTile(
                leading: const Icon(Icons.volume_up_rounded, color: Color(0xFF1BACA6)),
                title: const Text('Preview Coach Vishy Voice'),
                subtitle: const Text('Default voice across Review, Coach, Drills & Openings'),
                onTap: VoiceCoach.previewVishy,
              ),
              ListTile(
                leading: const Icon(Icons.record_voice_over_outlined),
                title: const Text('Voice Coach Studio'),
                subtitle: const Text('Advanced voice options, speed & pitch'),
                onTap: () => Navigator.of(context).push(VoiceCoachSettingsScreen.buildRoute()),
              ),
              if (widget.fromReview)
                ListTile(
                  leading: const Icon(Icons.volume_up_outlined),
                  title: const Text('Sound Theme & Volume'),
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
