import type { ChessPuzzle, EngineLine, PieceColor, SavedGame } from '../types/chess';
import { Chess } from 'chess.js';

export interface ExplorerMove {
  uci: string;
  san: string;
  white: number;
  draws: number;
  black: number;
  averageRating?: number;
}

export interface ExplorerResponse {
  opening: { eco: string; name: string } | null;
  moves: ExplorerMove[];
  white: number;
  draws: number;
  black: number;
  source: 'masters' | 'lichess';
}

async function fetchWithTimeout(url: string, init: RequestInit = {}, timeoutMs = 4500): Promise<Response> {
  const controller = new AbortController();
  const timer = window.setTimeout(() => controller.abort(), timeoutMs);
  try {
    return await fetch(url, { ...init, signal: controller.signal });
  } finally {
    window.clearTimeout(timer);
  }
}

export async function fetchLichessCloudEval(fen: string): Promise<EngineLine | null> {
  try {
    const url = `https://lichess.org/api/cloud-eval?fen=${encodeURIComponent(fen)}&multiPv=1`;
    const res = await fetchWithTimeout(url, {}, 3500);
    if (!res.ok) return null;
    const data = await res.json();
    const pv = data?.pvs?.[0];
    if (!pv || !pv.moves) return null;

    const uciMoves: string[] = String(pv.moves).trim().split(/\s+/);
    const firstUci = uciMoves[0];
    if (!firstUci || firstUci.length < 4) return null;

    const chess = new Chess(fen);
    const pvSan: string[] = [];
    for (const u of uciMoves.slice(0, 6)) {
      try {
        const moved = chess.move({
          from: u.slice(0, 2),
          to: u.slice(2, 4),
          promotion: u[4] || undefined,
        });
        if (!moved) break;
        pvSan.push(moved.san);
      } catch {
        break;
      }
    }
    if (pvSan.length === 0) return null;

    let scoreCp = 0;
    let mateIn: number | null = null;
    if (typeof pv.mate === 'number') {
      mateIn = pv.mate;
      scoreCp = pv.mate > 0 ? 100000 - Math.abs(pv.mate) * 2 : -100000 + Math.abs(pv.mate) * 2;
    } else if (typeof pv.cp === 'number') {
      scoreCp = pv.cp;
    }

    return {
      bestMoveUci: firstUci,
      bestMoveSan: pvSan[0],
      scoreCp,
      mateIn,
      pvSan,
      depth: data.depth ?? 30,
      source: 'lichess',
    };
  } catch {
    return null;
  }
}

export async function fetchOpeningExplorer(
  fen: string,
  db: 'masters' | 'lichess' = 'masters',
): Promise<ExplorerResponse | null> {
  try {
    const endpoint =
      db === 'masters'
        ? `https://explorer.lichess.ovh/masters?fen=${encodeURIComponent(fen)}&moves=8`
        : `https://explorer.lichess.ovh/lichess?variant=standard&speeds=rapid,classical,blitz&ratings=1600,1800,2000,2200&fen=${encodeURIComponent(fen)}&moves=8`;
    const res = await fetchWithTimeout(endpoint, {}, 5000);
    if (!res.ok) return null;
    const data = await res.json();
    if (!Array.isArray(data?.moves)) return null;
    return {
      opening: data.opening ?? null,
      moves: data.moves.slice(0, 8),
      white: data.white ?? 0,
      draws: data.draws ?? 0,
      black: data.black ?? 0,
      source: db,
    };
  } catch {
    return null;
  }
}

export async function fetchLichessUserGames(username: string, max = 12): Promise<SavedGame[]> {
  const clean = username.trim().replace(/[^a-zA-Z0-9_-]/g, '');
  if (!clean) return [];

  const url = `https://lichess.org/api/games/user/${encodeURIComponent(clean)}?max=${max}&pgnInJson=true&opening=true&perfType=blitz,rapid,classical,bullet`;
  const res = await fetchWithTimeout(
    url,
    { headers: { Accept: 'application/x-ndjson' } },
    8000,
  );

  if (!res.ok) {
    throw new Error(res.status === 404 ? `Lichess user "${clean}" was not found.` : 'Could not reach Lichess right now.');
  }

  const text = await res.text();
  const lines = text.split('\n').filter((l) => l.trim().length > 0);
  const games: SavedGame[] = [];

  for (const line of lines) {
    try {
      const g = JSON.parse(line);
      if (!g.pgn) continue;
      const whiteName = g.players?.white?.user?.name ?? g.players?.white?.aiLevel ? `Stockfish Lv ${g.players?.white?.aiLevel}` : 'White';
      const blackName = g.players?.black?.user?.name ?? g.players?.black?.aiLevel ? `Stockfish Lv ${g.players?.black?.aiLevel}` : 'Black';
      const actualWhite = g.players?.white?.user?.name ?? whiteName;
      const actualBlack = g.players?.black?.user?.name ?? blackName;
      const isWhite = actualWhite.toLowerCase() === clean.toLowerCase();
      const playerColor: PieceColor = isWhite ? 'w' : 'b';
      const result: SavedGame['result'] =
        g.winner === 'white' ? '1-0' : g.winner === 'black' ? '0-1' : '1/2-1/2';

      const movesCount = typeof g.moves === 'string' && g.moves.trim()
        ? g.moves.trim().split(/\s+/).length
        : 0;

      games.push({
        id: `lichess-${g.id}`,
        date: g.createdAt ? new Date(g.createdAt).toLocaleDateString() : 'Recent',
        whiteName: actualWhite,
        blackName: actualBlack,
        playerColor,
        result,
        pgn: g.pgn,
        openingName: g.opening?.name ?? 'Standard Game',
        movesCount,
        source: 'lichess',
      });
    } catch {
      // skip malformed line
    }
  }

  return games;
}

export async function fetchLichessDailyPuzzle(): Promise<ChessPuzzle | null> {
  try {
    const res = await fetchWithTimeout('https://lichess.org/api/puzzle/daily', {}, 5000);
    if (!res.ok) return null;
    const data = await res.json();
    const pgn: string | undefined = data?.game?.pgn;
    const solutionUci: string[] | undefined = data?.puzzle?.solution;
    const initialPly: number | undefined = data?.puzzle?.initialPly;
    if (!pgn || !Array.isArray(solutionUci) || solutionUci.length === 0) return null;

    const chess = new Chess();
    chess.loadPgn(pgn);
    const history = chess.history({ verbose: true });
    const startIdx = typeof initialPly === 'number' ? Math.min(initialPly + 1, history.length) : history.length;

    const replay = new Chess();
    for (let i = 0; i < startIdx; i++) {
      replay.move(history[i].san);
    }
    const startFen = replay.fen();

    const solutionSan: string[] = [];
    for (const uci of solutionUci) {
      try {
        const mv = replay.move({
          from: uci.slice(0, 2),
          to: uci.slice(2, 4),
          promotion: uci[4] || undefined,
        });
        if (!mv) break;
        solutionSan.push(mv.san);
      } catch {
        break;
      }
    }
    if (solutionSan.length === 0) return null;

    const themes: string[] = Array.isArray(data?.puzzle?.themes) ? data.puzzle.themes : [];
    const primaryTheme = themes[0]
      ? themes[0].replace(/([A-Z])/g, ' $1').replace(/^./, (c) => c.toUpperCase())
      : 'Tactics';

    return {
      id: `lichess-daily-${data?.puzzle?.id ?? Date.now()}`,
      title: `Lichess Daily Puzzle`,
      theme: primaryTheme,
      rating: data?.puzzle?.rating ?? 1500,
      fen: startFen,
      solutionSan,
      explanation: `Daily tactical puzzle sourced live from Lichess (${primaryTheme}). Find the forcing sequence!`,
      source: 'lichess',
    };
  } catch {
    return null;
  }
}
