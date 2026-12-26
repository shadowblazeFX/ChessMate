import { Chess, Move, Square } from 'chess.js';
import type {
  BoardArrow,
  CoachMessage,
  CoachPersonaId,
  MoveClassification,
  PieceColor,
} from '../types/chess';

const PIECE_NAME: Record<string, string> = {
  p: 'pawn',
  n: 'knight',
  b: 'bishop',
  r: 'rook',
  q: 'queen',
  k: 'king',
};

const PIECE_VAL: Record<string, number> = {
  p: 1,
  n: 3,
  b: 3,
  r: 5,
  q: 9,
  k: 100,
};

const CENTER_SQUARES = new Set(['d4', 'e4', 'd5', 'e5']);

export const CLASSIFICATION_META: Record<
  MoveClassification,
  { label: string; symbol: string; color: string; bg: string }
> = {
  brilliant: { label: 'Brilliant', symbol: '!!', color: '#26c2a3', bg: 'rgba(38,194,163,0.18)' },
  great: { label: 'Great', symbol: '!', color: '#5c8bb0', bg: 'rgba(92,139,176,0.18)' },
  best: { label: 'Best', symbol: '★', color: '#81b64c', bg: 'rgba(129,182,76,0.18)' },
  excellent: { label: 'Excellent', symbol: '✓', color: '#96bc4b', bg: 'rgba(150,188,75,0.16)' },
  good: { label: 'Good', symbol: '○', color: '#97af8b', bg: 'rgba(151,175,139,0.14)' },
  book: { label: 'Book', symbol: 'B', color: '#a88865', bg: 'rgba(168,136,101,0.18)' },
  inaccuracy: { label: 'Inaccuracy', symbol: '?!', color: '#f7c631', bg: 'rgba(247,198,49,0.18)' },
  mistake: { label: 'Mistake', symbol: '?', color: '#e6912c', bg: 'rgba(230,145,44,0.18)' },
  missed_win: { label: 'Miss', symbol: '×', color: '#df6b35', bg: 'rgba(223,107,53,0.18)' },
  blunder: { label: 'Blunder', symbol: '??', color: '#ca3431', bg: 'rgba(202,52,49,0.20)' },
};

export function classifyMove(
  cpLoss: number,
  evalBefore: number,
  evalAfter: number,
  moverColor: PieceColor,
  isBook = false,
  meta?: { isCapture?: boolean; isCheck?: boolean; isSacrifice?: boolean },
): MoveClassification {
  if (isBook) return 'book';
  const beforeForMover = moverColor === 'w' ? evalBefore : -evalBefore;
  const afterForMover = moverColor === 'w' ? evalAfter : -evalAfter;
  const swing = afterForMover - beforeForMover;

  if (beforeForMover > 320 && afterForMover < 80) return 'missed_win';
  if (meta?.isSacrifice && cpLoss <= 30 && afterForMover >= -40) return 'brilliant';
  if (cpLoss <= 12 && (swing >= 90 || (meta?.isCheck && afterForMover > 150))) return 'great';
  if (cpLoss <= 18) return 'best';
  if (cpLoss <= 40) return 'excellent';
  if (cpLoss <= 70) return 'good';
  if (cpLoss <= 135) return 'inaccuracy';
  if (cpLoss <= 270) return 'mistake';
  return 'blunder';
}

/**
 * Official Chess.com-style move classification from real Stockfish win% drop.
 */
export function classifyMoveByWinPct(params: {
  winPctBeforeForMover: number;
  winPctAfterForMover: number;
  isBestMove: boolean;
  isBook: boolean;
  isSacrifice?: boolean;
  isCheck?: boolean;
  secondBestWinPctGap?: number;
}): MoveClassification {
  const {
    winPctBeforeForMover,
    winPctAfterForMover,
    isBestMove,
    isBook,
    isSacrifice,
    secondBestWinPctGap,
  } = params;

  if (isBook) return 'book';

  const loss = Math.max(0, winPctBeforeForMover - winPctAfterForMover);

  // Missed a winning tactical chance
  if (winPctBeforeForMover >= 78 && winPctAfterForMover <= 52) {
    return 'missed_win';
  }

  // Real Brilliant (!!): genuine piece sacrifice that stays strong
  if (isSacrifice && loss <= 2.5 && winPctAfterForMover >= 48) {
    return 'brilliant';
  }

  // Real Great (!): only winning/holding move when #2 move is significantly worse
  if (isBestMove && typeof secondBestWinPctGap === 'number' && secondBestWinPctGap >= 14 && winPctAfterForMover >= 48) {
    return 'great';
  }

  if (isBestMove || loss <= 1.2) return 'best';
  if (loss <= 3.5) return 'excellent';
  if (loss <= 7.5) return 'good';
  if (loss <= 14.5) return 'inaccuracy';
  if (loss <= 25) return 'mistake';
  return 'blunder';
}

export function estimatePerformanceRating(accuracy: number, movesCount: number): number {
  const clampedAcc = Math.max(25, Math.min(99, accuracy || 50));
  const raw = Math.round((450 + Math.pow(clampedAcc / 100, 1.85) * 2150) / 25) * 25;
  if (movesCount < 10) return Math.min(1800, raw);
  return Math.max(400, Math.min(2650, raw));
}

export function computePhaseLabel(avgCpLoss: number): { label: string; color: string } {
  if (avgCpLoss <= 35) return { label: 'Strong', color: '#81b64c' };
  if (avgCpLoss <= 80) return { label: 'Solid', color: '#96bc4b' };
  if (avgCpLoss <= 145) return { label: 'Mixed', color: '#f7c631' };
  return { label: 'Needs Work', color: '#e6912c' };
}

export function findHangingPieces(chess: Chess, color: PieceColor): Array<{ square: Square; piece: string; attacker: Square | null }> {
  const opponent: PieceColor = color === 'w' ? 'b' : 'w';
  const result: Array<{ square: Square; piece: string; attacker: Square | null }> = [];
  const board = chess.board();

  for (let r = 0; r < 8; r++) {
    for (let c = 0; c < 8; c++) {
      const sq = board[r][c];
      if (!sq || sq.color !== color || sq.type === 'k') continue;
      const square = sq.square as Square;
      const attackers = chess.attackers(square, opponent);
      if (attackers.length === 0) continue;
      const defenders = chess.attackers(square, color);

      if (defenders.length === 0) {
        result.push({ square, piece: sq.type, attacker: attackers[0] ?? null });
      } else {
        // Check if attacked by a strictly lower-value piece
        const minAttackerVal = Math.min(
          ...attackers.map((a) => PIECE_VAL[chess.get(a)?.type ?? 'q'] ?? 9),
        );
        if (minAttackerVal < (PIECE_VAL[sq.type] ?? 0)) {
          result.push({ square, piece: sq.type, attacker: attackers[0] ?? null });
        }
      }
    }
  }
  return result.sort((a, b) => (PIECE_VAL[b.piece] ?? 0) - (PIECE_VAL[a.piece] ?? 0));
}

export function detectForkTargetCount(chess: Chess, movedSquare: Square, moverColor: PieceColor): Square[] {
  const opponent: PieceColor = moverColor === 'w' ? 'b' : 'w';
  const targets: Square[] = [];
  const board = chess.board();
  for (let r = 0; r < 8; r++) {
    for (let c = 0; c < 8; c++) {
      const sq = board[r][c];
      if (!sq || sq.color !== opponent) continue;
      if (sq.type === 'p') continue;
      const attackers = chess.attackers(sq.square as Square, moverColor);
      if (attackers.includes(movedSquare)) {
        targets.push(sq.square as Square);
      }
    }
  }
  return targets;
}

function detectMotifForMove(
  fenBefore: string,
  move: Move,
  bestMoveSan: string,
  cpLoss: number,
): { motif: string; detail: string; arrows: BoardArrow[] } {
  const after = new Chess(fenBefore);
  after.move(move.san);
  const arrows: BoardArrow[] = [];

  if (after.isCheckmate()) {
    return { motif: 'Checkmate', detail: `Delivers checkmate with ${move.san}!`, arrows };
  }

  const hangingOwn = findHangingPieces(after, move.color);
  if (cpLoss >= 120 && hangingOwn.length > 0) {
    const h = hangingOwn[0];
    if (h.attacker) {
      arrows.push({ from: h.attacker, to: h.square, color: '#e04f4b' });
    }
    return {
      motif: 'Hanging Piece',
      detail: `Your ${PIECE_NAME[h.piece]} on ${h.square} is exposed to capture.`,
      arrows,
    };
  }

  const forkTargets = detectForkTargetCount(after, move.to as Square, move.color);
  if (forkTargets.length >= 2 && !move.captured) {
    forkTargets.forEach((t) => arrows.push({ from: move.to, to: t, color: '#81b64c' }));
    return {
      motif: 'Fork',
      detail: `Your ${PIECE_NAME[move.piece]} hits both ${forkTargets[0]} and ${forkTargets[1]}.`,
      arrows,
    };
  }

  if (move.san.includes('+')) {
    return {
      motif: 'Check',
      detail: `Forces the enemy king to react right away.`,
      arrows,
    };
  }

  if (move.flags.includes('k') || move.flags.includes('q')) {
    return {
      motif: 'King Safety',
      detail: `Tucks your king away safely and brings your rook into play.`,
      arrows,
    };
  }

  if (cpLoss >= 160) {
    if (after.inCheck() === false) {
      const oppHanging = findHangingPieces(new Chess(fenBefore), move.color === 'w' ? 'b' : 'w');
      if (oppHanging.length > 0) {
        return {
          motif: 'Missed Capture',
          detail: `There was a strong tactical chance around ${oppHanging[0].square}. Try looking at ${bestMoveSan}.`,
          arrows,
        };
      }
    }
    return {
      motif: 'Tactical Slip',
      detail: `${bestMoveSan} kept much stronger control of the position.`,
      arrows,
    };
  }

  if (move.captured) {
    return {
      motif: 'Trade / Capture',
      detail: `Captures the ${PIECE_NAME[move.captured]} on ${move.to}.`,
      arrows,
    };
  }

  if (CENTER_SQUARES.has(move.to)) {
    return {
      motif: 'Center Control',
      detail: `Claims key central space on ${move.to}.`,
      arrows,
    };
  }

  if ((move.piece === 'n' || move.piece === 'b') && (move.from[1] === '1' || move.from[1] === '8')) {
    return {
      motif: 'Development',
      detail: `Brings your ${PIECE_NAME[move.piece]} into an active square.`,
      arrows,
    };
  }

  return {
    motif: 'Positional Play',
    detail: `Keeps your position flexible and coordinated.`,
    arrows,
  };
}

function applyPersonaTone(persona: CoachPersonaId, base: string, classification: MoveClassification): string {
  if (persona === 'blitz') {
    if (classification === 'blunder' || classification === 'mistake') return `Watch out! ${base}`;
    if (classification === 'best' || classification === 'brilliant') return `Sharp! ${base}`;
    return base;
  }
  if (persona === 'gm') {
    if (classification === 'best' || classification === 'great') return `Principled choice. ${base}`;
    if (classification === 'blunder' || classification === 'mistake') return `This concedes an important advantage. ${base}`;
    return base;
  }
  // Dr. Calm default
  if (classification === 'blunder' || classification === 'mistake') return `Hold on a moment — ${base.charAt(0).toLowerCase()}${base.slice(1)}`;
  if (classification === 'best' || classification === 'brilliant') return `Nice one! ${base}`;
  if (classification === 'inaccuracy') return `Almost there. ${base}`;
  return base;
}

export function buildMoveExplanation(
  fenBefore: string,
  move: Move,
  bestMoveSan: string,
  cpLoss: number,
  classification: MoveClassification,
  persona: CoachPersonaId = 'calm',
): { title: string; text: string; motif: string; arrows: BoardArrow[] } {
  const { motif, detail, arrows } = detectMotifForMove(fenBefore, move, bestMoveSan, cpLoss);
  const meta = CLASSIFICATION_META[classification];

  let raw = detail;
  if (classification === 'inaccuracy' && bestMoveSan && bestMoveSan !== move.san) {
    raw = `${detail} ${bestMoveSan} would have been a bit more accurate.`;
  } else if ((classification === 'mistake' || classification === 'blunder' || classification === 'missed_win') && bestMoveSan && bestMoveSan !== move.san) {
    raw = `${detail} Consider ${bestMoveSan} instead.`;
  }

  return {
    title: `${move.san} · ${meta.label}`,
    text: applyPersonaTone(persona, raw, classification),
    motif,
    arrows,
  };
}

export function buildPreMoveWarning(
  fenBefore: string,
  move: Move,
  bestMoveUci: string,
  bestMoveSan: string,
  cpLoss: number,
  persona: CoachPersonaId,
): CoachMessage | null {
  if (cpLoss < 155) return null;
  const classification: MoveClassification = cpLoss >= 260 ? 'blunder' : 'mistake';
  const { text, arrows } = buildMoveExplanation(fenBefore, move, bestMoveSan, cpLoss, classification, persona);

  const hintArrow: BoardArrow[] = bestMoveUci.length >= 4
    ? [{ from: bestMoveUci.slice(0, 2), to: bestMoveUci.slice(2, 4), color: '#81b64c' }]
    : [];

  return {
    id: `warn-${Date.now()}`,
    title: classification === 'blunder' ? 'Coach Pause · Big Threat' : 'Coach Pause · Double Check',
    text,
    tone: classification === 'blunder' ? 'critical' : 'warning',
    moveSan: move.san,
    classification,
    arrows: [...arrows, ...hintArrow],
    timestamp: Date.now(),
  };
}

export function buildWhyMessage(
  chess: Chess,
  lastMove: Move | null,
  bestMoveSan: string | undefined,
  persona: CoachPersonaId,
): CoachMessage {
  const turnLabel = chess.turn() === 'w' ? 'White' : 'Black';
  const hanging = findHangingPieces(chess, chess.turn());
  const oppHanging = findHangingPieces(chess, chess.turn() === 'w' ? 'b' : 'w');

  let explanation = '';
  const arrows: BoardArrow[] = [];

  if (hanging.length > 0) {
    const h = hanging[0];
    if (h.attacker) arrows.push({ from: h.attacker, to: h.square, color: '#e04f4b' });
    explanation = `First check safety: the ${PIECE_NAME[h.piece]} on ${h.square} is under attack. Protect it or move it to a safer square.`;
  } else if (oppHanging.length > 0) {
    explanation = `Look for forcing chances: your opponent's ${PIECE_NAME[oppHanging[0].piece]} on ${oppHanging[0].square} looks vulnerable.`;
  } else if (chess.history().length <= 12) {
    explanation = `We're in the opening. Focus on controlling the center, developing your knights and bishops, and castling soon.`;
  } else if (lastMove) {
    explanation = `After ${lastMove.san}, ask what your opponent threatens next and which of your pieces could be more active.`;
  } else {
    explanation = `It's ${turnLabel} to move. Look for checks, captures, and threats before committing.`;
  }

  if (bestMoveSan) {
    explanation += ` My top recommendation here is ${bestMoveSan}.`;
  }

  const prefix =
    persona === 'blitz'
      ? 'Quick read: '
      : persona === 'gm'
      ? 'Positional view: '
      : '';

  return {
    id: `why-${Date.now()}`,
    title: 'Coach Insight',
    text: `${prefix}${explanation}`,
    tone: 'tip',
    arrows,
    timestamp: Date.now(),
  };
}
