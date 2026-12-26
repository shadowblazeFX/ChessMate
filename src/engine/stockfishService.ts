import { Chess } from 'chess.js';
import type { EngineLine } from '../types/chess';

const MATE_SCORE = 100000;

export interface StockfishResult extends EngineLine {
  secondBestScoreCp?: number;
}

class StockfishWorkerEngine {
  private worker: Worker | null = null;
  private ready = false;
  private booting: Promise<boolean> | null = null;
  private queue: Promise<void> = Promise.resolve();
  private listeners: Array<(line: string) => void> = [];
  private failed = false;

  isAvailable(): boolean {
    return !this.failed && typeof Worker !== 'undefined';
  }

  private emit(line: string) {
    for (const fn of [...this.listeners]) {
      fn(line);
    }
  }

  private waitFor(predicate: (line: string) => boolean, timeoutMs = 6000): Promise<string | null> {
    return new Promise((resolve) => {
      let settled = false;
      const done = (value: string | null) => {
        if (settled) return;
        settled = true;
        window.clearTimeout(timer);
        this.listeners = this.listeners.filter((fn) => fn !== onLine);
        resolve(value);
      };
      const onLine = (line: string) => {
        if (predicate(line)) done(line);
      };
      const timer = window.setTimeout(() => done(null), timeoutMs);
      this.listeners.push(onLine);
    });
  }

  private async trySpawn(scriptUrl: string): Promise<boolean> {
    try {
      const w = new Worker(scriptUrl);
      this.worker = w;
      this.listeners = [];
      w.onmessage = (ev) => {
        const raw = typeof ev.data === 'string' ? ev.data : String(ev.data ?? '');
        for (const line of raw.split('\n')) {
          const trimmed = line.trim();
          if (trimmed) this.emit(trimmed);
        }
      };
      w.onerror = () => {
        this.ready = false;
      };

      const uciOk = this.waitFor((l) => l === 'uciok', 4500);
      w.postMessage('uci');
      const r1 = await uciOk;
      if (!r1) {
        w.terminate();
        this.worker = null;
        return false;
      }

      w.postMessage('setoption name Hash value 16');
      w.postMessage('setoption name Threads value 1');
      const readyOk = this.waitFor((l) => l === 'readyok', 4500);
      w.postMessage('isready');
      const r2 = await readyOk;
      if (!r2) {
        w.terminate();
        this.worker = null;
        return false;
      }

      this.ready = true;
      return true;
    } catch {
      if (this.worker) {
        this.worker.terminate();
        this.worker = null;
      }
      return false;
    }
  }

  async ensureReady(): Promise<boolean> {
    if (this.ready && this.worker) return true;
    if (this.failed) return false;
    if (this.booting) return this.booting;

    this.booting = (async () => {
      const base = import.meta.env.BASE_URL || '/';
      const prefix = base.endsWith('/') ? base : `${base}/`;
      const wasmOk = typeof WebAssembly !== 'undefined'
        ? await this.trySpawn(`${prefix}stockfish/stockfish.wasm.js`)
        : false;
      if (wasmOk) return true;

      const jsOk = await this.trySpawn(`${prefix}stockfish/stockfish.js`);
      if (jsOk) return true;

      this.failed = true;
      return false;
    })();

    const ok = await this.booting;
    this.booting = null;
    return ok;
  }

  stop(): void {
    try {
      this.worker?.postMessage('stop');
    } catch {
      // ignore
    }
  }

  /**
   * Queued Stockfish evaluation returning White-perspective centipawns, mate-in-N,
   * exact best move, full PV line in SAN, and optional #2 move score for Great (!) detection.
   */
  analyzeFen(
    fen: string,
    opts?: { depth?: number; movetimeMs?: number; multiPv?: 1 | 2; skillLevel?: number },
  ): Promise<StockfishResult | null> {
    const task = async (): Promise<StockfishResult | null> => {
      const ok = await this.ensureReady();
      if (!ok || !this.worker) return null;

      let sideToMove: 'w' | 'b' = 'w';
      try {
        const c = new Chess(fen);
        if (c.isGameOver()) {
          if (c.isCheckmate()) {
            const scoreCp = c.turn() === 'w' ? -MATE_SCORE : MATE_SCORE;
            return {
              bestMoveUci: '',
              bestMoveSan: '',
              scoreCp,
              mateIn: 0,
              pvSan: [],
              depth: 0,
              source: 'stockfish',
            };
          }
          return {
            bestMoveUci: '',
            bestMoveSan: '',
            scoreCp: 0,
            mateIn: null,
            pvSan: [],
            depth: 0,
            source: 'stockfish',
          };
        }
        sideToMove = c.turn();
      } catch {
        return null;
      }

      const depth = opts?.depth ?? 10;
      const movetimeMs = opts?.movetimeMs ?? 550;
      const multiPv = opts?.multiPv ?? 1;
      const skill = opts?.skillLevel ?? 20;

      const pvMap = new Map<number, { scoreCp: number; mateIn: number | null; depth: number; pvUci: string[] }>();

      const onInfo = (line: string) => {
        if (!line.startsWith('info ') || !line.includes(' pv ')) return;
        const depthMatch = line.match(/\bdepth\s+(\d+)/);
        const multiMatch = line.match(/\bmultipv\s+(\d+)/);
        const cpMatch = line.match(/\bscore\s+cp\s+(-?\d+)/);
        const mateMatch = line.match(/\bscore\s+mate\s+(-?\d+)/);
        const pvIdx = line.indexOf(' pv ');
        if (pvIdx === -1) return;

        const pvUci = line.slice(pvIdx + 4).trim().split(/\s+/).filter(Boolean);
        if (pvUci.length === 0) return;

        const pvNum = multiMatch ? Number(multiMatch[1]) : 1;
        const d = depthMatch ? Number(depthMatch[1]) : 0;

        let rawScore = 0;
        let rawMate: number | null = null;
        if (mateMatch) {
          rawMate = Number(mateMatch[1]);
          rawScore =
            rawMate > 0
              ? MATE_SCORE - Math.abs(rawMate) * 2
              : -MATE_SCORE + Math.abs(rawMate) * 2;
        } else if (cpMatch) {
          rawScore = Number(cpMatch[1]);
        }

        // Convert Stockfish side-to-move score to White-perspective score
        const whiteScore = sideToMove === 'w' ? rawScore : -rawScore;
        const whiteMate = rawMate !== null ? (sideToMove === 'w' ? rawMate : -rawMate) : null;

        const prev = pvMap.get(pvNum);
        if (!prev || d >= prev.depth) {
          pvMap.set(pvNum, { scoreCp: whiteScore, mateIn: whiteMate, depth: d, pvUci });
        }
      };

      this.listeners.push(onInfo);
      const bestPromise = this.waitFor((l) => l.startsWith('bestmove '), Math.max(2500, movetimeMs + 3500));

      try {
        this.worker.postMessage(`setoption name MultiPV value ${multiPv}`);
        this.worker.postMessage(`setoption name Skill Level value ${skill}`);
        this.worker.postMessage(`position fen ${fen}`);
        this.worker.postMessage(`go depth ${depth} movetime ${movetimeMs}`);
      } catch {
        this.listeners = this.listeners.filter((fn) => fn !== onInfo);
        return null;
      }

      const bestLine = await bestPromise;
      this.listeners = this.listeners.filter((fn) => fn !== onInfo);

      const bestToken = bestLine?.split(/\s+/)[1] ?? '';
      const primary = pvMap.get(1);
      const secondary = pvMap.get(2);
      const firstUci = primary?.pvUci[0] || (bestToken !== '(none)' ? bestToken : '');
      if (!firstUci || firstUci.length < 4) return null;

      // Convert UCI PV to readable SAN sequence
      const pvSan: string[] = [];
      try {
        const replay = new Chess(fen);
        const uciSeq = primary?.pvUci?.length ? primary.pvUci : [firstUci];
        for (const uci of uciSeq.slice(0, 7)) {
          const moved = replay.move({
            from: uci.slice(0, 2),
            to: uci.slice(2, 4),
            promotion: uci[4] || undefined,
          });
          if (!moved) break;
          pvSan.push(moved.san);
        }
      } catch {
        // ignore invalid tail
      }

      if (pvSan.length === 0) return null;

      return {
        bestMoveUci: firstUci,
        bestMoveSan: pvSan[0],
        scoreCp: primary?.scoreCp ?? 0,
        mateIn: primary?.mateIn ?? null,
        pvSan,
        depth: primary?.depth ?? depth,
        source: 'stockfish',
        secondBestScoreCp: secondary?.scoreCp,
      };
    };

    const run = this.queue.then(task, task);
    this.queue = run.then(
      () => undefined,
      () => undefined,
    );
    return run;
  }
}

export const stockfishEngine = new StockfishWorkerEngine();
