import 'package:dartchess/dartchess.dart';
import 'package:lichess_mobile/src/model/analysis/analysis_controller.dart';
import 'package:lichess_mobile/src/model/common/chess.dart';
import 'package:lichess_mobile/src/model/common/id.dart';
import 'package:lichess_mobile/src/utils/navigation.dart';
import 'package:lichess_mobile/src/utils/studio_store.dart';
import 'package:lichess_mobile/src/utils/voice_coach.dart';
import 'package:lichess_mobile/src/view/board_editor/board_editor_screen.dart';
import 'package:lichess_mobile/src/view/coordinate_training/coordinate_training_screen.dart';
import 'package:lichess_mobile/src/view/drills/coach_mode_screen.dart';
import 'package:lichess_mobile/src/view/drills/coach_personas.dart';
import 'package:lichess_mobile/src/view/drills/drills_data.dart';
import 'package:lichess_mobile/src/view/drills/drills_hub_screen.dart';
import 'package:lichess_mobile/src/view/drills/game_import_roadmap_screen.dart';
import 'package:lichess_mobile/src/view/drills/opening_roadmap_screen.dart';
import 'package:lichess_mobile/src/view/explorer/opening_explorer_screen.dart';
import 'package:lichess_mobile/src/view/practice/practice_screen.dart';
import 'package:lichess_mobile/src/view/settings/board_style_sheet.dart';
import 'package:lichess_mobile/src/view/watch/in_app_webview_screen.dart';
import 'package:lichess_mobile/src/view/watch/video_library_screen.dart';
import 'package:lichess_mobile/src/widgets/platform.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

class _StudioItem {
  const _StudioItem(this.icon, this.title, this.subtitle, this.onTap);
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
}

class _StudioSection {
  const _StudioSection(this.title, this.accent, this.items);
  final String title;
  final Color accent;
  final List<_StudioItem> items;
}

/// Organized ChessMate Studio — 100% IN-APP!
/// Grouped into 5 clean sections without touching the official Learn tab.
class AllInOneStudioScreen extends StatelessWidget {
  const AllInOneStudioScreen({super.key});

  static Route<dynamic> buildRoute() {
    return buildScreenRoute(screen: const AllInOneStudioScreen());
  }

  @override
  Widget build(BuildContext context) {
    final sections = <_StudioSection>[
      _StudioSection(
        'Coaching & Review',
        const Color(0xFF3692E7),
        [
          _StudioItem(
            Icons.psychology_alt_outlined,
            'Coach Mode',
            'Live hints, blunder warnings, take-backs & voice coach',
            () => Navigator.of(context).push(CoachModeScreen.buildRoute()),
          ),
          _StudioItem(
            Icons.record_voice_over_outlined,
            'Voice Coach Studio (4 TTS Voices)',
            '4 instant Male & Female coach voices (no cloud lag)',
            () => Navigator.of(context).push(VoiceCoachSettingsScreen.buildRoute()),
          ),
          _StudioItem(
            Icons.bookmark_outlined,
            'Blunder Notebook',
            'Saved game reviews & retry queue',
            () => Navigator.of(context).push(buildScreenRoute(screen: const _BlunderNotebookScreen())),
          ),
        ],
      ),
      _StudioSection(
        'Openings & Roadmap',
        const Color(0xFF629924),
        [
          _StudioItem(
            Icons.menu_book_outlined,
            'Opening Chapters & Connected Drills',
            '5 chapters, mastery bars, Learn → Drill → Coach inside every line',
            () => Navigator.of(context).push(OpeningRoadmapScreen.buildRoute(initialTab: 0)),
          ),
          _StudioItem(
            Icons.account_tree_outlined,
            'Live Move Tree (Green Arrow)',
            'Build lines on the board with green arrow hints & instant drills',
            () => Navigator.of(context).push(OpeningRoadmapScreen.buildRoute(initialTab: 1)),
          ),
          _StudioItem(
            Icons.cloud_download_outlined,
            'Game Review (Brilliant & Tricky)',
            'Analyze any game with accuracy, rating & coach feedback',
            () => Navigator.of(context).push(GameImportRoadmapScreen.buildRoute()),
          ),
          _StudioItem(
            Icons.style_outlined,
            'All ECO Openings & My Drill Deck',
            '3,600+ verified lines offline + saved drills from games & tree',
            () => Navigator.of(context).push(OpeningRoadmapScreen.buildRoute(initialTab: 2)),
          ),
          _StudioItem(
            Icons.library_books_outlined,
            'Repertoire Builder & PGN Export',
            'Save lines, starter templates & share PGN',
            () => Navigator.of(context).push(buildScreenRoute(screen: const _RepertoireScreen())),
          ),
          _StudioItem(
            Icons.explore_outlined,
            'Opening Explorer',
            'Master & live server opening database',
            () => Navigator.of(context).push(
              OpeningExplorerScreen.buildRoute(
                const AnalysisOptions.pgn(
                  id: StringId('standalone_opening_explorer'),
                  orientation: Side.white,
                  pgn: '',
                  isComputerAnalysisAllowed: false,
                  variant: Variant.standard,
                ),
              ),
            ),
          ),
        ],
      ),
      _StudioSection(
        'Drills & Practice',
        const Color(0xFFE58F2A),
        [
          _StudioItem(
            Icons.track_changes_outlined,
            'Drills Hub (Openings, Middlegame & Mates)',
            'Interactive board with hints & instant feedback',
            () => Navigator.of(context).push(DrillsHubScreen.buildRoute(initialCategory: DrillCategory.opening)),
          ),
          _StudioItem(
            Icons.bolt_outlined,
            'Daily Warmup Queue',
            'Mixed opening, middlegame & endgame set',
            () => Navigator.of(context).push(DrillsHubScreen.buildRoute(initialCategory: DrillCategory.middlegame)),
          ),
          _StudioItem(
            Icons.school_outlined,
            'Endgame Practice',
            'Interactive checkmates & rook endings',
            () => Navigator.of(context).push(PracticeScreen.buildRoute()),
          ),
          _StudioItem(
            Icons.grid_on_outlined,
            'Coordinate Trainer',
            'Fast board vision & coordinate drill',
            () => Navigator.of(context).push(CoordinateTrainingScreen.buildRoute()),
          ),
          _StudioItem(
            Icons.auto_stories_outlined,
            'Endgame Rulebook',
            'Lucena, Philidor, Opposition & square rule',
            () => Navigator.of(context).push(buildScreenRoute(screen: const _EndgameGuideScreen())),
          ),
          _StudioItem(
            Icons.checklist_outlined,
            'Tactical Pattern Checklist',
            'Track fork, pin, skewer & mate mastery',
            () => Navigator.of(context).push(buildScreenRoute(screen: const _PatternChecklistScreen())),
          ),
        ],
      ),
      _StudioSection(
        'Video & Media',
        const Color(0xFF8E44AD),
        [
          _StudioItem(
            Icons.video_library_outlined,
            'Video Library (32+ Lessons)',
            'Openings, tactics, endgames & speedruns — all in-app',
            () => Navigator.of(context).push(VideoLibraryScreen.buildRoute()),
          ),
          _StudioItem(
            Icons.public_outlined,
            'Chess Videos (Live Feed)',
            'Curated live video feed inside ChessMate',
            () => Navigator.of(context).push(
              InAppWebViewScreen.buildRoute(
                title: 'Chess Videos',
                url: 'https://lichess.org/video',
              ),
            ),
          ),
        ],
      ),
      _StudioSection(
        'Board & Style',
        const Color(0xFF16A085),
        [
          _StudioItem(
            Icons.edit_note_outlined,
            'Board Editor',
            'Set up custom FEN positions inside the app',
            () => Navigator.of(context).push(
              BoardEditorScreen.buildRoute((
                initialVariant: Variant.standard,
                initialFen: null,
                initialOrientation: null,
              )),
            ),
          ),
          _StudioItem(
            Icons.extension_outlined,
            'Piece Set & Board Style',
            'Choose cburnett, merida, alpha & board theme',
            () => showBoardStyleQuickSheet(context),
          ),
        ],
      ),
    ];

    return PlatformScaffold(
      appBar: PlatformAppBar(title: const Text('ChessMate Studio')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
        children: [
          for (final section in sections) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
              child: Row(
                children: [
                  Container(
                    width: 4,
                    height: 16,
                    decoration: BoxDecoration(
                      color: section.accent,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    section.title,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            for (final item in section.items)
              Card(
                margin: const EdgeInsets.only(bottom: 7),
                child: ListTile(
                  leading: Icon(item.icon, color: section.accent),
                  title: Text(item.title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  subtitle: Text(item.subtitle, style: const TextStyle(fontSize: 12)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: item.onTap,
                ),
              ),
            const SizedBox(height: 4),
          ],
        ],
      ),
    );
  }
}

class _BlunderNotebookScreen extends StatefulWidget {
  const _BlunderNotebookScreen();

  @override
  State<_BlunderNotebookScreen> createState() => _BlunderNotebookScreenState();
}

class _BlunderNotebookScreenState extends State<_BlunderNotebookScreen> {
  List<Map<String, dynamic>> _notes = const [];

  @override
  void initState() {
    super.initState();
    StudioStore.getBlunderNotes().then((list) {
      if (mounted) setState(() => _notes = list);
    });
  }

  @override
  Widget build(BuildContext context) {
    return PlatformScaffold(
      appBar: PlatformAppBar(title: const Text('Blunder Notebook')),
      body: _notes.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('No saved reviews yet. Tap "Save to Notebook" inside any analyzed game review.'),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _notes.length,
              itemBuilder: (context, idx) {
                final n = _notes[idx];
                final solved = n['solved'] == true;
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: IconButton(
                      icon: Icon(
                        solved ? Icons.check_circle : Icons.radio_button_unchecked,
                        color: solved ? const Color(0xFF629924) : null,
                      ),
                      onPressed: () async {
                        final copy = List<Map<String, dynamic>>.from(_notes);
                        copy[idx] = {...n, 'solved': !solved};
                        await StudioStore.saveBlunderNotes(copy);
                        if (mounted) setState(() => _notes = copy);
                      },
                    ),
                    title: Text(n['title'] as String? ?? 'Saved Game'),
                    subtitle: Text('${n['opening'] ?? ''}\n${n['summary'] ?? ''}'),
                    isThreeLine: true,
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        final copy = List<Map<String, dynamic>>.from(_notes)..removeAt(idx);
                        await StudioStore.saveBlunderNotes(copy);
                        if (mounted) setState(() => _notes = copy);
                      },
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _RepertoireScreen extends StatefulWidget {
  const _RepertoireScreen();

  @override
  State<_RepertoireScreen> createState() => _RepertoireScreenState();
}

class _RepertoireScreenState extends State<_RepertoireScreen> {
  final _nameCtrl = TextEditingController();
  final _pgnCtrl = TextEditingController();
  List<Map<String, dynamic>> _lines = const [];

  @override
  void initState() {
    super.initState();
    StudioStore.getRepertoireLines().then((list) async {
      if (list.isEmpty) {
        final starters = <Map<String, dynamic>>[
          {
            'name': 'Italian Game — Giuoco Piano',
            'pgn': '1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5 4. c3 Nf6 5. d3',
          },
          {
            'name': 'London System Setup',
            'pgn': '1. d4 d5 2. Bf4 Nf6 3. Nf3 e6 4. e3 c5 5. c3',
          },
          {
            'name': 'Caro-Kann Classical',
            'pgn': '1. e4 c6 2. d4 d5 3. Nc3 dxe4 4. Nxe4 Bf5',
          },
        ];
        await StudioStore.saveRepertoireLines(starters);
        if (mounted) setState(() => _lines = starters);
      } else {
        if (mounted) setState(() => _lines = list);
      }
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _pgnCtrl.dispose();
    super.dispose();
  }

  Future<void> _addLine() async {
    final name = _nameCtrl.text.trim();
    final pgn = _pgnCtrl.text.trim();
    if (name.isEmpty || pgn.isEmpty) return;
    final next = <Map<String, dynamic>>[
      {'name': name, 'pgn': pgn},
      ..._lines,
    ];
    await StudioStore.saveRepertoireLines(next);
    _nameCtrl.clear();
    _pgnCtrl.clear();
    if (mounted) setState(() => _lines = next);
  }

  @override
  Widget build(BuildContext context) {
    return PlatformScaffold(
      appBar: PlatformAppBar(title: const Text('Repertoire Builder')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(
              labelText: 'Line name (e.g., Sicilian Najdorf)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _pgnCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Moves / PGN (e.g., 1. e4 c5 2. Nf3 d6 3. d4 cxd4)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            icon: const Icon(Icons.save_outlined),
            label: const Text('Save Line'),
            onPressed: _addLine,
          ),
          const SizedBox(height: 16),
          ..._lines.asMap().entries.map((entry) {
            final idx = entry.key;
            final l = entry.value;
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                title: Text(l['name'] as String? ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(l['pgn'] as String? ?? ''),
                trailing: Wrap(
                  spacing: 2,
                  children: [
                    IconButton(
                      tooltip: 'Open in Explorer',
                      icon: const Icon(Icons.menu_book_outlined),
                      onPressed: () {
                        Navigator.of(context).push(
                          OpeningExplorerScreen.buildRoute(
                            AnalysisOptions.pgn(
                              id: StringId('rep_$idx'),
                              orientation: Side.white,
                              pgn: l['pgn'] as String? ?? '',
                              isComputerAnalysisAllowed: false,
                              variant: Variant.standard,
                            ),
                          ),
                        );
                      },
                    ),
                    IconButton(
                      tooltip: 'Share PGN',
                      icon: const Icon(Icons.share_outlined),
                      onPressed: () => SharePlus.instance.share(
                        ShareParams(text: '${l['name']}\n${l['pgn']}'),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        final next = List<Map<String, dynamic>>.from(_lines)..removeAt(idx);
                        await StudioStore.saveRepertoireLines(next);
                        if (mounted) setState(() => _lines = next);
                      },
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _EndgameGuideScreen extends StatelessWidget {
  const _EndgameGuideScreen();

  @override
  Widget build(BuildContext context) {
    final guides = <(String, String, String?)>[
      (
        'Lucena Position (Bridge)',
        'Cut off the enemy king, lift your rook to the 4th rank, then step out and block vertical checks.',
        'eg-lucena',
      ),
      (
        'Philidor Defense (Draw)',
        'Hold your rook on the 3rd/6th rank until the pawn pushes forward, then check endlessly from behind.',
        'eg-philidor',
      ),
      (
        'Direct Opposition',
        'When kings face each other with one square between, the side NOT to move holds the opposition.',
        'eg-opposition',
      ),
      (
        'King & Rook Box Mate',
        'Shrink the enemy king into an ever-smaller rectangle before snapping checkmate in opposition.',
        'eg-kr-mate',
      ),
      (
        'Arabian Checkmate',
        'Knight protects the rook on the corner rank while controlling the escape square diagonally.',
        'eg-arabian',
      ),
      (
        'Ladder (Two Rooks) Mate',
        'Alternate checks on adjacent ranks/files while keeping both rooks safe from the opposing king.',
        'eg-ladder',
      ),
    ];

    return PlatformScaffold(
      appBar: PlatformAppBar(title: const Text('Endgame Rulebook')),
      body: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: guides.length,
        itemBuilder: (context, idx) {
          final (title, rule, drillId) = guides[idx];
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(rule),
              trailing: drillId != null ? const Icon(Icons.play_arrow_rounded, color: Color(0xFF3692E7)) : null,
              onTap: drillId != null
                  ? () => Navigator.of(context).push(
                        DrillsHubScreen.buildRoute(
                          initialCategory: DrillCategory.endgame,
                          initialDrillId: drillId,
                        ),
                      )
                  : null,
            ),
          );
        },
      ),
    );
  }
}

class _PatternChecklistScreen extends StatefulWidget {
  const _PatternChecklistScreen();

  @override
  State<_PatternChecklistScreen> createState() => _PatternChecklistScreenState();
}

class _PatternChecklistScreenState extends State<_PatternChecklistScreen> {
  static const _patterns = [
    'Knight Fork',
    'Absolute Pin',
    'Skewer',
    'Discovered Check',
    'Back-Rank Deflection',
    'Greek Gift Bxh7+',
    'Smothered Mate',
    'Arabian Mate',
    'Lucena Bridge',
    'Philidor Draw',
  ];

  List<String> _checked = const [];

  @override
  void initState() {
    super.initState();
    StudioStore.getCheckedPatterns().then((list) {
      if (mounted) setState(() => _checked = list);
    });
  }

  @override
  Widget build(BuildContext context) {
    final pct = (_checked.length / _patterns.length).clamp(0.0, 1.0);
    return PlatformScaffold(
      appBar: PlatformAppBar(title: const Text('Tactical Checklist')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Pattern Mastery', style: TextStyle(fontWeight: FontWeight.w600)),
                    Text('${_checked.length} / ${_patterns.length}', style: const TextStyle(color: Color(0xFF81B64C))),
                  ],
                ),
                const SizedBox(height: 6),
                LinearProgressIndicator(value: pct, minHeight: 6, color: const Color(0xFF629924)),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(8),
              itemCount: _patterns.length,
              itemBuilder: (context, idx) {
                final name = _patterns[idx];
                final done = _checked.contains(name);
                return CheckboxListTile(
                  value: done,
                  title: Text(name),
                  onChanged: (v) async {
                    final set = _checked.toSet();
                    if (v == true) {
                      set.add(name);
                    } else {
                      set.remove(name);
                    }
                    final next = set.toList();
                    await StudioStore.setCheckedPatterns(next);
                    if (mounted) setState(() => _checked = next);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Professional Voice Coach Studio — supports Studio AI Voice (Gemini TTS 24kHz WAV)
/// AND ranked HD Cloud/Network Android voices with live voice picker & preview!
class VoiceCoachSettingsScreen extends StatefulWidget {
  const VoiceCoachSettingsScreen({super.key});

  static Route<dynamic> buildRoute() {
    return buildScreenRoute(screen: const VoiceCoachSettingsScreen());
  }

  @override
  State<VoiceCoachSettingsScreen> createState() => _VoiceCoachSettingsScreenState();
}

class _VoiceCoachSettingsScreenState extends State<VoiceCoachSettingsScreen> {
  final _apiKeyCtrl = TextEditingController();
  final _endpointCtrl = TextEditingController();

  bool _enabled = true;
  String _mode = 'hd_voice'; // 'hd_voice' (instant default) | 'hf_kokoro' | 'studio_ai'
  double _rate = 0.98;
  double _pitch = 1.0;
  String _persona = 'Charon';
  Map<String, String> _coachVoices = {};
  List<VoiceOption> _voices = const [];
  String _status = '';
  bool _loadingVoices = true;

  @override
  void initState() {
    super.initState();
    VoiceCoach.setListeners(
      owner: 'voice_settings',
      onStart: () {
        if (mounted) setState(() => _status = 'Playing voice preview…');
      },
      onDone: () {
        if (mounted && _status.startsWith('Playing')) setState(() => _status = 'Preview finished.');
      },
      onError: (msg) {
        if (mounted) setState(() => _status = msg);
      },
    );
    _load();
  }

  Future<void> _load() async {
    final enabled = await VoiceCoach.isEnabled();
    final mode = await VoiceCoach.getMode();
    final rate = await VoiceCoach.getRate();
    final pitch = await VoiceCoach.getPitch();
    final persona = await VoiceCoach.getStudioPersona();
    final apiKey = await VoiceCoach.getApiKey();
    final endpoint = await VoiceCoach.getCustomEndpoint();
    final voices = await VoiceCoach.getVoices();
    final overrides = <String, String>{};
    for (final c in kCoachPersonalities) {
      overrides[c.id] = await VoiceCoach.getCoachVoiceName(c.id);
    }
    if (!mounted) return;
    _apiKeyCtrl.text = apiKey;
    _endpointCtrl.text = endpoint;
    setState(() {
      _enabled = enabled;
      _mode = mode;
      _rate = rate;
      _pitch = pitch;
      _persona = persona;
      _coachVoices = overrides;
      _voices = voices;
      _loadingVoices = false;
    });
  }

  @override
  void dispose() {
    VoiceCoach.clearListeners(owner: 'voice_settings');
    _apiKeyCtrl.dispose();
    _endpointCtrl.dispose();
    super.dispose();
  }

  List<VoiceOption> _voicesForCoach(CoachPersonality coach) {
    final targetGender = coach.isFemale ? 'female' : 'male';
    final exact = _voices.where((v) => v.gender == targetGender).toList();
    if (exact.isNotEmpty) return exact;
    final neutral = _voices.where((v) => v.gender == 'unknown').toList();
    return neutral.isNotEmpty ? neutral : _voices;
  }

  void _previewCoach(CoachPersonality coach) {
    final sample = coach.isFemale
        ? 'Great move! Developing your pieces toward the center keeps your king safe.'
        : switch (coach.id) {
            'tactical' => 'Brilliant shot! That knight sacrifice opens the king immediately.',
            'endgame' => 'Precise endgame play. Activate your king before pushing the passed pawn.',
            _ => 'Nice steady move! Keep your pieces active and stay alert for tactics.',
          };
    setState(() => _status = 'Previewing ${coach.name} (${coach.isFemale ? "Female" : "Male"})…');
    VoiceCoach.speak(
      sample,
      rate: _rate * coach.voiceRateFactor,
      pitch: coach.voicePitch,
      coachId: coach.id,
      force: true,
      interrupt: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PlatformScaffold(
      appBar: PlatformAppBar(title: const Text('Voice Coach Studio')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Enable Voice Coach'),
            subtitle: const Text('Instant spoken explanations during review & coach mode'),
            value: _enabled,
            onChanged: (v) async {
              setState(() => _enabled = v);
              await VoiceCoach.setEnabled(v);
              await StudioStore.setCoachAutoVoice(v);
              if (!v) VoiceCoach.stop();
            },
          ),
          const Divider(),
          Text('Voice Engine', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'hd_voice', icon: Icon(Icons.flash_on_rounded), label: Text('Instant TTS')),
              ButtonSegment(value: 'hf_kokoro', icon: Icon(Icons.cloud_outlined), label: Text('HF Cloud')),
              ButtonSegment(value: 'studio_ai', icon: Icon(Icons.auto_awesome), label: Text('Custom API')),
            ],
            selected: {_mode},
            onSelectionChanged: (sel) async {
              final next = sel.first;
              setState(() => _mode = next);
              await VoiceCoach.setMode(next);
            },
          ),
          const SizedBox(height: 14),
          if (_mode == 'hd_voice') ...[
            Text(
              '4 Distinct Coach Voices (Gender-Locked)',
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              'Zero download delay. Local on-device TTS runs first with strict Male/Female separation so voices never mix up.',
              style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 10),
            if (_loadingVoices)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator.adaptive()),
              )
            else
              ...kCoachPersonalities.map((coach) {
                final options = _voicesForCoach(coach);
                final current = _coachVoices[coach.id] ?? '';
                final genderLabel = coach.isFemale ? 'Female' : 'Male';
                final genderColor = coach.isFemale ? const Color(0xFFD86BA0) : const Color(0xFF3692E7);
                final accentNote = switch (coach.id) {
                  'tactical' => 'Crisp Analytical · IN/GB',
                  'mentor' => 'Warm Mentor · US',
                  'opening' => 'Clear Expressive · US/GB',
                  'endgame' => 'Deep GM · GB/AU',
                  _ => 'Balanced',
                };
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CoachAvatarWidget(persona: coach, size: 38),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          coach.name,
                                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: genderColor.withValues(alpha: 0.16),
                                          borderRadius: BorderRadius.circular(5),
                                        ),
                                        child: Text(
                                          genderLabel,
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                            color: genderColor,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    '$accentNote · Pitch ${coach.voicePitch.toStringAsFixed(2)}',
                                    style: TextStyle(fontSize: 11.5, color: theme.colorScheme.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                            FilledButton.tonalIcon(
                              style: FilledButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                              ),
                              onPressed: () => _previewCoach(coach),
                              icon: const Icon(Icons.play_arrow_rounded, size: 17),
                              label: const Text('Test', style: TextStyle(fontSize: 12)),
                            ),
                          ],
                        ),
                        if (options.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              isExpanded: true,
                              isDense: true,
                              value: options.any((v) => v.name == current) ? current : '',
                              items: [
                                DropdownMenuItem(
                                  value: '',
                                  child: Text(
                                    'Auto — Best distinct $genderLabel voice',
                                    style: const TextStyle(fontSize: 12.5),
                                  ),
                                ),
                                ...options.map(
                                  (v) => DropdownMenuItem(
                                    value: v.name,
                                    child: Text(
                                      v.label,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (val) async {
                                final next = val ?? '';
                                setState(() => _coachVoices[coach.id] = next);
                                await VoiceCoach.setCoachVoiceName(coach.id, next);
                              },
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              }),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh, size: 17),
                label: const Text('Refresh Device Voices'),
              ),
            ),
          ] else if (_mode == 'hf_kokoro') ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Optional Cloud HF Kokoro-82M (Slower)',
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Public cloud spaces can take several seconds per line. Switch back to Instant TTS for zero-delay coaching during reviews.',
                      style: TextStyle(fontSize: 12.5, color: Colors.grey),
                    ),
                    const SizedBox(height: 10),
                    const Text('• Coach Vishy (Male) → bm_lewis', style: TextStyle(fontSize: 12.5)),
                    const Text('• Coach David (Male) → am_michael', style: TextStyle(fontSize: 12.5)),
                    const Text('• Coach Maya (Female) → af_heart', style: TextStyle(fontSize: 12.5)),
                    const Text('• Coach Viktor (Male) → bm_george', style: TextStyle(fontSize: 12.5)),
                  ],
                ),
              ),
            ),
          ] else ...[
            Text('Custom API Persona', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ...kStudioVoicePersonas.map((p) {
              return Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  leading: Icon(
                    _persona == p.id ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                    color: _persona == p.id ? const Color(0xFF3692E7) : null,
                  ),
                  title: Text(p.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(p.subtitle, style: const TextStyle(fontSize: 12)),
                  onTap: () async {
                    setState(() => _persona = p.id);
                    await VoiceCoach.setStudioPersona(p.id);
                  },
                ),
              );
            }),
            const SizedBox(height: 12),
            TextField(
              controller: _apiKeyCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'API Key (stored only on this device)',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: VoiceCoach.setApiKey,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _endpointCtrl,
              decoration: const InputDecoration(
                labelText: 'Optional Custom /api/tts Server URL',
                hintText: 'https://your-server.example/api/tts',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: VoiceCoach.setCustomEndpoint,
            ),
          ],
          const SizedBox(height: 14),
          Text('Speech Rate: ${_rate.toStringAsFixed(2)}x'),
          Slider(
            value: _rate,
            min: 0.75,
            max: 1.45,
            divisions: 14,
            onChanged: (v) async {
              setState(() => _rate = v);
              await VoiceCoach.setRate(v);
            },
          ),
          if (_mode == 'hd_voice') ...[
            Text('Default Fallback Pitch: ${_pitch.toStringAsFixed(2)}'),
            Slider(
              value: _pitch,
              min: 0.80,
              max: 1.20,
              divisions: 16,
              onChanged: (v) async {
                setState(() => _pitch = v);
                await VoiceCoach.setPitch(v);
              },
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Test Active Voice'),
                  onPressed: () {
                    setState(() => _status = 'Starting voice preview…');
                    VoiceCoach.speak(
                      'Brilliant move! Sacrificing the knight opens the center and forces checkmate.',
                      rate: _rate,
                      coachId: 'tactical',
                      force: true,
                      interrupt: true,
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.stop_rounded),
                label: const Text('Stop'),
                onPressed: VoiceCoach.stop,
              ),
            ],
          ),
          if (_status.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_status, style: const TextStyle(fontSize: 12, color: Color(0xFF3692E7))),
            ),
        ],
      ),
    );
  }
}