import { useEffect, useMemo, useRef, useState } from 'react';
import { Chess } from 'chess.js';
import {
  ChevronLeft,
  ChevronRight,
  Copy,
  FlipVertical2,
  RotateCcw,
  Sparkles,
  Upload,
} from 'lucide-react';
import type { BoardArrow, EngineLine, PieceColor, UserSettings } from '../types/chess';
import { analyzeLocalPosition, evaluatePosition, formatEvalLabel } from '../engine/chessEngine';
import { stockfishEngine } from '../engine/stockfishService';
import { fetchLichessCloudEval } from '../services/lichessService';
import { playChessSound } from '../services/soundService';
import { ChessBoard } from '../components/ChessBoard';

interface AnalysisViewProps {
  settings: UserSettings;
}

export function AnalysisView({ settings }: AnalysisViewProps) {
  const [movesSan, setMovesSan] = useState<string[]>([]);
  const [baseFen, setBaseFen] = useState<string>(new Chess().fen());
  const [cursor, setCursor] = useState(0);
  const [orientation, setOrientation] = useState<PieceColor>('w');
  const [fenInput, setFenInput] = useState('');
  const [pgnInput, setPgnInput] = useState('');
  const [importError, setImportError] = useState('');
  const [copied, setCopied] = useState('');
  const [engineLine, setEngineLine] = useState<EngineLine | null>(null);
  const [analyzing, setAnalyzing] = useState(false);

  const reqRef = useRef(0);

  const currentState = useMemo(() => {
    const c = new Chess(baseFen);
    let lastMove: { from: string; to: string } | null = null;
    for (let i = 0; i < cursor && i < movesSan.length; i++) {
      try {
        const m = c.move(movesSan[i]);
        if (m) lastMove = { from: m.from, to: m.to };
      } catch {
        break;
      }
    }
    return { chess: c, fen: c.fen(), lastMove, evalCp: evaluatePosition(c) };
  }, [baseFen, movesSan, cursor]);

  useEffect(() => {
    const id = ++reqRef.current;
    setAnalyzing(true);
    let active = true;
    let bestDepth = -1;

    const applyIfBetter = (line: EngineLine | null, force = false) => {
      if (!active || id !== reqRef.current || !line) return;
      if (force || line.depth >= bestDepth) {
        bestDepth = line.depth;
        setEngineLine(line);
      }
    };

    const cloudPromise = fetchLichessCloudEval(currentState.fen).then((cloud) => {
      if (cloud) applyIfBetter(cloud);
      return cloud;
    });

    const sfPromise = stockfishEngine
      .analyzeFen(currentState.fen, { depth: 12, movetimeMs: 750, multiPv: 1 })
      .then((sf) => {
        if (sf) {
          applyIfBetter(sf);
          return sf;
        }
        return null;
      });

    Promise.all([cloudPromise, sfPromise])
      .then(([cloud, sf]) => {
        if (!active || id !== reqRef.current) return;
        if (!cloud && !sf) {
          applyIfBetter(analyzeLocalPosition(currentState.fen, 3, 400), true);
        }
      })
      .finally(() => {
        if (active && id === reqRef.current) setAnalyzing(false);
      });

    return () => {
      active = false;
      stockfishEngine.stop();
    };
  }, [currentState.fen]);

  const handleMove = ({ from, to, promotion }: { from: string; to: string; promotion?: string }) => {
    const c = new Chess(currentState.fen);
    try {
      const m = c.move({ from, to, promotion: promotion || 'q' });
      playChessSound(m.captured ? 'capture' : 'move', settings.soundEnabled);
      const nextMoves = [...movesSan.slice(0, cursor), m.san];
      setMovesSan(nextMoves);
      setCursor(nextMoves.length);
      return true;
    } catch {
      return false;
    }
  };

  const handleLoadFen = () => {
    setImportError('');
    try {
      const c = new Chess(fenInput.trim());
      setBaseFen(c.fen());
      setMovesSan([]);
      setCursor(0);
      setFenInput('');
    } catch {
      setImportError('Invalid FEN string.');
    }
  };

  const handleLoadPgn = () => {
    setImportError('');
    try {
      const c = new Chess();
      c.loadPgn(pgnInput.trim());
      setBaseFen(new Chess().fen());
      const h = c.history();
      setMovesSan(h);
      setCursor(h.length);
      setPgnInput('');
    } catch {
      setImportError('Could not parse PGN.');
    }
  };

  const copyText = (label: string, text: string) => {
    navigator.clipboard?.writeText(text).catch(() => {});
    setCopied(label);
    window.setTimeout(() => setCopied(''), 1400);
  };

  const buildPgnString = () => {
    const c = new Chess(baseFen);
    for (const san of movesSan) {
      try {
        c.move(san);
      } catch {
        break;
      }
    }
    return c.pgn();
  };

  const arrows: BoardArrow[] = engineLine?.bestMoveUci
    ? [{ from: engineLine.bestMoveUci.slice(0, 2), to: engineLine.bestMoveUci.slice(2, 4), color: '#16a34a' }]
    : [];

  return (
    <div className="max-w-[1200px] mx-auto px-4 sm:px-6 py-4 sm:py-6">
      <div className="grid grid-cols-1 lg:grid-cols-[minmax(0,1fr)_390px] gap-6 items-start">
        <div className="w-full max-w-[640px] mx-auto lg:mx-0 space-y-3">
          <div className="flex items-center justify-between">
            <h1 className="text-lg font-bold text-[#f3f4f6]">Free Analysis Board</h1>
            <div className="flex items-center gap-1.5">
              <button
                type="button"
                onClick={() => setOrientation((o) => (o === 'w' ? 'b' : 'w'))}
                className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-md bg-[#161b23] hover:bg-[#303038] text-xs text-[#f3f4f6] border border-white/8 cursor-pointer"
              >
                <FlipVertical2 className="w-3.5 h-3.5" />
                Flip
              </button>
              <button
                type="button"
                onClick={() => {
                  setBaseFen(new Chess().fen());
                  setMovesSan([]);
                  setCursor(0);
                }}
                className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-md bg-[#161b23] hover:bg-[#303038] text-xs text-[#f3f4f6] border border-white/8 cursor-pointer"
              >
                <RotateCcw className="w-3.5 h-3.5" />
                Reset
              </button>
            </div>
          </div>

          <ChessBoard
            fen={currentState.fen}
            orientation={orientation}
            themeId={settings.boardTheme}
            pieceSetId={settings.pieceSet}
            interactive
            allowedColor="both"
            lastMove={currentState.lastMove}
            arrows={arrows}
            showCoordinates={settings.showCoordinates}
            showEvalBar={settings.showEvalBar}
            evalCp={engineLine?.scoreCp ?? currentState.evalCp}
            onMove={handleMove}
          />

          <div className="flex items-center justify-between gap-2">
            <button
              type="button"
              onClick={() => setCursor((c) => Math.max(0, c - 1))}
              disabled={cursor === 0}
              className="flex-1 inline-flex items-center justify-center gap-1 py-2 rounded-md bg-[#161b23] hover:bg-[#2f2f38] disabled:opacity-40 text-xs text-white cursor-pointer"
            >
              <ChevronLeft className="w-4 h-4" />
              Back
            </button>
            <span className="font-mono-tabular text-xs text-[#98a2b3] px-2">
              {cursor}/{movesSan.length}
            </span>
            <button
              type="button"
              onClick={() => setCursor((c) => Math.min(movesSan.length, c + 1))}
              disabled={cursor >= movesSan.length}
              className="flex-1 inline-flex items-center justify-center gap-1 py-2 rounded-md bg-[#161b23] hover:bg-[#2f2f38] disabled:opacity-40 text-xs text-white cursor-pointer"
            >
              Forward
              <ChevronRight className="w-4 h-4" />
            </button>
          </div>
        </div>

        <div className="flex flex-col gap-4 w-full">
          {/* Engine Line Card */}
          <div className="rounded-lg bg-[#161b23] border border-white/10 p-4 space-y-2.5">
            <div className="flex items-center justify-between">
              <div className="inline-flex items-center gap-1.5 text-xs font-semibold text-[#f3f4f6]">
                <Sparkles className="w-3.5 h-3.5 text-[#16a34a]" />
                Engine Line{' '}
                {engineLine?.source === 'stockfish'
                  ? '(Stockfish 10 WASM)'
                  : engineLine?.source === 'lichess'
                  ? '(Lichess Cloud)'
                  : '(Offline)'}
              </div>
              <span className="font-mono-tabular text-sm font-bold text-[#16a34a]">
                {formatEvalLabel(engineLine?.scoreCp ?? currentState.evalCp)}
              </span>
            </div>
            {engineLine ? (
              <div className="space-y-1.5">
                <div className="text-xs text-[#f3f4f6]">
                  Best move: <span className="font-mono-tabular font-semibold text-[#16a34a]">{engineLine.bestMoveSan}</span>
                  <span className="text-[#7f8b9c] ml-2">depth {engineLine.depth}</span>
                </div>
                <div className="font-mono-tabular text-[11px] text-[#b6c0ce] bg-[#0e1116] rounded p-2.5 break-words">
                  {engineLine.pvSan.join(' ') || engineLine.bestMoveSan}
                </div>
              </div>
            ) : (
              <p className="text-xs text-[#7f8b9c]">{analyzing ? 'Calculating…' : 'No legal moves.'}</p>
            )}
          </div>

          {/* Export FEN / PGN */}
          <div className="rounded-lg bg-[#161b23] border border-white/10 p-4 space-y-2.5">
            <h2 className="text-xs font-semibold text-[#f3f4f6]">Export Position</h2>
            <div className="flex gap-2">
              <button
                type="button"
                onClick={() => copyText('FEN', currentState.fen)}
                className="flex-1 inline-flex items-center justify-center gap-1.5 px-3 py-2 rounded-md bg-white/8 hover:bg-white/14 text-xs text-white cursor-pointer"
              >
                <Copy className="w-3.5 h-3.5" />
                {copied === 'FEN' ? 'Copied FEN' : 'Copy FEN'}
              </button>
              <button
                type="button"
                onClick={() => copyText('PGN', buildPgnString())}
                className="flex-1 inline-flex items-center justify-center gap-1.5 px-3 py-2 rounded-md bg-white/8 hover:bg-white/14 text-xs text-white cursor-pointer"
              >
                <Copy className="w-3.5 h-3.5" />
                {copied === 'PGN' ? 'Copied PGN' : 'Copy PGN'}
              </button>
            </div>
          </div>

          {/* Import FEN / PGN */}
          <div className="rounded-lg bg-[#161b23] border border-white/10 p-4 space-y-3">
            <h2 className="text-xs font-semibold text-[#f3f4f6]">Import FEN / PGN</h2>
            <div className="flex gap-2">
              <input
                type="text"
                value={fenInput}
                onChange={(e) => setFenInput(e.target.value)}
                placeholder="Paste FEN position…"
                className="flex-1 min-w-0 px-2.5 py-1.5 rounded bg-[#0e1116] border border-white/10 text-xs text-white placeholder:text-[#6f707a] focus:outline-none focus:border-[#16a34a]"
              />
              <button
                type="button"
                onClick={handleLoadFen}
                className="inline-flex items-center gap-1 px-3 py-1.5 rounded bg-[#16a34a] hover:bg-[#15803d] text-white text-xs font-semibold cursor-pointer"
              >
                <Upload className="w-3.5 h-3.5" />
                Load
              </button>
            </div>

            <div className="space-y-1.5">
              <textarea
                rows={3}
                value={pgnInput}
                onChange={(e) => setPgnInput(e.target.value)}
                placeholder="Paste PGN moves…"
                className="w-full px-2.5 py-2 rounded bg-[#0e1116] border border-white/10 text-xs font-mono-tabular text-white placeholder:text-[#6f707a] focus:outline-none focus:border-[#16a34a]"
              />
              <button
                type="button"
                onClick={handleLoadPgn}
                className="w-full py-1.5 rounded bg-white/10 hover:bg-white/16 text-xs text-white font-medium cursor-pointer"
              >
                Load PGN into Board
              </button>
            </div>
            {importError && <p className="text-xs text-red-400">{importError}</p>}
          </div>

          {/* Moves List */}
          <div className="rounded-lg bg-[#161b23] border border-white/10 p-3 max-h-[180px] overflow-y-auto chess-scroll">
            {movesSan.length === 0 ? (
              <p className="text-xs text-[#667085] text-center py-4">Play any moves freely to analyze variations.</p>
            ) : (
              <div className="flex flex-wrap gap-1 font-mono-tabular text-xs">
                {movesSan.map((san, idx) => (
                  <button
                    key={`${san}-${idx}`}
                    type="button"
                    onClick={() => setCursor(idx + 1)}
                    className={`px-1.5 py-0.5 rounded cursor-pointer ${
                      cursor === idx + 1 ? 'bg-[#16a34a] text-white font-semibold' : 'text-[#e2e8f0] hover:bg-white/10'
                    }`}
                  >
                    {idx % 2 === 0 ? `${Math.floor(idx / 2) + 1}. ` : ''}
                    {san}
                  </button>
                ))}
              </div>
            )}
          </div>
        </div>
      </div>
    </div>
  );
}
