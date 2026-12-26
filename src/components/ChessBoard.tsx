import { useEffect, useMemo, useRef, useState } from 'react';
import { Chess, type Square } from 'chess.js';
import { Chessground } from 'chessground';
import type { Api } from 'chessground/api';
import type { DrawShape } from 'chessground/draw';
import type { Key } from 'chessground/types';
import type {
  BoardArrow,
  BoardTheme,
  MoveClassification,
  PieceColor,
  PieceSetId,
  PieceType,
} from '../types/chess';
import { BOARD_THEMES, PIECE_SETS } from '../types/chess';
import { evalToWhiteBarPercent, formatEvalLabel } from '../engine/chessEngine';
import { CLASSIFICATION_META } from '../engine/coachEngine';
import { ChessPieceSvg } from './ChessPieces';

interface ChessBoardProps {
  fen: string;
  orientation?: PieceColor;
  themeId?: keyof typeof BOARD_THEMES;
  pieceSetId?: PieceSetId;
  interactive?: boolean;
  allowedColor?: PieceColor | 'both';
  lastMove?: { from: string; to: string } | null;
  arrows?: BoardArrow[];
  showCoordinates?: boolean;
  showEvalBar?: boolean;
  evalCp?: number;
  moveBadge?: { square: string; classification: MoveClassification } | null;
  onMove?: (move: { from: string; to: string; promotion?: string }) => boolean | void;
  className?: string;
}

function buildBoardSvgDataUrl(light: string, dark: string): string {
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 8 8" shape-rendering="crispEdges"><rect width="8" height="8" fill="${light}"/><path d="M1 0h1v1H1zm2 0h1v1H3zm2 0h1v1H5zm2 0h1v1H7zM0 1h1v1H0zm2 0h1v1H2zm2 0h1v1H4zm2 0h1v1H6zM1 2h1v1H1zm2 0h1v1H3zm2 0h1v1H5zm2 0h1v1H7zM0 3h1v1H0zm2 0h1v1H2zm2 0h1v1H4zm2 0h1v1H6zM1 4h1v1H1zm2 0h1v1H3zm2 0h1v1H5zm2 0h1v1H7zM0 5h1v1H0zm2 0h1v1H2zm2 0h1v1H4zm2 0h1v1H6zM1 6h1v1H1zm2 0h1v1H3zm2 0h1v1H5zm2 0h1v1H7zM0 7h1v1H0zm2 0h1v1H2zm2 0h1v1H4zm2 0h1v1H6z" fill="${dark}"/></svg>`;
  return `url("data:image/svg+xml,${encodeURIComponent(svg)}")`;
}

function computeLegalDests(chess: Chess): Map<Key, Key[]> {
  const dests = new Map<Key, Key[]>();
  const moves = chess.moves({ verbose: true });
  for (const m of moves) {
    const existing = dests.get(m.from as Key);
    if (existing) {
      if (!existing.includes(m.to as Key)) existing.push(m.to as Key);
    } else {
      dests.set(m.from as Key, [m.to as Key]);
    }
  }
  return dests;
}

function colorToBrush(hex: string): string {
  const h = hex.toLowerCase();
  if (h.includes('ef44') || h.includes('dc26') || h.includes('e034') || h.includes('c33') || h.includes('f871')) {
    return 'red';
  }
  if (h.includes('3b82') || h.includes('3692') || h.includes('60a5') || h.includes('2563')) {
    return 'blue';
  }
  if (h.includes('f59e') || h.includes('fbbf') || h.includes('f5c5') || h.includes('bf81') || h.includes('e691')) {
    return 'yellow';
  }
  return 'green';
}

function squareToGridPosition(sq: string, orientation: PieceColor): { left: string; top: string } {
  const file = sq.charCodeAt(0) - 97;
  const rank = 8 - Number(sq[1]);
  const col = orientation === 'w' ? file : 7 - file;
  const row = orientation === 'w' ? rank : 7 - rank;
  return {
    left: `${(col + 1) * 12.5}%`,
    top: `${row * 12.5}%`,
  };
}

/**
 * Official open-source Lichess Chessground board component with CBurnett pieces,
 * silky piece animations, right-click arrows/circles, 20 board themes, eval bar,
 * promotion picker, and move classification badges.
 */
export function ChessBoard({
  fen,
  orientation = 'w',
  themeId = 'walnut',
  pieceSetId = 'classic',
  interactive = true,
  allowedColor = 'both',
  lastMove = null,
  arrows = [],
  showCoordinates = true,
  showEvalBar = false,
  evalCp = 0,
  moveBadge = null,
  onMove,
  className = '',
}: ChessBoardProps) {
  const theme: BoardTheme = BOARD_THEMES[themeId] ?? BOARD_THEMES.walnut;
  const pieceFilter = PIECE_SETS[pieceSetId]?.filterCss ?? 'none';

  const hostRef = useRef<HTMLDivElement | null>(null);
  const cgRef = useRef<Api | null>(null);
  const onMoveRef = useRef(onMove);
  const fenRef = useRef(fen);
  const syncKeyRef = useRef(0);

  const [promotionPending, setPromotionPending] = useState<{
    from: string;
    to: string;
    color: PieceColor;
  } | null>(null);
  const [syncVersion, setSyncVersion] = useState(0);

  onMoveRef.current = onMove;
  fenRef.current = fen;

  const chess = useMemo(() => {
    try {
      return new Chess(fen);
    } catch {
      return new Chess();
    }
  }, [fen, syncVersion]);

  const boardBgImage = useMemo(
    () => buildBoardSvgDataUrl(theme.light, theme.dark),
    [theme.light, theme.dark],
  );

  // Mount Chessground instance once
  useEffect(() => {
    const el = hostRef.current;
    if (!el) return;

    const api = Chessground(el, {
      fen: fenRef.current,
      orientation: orientation === 'w' ? 'white' : 'black',
      coordinates: showCoordinates,
      animation: {
        enabled: true,
        duration: 180,
      },
      highlight: {
        lastMove: true,
        check: true,
      },
      drawable: {
        enabled: true,
        visible: true,
        eraseOnClick: true,
      },
      movable: {
        free: false,
        showDests: true,
        events: {
          after: (orig: Key, dest: Key) => {
            const c = new Chess(fenRef.current);
            const piece = c.get(orig as Square);
            if (!piece) return;

            const legal = c.moves({ square: orig as Square, verbose: true });
            const match = legal.find((m) => m.to === dest);
            if (!match) {
              syncKeyRef.current += 1;
              setSyncVersion(syncKeyRef.current);
              return;
            }

            if (match.promotion) {
              setPromotionPending({ from: orig, to: dest, color: piece.color });
              return;
            }

            const result = onMoveRef.current?.({ from: orig, to: dest });
            if (result === false) {
              // Snap piece back cleanly if coach paused or rejected the move
              syncKeyRef.current += 1;
              setSyncVersion(syncKeyRef.current);
            }
          },
        },
      },
    });

    cgRef.current = api;
    return () => {
      api.destroy();
      cgRef.current = null;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  // Synchronize board state whenever props or rejection key change
  useEffect(() => {
    const api = cgRef.current;
    if (!api) return;

    const turnColor: 'white' | 'black' = chess.turn() === 'w' ? 'white' : 'black';
    const canAct =
      interactive &&
      Boolean(onMove) &&
      !chess.isGameOver() &&
      (allowedColor === 'both' || allowedColor === chess.turn());

    const autoShapes: DrawShape[] = arrows.map((a) => ({
      orig: a.from as Key,
      dest: a.to as Key,
      brush: colorToBrush(a.color),
    }));

    api.set({
      fen,
      orientation: orientation === 'w' ? 'white' : 'black',
      turnColor,
      coordinates: showCoordinates,
      check: chess.inCheck() ? turnColor : undefined,
      lastMove: lastMove ? [lastMove.from as Key, lastMove.to as Key] : undefined,
      movable: {
        color: canAct ? turnColor : undefined,
        dests: canAct ? computeLegalDests(chess) : new Map(),
        free: false,
        showDests: true,
      },
      drawable: {
        autoShapes,
      },
    });
  }, [fen, chess, orientation, interactive, allowedColor, lastMove, arrows, showCoordinates, onMove, syncVersion]);

  // Apply custom board theme SVG background directly to Chessground's <cg-board>
  useEffect(() => {
    const boardEl = hostRef.current?.querySelector('cg-board') as HTMLElement | null;
    if (boardEl) {
      boardEl.style.backgroundImage = boardBgImage;
      boardEl.style.backgroundColor = theme.light;
    }
  }, [boardBgImage, theme.light, themeId]);

  const whiteBarPct = evalToWhiteBarPercent(evalCp);
  const evalLabel = formatEvalLabel(evalCp);

  return (
    <div className={`flex items-stretch gap-2 select-none ${className}`}>
      {showEvalBar && (
        <div
          className="relative w-5 sm:w-6 rounded-[3px] overflow-hidden shrink-0 border border-white/10 bg-[#161b23]"
          aria-label={`Position evaluation ${evalLabel}`}
        >
          <div
            className="absolute left-0 right-0 transition-all duration-300 ease-out"
            style={{
              backgroundColor: '#e8e6e3',
              height: `${whiteBarPct}%`,
              bottom: orientation === 'w' ? 0 : undefined,
              top: orientation === 'b' ? 0 : undefined,
            }}
          />
          <span
            className={`absolute left-0 right-0 text-center font-mono-tabular text-[9px] font-semibold leading-none ${
              whiteBarPct >= 50
                ? 'bottom-1 text-[#0e1116]'
                : 'top-1 text-[#f3f4f6]'
            }`}
          >
            {evalLabel}
          </span>
        </div>
      )}

      <div
        className="chessmate-cg relative aspect-square w-full"
        data-piece-filter={pieceFilter !== 'none' ? 'active' : 'none'}
        style={
          pieceFilter !== 'none'
            ? ({ '--cm-piece-filter': pieceFilter } as React.CSSProperties)
            : undefined
        }
      >
        <div ref={hostRef} className="w-full h-full" />

        {/* Move classification badge overlay (Chess.com-style) */}
        {moveBadge && (() => {
          const meta = CLASSIFICATION_META[moveBadge.classification];
          const pos = squareToGridPosition(moveBadge.square, orientation);
          return (
            <div
              className="absolute z-20 -translate-x-1/2 -translate-y-1/2 w-5 h-5 sm:w-6 sm:h-6 rounded-full flex items-center justify-center text-[10px] sm:text-[11px] font-bold text-white shadow-md border border-black/35 pointer-events-none"
              style={{
                backgroundColor: meta.color,
                left: pos.left,
                top: `calc(${pos.top} + 10px)`,
              }}
              title={meta.label}
            >
              {meta.symbol}
            </div>
          );
        })()}

        {/* Promotion Picker */}
        {promotionPending && (
          <div className="absolute inset-0 z-30 flex items-center justify-center bg-black/55 rounded-[3px]">
            <div className="flex items-center gap-2 rounded bg-[#161b23] p-3 border border-white/15 shadow-2xl">
              {(['q', 'r', 'b', 'n'] as PieceType[]).map((pt) => (
                <button
                  key={pt}
                  type="button"
                  onClick={() => {
                    onMove?.({
                      from: promotionPending.from,
                      to: promotionPending.to,
                      promotion: pt,
                    });
                    setPromotionPending(null);
                  }}
                  className="w-14 h-14 rounded bg-[#1e2430] hover:bg-[#16a34a]/40 flex items-center justify-center transition-colors cursor-pointer"
                  aria-label={`Promote to ${pt}`}
                >
                  <ChessPieceSvg color={promotionPending.color} type={pt} className="w-12 h-12" />
                </button>
              ))}
            </div>
          </div>
        )}
      </div>
    </div>
  );
}
