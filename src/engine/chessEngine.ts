import { Chess, Move } from 'chess.js';
import type { BotLevel, EngineLine } from '../types/chess';

const PIECE_VALUES: Record<string, number> = {
  p: 100,
  n: 320,
  b: 335,
  r: 500,
  q: 900,
  k: 20000,
};

// Piece-square tables from White's perspective (a8 = index 0 ... h1 = index 63)
const PST_PAWN = [
  0, 0, 0, 0, 0, 0, 0, 0,
  50, 50, 50, 50, 50, 50, 50, 50,
  12, 14, 22, 32, 32, 22, 14, 12,
  6, 6, 12, 28, 28, 12, 6, 6,
  0, 0, 4, 24, 24, 4, 0, 0,
  4, -4, -8, 4, 4, -8, -4, 4,
  6, 10, 10, -20, -20, 10, 10, 6,
  0, 0, 0, 0, 0, 0, 0, 0,
];

const PST_KNIGHT = [
  -50, -40, -30, -30, -30, -30, -40, -50,
  -40, -20, 0, 2, 2, 0, -20, -40,
  -30, 4, 12, 16, 16, 12, 4, -30,
  -30, 6, 16, 22, 22, 16, 6, -30,
  -30, 2, 16, 22, 22, 16, 2, -30,
  -30, 6, 12, 16, 16, 12, 6, -30,
  -40, -20, 0, 6, 6, 0, -20, -40,
  -50, -40, -30, -30, -30, -30, -40, -50,
];

const PST_BISHOP = [
  -20, -10, -10, -10, -10, -10, -10, -20,
  -10, 2, 0, 0, 0, 0, 2, -10,
  -10, 4, 8, 12, 12, 8, 4, -10,
  -10, 2, 10, 12, 12, 10, 2, -10,
  -10, 6, 8, 12, 12, 8, 6, -10,
  -10, 10, 10, 10, 10, 10, 10, -10,
  -10, 6, 0, 0, 0, 0, 6, -10,
  -20, -10, -10, -10, -10, -10, -10, -20,
];

const PST_ROOK = [
  0, 0, 0, 2, 2, 0, 0, 0,
  6, 12, 12, 12, 12, 12, 12, 6,
  -4, 0, 0, 0, 0, 0, 0, -4,
  -4, 0, 0, 0, 0, 0, 0, -4,
  -4, 0, 0, 0, 0, 0, 0, -4,
  -4, 0, 0, 0, 0, 0, 0, -4,
  -4, 0, 0, 0, 0, 0, 0, -4,
  0, 0, 2, 8, 8, 2, 0, 0,
];

const PST_QUEEN = [
  -20, -10, -10, -4, -4, -10, -10, -20,
  -10, 0, 0, 0, 0, 0, 0, -10,
  -10, 0, 5, 5, 5, 5, 0, -10,
  -4, 0, 5, 6, 6, 5, 0, -4,
  0, 0, 5, 6, 6, 5, 0, -4,
  -10, 4, 5, 5, 5, 5, 0, -10,
  -10, 0, 4, 0, 0, 0, 0, -10,
  -20, -10, -10, -4, -4, -10, -10, -20,
];

const PST_KING_MID = [
  -30, -40, -40, -50, -50, -40, -40, -30,
  -30, -40, -40, -50, -50, -40, -40, -30,
  -30, -40, -40, -50, -50, -40, -40, -30,
  -30, -40, -40, -50, -50, -40, -40, -30,
  -20, -30, -30, -40, -40, -30, -30, -20,
  -10, -20, -20, -20, -20, -20, -20, -10,
  20, 20, 0, 0, 0, 0, 20, 20,
  20, 32, 12, 0, 0, 12, 32, 20,
];

const PST_KING_END = [
  -40, -30, -20, -10, -10, -20, -30, -40,
  -30, -15, -5, 5, 5, -5, -15, -30,
  -20, -5, 16, 22, 22, 16, -5, -20,
  -10, 5, 22, 28, 28, 22, 5, -10,
  -10, 5, 22, 28, 28, 22, 5, -10,
  -20, -5, 16, 22, 22, 16, -5, -20,
  -30, -15, -5, 5, 5, -5, -15, -30,
  -40, -30, -20, -10, -10, -20, -30, -40,
];

const PST: Record<string, number[]> = {
  p: PST_PAWN,
  n: PST_KNIGHT,
  b: PST_BISHOP,
  r: PST_ROOK,
  q: PST_QUEEN,
};

// Lightweight built-in opening book (UCI replies) for instant natural openings offline
const OPENING_BOOK: Record<string, string[]> = {
  'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1': ['e2e4', 'd2d4', 'c2c4', 'g1f3'],
  'rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1': ['e7e5', 'c7c5', 'e7e6', 'c7c6', 'd7d5'],
  'rnbqkbnr/pppppppp/8/8/3P4/8/PPP1PPPP/RNBQKBNR b KQkq - 0 1': ['d7d5', 'g8f6', 'e7e6'],
  'rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 2': ['g1f3', 'f1c4', 'b1c3'],
  'rnbqkbnr/pppp1ppp/8/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R b KQkq - 1 2': ['b8c6', 'g8f6'],
  'r1bqkbnr/pppp1ppp/2n5/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R w KQkq - 2 3': ['f1c4', 'f1b5', 'd2d4'],
  'r1bqkbnr/pppp1ppp/2n5/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R b KQkq - 3 3': ['f8c5', 'g8f6'],
  'rnbqkbnr/pp1ppppp/8/2p5/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 2': ['g1f3', 'b1c3', 'c2c3'],
  'rnbqkbnr/ppp1pppp/8/3p4/3P4/8/PPP1PPPP/RNBQKBNR w KQkq - 0 2': ['c2c4', 'g1f3', 'c1f4'],
  'rnbqkbnr/ppp1pppp/8/3p4/2PP4/8/PP2PPPP/RNBQKBNR b KQkq - 0 2': ['e7e6', 'c7c6', 'd5c4'],
};

const MATE_SCORE = 100000;

export function moveToUci(m: Move): string {
  return `${m.from}${m.to}${m.promotion ?? ''}`;
}

export function evaluatePosition(chess: Chess): number {
  if (chess.isCheckmate()) {
    return chess.turn() === 'w' ? -MATE_SCORE : MATE_SCORE;
  }
  if (chess.isDraw() || chess.isStalemate() || chess.isThreefoldRepetition() || chess.isInsufficientMaterial()) {
    return 0;
  }

  const board = chess.board();
  let whiteMaterial = 0;
  let blackMaterial = 0;
  let whiteScore = 0;
  let blackScore = 0;
  let whiteBishops = 0;
  let blackBishops = 0;
  let nonPawnCount = 0;

  for (let r = 0; r < 8; r++) {
    for (let c = 0; c < 8; c++) {
      const piece = board[r][c];
      if (!piece) continue;
      if (piece.type !== 'p' && piece.type !== 'k') nonPawnCount++;
      const idx = piece.color === 'w' ? r * 8 + c : (7 - r) * 8 + c;
      const base = PIECE_VALUES[piece.type] ?? 0;

      if (piece.type !== 'k') {
        const pstVal = PST[piece.type]?.[idx] ?? 0;
        if (piece.color === 'w') {
          whiteMaterial += base;
          whiteScore += base + pstVal;
          if (piece.type === 'b') whiteBishops++;
        } else {
          blackMaterial += base;
          blackScore += base + pstVal;
          if (piece.type === 'b') blackBishops++;
        }
      }
    }
  }

  const isEndgame = nonPawnCount <= 6 || (whiteMaterial < 1500 && blackMaterial < 1500);

  for (let r = 0; r < 8; r++) {
    for (let c = 0; c < 8; c++) {
      const piece = board[r][c];
      if (!piece || piece.type !== 'k') continue;
      const idx = piece.color === 'w' ? r * 8 + c : (7 - r) * 8 + c;
      const kScore = isEndgame ? PST_KING_END[idx] : PST_KING_MID[idx];
      if (piece.color === 'w') whiteScore += kScore;
      else blackScore += kScore;
    }
  }

  if (whiteBishops >= 2) whiteScore += 32;
  if (blackBishops >= 2) blackScore += 32;

  return whiteScore - blackScore;
}

function orderMoves(moves: Move[]): Move[] {
  return moves.sort((a, b) => {
    const scoreMove = (m: Move) => {
      let s = 0;
      if (m.captured) {
        s += 10 * (PIECE_VALUES[m.captured] ?? 0) - (PIECE_VALUES[m.piece] ?? 0);
      }
      if (m.promotion) {
        s += 800 + (PIECE_VALUES[m.promotion] ?? 0);
      }
      if (m.san.includes('+')) s += 45;
      if (m.san.includes('#')) s += 10000;
      if (m.flags.includes('k') || m.flags.includes('q')) s += 35;
      return s;
    };
    return scoreMove(b) - scoreMove(a);
  });
}

function quiescence(chess: Chess, alpha: number, beta: number, maximizing: boolean, depthLeft: number): number {
  const standPat = evaluatePosition(chess);
  if (depthLeft <= 0 || chess.isGameOver()) return standPat;

  if (maximizing) {
    if (standPat >= beta) return beta;
    if (standPat > alpha) alpha = standPat;
    const captures = orderMoves(
      chess.moves({ verbose: true }).filter((m) => Boolean(m.captured) || Boolean(m.promotion)),
    );
    for (const m of captures) {
      chess.move(m);
      const score = quiescence(chess, alpha, beta, false, depthLeft - 1);
      chess.undo();
      if (score >= beta) return beta;
      if (score > alpha) alpha = score;
    }
    return alpha;
  }

  if (standPat <= alpha) return alpha;
  if (standPat < beta) beta = standPat;
  const captures = orderMoves(
    chess.moves({ verbose: true }).filter((m) => Boolean(m.captured) || Boolean(m.promotion)),
  );
  for (const m of captures) {
    chess.move(m);
    const score = quiescence(chess, alpha, beta, true, depthLeft - 1);
    chess.undo();
    if (score <= alpha) return alpha;
    if (score < beta) beta = score;
  }
  return beta;
}

function alphabeta(
  chess: Chess,
  depth: number,
  alpha: number,
  beta: number,
  maximizing: boolean,
  ply: number,
  deadline: number,
): number {
  if (Date.now() > deadline) {
    return evaluatePosition(chess);
  }
  if (chess.isGameOver()) {
    if (chess.isCheckmate()) {
      return maximizing ? -MATE_SCORE + ply : MATE_SCORE - ply;
    }
    return 0;
  }
  if (depth <= 0) {
    return quiescence(chess, alpha, beta, maximizing, 2);
  }

  const moves = orderMoves(chess.moves({ verbose: true }));
  if (maximizing) {
    let best = -Infinity;
    for (const m of moves) {
      chess.move(m);
      const val = alphabeta(chess, depth - 1, alpha, beta, false, ply + 1, deadline);
      chess.undo();
      if (val > best) best = val;
      if (best > alpha) alpha = best;
      if (beta <= alpha) break;
    }
    return best;
  }

  let best = Infinity;
  for (const m of moves) {
    chess.move(m);
    const val = alphabeta(chess, depth - 1, alpha, beta, true, ply + 1, deadline);
    chess.undo();
    if (val < best) best = val;
    if (best < beta) beta = best;
    if (beta <= alpha) break;
  }
  return best;
}

export function analyzeLocalPosition(fen: string, depth = 2, timeBudgetMs = 650): EngineLine | null {
  const chess = new Chess(fen);
  const legal = chess.moves({ verbose: true });
  if (legal.length === 0) return null;

  const isWhite = chess.turn() === 'w';
  const deadline = Date.now() + timeBudgetMs;
  const ordered = orderMoves(legal);

  let bestMove = ordered[0];
  let bestScore = isWhite ? -Infinity : Infinity;

  for (const m of ordered) {
    chess.move(m);
    const score = alphabeta(chess, depth - 1, -Infinity, Infinity, !isWhite, 1, deadline);
    chess.undo();

    if (isWhite ? score > bestScore : score < bestScore) {
      bestScore = score;
      bestMove = m;
    }
    if (Date.now() > deadline) break;
  }

  const mateIn =
    Math.abs(bestScore) > MATE_SCORE - 100
      ? Math.sign(bestScore) * Math.ceil((MATE_SCORE - Math.abs(bestScore)) / 2)
      : null;

  return {
    bestMoveUci: moveToUci(bestMove),
    bestMoveSan: bestMove.san,
    scoreCp: bestScore,
    mateIn,
    pvSan: [bestMove.san],
    depth,
    source: 'local',
  };
}

export function pickBotMove(fen: string, level: BotLevel): Move | null {
  const chess = new Chess(fen);
  const legal = chess.moves({ verbose: true });
  if (legal.length === 0) return null;

  // Check opening book for natural varied openings
  const bookChoices = OPENING_BOOK[fen];
  if (bookChoices && Math.random() > level.blunderChance * 0.5) {
    const validBook = legal.filter((m) => bookChoices.includes(moveToUci(m)));
    if (validBook.length > 0) {
      return validBook[Math.floor(Math.random() * validBook.length)];
    }
  }

  const isWhite = chess.turn() === 'w';
  const deadline = Date.now() + (level.depth >= 3 ? 750 : 400);
  const ordered = orderMoves(legal);

  const scored: Array<{ move: Move; score: number }> = [];
  for (const m of ordered) {
    chess.move(m);
    const raw = alphabeta(chess, level.depth - 1, -Infinity, Infinity, !isWhite, 1, deadline);
    chess.undo();
    const jitter = (Math.random() * 2 - 1) * level.noiseCp;
    scored.push({ move: m, score: raw + jitter });
    if (Date.now() > deadline && scored.length >= 6) break;
  }

  scored.sort((a, b) => (isWhite ? b.score - a.score : a.score - b.score));

  if (Math.random() < level.blunderChance && scored.length > 2) {
    const poolEnd = Math.min(scored.length, 6);
    const poolStart = Math.min(1, poolEnd - 1);
    const idx = poolStart + Math.floor(Math.random() * (poolEnd - poolStart));
    return scored[idx].move;
  }

  return scored[0]?.move ?? legal[0];
}

export function computeMaterialDiff(chess: Chess): {
  whiteCaptured: string[];
  blackCaptured: string[];
  diff: number;
} {
  const startCounts: Record<string, number> = { p: 8, n: 2, b: 2, r: 2, q: 1 };
  const currentW: Record<string, number> = { p: 0, n: 0, b: 0, r: 0, q: 0 };
  const currentB: Record<string, number> = { p: 0, n: 0, b: 0, r: 0, q: 0 };

  for (const row of chess.board()) {
    for (const sq of row) {
      if (!sq || sq.type === 'k') continue;
      if (sq.color === 'w') currentW[sq.type] = (currentW[sq.type] ?? 0) + 1;
      else currentB[sq.type] = (currentB[sq.type] ?? 0) + 1;
    }
  }

  const order = ['q', 'r', 'b', 'n', 'p'];
  const whiteCaptured: string[] = [];
  const blackCaptured: string[] = [];
  let diff = 0;
  const simpleVal: Record<string, number> = { p: 1, n: 3, b: 3, r: 5, q: 9 };

  for (const t of order) {
    const missingB = Math.max(0, startCounts[t] - (currentB[t] ?? 0));
    const missingW = Math.max(0, startCounts[t] - (currentW[t] ?? 0));
    for (let i = 0; i < missingB; i++) whiteCaptured.push(t);
    for (let i = 0; i < missingW; i++) blackCaptured.push(t);
    diff += ((currentW[t] ?? 0) - (currentB[t] ?? 0)) * simpleVal[t];
  }

  return { whiteCaptured, blackCaptured, diff };
}

export function formatEvalLabel(scoreCp: number): string {
  if (Math.abs(scoreCp) > MATE_SCORE - 100) {
    const plies = Math.max(1, MATE_SCORE - Math.abs(scoreCp));
    const moves = Math.ceil(plies / 2);
    return scoreCp > 0 ? `M${moves}` : `-M${moves}`;
  }
  const pawns = scoreCp / 100;
  const sign = pawns > 0 ? '+' : '';
  return `${sign}${pawns.toFixed(1)}`;
}

export function evalToWhiteBarPercent(scoreCp: number): number {
  if (Math.abs(scoreCp) > MATE_SCORE - 100) {
    return scoreCp > 0 ? 96 : 4;
  }
  // Smooth sigmoid centered at 0cp
  const pct = 50 + 50 * Math.tanh(scoreCp / 450);
  return Math.max(4, Math.min(96, pct));
}

/**
 * Official Lichess/Chess.com logistic centipawn-to-win% conversion.
 * Expects White-perspective centipawn score (negative favors Black).
 */
export function cpToWinPercent(scoreCp: number): number {
  if (Math.abs(scoreCp) > MATE_SCORE - 100) {
    return scoreCp > 0 ? 100 : 0;
  }
  const clamped = Math.max(-2000, Math.min(2000, scoreCp));
  return 50 + 50 * (2 / (1 + Math.exp(-0.00368208 * clamped)) - 1);
}

/**
 * Official Chess.com-style per-move accuracy from win-percentage drop (0–100 scale).
 */
export function winPercentLossToAccuracy(winPctLoss: number): number {
  const loss = Math.max(0, Math.min(100, winPctLoss));
  return Math.max(0, Math.min(100, 103.1668 * Math.exp(-0.04354 * loss) - 3.1669));
}

export function cpLossToAccuracy(cpLoss: number): number {
  const winBefore = cpToWinPercent(0);
  const winAfter = cpToWinPercent(-Math.max(0, cpLoss));
  return winPercentLossToAccuracy(winBefore - winAfter);
}
