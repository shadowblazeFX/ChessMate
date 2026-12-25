import React, { useMemo, useRef, useState } from 'react';
import { Chess, Square } from 'chess.js';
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

const FILES = ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h'];
const RANKS = ['8', '7', '6', '5', '4', '3', '2', '1'];

function squareToPercent(sq: string, orientation: PieceColor): { x: number; y: number } {
  const f = sq.charCodeAt(0) - 97;
  const r = 8 - Number(sq[1]);
  const col = orientation === 'w' ? f : 7 - f;
  const row = orientation === 'w' ? r : 7 - r;
  return { x: (col + 0.5) * 12.5, y: (row + 0.5) * 12.5 };
}

export function ChessBoard({
  fen,
  orientation = 'w',
  themeId = 'classic',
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
  const theme: BoardTheme = BOARD_THEMES[themeId] ?? BOARD_THEMES.classic;
  const pieceFilter = PIECE_SETS[pieceSetId]?.filterCss ?? 'none';
  const boardRef = useRef<HTMLDivElement | null>(null);

  const [selectedSquare, setSelectedSquare] = useState<Square | null>(null);
  const [draggingFrom, setDraggingFrom] = useState<Square | null>(null);
  const [dragPos, setDragPos] = useState<{ x: number; y: number } | null>(null);
  const [promotionPending, setPromotionPending] = useState<{ from: string; to: string; color: PieceColor } | null>(null);

  // User right-click arrows & square circles
  const [userArrows, setUserArrows] = useState<BoardArrow[]>([]);
  const [userCircles, setUserCircles] = useState<string[]>([]);
  const rightDragStart = useRef<string | null>(null);

  const chess = useMemo(() => {
    try {
      return new Chess(fen);
    } catch {
      return new Chess();
    }
  }, [fen]);

  const legalTargets = useMemo(() => {
    if (!selectedSquare) return new Map<string, boolean>();
    const map = new Map<string, boolean>();
    try {
      const moves = chess.moves({ square: selectedSquare, verbose: true });
      for (const m of moves) {
        map.set(m.to, Boolean(m.captured) || m.flags.includes('e'));
      }
    } catch {
      // ignore invalid square
    }
    return map;
  }, [chess, selectedSquare]);

  const checkedKingSquare = useMemo(() => {
    if (!chess.inCheck()) return null;
    const turn = chess.turn();
    for (const row of chess.board()) {
      for (const sq of row) {
        if (sq && sq.type === 'k' && sq.color === turn) return sq.square;
      }
    }
    return null;
  }, [chess]);

  const canMovePiece = (pieceColor: PieceColor) => {
    if (!interactive || !onMove) return false;
    if (chess.isGameOver()) return false;
    if (pieceColor !== chess.turn()) return false;
    if (allowedColor !== 'both' && pieceColor !== allowedColor) return false;
    return true;
  };

  const attemptMove = (from: string, to: string) => {
    if (!onMove || from === to) return;
    const piece = chess.get(from as Square);
    if (!piece) return;

    const moves = chess.moves({ square: from as Square, verbose: true });
    const match = moves.find((m) => m.to === to);
    if (!match) return;

    if (match.promotion) {
      setPromotionPending({ from, to, color: piece.color });
      setSelectedSquare(null);
      return;
    }

    onMove({ from, to });
    setSelectedSquare(null);
    setUserArrows([]);
    setUserCircles([]);
  };

  const squareFromClientPoint = (clientX: number, clientY: number): Square | null => {
    const el = boardRef.current;
    if (!el) return null;
    const rect = el.getBoundingClientRect();
    const x = clientX - rect.left;
    const y = clientY - rect.top;
    if (x < 0 || y < 0 || x >= rect.width || y >= rect.height) return null;
    const col = Math.floor((x / rect.width) * 8);
    const row = Math.floor((y / rect.height) * 8);
    const file = orientation === 'w' ? FILES[col] : FILES[7 - col];
    const rank = orientation === 'w' ? RANKS[row] : RANKS[7 - row];
    return `${file}${rank}` as Square;
  };

  const handleSquarePointerDown = (e: React.PointerEvent, sq: Square) => {
    if (e.button === 2) {
      rightDragStart.current = sq;
      return;
    }
    if (e.button !== 0) return;

    // Clear annotation arrows on left click
    if (userArrows.length > 0 || userCircles.length > 0) {
      setUserArrows([]);
      setUserCircles([]);
    }

    const piece = chess.get(sq);
    if (selectedSquare && legalTargets.has(sq)) {
      attemptMove(selectedSquare, sq);
      return;
    }

    if (piece && canMovePiece(piece.color)) {
      setSelectedSquare(sq);
      setDraggingFrom(sq);
      setDragPos({ x: e.clientX, y: e.clientY });
      (e.currentTarget as HTMLElement).setPointerCapture?.(e.pointerId);
    } else {
      setSelectedSquare(null);
    }
  };

  const handleBoardPointerMove = (e: React.PointerEvent) => {
    if (!draggingFrom) return;
    setDragPos({ x: e.clientX, y: e.clientY });
  };

  const handleBoardPointerUp = (e: React.PointerEvent) => {
    if (e.button === 2 && rightDragStart.current) {
      const target = squareFromClientPoint(e.clientX, e.clientY);
      const start = rightDragStart.current;
      rightDragStart.current = null;
      if (target) {
        if (target === start) {
          setUserCircles((prev) =>
            prev.includes(target) ? prev.filter((s) => s !== target) : [...prev, target],
          );
        } else {
          setUserArrows((prev) => {
            const exists = prev.some((a) => a.from === start && a.to === target);
            return exists
              ? prev.filter((a) => !(a.from === start && a.to === target))
              : [...prev, { from: start, to: target, color: '#f59e0b' }];
          });
        }
      }
      return;
    }

    if (!draggingFrom) return;
    const dropSq = squareFromClientPoint(e.clientX, e.clientY);
    const fromSq = draggingFrom;
    setDraggingFrom(null);
    setDragPos(null);

    if (dropSq && dropSq !== fromSq) {
      attemptMove(fromSq, dropSq);
    }
  };

  const allArrows = [...arrows, ...userArrows];
  const boardMatrix = chess.board();
  const displayRows = orientation === 'w' ? [0, 1, 2, 3, 4, 5, 6, 7] : [7, 6, 5, 4, 3, 2, 1, 0];
  const displayCols = orientation === 'w' ? [0, 1, 2, 3, 4, 5, 6, 7] : [7, 6, 5, 4, 3, 2, 1, 0];

  const whiteBarPct = evalToWhiteBarPercent(evalCp);
  const evalLabel = formatEvalLabel(evalCp);
  const draggedPiece = draggingFrom ? chess.get(draggingFrom) : null;

  return (
    <div className={`flex items-stretch gap-2 select-none ${className}`}>
      {showEvalBar && (
        <div
          className="relative w-6 sm:w-7 rounded-md overflow-hidden shrink-0 border border-white/10 bg-[#27272a]"
          aria-label={`Position evaluation ${evalLabel}`}
        >
          <div
            className="absolute left-0 right-0 transition-all duration-300 ease-out"
            style={{
              backgroundColor: '#f4f4f1',
              height: `${whiteBarPct}%`,
              bottom: orientation === 'w' ? 0 : undefined,
              top: orientation === 'b' ? 0 : undefined,
            }}
          />
          <span
            className={`absolute left-0 right-0 text-center font-mono-tabular text-[10px] font-semibold leading-none ${
              whiteBarPct >= 50
                ? 'bottom-1.5 text-[#18181b]'
                : 'top-1.5 text-[#f4f4f1]'
            }`}
          >
            {evalLabel}
          </span>
        </div>
      )}

      <div
        ref={boardRef}
        className="relative aspect-square w-full overflow-hidden rounded-md shadow-[0_14px_38px_rgba(0,0,0,0.45)] touch-none"
        onContextMenu={(e) => e.preventDefault()}
        onPointerMove={handleBoardPointerMove}
        onPointerUp={handleBoardPointerUp}
        onPointerCancel={() => {
          setDraggingFrom(null);
          setDragPos(null);
        }}
      >
        <div className="grid grid-cols-8 grid-rows-8 w-full h-full">
          {displayRows.map((rIdx, visualRow) =>
            displayCols.map((cIdx, visualCol) => {
              const sqName = `${FILES[cIdx]}${RANKS[rIdx]}` as Square;
              const piece = boardMatrix[rIdx][cIdx];
              const isLight = (rIdx + cIdx) % 2 === 0;
              const isLast =
                lastMove && (lastMove.from === sqName || lastMove.to === sqName);
              const isSelected = selectedSquare === sqName;
              const isCheck = checkedKingSquare === sqName;
              const isLegal = legalTargets.has(sqName);
              const isCaptureTarget = legalTargets.get(sqName) === true;
              const isCircled = userCircles.includes(sqName);
              const isBeingDragged = draggingFrom === sqName;

              let bgColor = isLight ? theme.light : theme.dark;
              if (isSelected) bgColor = theme.selected;
              else if (isLast) bgColor = isLight ? theme.lastMoveLight : theme.lastMoveDark;

              return (
                <div
                  key={sqName}
                  role="button"
                  tabIndex={-1}
                  aria-label={sqName}
                  onPointerDown={(e) => handleSquarePointerDown(e, sqName)}
                  className="relative flex items-center justify-center cursor-pointer"
                  style={{ backgroundColor: bgColor }}
                >
                  {isCheck && (
                    <div
                      className="absolute inset-0 pointer-events-none"
                      style={{
                        background:
                          'radial-gradient(circle at center, rgba(224,52,49,0.92) 0%, rgba(224,52,49,0.45) 48%, rgba(224,52,49,0) 76%)',
                      }}
                    />
                  )}

                  {isCircled && (
                    <div className="absolute inset-[6%] rounded-full border-[3.5px] border-amber-400/90 pointer-events-none" />
                  )}

                  {showCoordinates && visualCol === 0 && (
                    <span
                      className="absolute top-[3px] left-[4px] text-[10px] sm:text-[11px] font-semibold leading-none pointer-events-none"
                      style={{ color: isLight ? theme.coordLight : theme.coordDark }}
                    >
                      {RANKS[rIdx]}
                    </span>
                  )}
                  {showCoordinates && visualRow === 7 && (
                    <span
                      className="absolute bottom-[3px] right-[4px] text-[10px] sm:text-[11px] font-semibold leading-none pointer-events-none"
                      style={{ color: isLight ? theme.coordLight : theme.coordDark }}
                    >
                      {FILES[cIdx]}
                    </span>
                  )}

                  {piece && (
                    <div
                      className={`w-[88%] h-[88%] transition-transform duration-100 pointer-events-none ${
                        isBeingDragged ? 'opacity-25' : 'opacity-100'
                      }`}
                      style={pieceFilter !== 'none' ? { filter: pieceFilter } : undefined}
                    >
                      <ChessPieceSvg
                        color={piece.color as PieceColor}
                        type={piece.type as PieceType}
                      />
                    </div>
                  )}

                  {isLegal && !isCaptureTarget && (
                    <div className="w-[29%] h-[29%] rounded-full bg-black/22 pointer-events-none" />
                  )}
                  {isLegal && isCaptureTarget && (
                    <div className="absolute inset-[5%] rounded-full border-[5px] sm:border-[6px] border-black/22 pointer-events-none" />
                  )}

                  {moveBadge && moveBadge.square === sqName && (() => {
                    const meta = CLASSIFICATION_META[moveBadge.classification];
                    return (
                      <div
                        className="absolute -top-[4px] -right-[4px] z-20 w-5 h-5 sm:w-6 sm:h-6 rounded-full flex items-center justify-center text-[10px] sm:text-[11px] font-bold text-white shadow-md border border-black/25 pointer-events-none"
                        style={{ backgroundColor: meta.color }}
                        title={meta.label}
                      >
                        {meta.symbol}
                      </div>
                    );
                  })()}
                </div>
              );
            }),
          )}
        </div>

        {/* SVG Arrows Overlay */}
        {allArrows.length > 0 && (
          <svg
            viewBox="0 0 100 100"
            className="absolute inset-0 w-full h-full pointer-events-none"
          >
            <defs>
              {Array.from(new Set(allArrows.map((a) => a.color))).map((color) => (
                <marker
                  key={color}
                  id={`arrow-${color.replace('#', '')}`}
                  markerWidth="4"
                  markerHeight="4"
                  refX="2.5"
                  refY="2"
                  orient="auto"
                >
                  <path d="M0,0 L4,2 L0,4 Z" fill={color} opacity="0.88" />
                </marker>
              ))}
            </defs>
            {allArrows.map((arrow, i) => {
              const p1 = squareToPercent(arrow.from, orientation);
              const p2 = squareToPercent(arrow.to, orientation);
              const dx = p2.x - p1.x;
              const dy = p2.y - p1.y;
              const len = Math.hypot(dx, dy) || 1;
              const endX = p2.x - (dx / len) * 3.1;
              const endY = p2.y - (dy / len) * 3.1;
              return (
                <line
                  key={`${arrow.from}-${arrow.to}-${i}`}
                  x1={p1.x}
                  y1={p1.y}
                  x2={endX}
                  y2={endY}
                  stroke={arrow.color}
                  strokeWidth="2.1"
                  strokeLinecap="round"
                  opacity="0.85"
                  markerEnd={`url(#arrow-${arrow.color.replace('#', '')})`}
                />
              );
            })}
          </svg>
        )}

        {/* Dragged Piece Follower */}
        {draggedPiece && dragPos && (
          <div
            className="fixed z-50 pointer-events-none"
            style={{
              left: dragPos.x,
              top: dragPos.y,
              width: 68,
              height: 68,
              transform: 'translate(-50%, -56%)',
            }}
          >
            <ChessPieceSvg
              color={draggedPiece.color as PieceColor}
              type={draggedPiece.type as PieceType}
            />
          </div>
        )}

        {/* Promotion Picker */}
        {promotionPending && (
          <div className="absolute inset-0 z-30 flex items-center justify-center bg-black/55">
            <div className="flex items-center gap-2 rounded-lg bg-[#242429] p-3 border border-white/15 shadow-2xl">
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
                  className="w-14 h-14 rounded-md bg-[#34343b] hover:bg-[#81b64c]/30 flex items-center justify-center transition-colors cursor-pointer"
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
