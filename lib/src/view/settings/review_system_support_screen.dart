import 'package:lichess_mobile/src/model/analysis/move_classification.dart';
import 'package:lichess_mobile/src/utils/navigation.dart';
import 'package:lichess_mobile/src/view/settings/review_analysis_settings_screen.dart';
import 'package:lichess_mobile/src/widgets/list.dart';
import 'package:lichess_mobile/src/widgets/platform.dart';
import 'package:material_ui/material_ui.dart';

/// In-app ChessMate Review System Support page documenting Chess.com-aligned
/// Expected Points thresholds, what each move badge actually means, phase grades,
/// and offline fast-review behavior.
class ReviewSystemSupportScreen extends StatelessWidget {
  const ReviewSystemSupportScreen({super.key});

  static Route<dynamic> buildRoute() {
    return buildScreenRoute<dynamic>(screen: const ReviewSystemSupportScreen());
  }

  static const _badgeDetails = <(MoveClassification, String, String)>[
    (
      MoveClassification.brilliant,
      'Best / Excellent (≤ 2.0% EP loss) + real sacrifice',
      'A bold, sound piece or tactical pawn sacrifice that leaves you equal or better (≥ 50% EP) when you were not already completely winning without it.',
    ),
    (
      MoveClassification.great,
      'Engine top choice + only critical move',
      'Changes or saves the outcome: turns a losing position into a draw, an equal position into a win, or finds the sole move holding a winning edge.',
    ),
    (
      MoveClassification.tricky,
      '> 2.0% EP loss (Good / Inaccuracy) + unique threat',
      'An OK move (≥ 42% EP) posing a practical fork, pin, bait, or attack that the engine top move does not share. Toggle off for classic 11-badge mode.',
    ),
    (
      MoveClassification.best,
      '0.0% EP loss (engine top choice)',
      'Matches the strongest move found by Stockfish. Also covers single legal moves when Forced (→) is turned off.',
    ),
    (
      MoveClassification.excellent,
      '0.0% – 2.0% EP loss',
      'Nearly identical in strength to the engine top choice, keeping virtually all winning chances.',
    ),
    (
      MoveClassification.good,
      '> 2.0% – 5.0% EP loss',
      'A solid, playable move that keeps the position on track even though a slightly stronger option existed.',
    ),
    (
      MoveClassification.book,
      'Opening database theory (clean eval)',
      'Recognized opening theory that keeps evaluation sound. Dubious gambit blunders are still graded on merit.',
    ),
    (
      MoveClassification.forced,
      'Only 1 legal move (optional)',
      'No other legal move existed. Hidden by default to match Chess.com 11-badge mode (counts as Best).',
    ),
    (
      MoveClassification.inaccuracy,
      '> 5.0% – 10.0% EP loss',
      'Slightly compromises control, king safety, or initiative without throwing the game away.',
    ),
    (
      MoveClassification.mistake,
      '> 10.0% – 20.0% EP loss',
      'A clear error that noticeably worsens your evaluation or drops an advantage.',
    ),
    (
      MoveClassification.miss,
      'Failed to punish opponent error / forced mate',
      'Overlooked a winning tactic or checkmate right after an opponent slip while avoiding a self-inflicted collapse below 35% EP.',
    ),
    (
      MoveClassification.blunder,
      '≥ 20.0% EP loss (or allows forced mate)',
      'A severe error that drops decisive material, walks into a mating net, or turns the game sharply against you.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return PlatformScaffold(
      appBar: PlatformAppBar(title: const Text('Review System Support')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          ListSection(
            header: const Text('How Move Review Works'),
            hasLeading: false,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Chess.com-Aligned Expected Points Model',
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Engine evaluations are converted into Expected Points (0% losing, 50% equal, 100% winning) using a rating-aware curve. An extra pawn counts more for higher-rated players than for beginners. Moves are classified by how many expected points are lost compared to the best move, plus tactical context for Brilliant, Great, Tricky, Miss, Book, and Forced.',
                      style: theme.textTheme.bodySmall?.copyWith(height: 1.45, color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'All toggles (11/12-badge mode, Eval Bar, Move Badges, Voice Coach, and Brilliant & Tricky sound effects) stay synced across both Game Review and Coach Mode.',
                      style: theme.textTheme.bodySmall?.copyWith(height: 1.45, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          ListSection(
            header: const Text('Move Classifications & Meanings'),
            hasLeading: false,
            children: [
              for (final (cls, rule, meaning) in _badgeDetails)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: cls.color.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: cls.color.withValues(alpha: 0.45)),
                        ),
                        child: Text(
                          cls.glyph,
                          style: TextStyle(
                            color: cls.color,
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  cls.label,
                                  style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  '· $rule',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: cls.color,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              meaning,
                              style: theme.textTheme.bodySmall?.copyWith(
                                height: 1.4,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          ListSection(
            header: const Text('Accuracy, Phases & Key Moments'),
            hasLeading: false,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Accuracy (CAPS2-Style)',
                      style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Moves are scored exponentially from Expected Points loss and blended 50/50 between volatility-weighted mean and harmonic mean, so critical swings matter most.',
                      style: theme.textTheme.bodySmall?.copyWith(height: 1.4, color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Game Phases & Tactics',
                      style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Summary grades separate Opening (book theory), Middlegame, and Endgame accuracy alongside a length-normalized Tactics rating based on Blunders and Misses per move.',
                      style: theme.textTheme.bodySmall?.copyWith(height: 1.4, color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Key Moments',
                      style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Jump straight to turning points labeled as Last Book Move, Brilliant Find, Great Find, Tricky Threat, Missed Win, Mistake, or Blunder.',
                      style: theme.textTheme.bodySmall?.copyWith(height: 1.4, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          ListSection(
            header: const Text('Offline Mode & Fast Review Loading'),
            hasLeading: false,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Instant Offline Analysis',
                      style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Game Review runs on your device with local Stockfish and local opening data. When offline, online Syzygy tablebase and Opening Explorer lookups are skipped immediately with zero waiting, and Voice Coach uses instant on-device TTS.',
                      style: theme.textTheme.bodySmall?.copyWith(height: 1.4, color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'No More 99% Freeze',
                      style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'The loading screen tracks every stage live — Evaluating moves, Checking critical moments, and Preparing coach notes — with strict time budgets on Pass 2 and sacrifice checks so reviews finish reliably even on long games or offline devices.',
                      style: theme.textTheme.bodySmall?.copyWith(height: 1.4, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              ListTile(
                leading: const Icon(Icons.tune_rounded, color: Color(0xFF81B64C)),
                title: const Text('Open Review, Coach & Board Studio'),
                subtitle: const Text('Change depth, speed, 11/12-badge toggles & voice'),
                onTap: () => Navigator.of(context).push(ReviewAnalysisSettingsScreen.buildRoute()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
