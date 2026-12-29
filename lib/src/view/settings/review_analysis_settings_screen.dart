import 'package:lichess_mobile/src/utils/navigation.dart';
import 'package:lichess_mobile/src/utils/studio_store.dart';
import 'package:lichess_mobile/src/utils/voice_coach.dart';
import 'package:lichess_mobile/src/view/more/all_in_one_tools_screen.dart';
import 'package:lichess_mobile/src/view/settings/engine_settings_screen.dart';
import 'package:lichess_mobile/src/view/settings/piece_set_screen.dart';
import 'package:lichess_mobile/src/view/settings/sound_settings_screen.dart';
import 'package:lichess_mobile/src/widgets/list.dart';
import 'package:lichess_mobile/src/widgets/platform.dart';
import 'package:material_ui/material_ui.dart';

/// Unified ChessMate Review, Engine, Depth, Lines & Coach Settings Screen.
/// Returns `true` when popped if the caller wants to know whether review settings changed.
class ReviewAnalysisSettingsScreen extends StatefulWidget {
  const ReviewAnalysisSettingsScreen({this.fromReview = false, super.key});

  final bool fromReview;

  static Route<bool> buildRoute({bool fromReview = false}) {
    return buildScreenRoute<bool>(
      screen: ReviewAnalysisSettingsScreen(fromReview: fromReview),
    );
  }

  @override
  State<ReviewAnalysisSettingsScreen> createState() => _ReviewAnalysisSettingsScreenState();
}

class _ReviewAnalysisSettingsScreenState extends State<ReviewAnalysisSettingsScreen> {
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
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {},
      child: PlatformScaffold(
        appBar: PlatformAppBar(
          title: const Text('Review & Analysis Settings'),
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
              header: const Text('Game Review Engine'),
              hasLeading: false,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Choose which engine reviews your games',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _engineChip('auto', 'Auto (Best NNUE)'),
                          _engineChip('sf_latest', 'Stockfish Latest'),
                          _engineChip('sf_light', 'Stockfish Light'),
                          _engineChip('fast_local', 'Fast Offline'),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Auto uses Stockfish Latest NNUE if downloaded, otherwise bundled offline Stockfish Light.',
                        style: TextStyle(fontSize: 11.5, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            ListSection(
              header: const Text('Search Depth & Speed'),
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
                          _depthChip('fast', 'Fast (~60ms)'),
                          _depthChip('balanced', 'Balanced (~140ms)'),
                          _depthChip('deep', 'Deep (~300ms)'),
                          _depthChip('ultra', 'Ultra (~550ms)'),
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
                    ],
                  ),
                ),
              ],
            ),
            ListSection(
              header: const Text('Engine Lines (MultiPV)'),
              hasLeading: false,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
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
                      const Text(
                        '2+ lines enable Great Move / Only Move detection and blue alternative arrows.',
                        style: TextStyle(fontSize: 11.5, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            ListSection(
              header: const Text('Review Display & Book'),
              hasLeading: true,
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.menu_book_rounded),
                  title: const Text('Use Opening Book'),
                  subtitle: const Text('Classify sequential opening theory moves as Book'),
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
              ],
            ),
            ListSection(
              header: const Text('Connected Lichess & Audio Settings'),
              hasLeading: true,
              children: [
                ListTile(
                  leading: const Icon(Icons.memory_outlined),
                  title: const Text('Lichess Engine & NNUE Downloads'),
                  onTap: () => Navigator.of(context).push(EngineSettingsScreen.buildRoute()),
                ),
                ListTile(
                  leading: const Icon(Icons.record_voice_over_outlined),
                  title: const Text('Voice Coach Studio Settings'),
                  onTap: () => Navigator.of(context).push(VoiceCoachSettingsScreen.buildRoute()),
                ),
                ListTile(
                  leading: const Icon(Icons.palette_outlined),
                  title: const Text('Board & Piece Style'),
                  onTap: () => Navigator.of(context).push(PieceSetScreen.buildRoute()),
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
