import 'dart:async';

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lichess_mobile/src/db/openings_database.dart';
import 'package:lichess_mobile/src/model/common/chess.dart';
import 'package:lichess_mobile/src/model/settings/board_preferences.dart';
import 'package:lichess_mobile/src/service/move_feedback.dart';
import 'package:lichess_mobile/src/service/sound_service.dart';
import 'package:lichess_mobile/src/styles/styles.dart';
import 'package:lichess_mobile/src/utils/navigation.dart';
import 'package:lichess_mobile/src/utils/studio_store.dart';
import 'package:lichess_mobile/src/utils/voice_coach.dart';
import 'package:lichess_mobile/src/view/drills/coach_mode_screen.dart';
import 'package:lichess_mobile/src/view/drills/game_import_roadmap_screen.dart';
import 'package:lichess_mobile/src/view/drills/opening_roadmap_data.dart';
import 'package:lichess_mobile/src/view/settings/board_style_sheet.dart';
import 'package:lichess_mobile/src/widgets/board.dart';
import 'package:lichess_mobile/src/widgets/platform.dart';
import 'package:material_ui/material_ui.dart';

String _stripSanMarks(String s) => s.replaceAll(RegExp(r'[+#!?]'), '');

String _formatMoveList(List<String> moves) {
  if (moves.isEmpty) return '';
  final b = StringBuffer();
  for (int i = 0; i < moves.length; i++) {
    if (i.isEven) b.write('${(i ~/ 2) + 1}. ');
    b.write('${moves[i]} ');
  }
  return b.toString().trim();
}

List<String> _pgnTokens(String pgn) {
  return pgn
      .split(RegExp(r'\s+'))
      .where((t) => t.isNotEmpty && !RegExp(r'^\d+\.+$').hasMatch(t))
      .toList();
}

/// Chapter definition for Chessbook / Lotus Chess style opening learning.
class _OpeningChapter {
  const _OpeningChapter({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.icon,
    required this.items,
  });

  final String id;
  final String title;
  final String subtitle;
  final Color accent;
  final IconData icon;
  final List<RoadmapOpening> items;
}

List<_OpeningChapter> _buildChapters(List<RoadmapOpening> all) {
  final e4White = <RoadmapOpening>[];
  final vsE4Black = <RoadmapOpening>[];
  final d4White = <RoadmapOpening>[];
  final vsD4Black = <RoadmapOpening>[];
  final flank = <RoadmapOpening>[];

  for (final op in all) {
    final first = op.line.isNotEmpty ? _stripSanMarks(op.line.first) : '';
    if (op.side == Side.white) {
      if (first == 'e4') {
        e4White.add(op);
      } else if (first == 'd4') {
        d4White.add(op);
      } else {
        flank.add(op);
      }
    } else {
      if (first == 'e4') {
        vsE4Black.add(op);
      } else if (first == 'd4') {
        vsD4Black.add(op);
      } else {
        flank.add(op);
      }
    }
  }

  // Sort each chapter so popular Grandmaster drills appear first as Step 1.
  int gmPriority(RoadmapOpening op) {
    final t = op.title.toLowerCase();
    if (t.contains('fried liver')) return 0;
    if (t.contains('italian') || t.contains('najdorf') || t.contains('queen')) return 1;
    if (t.contains('ruy lopez') || t.contains('london') || t.contains('caro-kann')) return 2;
    if (t.contains('traxler') || t.contains('scotch') || t.contains('evans')) return 3;
    return 5;
  }
  for (final bucket in [e4White, vsE4Black, d4White, vsD4Black, flank]) {
    bucket.sort((a, b) => gmPriority(a).compareTo(gmPriority(b)));
  }
  return [
    _OpeningChapter(
      id: 'ch-e4-w',
      title: 'Chapter 1 · 1. e4 GM Drills & Variations (White)',
      subtitle: 'Start with Fried Liver GM drill → expected variations',
      accent: const Color(0xFF629924),
      icon: Icons.bolt_rounded,
      items: e4White,
    ),
    _OpeningChapter(
      id: 'ch-e4-b',
      title: 'Chapter 2 · Defend vs 1. e4 (Black)',
      subtitle: 'Counterattack Sicilian, Caro-Kann, Traxler & Petroff',
      accent: const Color(0xFF3692E7),
      icon: Icons.shield_outlined,
      items: vsE4Black,
    ),
    _OpeningChapter(
      id: 'ch-d4-w',
      title: 'Chapter 3 · 1. d4 Systems (White)',
      subtitle: 'Queen\'s Gambit, London & Catalan plans',
      accent: const Color(0xFFD89B2B),
      icon: Icons.account_balance_outlined,
      items: d4White,
    ),
    _OpeningChapter(
      id: 'ch-d4-b',
      title: 'Chapter 4 · Defend vs 1. d4 (Black)',
      subtitle: 'Slav, King\'s Indian, Grünfeld, Nimzo & Budapest',
      accent: const Color(0xFF9B51E0),
      icon: Icons.security_outlined,
      items: vsD4Black,
    ),
    _OpeningChapter(
      id: 'ch-flank',
      title: 'Chapter 5 · Flank & Surprise Systems',
      subtitle: 'English, Réti & flexible universal setups',
      accent: const Color(0xFF1BADA6),
      icon: Icons.explore_outlined,
      items: flank,
    ),
  ].where((c) => c.items.isNotEmpty).toList();
}

/// ChessMate Opening Studio (Chessbook & Lotus Chess style):
/// - Tab 0: Chapters — structured chapters with mastery bars; Drills live directly inside every line!
/// - Tab 1: Move Tree — live board with GREEN arrow suggesting the best book move + instant Drill/Coach.
/// - Tab 2: Explore & Deck — full 3,600+ ECO database + your saved Drill Deck & imported mistakes.
class OpeningRoadmapScreen extends ConsumerStatefulWidget {
  const OpeningRoadmapScreen({this.initialTab = 0, super.key});

  final int initialTab;

  static Route<dynamic> buildRoute({int initialTab = 0}) {
    final safeTab = initialTab.clamp(0, 2);
    return buildScreenRoute(screen: OpeningRoadmapScreen(initialTab: safeTab));
  }

  @override
  ConsumerState<OpeningRoadmapScreen> createState() => _OpeningRoadmapScreenState();
}

class _OpeningRoadmapScreenState extends ConsumerState<OpeningRoadmapScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  String _styleFilter = 'all';
  String _expandedChapterId = 'ch-e4-w';
  List<Map<String, dynamic>> _deck = [];
  Set<String> _mastered = {};
  Map<String, Map<String, dynamic>> _progress = {};

  // Explore & Deck tab state
  int _exploreMode = 0; // 0 = ECO DB, 1 = My Drill Deck
  String _ecoFilter = 'ALL';
  String _dbSearch = '';
  bool _dbLoading = false;
  List<Map<String, dynamic>> _dbResults = [];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 2),
    );
    _tabs.addListener(_onTabChanged);
    _loadState();
    _searchDb('');
  }

  void _onTabChanged() {
    if (_tabs.indexIsChanging) {
      VoiceCoach.stop();
    }
  }

  @override
  void dispose() {
    _tabs.removeListener(_onTabChanged);
    _tabs.dispose();
    VoiceCoach.stop();
    super.dispose();
  }

  Future<void> _loadState() async {
    final styleId = await StudioStore.getOpeningStyle();
    final deck = await StudioStore.getOpeningDrillDeck();
    final mastered = await StudioStore.getMasteredDrills();
    final progress = await StudioStore.getOpeningProgress();
    if (!mounted) return;
    setState(() {
      _styleFilter = styleId.isEmpty ? 'all' : styleId;
      _deck = deck;
      _mastered = mastered.toSet();
      _progress = progress;
    });
  }

  int _searchSeq = 0;

  Future<void> _searchDb(String query) async {
    final seq = ++_searchSeq;
    if (!mounted) return;
    setState(() => _dbLoading = true);
    try {
      final db = await ref.read(openingsDatabaseProvider.future);
      final q = query.trim();
      final whereParts = <String>[];
      final args = <Object?>[];
      if (_ecoFilter != 'ALL') {
        whereParts.add('eco LIKE ?');
        args.add('$_ecoFilter%');
      }
      if (q.isNotEmpty) {
        whereParts.add('(name LIKE ? OR eco LIKE ? OR pgn LIKE ?)');
        args.addAll(['%$q%', '%$q%', '%$q%']);
      }
      final rows = await db.query(
        'openings',
        columns: ['eco', 'name', 'pgn'],
        where: whereParts.isEmpty ? null : whereParts.join(' AND '),
        whereArgs: args.isEmpty ? null : args,
        orderBy: 'eco ASC, name ASC',
        limit: 80,
      );
      if (mounted && seq == _searchSeq) {
        setState(() {
          _dbResults = rows.map((r) => Map<String, dynamic>.from(r)).toList();
          _dbLoading = false;
        });
      }
    } catch (_) {
      if (mounted && seq == _searchSeq) setState(() => _dbLoading = false);
    }
  }

  Future<void> _launchTrainer(RoadmapOpening opening, {int initialStage = 0}) async {
    await Navigator.of(context).push(
      OpeningTrainerScreen.buildRoute(opening: opening, initialStage: initialStage),
    );
    _loadState();
  }

  void _launchCoach(RoadmapOpening opening) {
    Navigator.of(context).push(
      CoachModeScreen.buildRoute(
        initialMoves: opening.line.take(4).toList(),
        initialSide: opening.side,
        focusOpeningTitle: opening.title,
        enableOpeningGuide: true,
      ),
    );
  }

  RoadmapOpening _openingFromDbRow(Map<String, dynamic> row, {Side side = Side.white}) {
    final eco = row['eco'] as String? ?? '';
    final name = row['name'] as String? ?? 'Opening Line';
    final pgn = row['pgn'] as String? ?? '';
    final tokens = _pgnTokens(pgn);
    return RoadmapOpening(
      id: 'eco_${eco}_${name.hashCode}',
      style: OpeningStyle.classical,
      side: side,
      eco: eco,
      title: name,
      family: 'ECO $eco',
      difficulty: 'Database',
      line: tokens,
      overview: 'Verified opening line from the bundled Lichess ECO database ($eco).',
      stepNotes: const [],
      trapTip: 'Watch central tension and complete kingside castling early.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chapters = _buildChapters(kRoadmapOpenings);
    final deckIds = _deck.map((e) => e['id'] as String? ?? '').toSet();
    final totalLines = kRoadmapOpenings.length;
    final masteredCount = kRoadmapOpenings.where((o) => _mastered.contains(o.id)).length;
    final overallPct = totalLines == 0 ? 0.0 : masteredCount / totalLines;

    return PlatformScaffold(
      appBar: PlatformAppBar(
        title: const Text('Opening Chapters & Tree'),
        actions: [
          IconButton(
            tooltip: 'Import Lichess / Chess.com games',
            icon: const Icon(Icons.cloud_download_outlined),
            onPressed: () => Navigator.of(context)
                .push(GameImportRoadmapScreen.buildRoute())
                .then((_) => _loadState()),
          ),
          IconButton(
            tooltip: 'Board Color & Piece Style',
            icon: const Icon(Icons.palette_outlined),
            onPressed: () => showBoardStyleQuickSheet(context),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            const Tab(icon: Icon(Icons.route_rounded, size: 18), text: 'Opening Tree'),
            const Tab(icon: Icon(Icons.account_tree_rounded, size: 18), text: 'Board Tree'),
            Tab(
              icon: const Icon(Icons.style_rounded, size: 18),
              text: _deck.isEmpty ? 'Explore' : 'Explore (${_deck.length})',
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: TabBarView(
          controller: _tabs,
          children: [
            // TAB 0: CHAPTER-WISE OPENINGS + INTEGRATED DRILLS
            ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
              children: [
                // Overall Repertoire Mastery Card
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: const Color(0xFF629924).withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: const Color(0xFF629924),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.white, width: 1.5),
                            ),
                            child: const Icon(Icons.school_rounded, color: Colors.white, size: 20),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Chapter-Wise Opening Roadmap',
                                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                                ),
                                Text(
                                  '$masteredCount of $totalLines lines mastered · ${_deck.length} in Drill Deck',
                                  style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '${(overallPct * 100).round()}%',
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 18,
                              color: Color(0xFF629924),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: overallPct,
                          minHeight: 7,
                          backgroundColor: theme.colorScheme.surfaceContainerHighest,
                          valueColor: const AlwaysStoppedAnimation(Color(0xFF629924)),
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Every line connects directly to its Drill & Coach session — no separate menu needed.',
                        style: TextStyle(fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                const SizedBox(height: 12),
                // Popular Openings & Variations (10-11 full moves deep!)
                Row(
                  children: [
                    const Icon(Icons.local_fire_department_rounded, size: 18, color: Color(0xFFE58F2A)),
                    const SizedBox(width: 6),
                    Text(
                      'Popular Openings & Variations (10–11 moves)',
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 126,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final op in kRoadmapOpenings.where((o) => o.line.length >= 18).take(12))
                        Container(
                          width: 214,
                          margin: const EdgeInsets.only(right: 10),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: (op.side == Side.white ? const Color(0xFF81B64C) : const Color(0xFF5C8BB0))
                                  .withValues(alpha: 0.45),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: op.side == Side.white ? Colors.white : const Color(0xFF262421),
                                      borderRadius: BorderRadius.circular(5),
                                      border: Border.all(color: Colors.grey.shade500, width: 0.8),
                                    ),
                                    child: Text(
                                      op.side == Side.white ? 'White' : 'Black',
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                        color: op.side == Side.white ? const Color(0xFF1F1E1B) : Colors.white,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    '${op.eco} · ${(op.line.length + 1) ~/ 2} moves',
                                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF81B64C)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              Text(
                                op.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                              ),
                              Text(
                                op.family,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11, color: theme.colorScheme.onSurfaceVariant),
                              ),
                              const Spacer(),
                              Row(
                                children: [
                                  Expanded(
                                    child: SizedBox(
                                      height: 28,
                                      child: FilledButton(
                                        style: FilledButton.styleFrom(
                                          padding: EdgeInsets.zero,
                                          backgroundColor: const Color(0xFF81B64C),
                                        ),
                                        onPressed: () => _launchTrainer(op, initialStage: 0),
                                        child: const Text('Learn', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: SizedBox(
                                      height: 28,
                                      child: OutlinedButton(
                                        style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
                                        onPressed: () => _launchTrainer(op, initialStage: 1),
                                        child: const Text('Drill', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // Style Filter Chips
                SizedBox(
                  height: 38,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: const Text('All Styles', style: TextStyle(fontSize: 11.5)),
                          selected: _styleFilter == 'all',
                          onSelected: (_) => setState(() => _styleFilter = 'all'),
                        ),
                      ),
                      for (final st in OpeningStyle.values)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(st.label.split(' ').first, style: const TextStyle(fontSize: 11.5)),
                            selected: _styleFilter == st.id,
                            onSelected: (_) async {
                              setState(() => _styleFilter = st.id);
                              await StudioStore.setOpeningStyle(st.id);
                            },
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // Expandable Chapters with connected Learn -> Drill -> Coach cards
                for (final ch in chapters)
                  Builder(
                    builder: (context) {
                      final filtered = _styleFilter == 'all'
                          ? ch.items
                          : ch.items.where((o) => o.style.id == _styleFilter).toList();
                      if (filtered.isEmpty) return const SizedBox.shrink();
                      final chMastered = ch.items.where((o) => _mastered.contains(o.id)).length;
                      final chPct = ch.items.isEmpty ? 0.0 : chMastered / ch.items.length;
                      final isExpanded = _expandedChapterId == ch.id || _styleFilter != 'all';

                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            InkWell(
                              onTap: () => setState(() {
                                _expandedChapterId = isExpanded ? '' : ch.id;
                              }),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          width: 34,
                                          height: 34,
                                          decoration: BoxDecoration(
                                            color: ch.accent.withValues(alpha: 0.16),
                                            borderRadius: BorderRadius.circular(9),
                                          ),
                                          child: Icon(ch.icon, color: ch.accent, size: 19),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                ch.title,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 13.5,
                                                ),
                                              ),
                                              Text(
                                                ch.subtitle,
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  color: theme.colorScheme.onSurfaceVariant,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Text(
                                          '$chMastered/${ch.items.length}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                            color: ch.accent,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Icon(
                                          isExpanded
                                              ? Icons.keyboard_arrow_up_rounded
                                              : Icons.keyboard_arrow_down_rounded,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(4),
                                      child: LinearProgressIndicator(
                                        value: chPct,
                                        minHeight: 5,
                                        backgroundColor: theme.colorScheme.surfaceContainerHighest,
                                        valueColor: AlwaysStoppedAnimation(ch.accent),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (isExpanded)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                                child: Column(
                                  children: [
                                    for (int idx = 0; idx < filtered.length; idx++)
                                      _ChapterLineCard(
                                        opening: filtered[idx],
                                        stepLabel: idx == 0 ? 'Step 1 · GM Drill' : 'Step ${idx + 1} · Variation',
                                        accent: ch.accent,
                                        mastered: _mastered.contains(filtered[idx].id),
                                        inDeck: deckIds.contains(filtered[idx].id),
                                        onLearn: () => _launchTrainer(filtered[idx], initialStage: 0),
                                        onDrill: () => _launchTrainer(filtered[idx], initialStage: 1),
                                        onCoach: () => _launchCoach(filtered[idx]),
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),

                // Quick Jump to Interactive Tree
                OutlinedButton.icon(
                  icon: const Icon(Icons.account_tree_rounded),
                  label: const Text('Open Live Move Tree (with Green Arrow)'),
                  onPressed: () => _tabs.animateTo(1),
                ),
              ],
            ),

            // TAB 1: INTERACTIVE MOVE TREE WITH GREEN ARROW ON BOARD
            _OpeningTreeTab(
              progress: _progress,
              onDeckChanged: _loadState,
              onDrillBranch: (op) => _launchTrainer(op, initialStage: 1),
            ),

            // TAB 2: EXPLORE 3,600+ ECO DB & MY DRILL DECK
            Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                  child: SegmentedButton<int>(
                    segments: [
                      const ButtonSegment(
                        value: 0,
                        icon: Icon(Icons.search_rounded, size: 16),
                        label: Text('3,600+ ECO DB'),
                      ),
                      ButtonSegment(
                        value: 1,
                        icon: const Icon(Icons.bolt_rounded, size: 16),
                        label: Text('My Drills (${_deck.length})'),
                      ),
                    ],
                    selected: {_exploreMode},
                    onSelectionChanged: (s) => setState(() => _exploreMode = s.first),
                  ),
                ),
                Expanded(
                  child: _exploreMode == 0
                      ? Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
                              child: TextField(
                                decoration: const InputDecoration(
                                  hintText: 'Search Fried Liver, Najdorf, King\'s Gambit, C57…',
                                  prefixIcon: Icon(Icons.search),
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                                onChanged: (v) {
                                  _dbSearch = v;
                                  _searchDb(v);
                                },
                              ),
                            ),
                            SizedBox(
                              height: 38,
                              child: ListView(
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                scrollDirection: Axis.horizontal,
                                children: [
                                  for (final code in ['ALL', 'A', 'B', 'C', 'D', 'E'])
                                    Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: ChoiceChip(
                                        label: Text(
                                          code == 'ALL' ? 'All ECO' : 'ECO $code',
                                          style: const TextStyle(fontSize: 11.5),
                                        ),
                                        selected: _ecoFilter == code,
                                        onSelected: (_) {
                                          setState(() => _ecoFilter = code);
                                          _searchDb(_dbSearch);
                                        },
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (_dbLoading) const LinearProgressIndicator(minHeight: 2),
                            Expanded(
                              child: _dbResults.isEmpty && !_dbLoading
                                  ? const Center(child: Text('No openings matched your search.'))
                                  : ListView.builder(
                                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
                                      itemCount: _dbResults.length,
                                      itemBuilder: (context, idx) {
                                        final row = _dbResults[idx];
                                        final eco = row['eco'] as String? ?? '';
                                        final name = row['name'] as String? ?? '';
                                        final pgn = row['pgn'] as String? ?? '';
                                        return Card(
                                          margin: const EdgeInsets.only(bottom: 8),
                                          child: ListTile(
                                            leading: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFA88865),
                                                borderRadius: BorderRadius.circular(6),
                                                border: Border.all(color: Colors.white, width: 1.2),
                                              ),
                                              child: Text(
                                                eco,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ),
                                            title: Text(
                                              name,
                                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                                            ),
                                            subtitle: Text(
                                              pgn,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontSize: 11.5),
                                            ),
                                            trailing: const Icon(Icons.chevron_right_rounded),
                                            onTap: () {
                                              showModalBottomSheet<void>(
                                                context: context,
                                                builder: (ctx) => SafeArea(
                                                  child: Wrap(
                                                    children: [
                                                      ListTile(
                                                        leading: const Icon(Icons.play_circle_outline, color: Color(0xFF3692E7)),
                                                        title: const Text('Learn with Voice Demo (White)'),
                                                        onTap: () {
                                                          Navigator.pop(ctx);
                                                          _launchTrainer(_openingFromDbRow(row, side: Side.white));
                                                        },
                                                      ),
                                                      ListTile(
                                                        leading: const Icon(Icons.bolt_rounded, color: Color(0xFF629924)),
                                                        title: const Text('Drill Directly (as White)'),
                                                        onTap: () {
                                                          Navigator.pop(ctx);
                                                          _launchTrainer(
                                                            _openingFromDbRow(row, side: Side.white),
                                                            initialStage: 1,
                                                          );
                                                        },
                                                      ),
                                                      ListTile(
                                                        leading: const Icon(Icons.shield_outlined, color: Color(0xFF9B51E0)),
                                                        title: const Text('Drill Directly (as Black)'),
                                                        onTap: () {
                                                          Navigator.pop(ctx);
                                                          _launchTrainer(
                                                            _openingFromDbRow(row, side: Side.black),
                                                            initialStage: 1,
                                                          );
                                                        },
                                                      ),
                                                      ListTile(
                                                        leading: const Icon(Icons.psychology_alt_outlined, color: Color(0xFFD89B2B)),
                                                        title: const Text('Practice vs Coach (Opening Guide)'),
                                                        onTap: () {
                                                          Navigator.pop(ctx);
                                                          _launchCoach(_openingFromDbRow(row, side: Side.white));
                                                        },
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                        );
                                      },
                                    ),
                            ),
                          ],
                        )
                      : _deck.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.style_outlined, size: 46, color: Color(0xFFD89B2B)),
                                    const SizedBox(height: 10),
                                    const Text(
                                      'Your Drill Deck is empty',
                                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                                    ),
                                    const SizedBox(height: 6),
                                    const Text(
                                      'Save any line from Chapters, Move Tree, or Game Review to drill it daily.',
                                      textAlign: TextAlign.center,
                                    ),
                                    const SizedBox(height: 14),
                                    FilledButton.icon(
                                      icon: const Icon(Icons.menu_book_rounded),
                                      label: const Text('Browse Chapters'),
                                      onPressed: () => _tabs.animateTo(0),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
                              itemCount: _deck.length,
                              itemBuilder: (context, idx) {
                                final item = _deck[idx];
                                final id = item['id'] as String? ?? '$idx';
                                final side = (item['side'] as String? ?? 'w') == 'b' ? Side.black : Side.white;
                                final moves = (item['line'] as List<dynamic>? ?? [])
                                    .map((e) => e.toString())
                                    .toList();
                                final op = RoadmapOpening(
                                  id: id,
                                  style: OpeningStyle.classical,
                                  side: side,
                                  eco: item['eco'] as String? ?? '',
                                  title: item['title'] as String? ?? 'Opening Line',
                                  family: item['family'] as String? ?? 'Drill Deck',
                                  difficulty: item['difficulty'] as String? ?? 'Saved',
                                  line: moves,
                                  overview: item['overview'] as String? ?? '',
                                  stepNotes: (item['stepNotes'] as List<dynamic>? ?? [])
                                      .map((e) => e.toString())
                                      .toList(),
                                  trapTip: item['trapTip'] as String? ?? '',
                                );
                                final reps = item['reps'] as int? ?? 0;
                                return Card(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  child: ListTile(
                                    leading: const Icon(Icons.bolt_rounded, color: Color(0xFFD89B2B)),
                                    title: Text(
                                      '${op.title}${op.eco.isNotEmpty ? ' (${op.eco})' : ''}',
                                      style: const TextStyle(fontWeight: FontWeight.w700),
                                    ),
                                    subtitle: Text(
                                      '${side == Side.white ? "White" : "Black"} · Reviewed $reps×\n${op.pgnPreview}',
                                    ),
                                    isThreeLine: true,
                                    trailing: IconButton(
                                      icon: const Icon(Icons.delete_outline),
                                      onPressed: () async {
                                        await StudioStore.removeOpeningDrill(id);
                                        _loadState();
                                      },
                                    ),
                                    onTap: () => _launchTrainer(op, initialStage: 1),
                                  ),
                                );
                              },
                            ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ChapterLineCard extends StatelessWidget {
  const _ChapterLineCard({
    required this.opening,
    required this.stepLabel,
    required this.accent,
    required this.mastered,
    required this.inDeck,
    required this.onLearn,
    required this.onDrill,
    required this.onCoach,
  });

  final RoadmapOpening opening;
  final String stepLabel;
  final Color accent;
  final bool mastered;
  final bool inDeck;
  final VoidCallback onLearn;
  final VoidCallback onDrill;
  final VoidCallback onCoach;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: mastered
            ? const Color(0xFF629924).withValues(alpha: 0.08)
            : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: mastered ? const Color(0xFF629924).withValues(alpha: 0.45) : Colors.transparent,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: mastered ? const Color(0xFF629924) : const Color(0xFFA88865),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: Colors.white, width: 1.4),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      mastered ? Icons.check_rounded : Icons.menu_book_rounded,
                      size: 11,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      opening.eco,
                      style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      stepLabel,
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: accent),
                    ),
                    Text(
                      opening.title,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                    ),
                  ],
                ),
              ),
              if (inDeck)
                const Icon(Icons.bookmark_rounded, size: 17, color: Color(0xFFD89B2B)),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${opening.side == Side.white ? "White" : "Black"} · ${opening.style.label.split(' ').first} · ${opening.difficulty}',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: accent),
          ),
          const SizedBox(height: 3),
          Text(
            opening.pgnPreview,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  ),
                  icon: const Icon(Icons.play_arrow_rounded, size: 16),
                  label: const Text('Learn', style: TextStyle(fontSize: 11.5)),
                  onPressed: onLearn,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    backgroundColor: const Color(0xFF629924),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  ),
                  icon: const Icon(Icons.bolt_rounded, size: 15),
                  label: const Text('Drill', style: TextStyle(fontSize: 11.5)),
                  onPressed: onDrill,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  ),
                  icon: const Icon(Icons.psychology_alt_outlined, size: 15),
                  label: const Text('Coach', style: TextStyle(fontSize: 11.5)),
                  onPressed: onCoach,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 3-Stage Step-by-Step Trainer:
/// Stage 0: Voice Demo (green suggestion arrow & spoken coach script)
/// Stage 1: Interactive Drill (play from memory on official chessground board with hints & nav)
/// Stage 2: Memorize & Add to Drill Deck
class OpeningTrainerScreen extends ConsumerStatefulWidget {
  const OpeningTrainerScreen({
    required this.opening,
    this.initialStage = 0,
    super.key,
  });

  final RoadmapOpening opening;
  final int initialStage;

  static Route<dynamic> buildRoute({required RoadmapOpening opening, int initialStage = 0}) {
    return buildScreenRoute(
      screen: OpeningTrainerScreen(opening: opening, initialStage: initialStage),
    );
  }

  @override
  ConsumerState<OpeningTrainerScreen> createState() => _OpeningTrainerScreenState();
}

class _OpeningTrainerScreenState extends ConsumerState<OpeningTrainerScreen> {
  ChessboardController? _controller;
  late int _stage = widget.initialStage.clamp(0, 2);
  Position _pos = Chess.initial;
  int _ply = 0;
  Move? _lastMove;
  bool _playingDemo = false;
  Timer? _demoTimer;
  int _hintTier = 0;
  int _mistakes = 0;
  bool _testDone = false;
  bool _inDeck = false;
  String _message = '';

  @override
  void initState() {
    super.initState();
    VoiceCoach.setListeners(
      owner: 'opening_trainer',
      onDone: _onDemoSpeechFinished,
      onError: (_) => _onDemoSpeechFinished(),
    );
    _checkDeck();
    _resetBoardForStage(_stage);
  }

  @override
  void dispose() {
    _demoTimer?.cancel();
    VoiceCoach.clearListeners(owner: 'opening_trainer');
    VoiceCoach.stop();
    _controller?.dispose();
    super.dispose();
  }

  void _scheduleNextDemoStep({required int fallbackMs}) {
    _demoTimer?.cancel();
    if (!mounted || !_playingDemo || _stage != 0) return;
    _demoTimer = Timer(Duration(milliseconds: fallbackMs), () {
      if (!mounted || !_playingDemo || _stage != 0) return;
      _advanceDemoStep();
    });
  }

  void _onDemoSpeechFinished() {
    if (!mounted || !_playingDemo || _stage != 0) return;
    // Wait a crisp natural pause after narration finishes before playing next move.
    _demoTimer?.cancel();
    _demoTimer = Timer(const Duration(milliseconds: 550), () {
      if (!mounted || !_playingDemo || _stage != 0) return;
      _advanceDemoStep();
    });
  }

  void _advanceDemoStep() {
    if (_ply >= widget.opening.line.length) {
      _demoTimer?.cancel();
      if (mounted) {
        setState(() {
          _playingDemo = false;
          _message = 'Demo complete! Tap "2. Drill" to play it from memory.';
        });
      }
      return;
    }
    _stepDemoTo(_ply + 1, speak: true, interrupt: true);
    final note = widget.opening.noteForPly(_ply - 1);
    final fallbackMs = (note.length * 95).clamp(2800, 14000);
    _scheduleNextDemoStep(fallbackMs: fallbackMs);
  }

  Future<void> _checkDeck() async {
    final deck = await StudioStore.getOpeningDrillDeck();
    if (mounted) {
      setState(() => _inDeck = deck.any((e) => e['id'] == widget.opening.id));
    }
  }

  GameData _gameData(Position pos, {required bool allowPlay, Move? last}) {
    final prefs = ref.read(boardPreferencesProvider);
    final side = allowPlay
        ? (pos.turn == Side.white ? PlayerSide.white : PlayerSide.black)
        : PlayerSide.none;
    return buildGameData(
      fen: pos.fen,
      variant: Variant.standard,
      position: pos,
      playerSide: side,
      lastMove: last,
      castlingMethod: prefs.castlingMethod,
      boardHighlights: prefs.boardHighlights,
    );
  }

  void _syncBoard(Position pos, {required bool allowPlay, Move? last}) {
    final data = _gameData(pos, allowPlay: allowPlay, last: last);
    if (_controller == null) {
      _controller = ChessboardController(game: data);
    } else {
      _controller!.updatePosition(data, resetPremove: true);
    }
  }

  Position _positionAtPly(int targetPly) {
    Position p = Chess.initial;
    for (var i = 0; i < targetPly && i < widget.opening.line.length; i++) {
      final mv = p.parseSan(widget.opening.line[i]);
      if (mv is NormalMove) p = p.play(mv);
    }
    return p;
  }

  Move? _moveAtPly(int targetPly) {
    if (targetPly <= 0 || targetPly > widget.opening.line.length) return null;
    final p = _positionAtPly(targetPly - 1);
    final mv = p.parseSan(widget.opening.line[targetPly - 1]);
    return mv is NormalMove ? mv : null;
  }

  NormalMove? _expectedMove() {
    if (_ply >= widget.opening.line.length) return null;
    final mv = _pos.parseSan(widget.opening.line[_ply]);
    return mv is NormalMove ? mv : null;
  }

  void _resetBoardForStage(int stage) {
    _demoTimer?.cancel();
    VoiceCoach.stop();
    if (stage == 0 || stage == 2) {
      final startPly = stage == 2 ? widget.opening.line.length : 0;
      final p = _positionAtPly(startPly);
      final mv = _moveAtPly(startPly);
      _syncBoard(p, allowPlay: false, last: mv);
      setState(() {
        _stage = stage;
        _pos = p;
        _ply = startPly;
        _lastMove = mv;
        _playingDemo = false;
        _hintTier = 0;
        _testDone = stage == 2;
        _message = stage == 2
            ? 'Great job! Save this line to your Drill Deck or jump straight into Coach Mode.'
            : 'Follow the GREEN arrow on the board. Tap Play Voice Demo or step through moves!';
      });
    } else {
      Position p = Chess.initial;
      int ply = 0;
      Move? last;
      String msg = 'Your turn! Play the first move for White.';
      if (widget.opening.side == Side.black && widget.opening.line.isNotEmpty) {
        final mv = p.parseSan(widget.opening.line.first);
        if (mv is NormalMove) {
          p = p.play(mv);
          last = mv;
          ply = 1;
          msg = 'Opponent played ${widget.opening.line.first}. Play your Black move!';
        }
      }
      _syncBoard(p, allowPlay: true, last: last);
      setState(() {
        _stage = 1;
        _pos = p;
        _ply = ply;
        _lastMove = last;
        _playingDemo = false;
        _hintTier = 0;
        _mistakes = 0;
        _testDone = false;
        _message = msg;
      });
    }
  }

  void _stepDemoTo(int targetPly, {bool speak = true, bool interrupt = true}) {
    final clamped = targetPly.clamp(0, widget.opening.line.length);
    final p = _positionAtPly(clamped);
    final mv = _moveAtPly(clamped);
    if (mv != null) {
      ref.read(moveFeedbackServiceProvider).replayedMove(
            SanMove(widget.opening.line[clamped - 1], mv),
          );
    }
    _syncBoard(p, allowPlay: false, last: mv);
    final note = clamped == 0 ? widget.opening.overview : widget.opening.noteForPly(clamped - 1);
    setState(() {
      _pos = p;
      _ply = clamped;
      _lastMove = mv;
      _message = clamped == 0
          ? widget.opening.overview
          : '${(clamped - 1) ~/ 2 + 1}${(clamped - 1).isEven ? "." : "..."} ${widget.opening.line[clamped - 1]} — $note';
    });
    if (speak) {
      VoiceCoach.speak(
        note,
        coachId: VoiceCoach.defaultCoachId,
        rate: VoiceCoach.defaultCoachRate,
        pitch: VoiceCoach.defaultCoachPitch,
        force: true,
        interrupt: interrupt,
      );
    }
  }

  void _toggleDemoAutoPlay() {
    if (_playingDemo) {
      _demoTimer?.cancel();
      VoiceCoach.stop();
      setState(() => _playingDemo = false);
      return;
    }
    if (_ply >= widget.opening.line.length) {
      _stepDemoTo(0, speak: false);
    }
    setState(() => _playingDemo = true);
    _advanceDemoStep();
  }

  void _onTestMove(Move rawMove) {
    if (_stage != 1 || _testDone || rawMove is! NormalMove) return;
    final expected = _expectedMove();
    if (expected == null) return;
    NormalMove candidate = rawMove;
    final mover = _pos.board.pieceAt(rawMove.from);
    if (mover?.role == Role.pawn &&
        candidate.promotion == null &&
        (rawMove.to.rank == Rank.eighth || rawMove.to.rank == Rank.first)) {
      candidate = NormalMove(from: rawMove.from, to: rawMove.to, promotion: Role.queen);
    }
    if (!_pos.isLegal(candidate)) {
      _syncBoard(_pos, allowPlay: true, last: _lastMove);
      return;
    }

    final played = _pos.makeSan(candidate);
    final expectedSan = widget.opening.line[_ply];

    if (candidate.from == expected.from &&
        candidate.to == expected.to &&
        candidate.promotion == expected.promotion) {
      final afterPlayer = played.$1;
      ref.read(moveFeedbackServiceProvider).playedMove(SanMove(played.$2, candidate));
      var nextPos = afterPlayer;
      var nextPly = _ply + 1;
      Move nextLast = candidate;

      if (nextPly >= widget.opening.line.length) {
        _syncBoard(nextPos, allowPlay: false, last: nextLast);
        _onTestComplete();
        return;
      }

      // Auto-play opponent's reply
      final oppSan = widget.opening.line[nextPly];
      final oppMove = nextPos.parseSan(oppSan);
      if (oppMove is NormalMove) {
        final afterOpp = nextPos.makeSan(oppMove);
        nextPos = afterOpp.$1;
        nextPly += 1;
        nextLast = oppMove;
        ref.read(moveFeedbackServiceProvider).replayedMove(SanMove(afterOpp.$2, oppMove));
      }

      _syncBoard(nextPos, allowPlay: nextPly < widget.opening.line.length, last: nextLast);
      setState(() {
        _pos = nextPos;
        _ply = nextPly;
        _lastMove = nextLast;
        _hintTier = 0;
        _message = 'Correct! ${widget.opening.noteForPly(_ply - 2)}';
      });
      if (nextPly >= widget.opening.line.length) {
        _onTestComplete();
      }
    } else {
      ref.read(soundServiceProvider).play(Sound.error);
      _syncBoard(_pos, allowPlay: true, last: _lastMove);
      setState(() {
        _mistakes += 1;
        _hintTier = (_hintTier + 1).clamp(1, 2);
        _message = 'Not $expectedSan! Try again — tap Hint for a green arrow on the board.';
      });
    }
  }

  Future<void> _onTestComplete() async {
    ref.read(soundServiceProvider).play(Sound.confirmation);
    await StudioStore.markDrillMastered(widget.opening.id);
    await StudioStore.recordDrillReview(widget.opening.id, success: _mistakes == 0);
    if (!mounted) return;
    setState(() {
      _testDone = true;
      _stage = 2;
      _message = _mistakes == 0
          ? 'Flawless! Zero mistakes. Line mastered!'
          : 'Line completed with $_mistakes hint(s) — saved as mastered!';
    });
    VoiceCoach.speak(
      'Excellent! You completed ${widget.opening.title}. Save it to your drill deck to keep it sharp.',
      coachId: VoiceCoach.defaultCoachId,
      rate: VoiceCoach.defaultCoachRate,
      pitch: VoiceCoach.defaultCoachPitch,
      force: true,
      interrupt: true,
    );
  }

  Future<void> _addToDeck() async {
    final op = widget.opening;
    await StudioStore.upsertOpeningDrill({
      'id': op.id,
      'eco': op.eco,
      'title': op.title,
      'family': op.family,
      'difficulty': op.difficulty,
      'side': op.side == Side.black ? 'b' : 'w',
      'line': op.line,
      'overview': op.overview,
      'stepNotes': op.stepNotes,
      'trapTip': op.trapTip,
      'reps': 1,
    });
    if (!mounted) return;
    setState(() => _inDeck = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Added "${op.title}" to your Drill Deck!')),
    );
  }

  Set<Shape> _boardShapes() {
    final expected = _expectedMove();
    if (expected == null) return const {};
    // Always show green arrow in Learn Demo stage (0) and when Hint is active in Drill stage (1).
    if (_stage == 0 || (_stage == 1 && _hintTier >= 2)) {
      return {
        Arrow(color: ShapeColor.green.color, orig: expected.from, dest: expected.to),
      };
    }
    if (_stage == 1 && _hintTier == 1) {
      return {
        Circle(color: ShapeColor.green.color, orig: expected.from),
      };
    }
    return const {};
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(boardPreferencesProvider);
    final controller = _controller;
    if (controller == null) return const SizedBox.shrink();
    final op = widget.opening;
    final pct = op.line.isEmpty ? 0.0 : (_ply / op.line.length).clamp(0.0, 1.0);
    final theme = Theme.of(context);

    return PlatformScaffold(
      appBar: PlatformAppBar(
        title: Text('${op.title} (${op.eco})'),
        actions: [
          IconButton(
            tooltip: 'Practice with Coach',
            icon: const Icon(Icons.psychology_alt_outlined),
            onPressed: () => Navigator.of(context).push(
              CoachModeScreen.buildRoute(
                initialMoves: op.line.take(4).toList(),
                initialSide: op.side,
                focusOpeningTitle: op.title,
                enableOpeningGuide: true,
              ),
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
                // 3-Stage Stepper Header
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    children: [
                      _StagePill(
                        label: '1. Learn',
                        active: _stage == 0,
                        done: _stage > 0,
                        onTap: () => _resetBoardForStage(0),
                      ),
                      const SizedBox(width: 6),
                      _StagePill(
                        label: '2. Drill',
                        active: _stage == 1,
                        done: _testDone,
                        onTap: () => _resetBoardForStage(1),
                      ),
                      const SizedBox(width: 6),
                      _StagePill(
                        label: '3. Save',
                        active: _stage == 2,
                        done: _inDeck,
                        onTap: () => _resetBoardForStage(2),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: pct,
                      minHeight: 5,
                      valueColor: const AlwaysStoppedAnimation(Color(0xFF629924)),
                    ),
                  ),
                ),
                const SizedBox(height: 8),

                Center(
                  child: BoardWidget(
                    size: boardSize,
                    orientation: op.side,
                    controller: controller,
                    shapes: _boardShapes(),
                    settings: prefs
                        .toBoardSettings(Variant.standard, appBrightness: theme.brightness)
                        .copyWith(enablePremoves: false, borderRadius: Styles.boardBorderRadius),
                    onMove: (move, {viaDragAndDrop}) => _onTestMove(move),
                  ),
                ),
                const SizedBox(height: 10),

                // Coach Explanation Box
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _testDone
                          ? const Color(0xFF629924).withValues(alpha: 0.16)
                          : theme.colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _testDone ? const Color(0xFF629924) : Colors.transparent,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_message, style: const TextStyle(fontSize: 13.5, height: 1.35)),
                        if (op.trapTip.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Tip: ${op.trapTip}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),

                // Stage Controls
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: _stage == 0
                      ? Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                IconButton(
                                  tooltip: 'Start',
                                  onPressed: () { _demoTimer?.cancel(); VoiceCoach.stop(); setState(() => _playingDemo = false); _stepDemoTo(0, speak: false); },
                                  icon: const Icon(Icons.first_page_rounded),
                                ),
                                IconButton(
                                  tooltip: 'Previous move',
                                  onPressed: () { _demoTimer?.cancel(); setState(() => _playingDemo = false); _stepDemoTo(_ply - 1, speak: true, interrupt: true); },
                                  icon: const Icon(Icons.chevron_left_rounded),
                                ),
                                FilledButton.icon(
                                  onPressed: _toggleDemoAutoPlay,
                                  icon: Icon(_playingDemo ? Icons.pause_rounded : Icons.play_arrow_rounded),
                                  label: Text(_playingDemo ? 'Pause' : 'Voice Demo'),
                                ),
                                IconButton(
                                  tooltip: 'Next move',
                                  onPressed: () { _demoTimer?.cancel(); setState(() => _playingDemo = false); _stepDemoTo(_ply + 1, speak: true, interrupt: true); },
                                  icon: const Icon(Icons.chevron_right_rounded),
                                ),
                                IconButton(
                                  tooltip: 'End',
                                  onPressed: () { _demoTimer?.cancel(); VoiceCoach.stop(); setState(() => _playingDemo = false); _stepDemoTo(op.line.length, speak: false); },
                                  icon: const Icon(Icons.last_page_rounded),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: FilledButton.icon(
                                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFF629924)),
                                    icon: const Icon(Icons.bolt_rounded, size: 18),
                                    label: const Text('Start Drill'),
                                    onPressed: () => _resetBoardForStage(1),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 2,
                                  child: FilledButton.tonalIcon(
                                    icon: const Icon(Icons.psychology_alt_rounded, size: 18),
                                    label: const Text('Coach'),
                                    onPressed: () {
                                      _demoTimer?.cancel();
                                      VoiceCoach.stop();
                                      setState(() => _playingDemo = false);
                                      final startMoves = _ply > 0
                                          ? op.line.take(_ply).toList()
                                          : op.line.take(4).toList();
                                      Navigator.of(context).push(
                                        CoachModeScreen.buildRoute(
                                          initialMoves: startMoves,
                                          initialSide: op.side,
                                          focusOpeningTitle: op.title,
                                          enableOpeningGuide: true,
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ],
                        )
                      : _stage == 1
                          ? Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    icon: const Icon(Icons.lightbulb_outline_rounded),
                                    label: Text(_hintTier == 0 ? 'Show Piece' : 'Green Arrow'),
                                    onPressed: () => setState(() => _hintTier = (_hintTier + 1).clamp(1, 2)),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    icon: const Icon(Icons.refresh_rounded),
                                    label: const Text('Restart Drill'),
                                    onPressed: () => _resetBoardForStage(1),
                                  ),
                                ),
                              ],
                            )
                          : Column(
                              children: [
                                SizedBox(
                                  width: double.infinity,
                                  child: FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: _inDeck ? const Color(0xFF629924) : const Color(0xFFD89B2B),
                                    ),
                                    icon: Icon(_inDeck ? Icons.check_rounded : Icons.bookmark_add_rounded),
                                    label: Text(_inDeck ? 'Saved in Drill Deck' : 'Add to Drill Deck'),
                                    onPressed: _addToDeck,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        icon: const Icon(Icons.replay_rounded),
                                        label: const Text('Drill Again'),
                                        onPressed: () => _resetBoardForStage(1),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: FilledButton.icon(
                                        icon: const Icon(Icons.psychology_alt_outlined),
                                        label: const Text('Coach Spar'),
                                        onPressed: () => Navigator.of(context).push(
                                          CoachModeScreen.buildRoute(
                                            initialMoves: op.line.take(4).toList(),
                                            initialSide: op.side,
                                            focusOpeningTitle: op.title,
                                            enableOpeningGuide: true,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                ),
                const SizedBox(height: 10),

                // Tappable Move Strip
                if (op.line.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Wrap(
                      spacing: 5,
                      runSpacing: 5,
                      children: [
                        for (int i = 0; i < op.line.length; i++)
                          if (_stage == 0 || _stage == 2 || i < _ply)
                            InkWell(
                              borderRadius: BorderRadius.circular(6),
                              onTap: _stage == 0 ? () => _stepDemoTo(i + 1) : null,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(
                                  color: _ply == i + 1
                                      ? const Color(0xFF629924).withValues(alpha: 0.25)
                                      : theme.colorScheme.surfaceContainerHigh,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: _ply == i + 1 ? const Color(0xFF629924) : Colors.transparent,
                                  ),
                                ),
                                child: Text(
                                  '${i.isEven ? "${(i ~/ 2) + 1}. " : ""}${op.line[i]}',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _StagePill extends StatelessWidget {
  const _StagePill({
    required this.label,
    required this.active,
    required this.done,
    required this.onTap,
  });

  final String label;
  final bool active;
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = active
        ? const Color(0xFF629924)
        : done
            ? const Color(0xFF629924).withValues(alpha: 0.18)
            : Theme.of(context).colorScheme.surfaceContainerHigh;
    final fg = active
        ? Colors.white
        : done
            ? const Color(0xFF629924)
            : Theme.of(context).colorScheme.onSurfaceVariant;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 7),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
          child: Text(
            label,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg),
          ),
        ),
      ),
    );
  }
}

class _TreeBranch {
  const _TreeBranch({
    required this.san,
    required this.variations,
    required this.sampleEco,
    required this.sampleName,
    required this.isSharp,
  });

  final String san;
  final int variations;
  final String sampleEco;
  final String sampleName;
  final bool isSharp;
}

/// Interactive Opening Tree (Chessbook / Lotus Chess style):
/// Shows a live GREEN arrow directly on the board pointing to the top book move!
/// Users can also play straight on the board, jump Prev/Next/Start, save to Drill Deck,
/// Drill the current branch immediately, or spar in Coach Mode.
class _OpeningTreeTab extends ConsumerStatefulWidget {
  const _OpeningTreeTab({
    required this.progress,
    required this.onDeckChanged,
    required this.onDrillBranch,
  });

  final Map<String, Map<String, dynamic>> progress;
  final VoidCallback onDeckChanged;
  final void Function(RoadmapOpening opening) onDrillBranch;

  @override
  ConsumerState<_OpeningTreeTab> createState() => _OpeningTreeTabState();
}

class _OpeningTreeTabState extends ConsumerState<_OpeningTreeTab> {
  ChessboardController? _controller;
  Side _side = Side.white;
  List<String> _moves = [];
  String _styleFilter = 'all'; // 'all' | 'solid' | 'sharp'
  bool _loading = false;
  int _querySeq = 0;
  int _totalVariations = 0;
  String _currentName = 'Starting Position';
  String _currentEco = '';
  List<_TreeBranch> _branches = const [];

  @override
  void initState() {
    super.initState();
    _syncBoard();
    _queryTree();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  static bool _isSharp(String name) {
    final l = name.toLowerCase();
    return l.contains('gambit') ||
        l.contains('attack') ||
        l.contains('fried liver') ||
        l.contains('dragon') ||
        l.contains('traxler') ||
        l.contains('najdorf') ||
        l.contains('counter') ||
        l.contains('evans') ||
        l.contains('smith-morra') ||
        l.contains('budapest') ||
        l.contains('sicilian');
  }

  Position _currentPos() {
    Position p = Chess.initial;
    for (final s in _moves) {
      final mv = p.parseSan(s);
      if (mv is NormalMove) p = p.play(mv);
    }
    return p;
  }

  Move? _lastMove() {
    if (_moves.isEmpty) return null;
    Position p = Chess.initial;
    Move? last;
    for (final s in _moves) {
      final mv = p.parseSan(s);
      if (mv is NormalMove) {
        p = p.play(mv);
        last = mv;
      }
    }
    return last;
  }

  void _syncBoard() {
    final prefs = ref.read(boardPreferencesProvider);
    final pos = _currentPos();
    final data = buildGameData(
      fen: pos.fen,
      variant: Variant.standard,
      position: pos,
      playerSide: pos.turn == Side.white ? PlayerSide.white : PlayerSide.black,
      lastMove: _lastMove(),
      castlingMethod: prefs.castlingMethod,
      boardHighlights: prefs.boardHighlights,
    );
    if (_controller == null) {
      _controller = ChessboardController(game: data);
    } else {
      _controller!.updatePosition(data, resetPremove: true);
    }
  }

  List<_TreeBranch> _filteredBranches() {
    final list = _branches.where((b) {
      if (_styleFilter == 'solid') return !b.isSharp;
      if (_styleFilter == 'sharp') return b.isSharp;
      return true;
    }).toList();
    return list.isNotEmpty ? list : _branches;
  }

  Set<Shape> _treeShapes() {
    final shown = _filteredBranches();
    if (shown.isEmpty) return const {};
    final pos = _currentPos();
    final shapes = <Shape>{};
    // Primary recommended move gets a strong GREEN arrow directly on the board!
    final top = pos.parseSan(shown.first.san);
    if (top is NormalMove) {
      shapes.add(Arrow(color: ShapeColor.green.color, orig: top.from, dest: top.to));
    }
    // Optional secondary alternative gets a subtle blue arrow so users see their style choice.
    if (shown.length >= 2) {
      final alt = pos.parseSan(shown[1].san);
      if (alt is NormalMove) {
        shapes.add(Arrow(color: ShapeColor.blue.color, orig: alt.from, dest: alt.to));
      }
    }
    return shapes;
  }

  Future<void> _queryTree() async {
    final seq = ++_querySeq;
    setState(() => _loading = true);
    try {
      final db = await ref.read(openingsDatabaseProvider.future);
      final prefix = _formatMoveList(_moves);
      final rows = prefix.isEmpty
          ? await db.rawQuery('SELECT eco, name, pgn FROM openings')
          : await db.query(
              'openings',
              columns: ['eco', 'name', 'pgn'],
              where: 'pgn LIKE ?',
              whereArgs: ['$prefix%'],
            );
      int total = 0;
      String exactName = _moves.isEmpty ? 'Starting Position' : _currentName;
      String exactEco = _moves.isEmpty ? '' : _currentEco;
      final Map<String, ({int n, String eco, String name, bool sharp})> grouped = {};
      for (final r in rows) {
        final pgn = (r['pgn'] as String? ?? '').trim();
        final eco = (r['eco'] as String? ?? '').trim();
        final name = (r['name'] as String? ?? '').trim();
        final toks = _pgnTokens(pgn);
        if (toks.length < _moves.length) continue;
        bool ok = true;
        for (int i = 0; i < _moves.length; i++) {
          if (toks[i] != _moves[i]) {
            ok = false;
            break;
          }
        }
        if (!ok) continue;
        total++;
        if (toks.length == _moves.length) {
          exactName = name;
          exactEco = eco;
          continue;
        }
        final next = toks[_moves.length];
        final prev = grouped[next];
        final sharp = _isSharp(name);
        if (prev == null) {
          grouped[next] = (n: 1, eco: eco, name: name, sharp: sharp);
        } else {
          grouped[next] = (
            n: prev.n + 1,
            eco: prev.eco,
            name: prev.name,
            sharp: prev.sharp || sharp,
          );
        }
      }
      final branches = grouped.entries
          .map(
            (e) => _TreeBranch(
              san: e.key,
              variations: e.value.n,
              sampleEco: e.value.eco,
              sampleName: e.value.name,
              isSharp: e.value.sharp,
            ),
          )
          .toList()
        ..sort((a, b) => b.variations.compareTo(a.variations));
      if (mounted && seq == _querySeq) {
        setState(() {
          _loading = false;
          _totalVariations = total;
          _currentName = exactName;
          _currentEco = exactEco;
          _branches = branches;
        });
      }
    } catch (_) {
      if (mounted && seq == _querySeq) setState(() => _loading = false);
    }
  }

  void _setLine(List<String> moves, {Side? side}) {
    setState(() {
      if (side != null) _side = side;
      _moves = List<String>.from(moves);
      _syncBoard();
    });
    _queryTree();
  }

  void _pushMove(String san) {
    final pos = _currentPos();
    final mv = pos.parseSan(san);
    if (mv is NormalMove) {
      ref.read(moveFeedbackServiceProvider).replayedMove(SanMove(san, mv));
    }
    setState(() {
      _moves = [..._moves, san];
      _syncBoard();
    });
    _queryTree();
  }

  void _onBoardMove(Move rawMove) {
    if (rawMove is! NormalMove) return;
    final pos = _currentPos();
    NormalMove candidate = rawMove;
    final mover = pos.board.pieceAt(rawMove.from);
    if (mover?.role == Role.pawn &&
        candidate.promotion == null &&
        (rawMove.to.rank == Rank.eighth || rawMove.to.rank == Rank.first)) {
      candidate = NormalMove(from: rawMove.from, to: rawMove.to, promotion: Role.queen);
    }
    if (!pos.isLegal(candidate)) {
      _syncBoard();
      return;
    }
    final played = pos.makeSan(candidate);
    ref.read(moveFeedbackServiceProvider).playedMove(SanMove(played.$2, candidate));
    setState(() {
      _moves = [..._moves, played.$2];
      _syncBoard();
    });
    _queryTree();
  }

  void _popMove() {
    if (_moves.isEmpty) return;
    setState(() {
      _moves = _moves.sublist(0, _moves.length - 1);
      _syncBoard();
    });
    _queryTree();
  }

  Future<void> _saveCurrentToDeck() async {
    if (_moves.isEmpty) return;
    final id = 'tree_${_moves.join("_")}';
    await StudioStore.upsertOpeningDrill({
      'id': id,
      'title': _currentName,
      'eco': _currentEco,
      'side': _side == Side.white ? 'w' : 'b',
      'line': _moves,
      'family': 'Move Tree',
      'difficulty': '$_totalVariations vars',
      'overview': 'Built directly in the ChessMate Move Tree: ${_formatMoveList(_moves)}',
    });
    widget.onDeckChanged();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Saved "$_currentName" to your Drill Deck!')),
    );
  }

  void _drillCurrentBranch() {
    if (_moves.isEmpty) {
      final shown = _filteredBranches();
      if (shown.isEmpty) return;
      _pushMove(shown.first.san);
      return;
    }
    widget.onDrillBranch(
      RoadmapOpening(
        id: 'tree_${_moves.join("_")}',
        style: _styleFilter == 'sharp' ? OpeningStyle.aggressive : OpeningStyle.classical,
        side: _side,
        eco: _currentEco.isEmpty ? 'TREE' : _currentEco,
        title: _currentName,
        family: 'Move Tree',
        difficulty: '$_totalVariations vars',
        line: List<String>.from(_moves),
        overview: 'Drill the exact line you built in the Move Tree.',
        stepNotes: const [],
        trapTip: 'Follow the green arrow if you need a reminder.',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(boardPreferencesProvider);
    final controller = _controller;
    if (controller == null) return const SizedBox.shrink();
    final shownBranches = _filteredBranches();
    final theme = Theme.of(context);
    final key = _currentEco.isNotEmpty ? '$_currentEco:$_currentName' : _currentName;
    final stats = widget.progress[key];
    final cleanCount = stats?['clean'] as int? ?? 0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final boardSize = (constraints.maxWidth - 20).clamp(240.0, 420.0);
        return ListView(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 28),
          children: [
            // Side & Book Style Row
            Row(
              children: [
                Expanded(
                  child: SegmentedButton<Side>(
                    segments: const [
                      ButtonSegment(value: Side.white, label: Text('White')),
                      ButtonSegment(value: Side.black, label: Text('Black')),
                    ],
                    selected: {_side},
                    onSelectionChanged: (s) {
                      setState(() => _side = s.first);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Quick Starter Chips
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final op in kRoadmapOpenings.where((o) => o.side == _side && o.line.length >= 18))
                    _starterChip('${op.title.split("—").first.trim()} (${(op.line.length + 1) ~/ 2}m)', op.line),
                ],
              ),
            ),
            const SizedBox(height: 8),

            if (_moves.length >= 8) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF81B64C).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFF81B64C).withValues(alpha: 0.45)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Loaded ${( _moves.length + 1) ~/ 2} full moves (${_moves.length} plies) — tap any move below to jump:',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF81B64C)),
                    ),
                    const SizedBox(height: 4),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (int i = 0; i < _moves.length; i++)
                            Padding(
                              padding: const EdgeInsets.only(right: 4),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(4),
                                onTap: () {
                                  setState(() {
                                    _moves = _moves.sublist(0, i + 1);
                                    _syncBoard();
                                  });
                                  _queryTree();
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: i == _moves.length - 1
                                        ? const Color(0xFF81B64C)
                                        : theme.colorScheme.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    '${i.isEven ? "${(i ~/ 2) + 1}. " : ""}${_moves[i]}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: i == _moves.length - 1 ? FontWeight.w800 : FontWeight.w600,
                                      color: i == _moves.length - 1 ? Colors.white : theme.colorScheme.onSurface,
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
              ),
            ],
            // Title + Green Arrow hint banner
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: const Color(0xFFA88865),
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    child: const Icon(Icons.menu_book_rounded, color: Colors.white, size: 15),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_currentEco.isNotEmpty ? "$_currentEco · " : ""}$_currentName',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                        ),
                        Text(
                          shownBranches.isNotEmpty
                              ? 'Green arrow: ${shownBranches.first.san} (${shownBranches.first.variations} vars)${cleanCount > 0 ? " · Practiced $cleanCount×" : ""}'
                              : '$_totalVariations lines ahead · End of book',
                          style: const TextStyle(fontSize: 11.5, color: Color(0xFF629924), fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),

            // Live Official Board with GREEN Suggestion Arrow directly on the board!
            Center(
              child: BoardWidget(
                size: boardSize,
                orientation: _side,
                controller: controller,
                shapes: _treeShapes(),
                settings: prefs
                    .toBoardSettings(Variant.standard, appBrightness: theme.brightness)
                    .copyWith(enablePremoves: false, borderRadius: Styles.boardBorderRadius),
                onMove: (move, {viaDragAndDrop}) => _onBoardMove(move),
              ),
            ),
            const SizedBox(height: 8),

            // Nav Controls (Start, Prev, Next/Green Arrow, Reset)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(
                  tooltip: 'Start',
                  onPressed: _moves.isEmpty ? null : () => _setLine([]),
                  icon: const Icon(Icons.first_page_rounded),
                ),
                IconButton(
                  tooltip: 'Previous move',
                  onPressed: _moves.isEmpty ? null : _popMove,
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF629924)),
                  icon: const Icon(Icons.arrow_forward_rounded, size: 17),
                  label: Text(
                    shownBranches.isNotEmpty ? 'Play ${shownBranches.first.san}' : 'Book End',
                  ),
                  onPressed: shownBranches.isEmpty ? null : () => _pushMove(shownBranches.first.san),
                ),
                IconButton(
                  tooltip: 'Reset',
                  onPressed: () => _setLine([]),
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),

            // Tappable Move History Pills
            if (_moves.isNotEmpty) ...[
              const SizedBox(height: 4),
              Wrap(
                spacing: 5,
                runSpacing: 4,
                children: [
                  for (int i = 0; i < _moves.length; i++)
                    InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () => _setLine(_moves.sublist(0, i + 1)),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: i == _moves.length - 1
                              ? const Color(0xFF629924).withValues(alpha: 0.25)
                              : theme.colorScheme.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '${i.isEven ? "${(i ~/ 2) + 1}. " : ""}${_moves[i]}',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 8),

            // Direct Connected Actions: Drill Branch / Save / Practice w/ Coach
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFF629924)),
                    icon: const Icon(Icons.bolt_rounded, size: 16),
                    label: const Text('Drill Line', style: TextStyle(fontSize: 12)),
                    onPressed: _drillCurrentBranch,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.bookmark_add_outlined, size: 16),
                    label: const Text('Save Deck', style: TextStyle(fontSize: 12)),
                    onPressed: _moves.isEmpty ? null : _saveCurrentToDeck,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.psychology_alt_outlined, size: 16),
                    label: const Text('Coach', style: TextStyle(fontSize: 12)),
                    onPressed: () => Navigator.of(context).push(
                      CoachModeScreen.buildRoute(
                        initialMoves: _moves,
                        initialSide: _side,
                        focusOpeningTitle: _currentName,
                        enableOpeningGuide: true,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Style Filter & Next Candidate Branches
            Row(
              children: [
                const Text('Next Moves:', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                const Spacer(),
                for (final pair in [('all', 'All'), ('solid', 'Solid'), ('sharp', 'Sharp')])
                  Padding(
                    padding: const EdgeInsets.only(left: 5),
                    child: ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(pair.$2, style: const TextStyle(fontSize: 11)),
                      selected: _styleFilter == pair.$1,
                      onSelected: (_) => setState(() => _styleFilter = pair.$1),
                    ),
                  ),
              ],
            ),
            if (_loading) const Padding(padding: EdgeInsets.only(top: 6), child: LinearProgressIndicator(minHeight: 2)),
            const SizedBox(height: 6),
            for (int i = 0; i < shownBranches.length && i < 10; i++)
              Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  dense: true,
                  leading: Container(
                    width: 44,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: i == 0
                          ? const Color(0xFF629924)
                          : i == 1
                              ? const Color(0xFF3692E7)
                              : theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: Colors.white, width: 1.2),
                    ),
                    child: Text(
                      shownBranches[i].san,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 12.5,
                        color: i <= 1 ? Colors.white : theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                  title: Text(
                    shownBranches[i].sampleName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                  ),
                  subtitle: Text(
                    '${shownBranches[i].sampleEco} · ${shownBranches[i].variations} lines · ${shownBranches[i].isSharp ? "Sharp" : "Solid"}'
                    '${i == 0 ? " · Green Arrow" : i == 1 ? " · Blue Arrow" : ""}',
                    style: const TextStyle(fontSize: 11),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                  onTap: () => _pushMove(shownBranches[i].san),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _starterChip(String label, List<String> moves) {
    final active = _moves.length == moves.length &&
        List.generate(moves.length, (i) => _moves[i] == moves[i]).every((b) => b);
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label, style: const TextStyle(fontSize: 11.5)),
        selected: active,
        onSelected: (_) => _setLine(moves),
      ),
    );
  }
}
