import type {
  OnboardingProfile,
  OpeningLine,
  OpeningProgress,
  PlaystyleDNA,
  PuzzleStats,
  SavedGame,
  UserSettings,
} from '../types/chess';
import { DEFAULT_SETTINGS } from '../types/chess';

const KEYS = {
  settings: 'chessmate.settings.v1',
  games: 'chessmate.games.v1',
  openingsCustom: 'chessmate.openings.custom.v1',
  openingProgress: 'chessmate.openings.progress.v1',
  puzzleStats: 'chessmate.puzzles.stats.v1',
  completedLessons: 'chessmate.lessons.done.v1',
  onboarding: 'chessmate.onboarding.v1',
};

function safeRead<T>(key: string, fallback: T): T {
  try {
    const raw = window.localStorage.getItem(key);
    if (!raw) return fallback;
    return JSON.parse(raw) as T;
  } catch {
    return fallback;
  }
}

function safeWrite(key: string, value: unknown): void {
  try {
    window.localStorage.setItem(key, JSON.stringify(value));
  } catch {
    // ignore storage quota errors
  }
}

export function loadSettings(): UserSettings {
  return { ...DEFAULT_SETTINGS, ...safeRead<Partial<UserSettings>>(KEYS.settings, {}) };
}

export function saveSettings(settings: UserSettings): void {
  safeWrite(KEYS.settings, settings);
}

export function loadGames(): SavedGame[] {
  return safeRead<SavedGame[]>(KEYS.games, []);
}

export function saveGames(games: SavedGame[]): void {
  safeWrite(KEYS.games, games.slice(0, 60));
}

export function upsertGame(game: SavedGame): SavedGame[] {
  const existing = loadGames().filter((g) => g.id !== game.id);
  const updated = [game, ...existing].slice(0, 60);
  saveGames(updated);
  return updated;
}

export function deleteGame(gameId: string): SavedGame[] {
  const updated = loadGames().filter((g) => g.id !== gameId);
  saveGames(updated);
  return updated;
}

export function loadCustomOpenings(): OpeningLine[] {
  return safeRead<OpeningLine[]>(KEYS.openingsCustom, []);
}

export function saveCustomOpening(opening: OpeningLine): OpeningLine[] {
  const existing = loadCustomOpenings().filter((o) => o.id !== opening.id);
  const updated = [opening, ...existing];
  safeWrite(KEYS.openingsCustom, updated);
  return updated;
}

export function deleteCustomOpening(id: string): OpeningLine[] {
  const updated = loadCustomOpenings().filter((o) => o.id !== id);
  safeWrite(KEYS.openingsCustom, updated);
  return updated;
}

export function loadOpeningProgress(): Record<string, OpeningProgress> {
  return safeRead<Record<string, OpeningProgress>>(KEYS.openingProgress, {});
}

export function recordOpeningRun(openingId: string, perfect: boolean): Record<string, OpeningProgress> {
  const map = loadOpeningProgress();
  const prev: OpeningProgress = map[openingId] ?? {
    openingId,
    attempts: 0,
    correctRuns: 0,
    streak: 0,
    mastery: 0,
    nextReviewAt: Date.now(),
    lastPlayedAt: Date.now(),
  };

  const attempts = prev.attempts + 1;
  const correctRuns = prev.correctRuns + (perfect ? 1 : 0);
  const streak = perfect ? prev.streak + 1 : 0;
  const mastery = Math.max(0, Math.min(100, prev.mastery + (perfect ? 22 : -10)));
  // Spaced repetition interval in days: 0.5, 1, 3, 7, 14, 30
  const intervals = [0.5, 1, 3, 7, 14, 30];
  const days = intervals[Math.min(streak, intervals.length - 1)];

  map[openingId] = {
    openingId,
    attempts,
    correctRuns,
    streak,
    mastery,
    nextReviewAt: Date.now() + days * 24 * 60 * 60 * 1000,
    lastPlayedAt: Date.now(),
  };
  safeWrite(KEYS.openingProgress, map);
  return map;
}

export const DEFAULT_PUZZLE_STATS: PuzzleStats = {
  solvedIds: [],
  failedCount: 0,
  currentStreak: 0,
  bestStreak: 0,
  estimatedRating: 1100,
  themeStats: {},
};

export function loadPuzzleStats(): PuzzleStats {
  return { ...DEFAULT_PUZZLE_STATS, ...safeRead<Partial<PuzzleStats>>(KEYS.puzzleStats, {}) };
}

export function savePuzzleStats(stats: PuzzleStats): void {
  safeWrite(KEYS.puzzleStats, stats);
}

export function loadCompletedLessons(): string[] {
  return safeRead<string[]>(KEYS.completedLessons, []);
}

export function markLessonCompleted(lessonId: string): string[] {
  const existing = loadCompletedLessons();
  if (existing.includes(lessonId)) return existing;
  const updated = [...existing, lessonId];
  safeWrite(KEYS.completedLessons, updated);
  return updated;
}

export function loadOnboarding(): OnboardingProfile | null {
  return safeRead<OnboardingProfile | null>(KEYS.onboarding, null);
}

export function saveOnboarding(profile: OnboardingProfile): void {
  safeWrite(KEYS.onboarding, profile);
}

export function clearAllData(): void {
  Object.values(KEYS).forEach((k) => {
    try {
      window.localStorage.removeItem(k);
    } catch {
      // ignore
    }
  });
}

const MOTIF_ADVICE: Record<string, string> = {
  'Hanging Piece': 'Do a quick blunder check before moving: is every attacked piece defended?',
  'Tactical Slip': 'Scan checks, captures, and forcing threats for both sides on every turn.',
  'Missed Capture': 'Before quiet moves, look at what your opponent just left unprotected.',
  'Positional Play': 'Keep pieces active and pointed toward the center and enemy king.',
  'King Safety': 'Try castling within the first 10 moves to shelter your king.',
  'Fork': 'Watch knight hops and queen checks that attack two pieces simultaneously.',
  'Check': 'When under check, compare all legal replies before rushing.',
};

export function computePlaystyleDNA(
  games: SavedGame[],
  openingProgress: Record<string, OpeningProgress>,
  puzzleStats: PuzzleStats,
): PlaystyleDNA {
  const analyzedGames = games.filter((g) => Array.isArray(g.analysis) && g.analysis.length > 0);
  const playerMoves = analyzedGames.flatMap((g) =>
    (g.analysis ?? []).filter((m) => m.color === g.playerColor),
  );

  const avgAccuracy =
    analyzedGames.length > 0
      ? Math.round(
          analyzedGames.reduce((sum, g) => {
            const acc = g.playerColor === 'w' ? g.accuracyWhite : g.accuracyBlack;
            return sum + (acc ?? 72);
          }, 0) / analyzedGames.length,
        )
      : 0;

  // Favorite openings from all games
  const openingMap = new Map<string, { count: number; wins: number }>();
  for (const g of games) {
    const name = g.openingName || 'Standard Game';
    const curr = openingMap.get(name) ?? { count: 0, wins: 0 };
    curr.count++;
    const won =
      (g.playerColor === 'w' && g.result === '1-0') ||
      (g.playerColor === 'b' && g.result === '0-1');
    if (won) curr.wins++;
    openingMap.set(name, curr);
  }
  const favoriteOpenings = [...openingMap.entries()]
    .map(([name, d]) => ({
      name,
      count: d.count,
      winRate: Math.round((d.wins / Math.max(1, d.count)) * 100),
    }))
    .sort((a, b) => b.count - a.count)
    .slice(0, 5);

  // Blind spots from mistake/blunder moves
  const blindMap = new Map<string, number>();
  let captures = 0;
  let checks = 0;
  let blunders = 0;
  let earlyGood = 0;
  let earlyTotal = 0;
  let endgameGood = 0;
  let endgameTotal = 0;

  for (const m of playerMoves) {
    if (m.san.includes('x')) captures++;
    if (m.san.includes('+')) checks++;
    if (m.classification === 'mistake' || m.classification === 'blunder' || m.classification === 'missed_win') {
      blunders++;
      const key = m.motif || 'Tactical Slip';
      blindMap.set(key, (blindMap.get(key) ?? 0) + 1);
    }
    if (m.moveNumber <= 10) {
      earlyTotal++;
      if (m.cpLoss <= 65) earlyGood++;
    }
    if (m.moveNumber >= 28) {
      endgameTotal++;
      if (m.cpLoss <= 80) endgameGood++;
    }
  }

  const blindSpots = [...blindMap.entries()]
    .map(([motif, count]) => ({
      motif,
      count,
      advice: MOTIF_ADVICE[motif] ?? 'Pause briefly on critical moments and verify candidate moves.',
    }))
    .sort((a, b) => b.count - a.count)
    .slice(0, 4);

  const totalMoves = Math.max(1, playerMoves.length);
  const openingRuns = Object.values(openingProgress);
  const avgOpeningMastery =
    openingRuns.length > 0
      ? Math.round(openingRuns.reduce((s, o) => s + o.mastery, 0) / openingRuns.length)
      : 0;

  const aggression =
    playerMoves.length > 0
      ? Math.max(25, Math.min(95, Math.round(((captures * 1.4 + checks * 2.4) / totalMoves) * 140)))
      : 50;

  const puzzleBonus = Math.min(30, puzzleStats.solvedIds.length * 3);
  const tacticalSharpness =
    playerMoves.length > 0
      ? Math.max(25, Math.min(96, Math.round(avgAccuracy * 0.72 + puzzleBonus * 0.8)))
      : Math.min(80, 40 + puzzleBonus);

  const openingKnowledge =
    earlyTotal > 0
      ? Math.max(25, Math.min(98, Math.round((earlyGood / earlyTotal) * 70 + avgOpeningMastery * 0.3)))
      : avgOpeningMastery || 35;

  const endgameFocus =
    endgameTotal > 0
      ? Math.max(25, Math.min(95, Math.round((endgameGood / endgameTotal) * 100)))
      : 48;

  const blunderControl =
    playerMoves.length > 0
      ? Math.max(15, Math.min(98, Math.round(100 - (blunders / totalMoves) * 260)))
      : 50;

  let archetype = 'Emerging Strategist';
  let archetypeSummary = 'Play or review a couple of games so ChessMate can map your real strengths and blind spots.';

  if (analyzedGames.length > 0) {
    if (blunderControl >= 78 && openingKnowledge >= 72) {
      archetype = 'Calm Technician';
      archetypeSummary = 'You build clean positions from the opening and rarely hand away free material.';
    } else if (aggression >= 68) {
      archetype = 'Dynamic Attacker';
      archetypeSummary = 'You thrive in forcing positions full of captures, checks, and initiative.';
    } else if (tacticalSharpness >= 74) {
      archetype = 'Sharp Tactician';
      archetypeSummary = 'You spot concrete ideas quickly and convert tactical chances efficiently.';
    } else if (blunderControl < 55) {
      archetype = 'Creative Risk-Taker';
      archetypeSummary = 'You play ambitious chess—adding a 2-second blunder check before moving will spike your rating fast.';
    } else {
      archetype = 'Balanced All-Rounder';
      archetypeSummary = 'Solid fundamentals across phases. Targeted opening and mistake drills will unlock your next leap.';
    }
  }

  let recommendedAction: PlaystyleDNA['recommendedAction'] = {
    label: 'Play a Coached Game',
    reason: 'Play against the adaptive coach bot to start building your personal style profile.',
    tab: 'play',
  };

  if (blindSpots.length > 0 && blunders >= 2) {
    recommendedAction = {
      label: 'Run Mistake Lab',
      reason: `You had ${blunders} critical slips (top pattern: ${blindSpots[0].motif}). Replaying them builds instant intuition.`,
      tab: 'review',
    };
  } else if (openingKnowledge < 60) {
    recommendedAction = {
      label: 'Drill Opening Memory',
      reason: 'Strengthening your first 6–8 moves creates comfortable middlegames every game.',
      tab: 'openings',
    };
  } else if (puzzleStats.solvedIds.length < 5) {
    recommendedAction = {
      label: 'Open Interactive Lessons',
      reason: 'Short guided opening, middlegame, and endgame lessons build lasting intuition.',
      tab: 'lessons',
    };
  }

  return {
    gamesAnalyzed: analyzedGames.length,
    movesAnalyzed: playerMoves.length,
    averageAccuracy: avgAccuracy,
    dimensions: {
      aggression,
      tacticalSharpness,
      openingKnowledge,
      endgameFocus,
      blunderControl,
    },
    archetype,
    archetypeSummary,
    favoriteOpenings,
    blindSpots,
    recommendedAction,
  };
}
