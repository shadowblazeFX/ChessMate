export type PieceColor = 'w' | 'b';
export type PieceType = 'p' | 'n' | 'b' | 'r' | 'q' | 'k';

export type NavTab = 'play' | 'lessons' | 'review' | 'openings' | 'dna';

export type BoardThemeId = 'classic' | 'walnut' | 'slate' | 'tournament';

export interface BoardTheme {
  id: BoardThemeId;
  name: string;
  light: string;
  dark: string;
  lastMoveLight: string;
  lastMoveDark: string;
  selected: string;
  coordLight: string;
  coordDark: string;
}

export type CoachPersonaId = 'calm' | 'blitz' | 'gm';

export interface CoachPersona {
  id: CoachPersonaId;
  name: string;
  role: string;
  description: string;
  rate: number;
  pitch: number;
}

export type BotLevelId = 'beginner' | 'club' | 'intermediate' | 'strong' | 'master';

export interface BotLevel {
  id: BotLevelId;
  name: string;
  rating: number;
  depth: number;
  blunderChance: number;
  noiseCp: number;
  description: string;
}

export type MoveClassification =
  | 'brilliant'
  | 'great'
  | 'best'
  | 'excellent'
  | 'good'
  | 'book'
  | 'inaccuracy'
  | 'mistake'
  | 'blunder'
  | 'missed_win';

export interface BoardArrow {
  from: string;
  to: string;
  color: string;
}

export interface SquareHighlight {
  square: string;
  color: string;
}

export interface CoachMessage {
  id: string;
  title: string;
  text: string;
  tone: 'positive' | 'neutral' | 'warning' | 'critical' | 'tip';
  moveSan?: string;
  classification?: MoveClassification;
  arrows?: BoardArrow[];
  timestamp: number;
}

export interface EngineLine {
  bestMoveUci: string;
  bestMoveSan: string;
  scoreCp: number; // White's perspective, mate ~ +/-100000
  mateIn: number | null;
  pvSan: string[];
  depth: number;
  source: 'local' | 'lichess';
}

export interface AnalyzedMove {
  ply: number; // 1-indexed
  moveNumber: number;
  color: PieceColor;
  san: string;
  uci: string;
  from: string;
  to: string;
  fenBefore: string;
  fenAfter: string;
  evalBefore: number; // White perspective cp
  evalAfter: number; // White perspective cp
  cpLoss: number; // From mover perspective (>= 0)
  bestMoveUci: string;
  bestMoveSan: string;
  classification: MoveClassification;
  explanation: string;
  motif: string;
}

export interface SavedGame {
  id: string;
  date: string;
  whiteName: string;
  blackName: string;
  playerColor: PieceColor;
  result: '1-0' | '0-1' | '1/2-1/2' | '*';
  pgn: string;
  openingName: string;
  movesCount: number;
  source: 'chessmate' | 'lichess' | 'pgn';
  accuracyWhite?: number;
  accuracyBlack?: number;
  ratingWhite?: number;
  ratingBlack?: number;
  analysis?: AnalyzedMove[];
}

export interface OpeningLine {
  id: string;
  name: string;
  eco: string;
  color: PieceColor;
  moves: string[]; // SAN sequence
  description: string;
  keyPlans: string[];
  traps: string[];
  custom?: boolean;
}

export interface OpeningProgress {
  openingId: string;
  attempts: number;
  correctRuns: number;
  streak: number;
  mastery: number; // 0-100
  nextReviewAt: number; // epoch ms
  lastPlayedAt: number;
}

export type LessonCategory = 'opening' | 'middlegame' | 'endgame';

export interface LessonStep {
  fen: string;
  promptTitle: string;
  coachPrompt: string;
  expectedMoves: string[]; // accepted SAN replies (first is primary)
  replyMove?: string; // optional opponent reply SAN after correct move
  successText: string;
  hintText: string;
  arrows?: BoardArrow[];
}

export interface ChessLesson {
  id: string;
  category: LessonCategory;
  title: string;
  level: 'Beginner' | 'Club' | 'Intermediate';
  duration: string;
  summary: string;
  takeaway: string;
  orientation: PieceColor;
  steps: LessonStep[];
}

export interface ChessPuzzle {
  id: string;
  title: string;
  theme: string;
  rating: number;
  fen: string;
  solutionSan: string[]; // alternating player, opponent, player...
  explanation: string;
  source: 'built-in' | 'lichess';
}

export interface PuzzleStats {
  solvedIds: string[];
  failedCount: number;
  currentStreak: number;
  bestStreak: number;
  estimatedRating: number;
  themeStats: Record<string, { solved: number; failed: number }>;
}

export interface UserSettings {
  boardTheme: BoardThemeId;
  soundEnabled: boolean;
  voiceEnabled: boolean;
  autoSpeak: boolean;
  voiceName: string;
  speechRate: number;
  coachPersona: CoachPersonaId;
  coachInterrupts: boolean;
  showEvalBar: boolean;
  showCoordinates: boolean;
  showThreatArrows: boolean;
  lichessUsername: string;
}

export interface PlaystyleDNA {
  gamesAnalyzed: number;
  movesAnalyzed: number;
  averageAccuracy: number;
  dimensions: {
    aggression: number;
    tacticalSharpness: number;
    openingKnowledge: number;
    endgameFocus: number;
    blunderControl: number;
  };
  archetype: string;
  archetypeSummary: string;
  favoriteOpenings: Array<{ name: string; count: number; winRate: number }>;
  blindSpots: Array<{ motif: string; count: number; advice: string }>;
  recommendedAction: {
    label: string;
    reason: string;
    tab: NavTab;
  };
}

export const BOARD_THEMES: Record<BoardThemeId, BoardTheme> = {
  classic: {
    id: 'classic',
    name: 'Classic Green',
    light: '#eeeed2',
    dark: '#769656',
    lastMoveLight: '#f6f669',
    lastMoveDark: '#baca2b',
    selected: '#f7f769',
    coordLight: '#769656',
    coordDark: '#eeeed2',
  },
  walnut: {
    id: 'walnut',
    name: 'Walnut Wood',
    light: '#f0d9b5',
    dark: '#b58863',
    lastMoveLight: '#f4e07c',
    lastMoveDark: '#d2a846',
    selected: '#f4e07c',
    coordLight: '#b58863',
    coordDark: '#f0d9b5',
  },
  slate: {
    id: 'slate',
    name: 'Slate Blue',
    light: '#dee3e6',
    dark: '#6c8ba3',
    lastMoveLight: '#f0e78c',
    lastMoveDark: '#9ec07b',
    selected: '#e8df7e',
    coordLight: '#6c8ba3',
    coordDark: '#dee3e6',
  },
  tournament: {
    id: 'tournament',
    name: 'Tournament Teal',
    light: '#e4ebe7',
    dark: '#4d7c74',
    lastMoveLight: '#f2ec8a',
    lastMoveDark: '#8ab76e',
    selected: '#ece678',
    coordLight: '#4d7c74',
    coordDark: '#e4ebe7',
  },
};

export const COACH_PERSONAS: Record<CoachPersonaId, CoachPersona> = {
  calm: {
    id: 'calm',
    name: 'Dr. Calm',
    role: 'Patient Mentor',
    description: 'Warm, encouraging explanations that focus on understanding plans.',
    rate: 0.96,
    pitch: 0.98,
  },
  blitz: {
    id: 'blitz',
    name: 'Coach Blitz',
    role: 'Tactical Trainer',
    description: 'Direct, punchy feedback focused on forcing moves and quick threats.',
    rate: 1.07,
    pitch: 1.03,
  },
  gm: {
    id: 'gm',
    name: 'GM Classic',
    role: 'Positional Master',
    description: 'Measured guidance highlighting structure, harmony, and long-term plans.',
    rate: 0.9,
    pitch: 0.92,
  },
};

export const BOT_LEVELS: BotLevel[] = [
  {
    id: 'beginner',
    name: 'Maya',
    rating: 650,
    depth: 1,
    blunderChance: 0.28,
    noiseCp: 240,
    description: 'Friendly starter bot that leaves tactical chances open.',
  },
  {
    id: 'club',
    name: 'Leo',
    rating: 1050,
    depth: 2,
    blunderChance: 0.14,
    noiseCp: 130,
    description: 'Solid club player who develops pieces and spots simple forks.',
  },
  {
    id: 'intermediate',
    name: 'Nadia',
    rating: 1400,
    depth: 2,
    blunderChance: 0.05,
    noiseCp: 65,
    description: 'Disciplined tactician that punishes hanging pieces quickly.',
  },
  {
    id: 'strong',
    name: 'Viktor',
    rating: 1750,
    depth: 3,
    blunderChance: 0.015,
    noiseCp: 30,
    description: 'Calculates deep captures and fights hard for initiative.',
  },
  {
    id: 'master',
    name: 'Aria',
    rating: 2050,
    depth: 3,
    blunderChance: 0,
    noiseCp: 8,
    description: 'Top built-in engine strength with crisp positional evaluation.',
  },
];

export const DEFAULT_SETTINGS: UserSettings = {
  boardTheme: 'classic',
  soundEnabled: true,
  voiceEnabled: true,
  autoSpeak: true,
  voiceName: '',
  speechRate: 1,
  coachPersona: 'calm',
  coachInterrupts: true,
  showEvalBar: true,
  showCoordinates: true,
  showThreatArrows: true,
  lichessUsername: '',
};
