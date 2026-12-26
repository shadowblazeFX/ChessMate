export type PieceColor = 'w' | 'b';
export type PieceType = 'p' | 'n' | 'b' | 'r' | 'q' | 'k';

export type NavTab =
  | 'home'
  | 'play'
  | 'online'
  | 'lessons'
  | 'review'
  | 'openings'
  | 'analysis'
  | 'dna'
  | 'legal';

export type BoardThemeId =
  | 'classic'
  | 'walnut'
  | 'slate'
  | 'tournament'
  | 'brown'
  | 'dark'
  | 'obsidian'
  | 'neon'
  | 'emerald'
  | 'marble'
  | 'sand'
  | 'coral'
  | 'ocean'
  | 'icy'
  | 'lavender'
  | 'rosewood'
  | 'forest'
  | 'midnight'
  | 'bronze'
  | 'linen';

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

export type PieceSetId =
  | 'classic'
  | 'neo'
  | 'wood'
  | 'marble'
  | 'icy'
  | 'gold'
  | 'contrast'
  | 'sepia'
  | 'ocean'
  | 'neon';

export interface PieceSetMeta {
  id: PieceSetId;
  name: string;
  filterCss: string;
}

export type CoachPersonaId = 'calm' | 'blitz' | 'gm';
export type CoachAvatarId = 'wolf' | 'gm' | 'friendly' | 'robot';
export type CoachPersonalityId = 'friendly' | 'strict' | 'funny';
export type PlayerLevelId = 'abs_beginner' | 'beginner' | 'intermediate' | 'advanced' | 'expert';
export type PlayerGoalId = 'fun' | 'improve' | 'openings' | 'master';
export type PlaystyleChoiceId = 'aggressive' | 'solid' | 'tactical' | 'unknown';

export interface OnboardingProfile {
  completed: boolean;
  playerLevel: PlayerLevelId;
  goal: PlayerGoalId;
  playstyle: PlaystyleChoiceId;
  explanationDepth: 'simple' | 'balanced' | 'concise';
  startingElo: number;
}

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
  scoreCp: number;
  mateIn: number | null;
  pvSan: string[];
  depth: number;
  source: 'local' | 'lichess' | 'stockfish';
}

export interface AnalyzedMove {
  ply: number;
  moveNumber: number;
  color: PieceColor;
  san: string;
  uci: string;
  from: string;
  to: string;
  fenBefore: string;
  fenAfter: string;
  evalBefore: number;
  evalAfter: number;
  cpLoss: number;
  bestMoveUci: string;
  bestMoveSan: string;
  classification: MoveClassification;
  explanation: string;
  motif: string;
  pvSan?: string[];
  winPctBefore?: number;
  winPctAfter?: number;
  engineDepth?: number;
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
  source: 'chessmate' | 'lichess' | 'pgn' | 'online';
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
  moves: string[];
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
  mastery: number;
  nextReviewAt: number;
  lastPlayedAt: number;
}

export type LessonCategory = 'opening' | 'middlegame' | 'endgame';

export interface LessonStep {
  fen: string;
  promptTitle: string;
  coachPrompt: string;
  expectedMoves: string[];
  replyMove?: string;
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
  solutionSan: string[];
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
  pieceSet: PieceSetId;
  soundEnabled: boolean;
  voiceEnabled: boolean;
  autoSpeak: boolean;
  voiceName: string;
  speechRate: number;
  coachPersona: CoachPersonaId;
  coachAvatar: CoachAvatarId;
  coachPersonality: CoachPersonalityId;
  coachInterrupts: boolean;
  interruptEveryMove: boolean;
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
  classic: { id: 'classic', name: 'Classic Green', light: '#eeeed2', dark: '#769656', lastMoveLight: '#f6f669', lastMoveDark: '#baca2b', selected: '#f7f769', coordLight: '#769656', coordDark: '#eeeed2' },
  walnut: { id: 'walnut', name: 'Walnut Wood', light: '#f0d9b5', dark: '#b58863', lastMoveLight: '#f4e07c', lastMoveDark: '#d2a846', selected: '#f4e07c', coordLight: '#b58863', coordDark: '#f0d9b5' },
  brown: { id: 'brown', name: 'Warm Brown', light: '#e8d5b7', dark: '#8d5b4c', lastMoveLight: '#f5dc7f', lastMoveDark: '#c48f48', selected: '#f5dc7f', coordLight: '#8d5b4c', coordDark: '#e8d5b7' },
  slate: { id: 'slate', name: 'Slate Blue', light: '#dee3e6', dark: '#6c8ba3', lastMoveLight: '#f0e78c', lastMoveDark: '#9ec07b', selected: '#e8df7e', coordLight: '#6c8ba3', coordDark: '#dee3e6' },
  tournament: { id: 'tournament', name: 'Tournament Teal', light: '#e4ebe7', dark: '#4d7c74', lastMoveLight: '#f2ec8a', lastMoveDark: '#8ab76e', selected: '#ece678', coordLight: '#4d7c74', coordDark: '#e4ebe7' },
  dark: { id: 'dark', name: 'Dark Charcoal', light: '#686b73', dark: '#393b41', lastMoveLight: '#8a8d5a', lastMoveDark: '#696c3f', selected: '#9b9e63', coordLight: '#393b41', coordDark: '#a8abb4' },
  obsidian: { id: 'obsidian', name: 'Obsidian', light: '#595f6b', dark: '#292d35', lastMoveLight: '#64804a', lastMoveDark: '#475e33', selected: '#789957', coordLight: '#292d35', coordDark: '#9fa6b5' },
  neon: { id: 'neon', name: 'Neon Cyber', light: '#283445', dark: '#131b26', lastMoveLight: '#194d3b', lastMoveDark: '#0f3629', selected: '#1f6e52', coordLight: '#67e8f9', coordDark: '#38bdf8' },
  emerald: { id: 'emerald', name: 'Emerald', light: '#d8eedf', dark: '#2f855a', lastMoveLight: '#fef08a', lastMoveDark: '#84cc16', selected: '#fde047', coordLight: '#2f855a', coordDark: '#d8eedf' },
  marble: { id: 'marble', name: 'Marble Stone', light: '#e8eaec', dark: '#94a0ad', lastMoveLight: '#f5eb9e', lastMoveDark: '#b2be79', selected: '#f5eb9e', coordLight: '#6d7885', coordDark: '#e8eaec' },
  sand: { id: 'sand', name: 'Desert Sand', light: '#f4e9d3', dark: '#c69f73', lastMoveLight: '#f9e57c', lastMoveDark: '#d6a64c', selected: '#f9e57c', coordLight: '#9e784d', coordDark: '#f4e9d3' },
  coral: { id: 'coral', name: 'Coral Clay', light: '#f5e1db', dark: '#c26e5c', lastMoveLight: '#fae17d', lastMoveDark: '#d69754', selected: '#fae17d', coordLight: '#a65645', coordDark: '#f5e1db' },
  ocean: { id: 'ocean', name: 'Deep Ocean', light: '#dcecf5', dark: '#36759c', lastMoveLight: '#f5e986', lastMoveDark: '#74b072', selected: '#f5e986', coordLight: '#2b6182', coordDark: '#dcecf5' },
  icy: { id: 'icy', name: 'Icy Frost', light: '#eef6fa', dark: '#8fb4c9', lastMoveLight: '#fcf19c', lastMoveDark: '#a7cf93', selected: '#fcf19c', coordLight: '#60869c', coordDark: '#eef6fa' },
  lavender: { id: 'lavender', name: 'Lavender', light: '#ece8f6', dark: '#8b78b3', lastMoveLight: '#f7ec94', lastMoveDark: '#b1a86d', selected: '#f7ec94', coordLight: '#6c5a94', coordDark: '#ece8f6' },
  rosewood: { id: 'rosewood', name: 'Rosewood', light: '#ebd8d6', dark: '#7d4447', lastMoveLight: '#f5de82', lastMoveDark: '#b37a46', selected: '#f5de82', coordLight: '#7d4447', coordDark: '#ebd8d6' },
  forest: { id: 'forest', name: 'Pine Forest', light: '#dbe4d7', dark: '#446348', lastMoveLight: '#e8e878', lastMoveDark: '#7ea14c', selected: '#e8e878', coordLight: '#446348', coordDark: '#dbe4d7' },
  midnight: { id: 'midnight', name: 'Midnight Gold', light: '#4e5563', dark: '#232833', lastMoveLight: '#7f7241', lastMoveDark: '#574e2b', selected: '#9c8a47', coordLight: '#d4af37', coordDark: '#c5cddb' },
  bronze: { id: 'bronze', name: 'Antique Bronze', light: '#e8ddc8', dark: '#826b49', lastMoveLight: '#f2e07c', lastMoveDark: '#b89742', selected: '#f2e07c', coordLight: '#6b5637', coordDark: '#e8ddc8' },
  linen: { id: 'linen', name: 'Soft Linen', light: '#f4f1ea', dark: '#a9a296', lastMoveLight: '#f5ea93', lastMoveDark: '#b5b869', selected: '#f5ea93', coordLight: '#7a7368', coordDark: '#f4f1ea' },
};

export const PIECE_SETS: Record<PieceSetId, PieceSetMeta> = {
  classic: { id: 'classic', name: 'CBurnett', filterCss: 'none' },
  neo: { id: 'neo', name: 'Crisp Neo', filterCss: 'contrast(1.12) saturate(0.9)' },
  wood: { id: 'wood', name: 'Carved Wood', filterCss: 'sepia(0.38) contrast(1.06)' },
  marble: { id: 'marble', name: 'Marble', filterCss: 'grayscale(0.55) contrast(1.15) brightness(1.03)' },
  icy: { id: 'icy', name: 'Frost', filterCss: 'hue-rotate(175deg) saturate(0.6) brightness(1.05)' },
  gold: { id: 'gold', name: 'Royal Gold', filterCss: 'sepia(0.55) saturate(1.45) contrast(1.08)' },
  contrast: { id: 'contrast', name: 'High Contrast', filterCss: 'contrast(1.32) saturate(0)' },
  sepia: { id: 'sepia', name: 'Vintage', filterCss: 'sepia(0.65) contrast(1.02)' },
  ocean: { id: 'ocean', name: 'Oceanic', filterCss: 'hue-rotate(160deg) saturate(0.9)' },
  neon: { id: 'neon', name: 'Cyber Glow', filterCss: 'brightness(1.1) drop-shadow(0 0 2px rgba(129,182,76,0.55))' },
};

export const COACH_AVATARS: Record<CoachAvatarId, { id: CoachAvatarId; name: string; badge: string; desc: string }> = {
  wolf: { id: 'wolf', name: 'Wolf Coach', badge: 'WF', desc: 'Sharp, encouraging mentor inspired by classic lesson coaching.' },
  gm: { id: 'gm', name: 'Grandmaster', badge: 'GM', desc: 'Calm positional sage focused on long-term plans.' },
  friendly: { id: 'friendly', name: 'Friendly Guide', badge: 'FG', desc: 'Warm, patient teacher great for beginners.' },
  robot: { id: 'robot', name: 'Coach Bot', badge: 'AI', desc: 'Crisp tactical analysis and exact calculations.' },
};

export const COACH_PERSONALITIES: Record<CoachPersonalityId, { id: CoachPersonalityId; name: string; desc: string }> = {
  friendly: { id: 'friendly', name: 'Friendly', desc: 'Supportive and gentle nudges.' },
  strict: { id: 'strict', name: 'Strict', desc: 'Direct feedback focused on discipline.' },
  funny: { id: 'funny', name: 'Funny', desc: 'Lighthearted chess humor with real lessons.' },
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
  { id: 'beginner', name: 'Maya', rating: 650, depth: 1, blunderChance: 0.28, noiseCp: 240, description: 'Friendly starter bot that leaves tactical chances open.' },
  { id: 'club', name: 'Leo', rating: 1050, depth: 2, blunderChance: 0.14, noiseCp: 130, description: 'Solid club player who develops pieces and spots simple forks.' },
  { id: 'intermediate', name: 'Nadia', rating: 1400, depth: 2, blunderChance: 0.05, noiseCp: 65, description: 'Disciplined tactician that punishes hanging pieces quickly.' },
  { id: 'strong', name: 'Viktor', rating: 1750, depth: 3, blunderChance: 0.015, noiseCp: 30, description: 'Calculates deep captures and fights hard for initiative.' },
  { id: 'master', name: 'Aria', rating: 2050, depth: 3, blunderChance: 0, noiseCp: 8, description: 'Top built-in engine strength with crisp positional evaluation.' },
];

export const DEFAULT_SETTINGS: UserSettings = {
  boardTheme: 'walnut',
  pieceSet: 'classic',
  soundEnabled: true,
  voiceEnabled: false,
  autoSpeak: false,
  voiceName: '',
  speechRate: 1,
  coachPersona: 'calm',
  coachAvatar: 'wolf',
  coachPersonality: 'friendly',
  coachInterrupts: true,
  interruptEveryMove: false,
  showEvalBar: true,
  showCoordinates: true,
  showThreatArrows: true,
  lichessUsername: '',
};
