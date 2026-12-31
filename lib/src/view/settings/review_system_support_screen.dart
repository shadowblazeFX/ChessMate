import 'package:lichess_mobile/src/model/analysis/move_classification.dart';
import 'package:lichess_mobile/src/utils/navigation.dart';
import 'package:lichess_mobile/src/utils/voice_coach.dart';
import 'package:lichess_mobile/src/view/settings/review_analysis_settings_screen.dart';
import 'package:lichess_mobile/src/widgets/list.dart';
import 'package:lichess_mobile/src/widgets/platform.dart';
import 'package:material_ui/material_ui.dart';

/// Simple, Chess.com-style Game Review support page: quick visual badge grid,
/// plain-English FAQs, and 1-tap access to Coach Vishy preview & settings.
class ReviewSystemSupportScreen extends StatelessWidget {
  const ReviewSystemSupportScreen({super.key});

  static Route<dynamic> buildRoute() {
    return buildScreenRoute<dynamic>(screen: const ReviewSystemSupportScreen());
  }

  static const _badges = <(MoveClassification, String)>[
    (MoveClassification.brilliant, 'Best sound sacrifice'),
    (MoveClassification.great, 'Only move that saves or wins'),
    (MoveClassification.best, 'Engine\'s top choice'),
    (MoveClassification.excellent, 'Almost as good as Best'),
    (MoveClassification.good, 'Solid move, small slip'),
    (MoveClassification.book, 'Known opening move'),
    (MoveClassification.forced, 'Only legal move'),
    (MoveClassification.tricky, 'Hard-to-meet practical threat'),
    (MoveClassification.inaccuracy, 'Slight slip, better existed'),
    (MoveClassification.mistake, 'Gives opponent a real edge'),
    (MoveClassification.miss, 'Missed opponent\'s error'),
    (MoveClassification.blunder, 'Big error losing the game'),
  ];

  static const _faqs = <(String, String)>[
    (
      'What makes a move Brilliant (!!)?',
      'It must be Best or Excellent (≤ 2% Expected Points loss), include a real piece or tactical pawn sacrifice, leave you equal or better, and happen when you were not already easily winning.',
    ),
    (
      'What is the difference between Miss and Blunder?',
      'A Miss means your opponent gave you a chance (a free piece, tactic, or mate) and you failed to take it. A Blunder is a serious mistake of your own that throws away a winning or equal position.',
    ),
    (
      'How is Accuracy calculated?',
      'Every move is scored from how much Expected Points (winning chance) you kept. Moves in sharp positions count more, so the final percentage reflects how well you handled key moments.',
    ),
    (
      'Does Game Review work offline?',
      'Yes. Reviews run on your phone using local Stockfish and the built-in opening book. Online tablebase lookups are skipped immediately when offline so reviews load fast.',
    ),
    (
      'What if a review feels slow on my phone?',
      'Turn on Low-RAM / Smooth Board Mode in Review, Coach & Board settings. It lowers background thread load and disables extra board glow animations.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return PlatformScaffold(
      appBar: PlatformAppBar(
        title: const Text('Game Review Help'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF81B64C).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF81B64C).withValues(alpha: 0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Understand every move in seconds',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  'Each move gets a simple badge based on how much winning chance it gained or lost — just like Chess.com.',
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.4, color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Move Badges',
            style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = 8.0;
              final itemW = (constraints.maxWidth - gap) / 2;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final (cls, shortMeaning) in _badges)
                    SizedBox(
                      width: itemW,
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.5)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 30,
                              height: 30,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: cls.color,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                cls.glyph,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    cls.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w800),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    shortMeaning,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: cs.onSurfaceVariant,
                                      height: 1.25,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 18),
          Text(
            'Common Questions',
            style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (int i = 0; i < _faqs.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  ExpansionTile(
                    tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                    childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                    title: Text(
                      _faqs[i].$1,
                      style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _faqs[i].$2,
                          style: theme.textTheme.bodySmall?.copyWith(
                            height: 1.45,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),
          ListSection(
            hasLeading: true,
            margin: EdgeInsets.zero,
            children: [
              ListTile(
                leading: const Icon(Icons.volume_up_rounded, color: Color(0xFF1BACA6)),
                title: const Text('Preview Coach Vishy Voice'),
                subtitle: const Text('Default voice across Review, Coach, Drills & Openings'),
                onTap: VoiceCoach.previewVishy,
              ),
              ListTile(
                leading: const Icon(Icons.tune_rounded, color: Color(0xFF81B64C)),
                title: const Text('Review, Coach & Board Settings'),
                subtitle: const Text('Speed, badges, voice & Low-RAM mode'),
                onTap: () => Navigator.of(context).push(ReviewAnalysisSettingsScreen.buildRoute()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
