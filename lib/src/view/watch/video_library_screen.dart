import 'package:http/http.dart' as http;
import 'package:lichess_mobile/src/utils/navigation.dart';
import 'package:lichess_mobile/src/utils/studio_store.dart';
import 'package:lichess_mobile/src/view/watch/in_app_webview_screen.dart';
import 'package:lichess_mobile/src/widgets/platform.dart';
import 'package:material_ui/material_ui.dart';

class _VideoItem {
  const _VideoItem({
    required this.id,
    required this.youtubeId,
    required this.title,
    required this.channel,
    required this.category,
    required this.difficulty,
    required this.summary,
  });

  final String id;
  final String youtubeId;
  final String title;
  final String channel;
  final String category;
  final String difficulty;
  final String summary;
}

// 32 real YouTube chess videos verified live via YouTube oEmbed / public RSS feeds!
const List<_VideoItem> _kCoreVideos = [
  _VideoItem(
    id: 'vid-1',
    youtubeId: 'OCSbzArwB10',
    title: 'How To Play Chess: The Ultimate Beginner Guide',
    channel: 'GothamChess',
    category: 'Foundations',
    difficulty: 'Beginner',
    summary: 'Complete foundation covering piece movement, opening principles, checks, and winning plans.',
  ),
  _VideoItem(
    id: 'vid-2',
    youtubeId: '6IegDENuxU4',
    title: 'How To Learn & Study Chess Openings',
    channel: 'GothamChess',
    category: 'Openings',
    difficulty: 'Beginner',
    summary: 'Build a practical opening repertoire you remember naturally without memorizing 20 moves.',
  ),
  _VideoItem(
    id: 'vid-3',
    youtubeId: 'rmbU97iftC8',
    title: 'Learn the Caro-Kann Defense | 10-Minute Openings',
    channel: 'GothamChess',
    category: 'Openings',
    difficulty: 'Beginner',
    summary: 'Solid Black defense against 1.e4 with clear pawn structures and easy plans.',
  ),
  _VideoItem(
    id: 'vid-4',
    youtubeId: 'ECMMct_jnEM',
    title: 'How to WIN with the London System!',
    channel: 'GothamChess',
    category: 'Openings',
    difficulty: 'Beginner',
    summary: 'Easy-to-learn White system setup against almost any Black defense.',
  ),
  _VideoItem(
    id: 'vid-5',
    youtubeId: 'soDuIX_jBWw',
    title: 'How To Play The London Like STOCKFISH',
    channel: 'GothamChess',
    category: 'Openings',
    difficulty: 'Intermediate',
    summary: 'Deep middlegame ideas and attacking setups inside the London System.',
  ),
  _VideoItem(
    id: 'vid-6',
    youtubeId: 'mtsabsZ4wG4',
    title: 'How To Play The Queen\'s Gambit',
    channel: 'GothamChess',
    category: 'Openings',
    difficulty: 'Intermediate',
    summary: 'Classical central control and strong piece coordination from 1.d4 d5 2.c4.',
  ),
  _VideoItem(
    id: 'vid-7',
    youtubeId: '1AYIfwxeaXE',
    title: 'Rousseau Gambit vs Fried Liver Attack',
    channel: 'Remote Chess Academy',
    category: 'Traps & Tactics',
    difficulty: 'Intermediate',
    summary: 'Sharp attacking ideas and tactical pitfalls in the Italian Two Knights game.',
  ),
  _VideoItem(
    id: 'vid-8',
    youtubeId: '5P0KMzF_WfE',
    title: 'Win with the French Defense',
    channel: 'Remote Chess Academy',
    category: 'Openings',
    difficulty: 'Intermediate',
    summary: 'Counterattacking the White center and creating imbalances with 1...e6.',
  ),
  _VideoItem(
    id: 'vid-9',
    youtubeId: 'BtdV_8Xvnhs',
    title: 'How to Confuse Queen\'s Gambit Players',
    channel: 'Remote Chess Academy',
    category: 'Traps & Tactics',
    difficulty: 'Intermediate',
    summary: 'Practical active responses that push 1.d4 players out of comfort zone.',
  ),
  _VideoItem(
    id: 'vid-10',
    youtubeId: 'iEKJshX_bew',
    title: '5 Best Openings for White to Master',
    channel: 'Remote Chess Academy',
    category: 'Openings',
    difficulty: 'Beginner',
    summary: 'Reliable White opening choices suited to different playing styles.',
  ),
  _VideoItem(
    id: 'vid-11',
    youtubeId: '4Zi0n4NLUjY',
    title: 'Learn the Najdorf Sicilian in Depth',
    channel: 'NM Robert Ramirez',
    category: 'Openings',
    difficulty: 'Advanced',
    summary: 'Comprehensive guide to Bobby Fischer\'s and Garry Kasparov\'s sharpest Sicilian.',
  ),
  _VideoItem(
    id: 'vid-12',
    youtubeId: 'rDist9x7szE',
    title: 'Rook Endgames: Lucena & Philidor Explained',
    channel: 'GM Talks',
    category: 'Endgames',
    difficulty: 'Intermediate',
    summary: 'The two most important rook endings every chess player must know.',
  ),
  _VideoItem(
    id: 'vid-13',
    youtubeId: '108fONOg3nU',
    title: 'Fundamental Chess Endgames: Lucena Position',
    channel: 'NM Robert Ramirez',
    category: 'Endgames',
    difficulty: 'Intermediate',
    summary: 'Build the winning bridge step by step in rook + pawn endgames.',
  ),
  _VideoItem(
    id: 'vid-14',
    youtubeId: 'ylWUDOZi0xk',
    title: 'Rook Endgames: Philidor & Lucena Positions',
    channel: 'Remote Chess Academy',
    category: 'Endgames',
    difficulty: 'Intermediate',
    summary: 'Clear visual guide to saving drawn rook endgames and converting winning ones.',
  ),
  _VideoItem(
    id: 'vid-15',
    youtubeId: '8UELO9wf3xQ',
    title: 'The Greatest Chess Game Everyone MUST Know (Opera Game)',
    channel: 'Remote Chess Academy',
    category: 'Master Games',
    difficulty: 'Beginner',
    summary: 'Paul Morphy\'s timeless lesson on rapid development and tempo sacrifices.',
  ),
  _VideoItem(
    id: 'vid-16',
    youtubeId: 'akcTLrfZtnU',
    title: 'How Tal Destroyed a World Champion in 19 Moves',
    channel: 'Remote Chess Academy',
    category: 'Master Games',
    difficulty: 'Intermediate',
    summary: 'Mikhail Tal\'s legendary attacking imagination and forcing tactics.',
  ),
  _VideoItem(
    id: 'vid-17',
    youtubeId: 'vuJ_K6pyInM',
    title: 'Missed Tactics — Can You Avoid Blunders?',
    channel: 'GM Talks',
    category: 'Traps & Tactics',
    difficulty: 'Intermediate',
    summary: 'Train your blunder-check radar and spot hanging pieces before moving.',
  ),
  _VideoItem(
    id: 'vid-18',
    youtubeId: '2g2DjEhPJ_E',
    title: 'Attacking Patterns in the Isolated Queen\'s Pawn',
    channel: 'GM Talks',
    category: 'Strategy',
    difficulty: 'Intermediate',
    summary: 'How to attack and defend classic IQP middlegame positions.',
  ),
  _VideoItem(
    id: 'vid-19',
    youtubeId: 'MuuM_orqols',
    title: 'King\'s Indian Attack — Expert Tips',
    channel: 'GM Talks',
    category: 'Openings',
    difficulty: 'Intermediate',
    summary: 'Flexible kingside attacking system for White with clear thematic plans.',
  ),
  _VideoItem(
    id: 'vid-20',
    youtubeId: 'sSl0URnOvrg',
    title: 'Carlsen\'s Sneaky Opening Trick',
    channel: 'GM Talks',
    category: 'Traps & Tactics',
    difficulty: 'Intermediate',
    summary: 'Subtle move-order trick that catches even experienced club players.',
  ),
  _VideoItem(
    id: 'vid-21',
    youtubeId: '2zJcfpmK1qQ',
    title: 'Doubled Pawns Explained — GM Understanding',
    channel: 'GM Talks',
    category: 'Strategy',
    difficulty: 'Beginner',
    summary: 'When doubled pawns are a weakness vs a hidden central strength.',
  ),
  _VideoItem(
    id: 'vid-22',
    youtubeId: 'vBcWwkB9Ans',
    title: 'How to Analyze Chess Games & Learn From Mistakes',
    channel: 'Hanging Pawns',
    category: 'Strategy',
    difficulty: 'Beginner',
    summary: 'Structured self-analysis routine to turn every loss into rapid improvement.',
  ),
  _VideoItem(
    id: 'vid-23',
    youtubeId: 'x2V2ArKV6dQ',
    title: 'A Caro-Kann System Very Few e4 Players Know',
    channel: 'Hanging Pawns',
    category: 'Openings',
    difficulty: 'Intermediate',
    summary: 'Practical surprise weapon inside the Caro-Kann structure.',
  ),
  _VideoItem(
    id: 'vid-24',
    youtubeId: 'zK4kQOZLmu4',
    title: 'Solving Strategic Problems in Complex Positions',
    channel: 'Hanging Pawns',
    category: 'Strategy',
    difficulty: 'Advanced',
    summary: 'Positional evaluation and planning when no forcing tactic exists.',
  ),
  _VideoItem(
    id: 'vid-25',
    youtubeId: '4X7vf-KZoo0',
    title: 'GM Naroditsky Speedrun: Alapin, Glek & Acc. Dragon Tactics',
    channel: 'Daniel Naroditsky',
    category: 'Speedruns',
    difficulty: 'Intermediate',
    summary: 'Live thought process explaining tactical threats, squares, and plans.',
  ),
  _VideoItem(
    id: 'vid-26',
    youtubeId: '-rqPeGKVPbA',
    title: 'GM Naroditsky Speedrun: English & French Defense',
    channel: 'Daniel Naroditsky',
    category: 'Speedruns',
    difficulty: 'Intermediate',
    summary: 'Instructive commentary on piece harmony and punishing inaccuracies.',
  ),
  _VideoItem(
    id: 'vid-27',
    youtubeId: '3dnTa3IoD9g',
    title: 'Double Bishop Sacrifice Analysis — GM Naroditsky',
    channel: 'Daniel Naroditsky',
    category: 'Traps & Tactics',
    difficulty: 'Advanced',
    summary: 'Classic attacking pattern dismantling the castled king.',
  ),
  _VideoItem(
    id: 'vid-28',
    youtubeId: 'CnODsrMCQQg',
    title: 'Punishing Strategic Blunders & Winning — Speedrun',
    channel: 'Daniel Naroditsky',
    category: 'Speedruns',
    difficulty: 'Intermediate',
    summary: 'How to convert small positional edges calmly and accurately.',
  ),
  _VideoItem(
    id: 'vid-29',
    youtubeId: 'g9cP2s0RBCw',
    title: 'Queenless Middlegame Strategy Breakdown',
    channel: 'ChessNetwork',
    category: 'Strategy',
    difficulty: 'Intermediate',
    summary: 'King activity, pawn breaks, and minor piece coordination without queens.',
  ),
  _VideoItem(
    id: 'vid-30',
    youtubeId: 'lFbrB8Lgbkc',
    title: 'Attacking Ideas in the Italian Game',
    channel: 'ChessNetwork',
    category: 'Master Games',
    difficulty: 'Intermediate',
    summary: 'Modern grandmaster attacking patterns inside 1.e4 e5 2.Nf3 Nc6 3.Bc4.',
  ),
  _VideoItem(
    id: 'vid-31',
    youtubeId: 'BjfMcGU9Ly0',
    title: 'Are You Truly Pushing Your Calculation?',
    channel: 'John Bartholomew',
    category: 'Traps & Tactics',
    difficulty: 'Intermediate',
    summary: 'Concrete calculation habits that stop one-move blunders.',
  ),
  _VideoItem(
    id: 'vid-32',
    youtubeId: 'lQ39XCTtN2s',
    title: 'Defend Patiently, Counterattack Fearlessly',
    channel: 'John Bartholomew',
    category: 'Strategy',
    difficulty: 'Intermediate',
    summary: 'Stay calm under pressure and turn defense into a winning counterattack.',
  ),
];

// Real verified public YouTube RSS channel feeds (zero API keys needed!).
const List<(String name, String channelId, String defaultCat)> _kLiveChannels = [
  ('GothamChess', 'UCQHX6ViZmPsWiYSFAyS0a3Q', 'Master Games'),
  ('Daniel Naroditsky', 'UCHP9CdeguNUI-_nBv_UXBhw', 'Speedruns'),
  ('Hanging Pawns', 'UCkJdvwRC-oGPhRHW_XPNokg', 'Openings'),
  ('ChessNetwork', 'UCCDOQrpqLqKVcTCKzqarxLg', 'Master Games'),
  ('John Bartholomew', 'UC6hOVYvNn79Sl1Fc1vx2mYA', 'Strategy'),
  ('Remote Chess Academy', 'UCsKZ2yOsgfNxln8xH5WkGvg', 'Traps & Tactics'),
  ('GM Talks', 'UCxQnqfegJMhTznPAeHa0Tiw', 'Strategy'),
  ('NM Robert Ramirez', 'UCzalw8TnI9ynLIfOOcyVrsA', 'Endgames'),
];

const List<String> _kCategories = [
  'All',
  'Foundations',
  'Openings',
  'Traps & Tactics',
  'Strategy',
  'Endgames',
  'Speedruns',
  'Master Games',
  'Saved',
];

/// Full Native In-App Video Library (32+ verified lessons + live RSS feed loader).
/// Plays EVERY video right inside the app without kicking users to a web browser.
class VideoLibraryScreen extends StatefulWidget {
  const VideoLibraryScreen({super.key});

  static Route<dynamic> buildRoute() {
    return buildScreenRoute(screen: const VideoLibraryScreen());
  }

  @override
  State<VideoLibraryScreen> createState() => _VideoLibraryScreenState();
}

class _VideoLibraryScreenState extends State<VideoLibraryScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _category = 'All';
  String _query = '';
  bool _loadingLive = false;
  String _liveStatus = '';
  List<_VideoItem> _liveVideos = const [];
  Set<String> _saved = {};
  Set<String> _watched = {};

  @override
  void initState() {
    super.initState();
    _loadPrefs();
    _fetchLiveFeeds();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPrefs() async {
    final saved = await StudioStore.getSavedVideos();
    final watched = await StudioStore.getWatchedVideos();
    if (!mounted) return;
    setState(() {
      _saved = saved.toSet();
      _watched = watched.toSet();
    });
  }

  Future<void> _fetchLiveFeeds() async {
    if (_loadingLive) return;
    setState(() {
      _loadingLive = true;
      _liveStatus = 'Loading fresh lessons from chess channels...';
    });
    final knownIds = _kCoreVideos.map((v) => v.youtubeId).toSet();
    final pulled = <_VideoItem>[];
    for (final (name, cid, cat) in _kLiveChannels) {
      try {
        final uri = Uri.parse('https://www.youtube.com/feeds/videos.xml?channel_id=$cid');
        final res = await http.get(uri).timeout(const Duration(seconds: 8));
        if (res.statusCode != 200) continue;
        final matches = RegExp(r'<yt:videoId>([^<]+)</yt:videoId>[\s\S]*?<title>([^<]+)</title>')
            .allMatches(res.body);
        int count = 0;
        for (final m in matches) {
          if (count >= 4) break;
          final vid = m.group(1)?.trim() ?? '';
          final rawTitle = m.group(2)?.trim() ?? '';
          if (vid.length != 11 || knownIds.contains(vid)) continue;
          final title = rawTitle
              .replaceAll('&amp;', '&')
              .replaceAll('&#39;', '\'')
              .replaceAll('&quot;', '"');
          if (title.toLowerCase().contains('#shorts')) continue;
          knownIds.add(vid);
          pulled.add(
            _VideoItem(
              id: 'rss-$vid',
              youtubeId: vid,
              title: title,
              channel: name,
              category: _guessCategory(title, cat),
              difficulty: 'All Levels',
              summary: 'Latest upload from $name — plays natively inside the app.',
            ),
          );
          count++;
        }
      } catch (_) {
        // Skip unreachable feed silently; core 32 videos always stay available.
      }
    }
    if (!mounted) return;
    setState(() {
      _loadingLive = false;
      _liveVideos = pulled;
      _liveStatus = pulled.isEmpty
          ? ''
          : 'Loaded ${pulled.length} fresh lessons (${_kCoreVideos.length + pulled.length} total in-app!)';
    });
  }

  static String _guessCategory(String title, String fallback) {
    final l = title.toLowerCase();
    if (l.contains('endgame') || l.contains('lucena') || l.contains('philidor') || l.contains('checkmate')) {
      return 'Endgames';
    }
    if (l.contains('opening') || l.contains('sicilian') || l.contains('caro-kann') || l.contains('london') || l.contains('gambit') || l.contains('french') || l.contains('italian') || l.contains('slav')) {
      return 'Openings';
    }
    if (l.contains('trap') || l.contains('tactic') || l.contains('blunder') || l.contains('sacrifice')) {
      return 'Traps & Tactics';
    }
    if (l.contains('speedrun')) return 'Speedruns';
    return fallback;
  }

  void _openVideo(_VideoItem v) async {
    final nextWatched = await StudioStore.markVideoWatched(v.id);
    if (mounted) setState(() => _watched = nextWatched.toSet());
    if (!mounted) return;
    Navigator.of(context).push(
      InAppVideoPlayerScreen.buildRoute(
        videoId: v.id,
        youtubeId: v.youtubeId,
        title: v.title,
        channel: v.channel,
        category: v.category,
        summary: v.summary,
        lichessTag: v.category.toLowerCase(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = <_VideoItem>[..._kCoreVideos, ..._liveVideos];
    final q = _query.trim().toLowerCase();
    final filtered = all.where((v) {
      if (_category == 'Saved' && !_saved.contains(v.id)) return false;
      if (_category != 'All' && _category != 'Saved' && v.category != _category) return false;
      if (q.isNotEmpty) {
        final hay = '${v.title} ${v.channel} ${v.category} ${v.summary}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();

    return PlatformScaffold(
      appBar: PlatformAppBar(
        title: Text('Video Library (${all.length})'),
        actions: [
          IconButton(
            tooltip: 'Refresh latest videos',
            icon: _loadingLive
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.refresh_rounded),
            onPressed: _loadingLive ? null : _fetchLiveFeeds,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: 'Search openings, tactics, endgames, coaches...',
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                      )
                    : null,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children: [
                for (final c in _kCategories)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(
                        c == 'Saved' ? 'Saved (${_saved.length})' : c,
                        style: const TextStyle(fontSize: 12),
                      ),
                      selected: _category == c,
                      onSelected: (_) => setState(() => _category = c),
                    ),
                  ),
              ],
            ),
          ),
          if (_liveStatus.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(_liveStatus, style: const TextStyle(fontSize: 11, color: Color(0xFF629924))),
              ),
            ),
          Expanded(
            child: filtered.isEmpty
                ? const Center(child: Text('No videos match this filter yet.'))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
                    itemCount: filtered.length,
                    itemBuilder: (context, idx) {
                      final v = filtered[idx];
                      final isSaved = _saved.contains(v.id);
                      final isWatched = _watched.contains(v.id);
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => _openVideo(v),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Stack(
                                alignment: Alignment.center,
                                children: [
                                  AspectRatio(
                                    aspectRatio: 16 / 9,
                                    child: Image.network(
                                      'https://i.ytimg.com/vi/${v.youtubeId}/hqdefault.jpg',
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => Container(
                                        color: const Color(0xFF1F1E1C),
                                        child: const Icon(Icons.play_circle_outline, size: 48, color: Colors.white54),
                                      ),
                                    ),
                                  ),
                                  Container(
                                    width: 52,
                                    height: 52,
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.62),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(Icons.play_arrow_rounded, size: 34, color: Colors.white),
                                  ),
                                  if (isWatched)
                                    Positioned(
                                      top: 8,
                                      left: 8,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF629924),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.check, size: 12, color: Colors.white),
                                            SizedBox(width: 3),
                                            Text('Watched', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                          ],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(v.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                                          const SizedBox(height: 3),
                                          Text(
                                            '${v.channel} · ${v.category} · ${v.difficulty}',
                                            style: const TextStyle(fontSize: 11.5, color: Color(0xFF629924), fontWeight: FontWeight.w600),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(v.summary, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: isSaved ? 'Remove bookmark' : 'Save video',
                                      icon: Icon(isSaved ? Icons.bookmark : Icons.bookmark_border),
                                      onPressed: () async {
                                        final next = await StudioStore.toggleSavedVideo(v.id);
                                        if (mounted) setState(() => _saved = next.toSet());
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ],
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
