import { useEffect, useMemo, useRef, useState } from 'react';
import { Chess } from 'chess.js';
import {
  ChevronLeft,
  ChevronRight,
  ChevronsLeft,
  ChevronsRight,
  Download,
  Pause,
  Play,
  SkipForward,
  Target,
} from 'lucide-react';
import type {
  AnalyzedMove,
  BoardArrow,
  CoachMessage,
  MoveClassification,
  PieceColor,
  SavedGame,
  UserSettings,
} from '../types/chess';
import {
  analyzeLocalPosition,
  cpToWinPercent,
  evaluatePosition,
  formatEvalLabel,
  winPercentLossToAccuracy,
} from '../engine/chessEngine';
import { stockfishEngine } from '../engine/stockfishService';
import {
  buildMoveExplanation,
  CLASSIFICATION_META,
  classifyMoveByWinPct,
  computePhaseLabel,
  estimatePerformanceRating,
} from '../engine/coachEngine';
import { fetchChessComUserGames, fetchLichessUserGames } from '../services/lichessService';
import { SAMPLE_REVIEW_GAMES } from '../data/openings';
import { playChessSound } from '../services/soundService';
import { speakCoachText, stopSpeaking } from '../services/voiceService';
import { ChessBoard } from '../components/ChessBoard';
import { CoachPanel } from '../components/CoachPanel';

interface ReviewViewProps {
  settings: UserSettings;
  savedGames: SavedGame[];
  pendingGame: SavedGame | null;
  onClearPending: () => void;
  onSaveGame: (game: SavedGame) => void;
  onUpdateSettings: (patch: Partial<UserSettings>) => void;
}

const START_FEN = new Chess().fen();

const REVIEW_ROWS: MoveClassification[] = [
  'brilliant',
  'great',
  'best',
  'excellent',
  'good',
  'book',
  'inaccuracy',
  'mistake',
  'missed_win',
  'blunder',
];

export function ReviewView({
  settings,
  savedGames,
  pendingGame,
  onClearPending,
  onSaveGame,
  onUpdateSettings,
}: ReviewViewProps) {
  const [pgnInput, setPgnInput] = useState(SAMPLE_REVIEW_GAMES[0].pgn);
  const [importPlatform, setImportPlatform] = useState<'chesscom' | 'lichess'>('chesscom');
  const [lichessUser, setLichessUser] = useState(settings.lichessUsername);
  const [lichessLoading, setLichessLoading] = useState(false);
  const [lichessError, setLichessError] = useState('');
  const [lichessGames, setLichessGames] = useState<SavedGame[]>([]);

  const [activeGame, setActiveGame] = useState<SavedGame | null>(null);
  const [analysis, setAnalysis] = useState<AnalyzedMove[]>([]);
  const [analyzing, setAnalyzing] = useState(false);
  const [progress, setProgress] = useState(0);
  const [currentPly, setCurrentPly] = useState(0);
  const [orientation, setOrientation] = useState<PieceColor>('w');
  const [autoPlay, setAutoPlay] = useState(false);

  // Mistake Retry Lab state
  const [retryMode, setRetryMode] = useState(false);
  const [retryIndex, setRetryIndex] = useState(0);
  const [retrySolved, setRetrySolved] = useState<number[]>([]);
  const [retryFeedback, setRetryFeedback] = useState<CoachMessage | null>(null);

  const cancelRef = useRef(false);

  const mistakeItems = useMemo(() => {
    const color = activeGame?.playerColor ?? 'w';
    return analysis.filter(
      (m) =>
        m.color === color &&
        (m.classification === 'inaccuracy' ||
          m.classification === 'mistake' ||
          m.classification === 'blunder' ||
          m.classification === 'missed_win'),
    );
  }, [analysis, activeGame]);

  const keyMoments = useMemo(
    () =>
      analysis.filter(
        (m) =>
          m.classification === 'brilliant' ||
          m.classification === 'great' ||
          m.classification === 'blunder' ||
          m.classification === 'mistake' ||
          m.classification === 'missed_win',
      ),
    [analysis],
  );

  // Auto-play walkthrough like Chess.com Game Review
  useEffect(() => {
    if (!autoPlay || retryMode || analysis.length === 0) return;
    const timer = window.setInterval(() => {
      setCurrentPly((p) => {
        if (p >= analysis.length) {
          setAutoPlay(false);
          return p;
        }
        return p + 1;
      });
    }, 1850);
    return () => window.clearInterval(timer);
  }, [autoPlay, retryMode, analysis.length]);

  const runAnalysis = async (game: SavedGame) => {
    cancelRef.current = false;
    stopSpeaking();
    setAutoPlay(false);
    setActiveGame(game);
    setOrientation(game.playerColor);
    setRetryMode(false);
    setRetryIndex(0);
    setRetrySolved([]);
    setRetryFeedback(null);

    if (game.analysis && game.analysis.length > 0) {
      setAnalysis(game.analysis);
      setCurrentPly(0);
      setAnalyzing(false);
      setProgress(100);
      return;
    }

    const chess = new Chess();
    try {
      chess.loadPgn(game.pgn);
    } catch {
      setLichessError('Could not parse PGN. Please check the notation format.');
      return;
    }

    const verboseMoves = chess.history({ verbose: true });
    if (verboseMoves.length === 0) return;

    setAnalyzing(true);
    setProgress(0);
    setAnalysis([]);
    setCurrentPly(0);

    const replay = new Chess();
    const results: AnalyzedMove[] = [];
    const whiteAccList: number[] = [];
    const blackAccList: number[] = [];

    const sfReady = await stockfishEngine.ensureReady();
    // Evaluate position ONCE before loop, then reuse each evalAfter as next move's evalBefore (2x faster + consistent depth!)
    const evalCache = async (fen: string, wantMultiPv: boolean) => {
      if (sfReady) {
        const sf = await stockfishEngine.analyzeFen(fen, {
          depth: 9,
          movetimeMs: wantMultiPv ? 320 : 260,
          multiPv: wantMultiPv ? 2 : 1,
        });
        if (sf) return sf;
      }
      return analyzeLocalPosition(fen, 3, 220);
    };

    let prevEval = await evalCache(replay.fen(), true);

    for (let i = 0; i < verboseMoves.length; i++) {
      if (cancelRef.current) break;
      const mv = verboseMoves[i];
      const fenBefore = replay.fen();
      const beforeLine = prevEval;
      const evalBefore = beforeLine?.scoreCp ?? evaluatePosition(replay);
      const bestMoveSan = beforeLine?.bestMoveSan || mv.san;
      const bestMoveUci = beforeLine?.bestMoveUci || `${mv.from}${mv.to}${mv.promotion ?? ''}`;
      const pvSan = beforeLine?.pvSan ?? [bestMoveSan];

      const applied = replay.move(mv.san);
      const fenAfter = replay.fen();
      const afterLine = await evalCache(fenAfter, true);
      const evalAfter = afterLine?.scoreCp ?? evaluatePosition(replay);
      prevEval = afterLine;

      const winBeforeW = cpToWinPercent(evalBefore);
      const winAfterW = cpToWinPercent(evalAfter);
      const winBeforeForMover = applied.color === 'w' ? winBeforeW : 100 - winBeforeW;
      const winAfterForMover = applied.color === 'w' ? winAfterW : 100 - winAfterW;
      const winLoss = Math.max(0, winBeforeForMover - winAfterForMover);

      const cpLoss =
        applied.color === 'w'
          ? Math.max(0, evalBefore - evalAfter)
          : Math.max(0, evalAfter - evalBefore);

      // Compute gap between #1 and #2 Stockfish move for true Great (!) detection
      const secondCp = beforeLine && 'secondBestScoreCp' in beforeLine
        ? (beforeLine as { secondBestScoreCp?: number }).secondBestScoreCp
        : undefined;
      const secondWinForMover =
        typeof secondCp === 'number'
          ? applied.color === 'w'
            ? cpToWinPercent(secondCp)
            : 100 - cpToWinPercent(secondCp)
          : undefined;
      const secondGap =
        typeof secondWinForMover === 'number'
          ? Math.max(0, winBeforeForMover - secondWinForMover)
          : undefined;

      // True sacrifice detection for Brilliant (!!)
      const isSacrifice =
        !applied.captured &&
        (applied.piece === 'q' || applied.piece === 'r' || applied.piece === 'b' || applied.piece === 'n') &&
        replay.attackers(applied.to, applied.color === 'w' ? 'b' : 'w').length >
          replay.attackers(applied.to, applied.color).length;

      const isBook = i < 6 && winLoss <= 3;
      const isBestMove =
        `${applied.from}${applied.to}${applied.promotion ?? ''}` === bestMoveUci ||
        applied.san === bestMoveSan;

      const cls = classifyMoveByWinPct({
        winPctBeforeForMover: winBeforeForMover,
        winPctAfterForMover: winAfterForMover,
        isBestMove,
        isBook,
        isSacrifice,
        isCheck: applied.san.includes('+'),
        secondBestWinPctGap: secondGap,
      });

      const explained = buildMoveExplanation(
        fenBefore,
        applied,
        bestMoveSan,
        cpLoss,
        cls,
        settings.coachPersona,
      );

      const acc = winPercentLossToAccuracy(winLoss);
      if (applied.color === 'w') whiteAccList.push(acc);
      else blackAccList.push(acc);

      results.push({
        ply: i + 1,
        moveNumber: Math.floor(i / 2) + 1,
        color: applied.color,
        san: applied.san,
        uci: `${applied.from}${applied.to}${applied.promotion ?? ''}`,
        from: applied.from,
        to: applied.to,
        fenBefore,
        fenAfter,
        evalBefore,
        evalAfter,
        cpLoss,
        bestMoveUci,
        bestMoveSan,
        classification: cls,
        explanation: explained.text,
        motif: explained.motif,
        pvSan,
        winPctBefore: Math.round(winBeforeForMover * 10) / 10,
        winPctAfter: Math.round(winAfterForMover * 10) / 10,
        engineDepth: afterLine?.depth ?? (sfReady ? 9 : 3),
      });

      setAnalysis([...results]);
      setProgress(Math.round(((i + 1) / verboseMoves.length) * 100));
    }

    const avg = (arr: number[]) =>
      arr.length > 0 ? Math.round(arr.reduce((a, b) => a + b, 0) / arr.length * 10) / 10 : 0;

    const accW = avg(whiteAccList);
    const accB = avg(blackAccList);

    const updatedGame: SavedGame = {
      ...game,
      movesCount: verboseMoves.length,
      accuracyWhite: accW,
      accuracyBlack: accB,
      ratingWhite: estimatePerformanceRating(accW, verboseMoves.length),
      ratingBlack: estimatePerformanceRating(accB, verboseMoves.length),
      analysis: results,
    };
    setActiveGame(updatedGame);
    onSaveGame(updatedGame);
    setAnalyzing(false);
    setCurrentPly(Math.min(1, results.length));
  };

  useEffect(() => {
    if (pendingGame) {
      runAnalysis(pendingGame);
      onClearPending();
    }
    return () => {
      cancelRef.current = true;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [pendingGame]);

  const handleAnalyzePgn = () => {
    setLichessError('');
    const test = new Chess();
    try {
      test.loadPgn(pgnInput);
    } catch {
      setLichessError('Invalid PGN. Paste a complete game with algebraic moves (e.g. 1. e4 e5 ...).');
      return;
    }
    const headers = test.getHeaders();
    const resStr = headers.Result;
    const result: SavedGame['result'] =
      resStr === '1-0' || resStr === '0-1' || resStr === '1/2-1/2' ? resStr : '*';
    const game: SavedGame = {
      id: `pgn-${Date.now()}`,
      date: new Date().toLocaleDateString(),
      whiteName: headers.White || 'White',
      blackName: headers.Black || 'Black',
      playerColor: 'w',
      result,
      pgn: pgnInput,
      openingName: headers.Opening || 'Imported PGN',
      movesCount: test.history().length,
      source: 'pgn',
    };
    runAnalysis(game);
  };

  const handleFetchLichess = async () => {
    setLichessError('');
    const trimmed = lichessUser.trim();
    if (!trimmed) {
      setLichessError(`Enter a ${importPlatform === 'chesscom' ? 'Chess.com' : 'Lichess'} username to import recent games.`);
      return;
    }
    setLichessLoading(true);
    if (importPlatform === 'lichess') onUpdateSettings({ lichessUsername: trimmed });
    try {
      const fetched =
        importPlatform === 'chesscom'
          ? await fetchChessComUserGames(trimmed, 12)
          : await fetchLichessUserGames(trimmed, 12);
      setLichessGames(fetched);
      if (fetched.length === 0) {
        setLichessError(`No public standard games found for "${trimmed}".`);
      }
    } catch (err) {
      setLichessError(err instanceof Error ? err.message : 'Unable to fetch games right now.');
    } finally {
      setLichessLoading(false);
    }
  };

  const currentAnalyzed = currentPly > 0 ? analysis[currentPly - 1] : null;
  const activeRetry = retryMode ? mistakeItems[retryIndex] : null;

  const displayFen = activeRetry
    ? activeRetry.fenBefore
    : currentAnalyzed
    ? currentAnalyzed.fenAfter
    : START_FEN;

  const displayEval = activeRetry
    ? activeRetry.evalBefore
    : currentAnalyzed
    ? currentAnalyzed.evalAfter
    : 0;

  const boardArrows: BoardArrow[] = useMemo(() => {
    if (activeRetry) {
      if (retryFeedback?.arrows) return retryFeedback.arrows;
      return [];
    }
    if (!currentAnalyzed) return [];
    const list: BoardArrow[] = [];
    if (
      currentAnalyzed.classification !== 'best' &&
      currentAnalyzed.classification !== 'brilliant' &&
      currentAnalyzed.classification !== 'great' &&
      currentAnalyzed.classification !== 'book' &&
      currentAnalyzed.bestMoveUci.length >= 4 &&
      currentAnalyzed.bestMoveUci !== currentAnalyzed.uci
    ) {
      list.push({
        from: currentAnalyzed.bestMoveUci.slice(0, 2),
        to: currentAnalyzed.bestMoveUci.slice(2, 4),
        color: '#16a34a',
      });
    }
    return list;
  }, [activeRetry, currentAnalyzed, retryFeedback]);

  const coachMessage: CoachMessage = useMemo(() => {
    if (activeRetry) {
      if (retryFeedback) return retryFeedback;
      return {
        id: `retry-prompt-${activeRetry.ply}`,
        title: `Retry Move ${activeRetry.moveNumber} (${activeRetry.color === 'w' ? 'White' : 'Black'})`,
        text: `In the game you played ${activeRetry.san} (${CLASSIFICATION_META[activeRetry.classification].label}). Find a stronger move on the board.`,
        tone: 'warning',
        classification: activeRetry.classification,
        timestamp: Date.now(),
      };
    }
    if (currentAnalyzed) {
      return {
        id: `rev-${currentAnalyzed.ply}`,
        title: `Move ${currentAnalyzed.moveNumber} · ${currentAnalyzed.san} (${formatEvalLabel(currentAnalyzed.evalAfter)})`,
        text: currentAnalyzed.explanation,
        tone:
          currentAnalyzed.classification === 'blunder'
            ? 'critical'
            : currentAnalyzed.classification === 'mistake' ||
              currentAnalyzed.classification === 'inaccuracy' ||
              currentAnalyzed.classification === 'missed_win'
            ? 'warning'
            : 'positive',
        classification: currentAnalyzed.classification,
        timestamp: Date.now(),
      };
    }
    return {
      id: 'rev-idle',
      title: 'Unlimited Free Game Review',
      text: 'Enter any Chess.com or Lichess username (no account needed), paste a PGN, or pick a saved game below for accuracy breakdown, plain-word coaching, and interactive Retry Mistakes.',
      tone: 'neutral',
      timestamp: Date.now(),
    };
  }, [activeRetry, currentAnalyzed, retryFeedback]);

  const handleRetryMove = ({ from, to, promotion }: { from: string; to: string; promotion?: string }) => {
    if (!activeRetry) return false;
    const chess = new Chess(activeRetry.fenBefore);
    let moved;
    try {
      moved = chess.move({ from, to, promotion: promotion || 'q' });
    } catch {
      return false;
    }
    const evalAfter = evaluatePosition(chess);
    const cpLoss =
      moved.color === 'w'
        ? Math.max(0, activeRetry.evalBefore - evalAfter)
        : Math.max(0, evalAfter - activeRetry.evalBefore);

    if (moved.san === activeRetry.bestMoveSan || cpLoss <= 50) {
      playChessSound('success', settings.soundEnabled);
      const text = `Spot on! ${moved.san} solves the position cleanly and avoids the slip from your game.`;
      setRetrySolved((prev) => (prev.includes(activeRetry.ply) ? prev : [...prev, activeRetry.ply]));
      setRetryFeedback({
        id: `retry-ok-${Date.now()}`,
        title: 'Solved!',
        text,
        tone: 'positive',
        classification: 'best',
        arrows: [{ from, to, color: '#16a34a' }],
        timestamp: Date.now(),
      });
      speakCoachText(text, {
        enabled: settings.voiceEnabled && settings.autoSpeak,
        persona: settings.coachPersona,
        voiceName: settings.voiceName,
        rateMultiplier: settings.speechRate,
      });
      return true;
    }

    playChessSound('error', settings.soundEnabled);
    const text = `Close, but ${moved.san} still misses the strongest idea. Check ${activeRetry.bestMoveUci.slice(0, 2)} → ${activeRetry.bestMoveUci.slice(2, 4)}.`;
    setRetryFeedback({
      id: `retry-no-${Date.now()}`,
      title: 'Try Again',
      text,
      tone: 'warning',
      timestamp: Date.now(),
    });
    return false;
  };

  // Speak coach commentary when auto-playing
  useEffect(() => {
    if (!autoPlay || !currentAnalyzed) return;
    speakCoachText(currentAnalyzed.explanation, {
      enabled: settings.voiceEnabled,
      persona: settings.coachPersona,
      voiceName: settings.voiceName,
      rateMultiplier: settings.speechRate,
    });
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [currentPly, autoPlay]);

  // White vs Black counts for Chess.com-style comparison table
  const countsBoth = useMemo(() => {
    const white: Partial<Record<MoveClassification, number>> = {};
    const black: Partial<Record<MoveClassification, number>> = {};
    for (const m of analysis) {
      if (m.color === 'w') white[m.classification] = (white[m.classification] ?? 0) + 1;
      else black[m.classification] = (black[m.classification] ?? 0) + 1;
    }
    return { white, black };
  }, [analysis]);

  // Phase summary (Opening / Middlegame / Endgame)
  const phaseSummary = useMemo(() => {
    const color = activeGame?.playerColor ?? 'w';
    const own = analysis.filter((m) => m.color === color);
    const calc = (items: AnalyzedMove[]) =>
      items.length === 0 ? null : computePhaseLabel(items.reduce((s, m) => s + m.cpLoss, 0) / items.length);
    return {
      opening: calc(own.filter((m) => m.moveNumber <= 10)),
      middlegame: calc(own.filter((m) => m.moveNumber > 10 && m.moveNumber <= 26)),
      endgame: calc(own.filter((m) => m.moveNumber > 26)),
    };
  }, [analysis, activeGame]);

  const jumpNextKeyMoment = () => {
    if (keyMoments.length === 0) return;
    const next = keyMoments.find((m) => m.ply > currentPly) ?? keyMoments[0];
    setRetryMode(false);
    setAutoPlay(false);
    setCurrentPly(next.ply);
  };

  // SVG Eval graph path
  const evalGraphPoints = useMemo(() => {
    if (analysis.length === 0) return '';
    return analysis
      .map((m, i) => {
        const x = analysis.length === 1 ? 50 : (i / (analysis.length - 1)) * 100;
        const clamped = Math.max(-700, Math.min(700, m.evalAfter));
        const y = 50 - (clamped / 700) * 44;
        return `${x.toFixed(2)},${y.toFixed(2)}`;
      })
      .join(' ');
  }, [analysis]);

  return (
    <div className="max-w-[1200px] mx-auto px-4 sm:px-6 py-4 sm:py-6">
      <div className="grid grid-cols-1 lg:grid-cols-[minmax(0,1fr)_400px] gap-6 items-start">
        {/* Left: Board + Review Controls + Eval Graph */}
        <div className="w-full max-w-[640px] mx-auto lg:mx-0 space-y-3">
          <ChessBoard
            fen={displayFen}
            orientation={orientation}
            themeId={settings.boardTheme}
            interactive={Boolean(activeRetry)}
            allowedColor={activeRetry?.color ?? 'both'}
            lastMove={
              !activeRetry && currentAnalyzed
                ? { from: currentAnalyzed.from, to: currentAnalyzed.to }
                : null
            }
            moveBadge={
              !activeRetry && currentAnalyzed
                ? { square: currentAnalyzed.to, classification: currentAnalyzed.classification }
                : null
            }
            arrows={boardArrows}
            showCoordinates={settings.showCoordinates}
            showEvalBar={settings.showEvalBar}
            evalCp={displayEval}
            onMove={activeRetry ? handleRetryMove : undefined}
          />

          {/* Stepper & Auto-Play Bar */}
          {analysis.length > 0 && !retryMode && (
            <div className="flex flex-wrap items-center justify-between gap-2 bg-[#161b23] rounded-lg px-3 py-2 border border-white/8">
              <div className="flex items-center gap-0.5">
                <button
                  type="button"
                  onClick={() => { setAutoPlay(false); setCurrentPly(0); }}
                  className="w-8 h-8 rounded hover:bg-white/10 flex items-center justify-center text-[#e2e8f0] cursor-pointer"
                  aria-label="First position"
                >
                  <ChevronsLeft className="w-4 h-4" />
                </button>
                <button
                  type="button"
                  onClick={() => { setAutoPlay(false); setCurrentPly((p) => Math.max(0, p - 1)); }}
                  className="w-8 h-8 rounded hover:bg-white/10 flex items-center justify-center text-[#e2e8f0] cursor-pointer"
                  aria-label="Previous move"
                >
                  <ChevronLeft className="w-4 h-4" />
                </button>
                <button
                  type="button"
                  onClick={() => setAutoPlay((a) => !a)}
                  className="w-8 h-8 rounded bg-white/8 hover:bg-white/14 flex items-center justify-center text-[#16a34a] cursor-pointer"
                  aria-label={autoPlay ? 'Pause review' : 'Auto-play review'}
                >
                  {autoPlay ? <Pause className="w-4 h-4" /> : <Play className="w-4 h-4" />}
                </button>
                <button
                  type="button"
                  onClick={() => { setAutoPlay(false); setCurrentPly((p) => Math.min(analysis.length, p + 1)); }}
                  className="w-8 h-8 rounded hover:bg-white/10 flex items-center justify-center text-[#e2e8f0] cursor-pointer"
                  aria-label="Next move"
                >
                  <ChevronRight className="w-4 h-4" />
                </button>
                <button
                  type="button"
                  onClick={() => { setAutoPlay(false); setCurrentPly(analysis.length); }}
                  className="w-8 h-8 rounded hover:bg-white/10 flex items-center justify-center text-[#e2e8f0] cursor-pointer"
                  aria-label="Last move"
                >
                  <ChevronsRight className="w-4 h-4" />
                </button>
              </div>

              <div className="flex items-center gap-1.5">
                {keyMoments.length > 0 && (
                  <button
                    type="button"
                    onClick={jumpNextKeyMoment}
                    className="inline-flex items-center gap-1 px-2.5 py-1.5 rounded-md bg-white/8 hover:bg-white/14 text-xs text-white cursor-pointer whitespace-nowrap"
                  >
                    <SkipForward className="w-3.5 h-3.5 text-[#f7c631]" />
                    Key Moment
                  </button>
                )}
                {mistakeItems.length > 0 && (
                  <button
                    type="button"
                    onClick={() => {
                      setAutoPlay(false);
                      setRetryMode(true);
                      setRetryIndex(0);
                      setRetryFeedback(null);
                    }}
                    className="inline-flex items-center gap-1 px-2.5 py-1.5 rounded-md bg-[#16a34a] hover:bg-[#15803d] text-white text-xs font-semibold cursor-pointer whitespace-nowrap"
                  >
                    <Target className="w-3.5 h-3.5" />
                    Retry {mistakeItems.length}
                  </button>
                )}
              </div>
            </div>
          )}

          {/* Retry Lab Controls */}
          {retryMode && activeRetry && (
            <div className="flex items-center justify-between gap-2 bg-[#161b23] rounded-lg px-3 py-2.5 border border-[#16a34a]/35">
              <div className="text-xs text-[#e2e8f0] font-mono-tabular">
                Mistake {retryIndex + 1}/{mistakeItems.length} · Solved {retrySolved.length}
              </div>
              <div className="flex items-center gap-1.5">
                <button
                  type="button"
                  onClick={() => {
                    setRetryFeedback({
                      id: `show-${Date.now()}`,
                      title: `Best move: ${activeRetry.bestMoveSan}`,
                      text: activeRetry.explanation,
                      tone: 'tip',
                      arrows: [
                        {
                          from: activeRetry.bestMoveUci.slice(0, 2),
                          to: activeRetry.bestMoveUci.slice(2, 4),
                          color: '#16a34a',
                        },
                      ],
                      timestamp: Date.now(),
                    });
                  }}
                  className="px-2.5 py-1.5 rounded bg-white/8 hover:bg-white/14 text-xs text-white cursor-pointer"
                >
                  Show Best
                </button>
                <button
                  type="button"
                  onClick={() => {
                    setRetryIndex((i) => (i + 1) % mistakeItems.length);
                    setRetryFeedback(null);
                  }}
                  className="px-2.5 py-1.5 rounded bg-[#16a34a] hover:bg-[#15803d] text-xs font-semibold text-white cursor-pointer"
                >
                  Next
                </button>
                <button
                  type="button"
                  onClick={() => {
                    setRetryMode(false);
                    setRetryFeedback(null);
                  }}
                  className="px-2.5 py-1.5 rounded bg-white/8 hover:bg-white/14 text-xs text-[#cbd5e1] cursor-pointer"
                >
                  Exit
                </button>
              </div>
            </div>
          )}

          {/* Stockfish Evaluation Graph with clickable turning-point dots */}
          {analysis.length > 1 && (
            <div className="rounded-lg bg-[#161b23] border border-white/8 p-3">
              <div className="flex items-center justify-between text-xs text-[#98a2b3] mb-2">
                <span>Stockfish Eval Graph (click any move)</span>
                <span className="font-mono-tabular">
                  {analyzing ? `Stockfish ${progress}%…` : `Depth ${currentAnalyzed?.engineDepth ?? 9} · Ply ${currentPly}/${analysis.length}`}
                </span>
              </div>
              <svg
                viewBox="0 0 100 100"
                preserveAspectRatio="none"
                className="w-full h-24 rounded bg-[#0e1116] cursor-pointer"
                onClick={(e) => {
                  const rect = e.currentTarget.getBoundingClientRect();
                  const ratio = (e.clientX - rect.left) / rect.width;
                  const idx = Math.max(0, Math.min(analysis.length - 1, Math.round(ratio * (analysis.length - 1))));
                  setAutoPlay(false);
                  setRetryMode(false);
                  setCurrentPly(idx + 1);
                }}
              >
                <line x1="0" y1="50" x2="100" y2="50" stroke="rgba(255,255,255,0.16)" strokeWidth="0.8" />
                <polygon
                  points={`0,50 ${evalGraphPoints} 100,50`}
                  fill="rgba(244,244,241,0.16)"
                />
                <polyline
                  points={evalGraphPoints}
                  fill="none"
                  stroke="#22c55e"
                  strokeWidth="1.5"
                />
                {analysis.map((m, i) => {
                  if (
                    m.classification !== 'blunder' &&
                    m.classification !== 'mistake' &&
                    m.classification !== 'brilliant' &&
                    m.classification !== 'great'
                  ) {
                    return null;
                  }
                  const cx = analysis.length === 1 ? 50 : (i / (analysis.length - 1)) * 100;
                  const clamped = Math.max(-700, Math.min(700, m.evalAfter));
                  const cy = 50 - (clamped / 700) * 44;
                  return (
                    <circle
                      key={m.ply}
                      cx={cx}
                      cy={cy}
                      r="1.9"
                      fill={CLASSIFICATION_META[m.classification].color}
                    />
                  );
                })}
                {currentPly > 0 && analysis.length > 1 && (
                  <line
                    x1={((currentPly - 1) / (analysis.length - 1)) * 100}
                    y1="0"
                    x2={((currentPly - 1) / (analysis.length - 1)) * 100}
                    y2="100"
                    stroke="#f7c631"
                    strokeWidth="1.1"
                  />
                )}
              </svg>
            </div>
          )}

          {/* Stockfish Best Continuation Line (PV) */}
          {!retryMode && currentAnalyzed?.pvSan && currentAnalyzed.pvSan.length > 0 && (
            <div className="rounded-lg bg-[#161b23] border border-white/8 px-3.5 py-2.5 flex flex-wrap items-center gap-2 text-xs">
              <span className="font-semibold text-[#22c55e]">Stockfish Best Line</span>
              <span className="font-mono-tabular text-[#e2e8f0]">
                {currentAnalyzed.pvSan.join(' ')}
              </span>
              {typeof currentAnalyzed.winPctAfter === 'number' && (
                <span className="ml-auto font-mono-tabular text-[11px] text-[#98a2b3]">
                  Win% {currentAnalyzed.winPctAfter}%
                </span>
              )}
            </div>
          )}
        </div>

        {/* Right: Coach + Chess.com Review Report + Import */}
        <div className="flex flex-col gap-4 w-full">
          <CoachPanel
            personaId={settings.coachPersona}
            message={coachMessage}
            voiceEnabled={settings.voiceEnabled}
            onToggleVoice={() => onUpdateSettings({ voiceEnabled: !settings.voiceEnabled })}
            onReplayVoice={() =>
              speakCoachText(coachMessage.text, {
                enabled: true,
                persona: settings.coachPersona,
                voiceName: settings.voiceName,
                rateMultiplier: settings.speechRate,
              })
            }
          />

          {/* Chess.com-Style White vs Black Game Review Report */}
          {activeGame && analysis.length > 0 && (
            <div className="rounded-lg bg-[#161b23] border border-white/8 p-4 space-y-4">
              <div className="flex items-center justify-between gap-2">
                <div className="min-w-0">
                  <div className="text-sm font-semibold text-[#f3f4f6] truncate">Game Review</div>
                  <div className="text-[11px] text-[#7f8b9c] truncate">
                    {activeGame.openingName} · {activeGame.result}
                  </div>
                </div>
                {analyzing && (
                  <span className="font-mono-tabular text-xs text-[#16a34a]">{progress}%</span>
                )}
              </div>

              {/* Side-by-Side Accuracy & Game Rating */}
              <div className="grid grid-cols-[1fr_auto_1fr] items-center gap-2 text-center">
                <div className="rounded-md bg-[#f3f4f6] text-[#0e1116] py-2.5 px-2">
                  <div className="text-[11px] font-medium truncate">{activeGame.whiteName}</div>
                  <div className="font-mono-tabular text-xl font-bold leading-tight">
                    {activeGame.accuracyWhite ?? '—'}%
                  </div>
                  <div className="font-mono-tabular text-[10px] text-[#52525b]">
                    Est. {activeGame.ratingWhite ?? '—'}
                  </div>
                </div>

                <span className="text-[11px] text-[#667085] font-medium">vs</span>

                <div className="rounded-md bg-[#0e1116] border border-white/12 text-[#f3f4f6] py-2.5 px-2">
                  <div className="text-[11px] font-medium text-[#cbd5e1] truncate">{activeGame.blackName}</div>
                  <div className="font-mono-tabular text-xl font-bold leading-tight">
                    {activeGame.accuracyBlack ?? '—'}%
                  </div>
                  <div className="font-mono-tabular text-[10px] text-[#7f8b9c]">
                    Est. {activeGame.ratingBlack ?? '—'}
                  </div>
                </div>
              </div>

              {/* Phase Breakdown */}
              <div className="grid grid-cols-3 gap-2 pt-1 border-t border-white/8 text-center">
                {[
                  { label: 'Opening', data: phaseSummary.opening },
                  { label: 'Middlegame', data: phaseSummary.middlegame },
                  { label: 'Endgame', data: phaseSummary.endgame },
                ].map((ph) => (
                  <div key={ph.label} className="rounded bg-[#1b1b20] py-1.5 px-1">
                    <div className="text-[10px] text-[#7f8b9c]">{ph.label}</div>
                    <div
                      className="text-[11px] font-semibold"
                      style={{ color: ph.data?.color ?? '#667085' }}
                    >
                      {ph.data?.label ?? '—'}
                    </div>
                  </div>
                ))}
              </div>

              {/* Full White vs Black Classification Table */}
              <div className="space-y-1 pt-2 border-t border-white/8 text-xs">
                {REVIEW_ROWS.map((cls) => {
                  const meta = CLASSIFICATION_META[cls];
                  const wc = countsBoth.white[cls] ?? 0;
                  const bc = countsBoth.black[cls] ?? 0;
                  if (wc === 0 && bc === 0 && (cls === 'brilliant' || cls === 'great' || cls === 'missed_win')) {
                    return null;
                  }
                  return (
                    <div
                      key={cls}
                      className="grid grid-cols-[44px_1fr_44px] items-center py-0.5 px-1 rounded hover:bg-white/4"
                    >
                      <span className="font-mono-tabular font-semibold text-left text-[#f3f4f6]">
                        {wc}
                      </span>
                      <span className="flex items-center justify-center gap-1.5 text-[11px] text-[#cbd5e1]">
                        <span
                          className="w-4 h-4 rounded-full inline-flex items-center justify-center text-[9px] font-bold text-white shrink-0"
                          style={{ backgroundColor: meta.color }}
                        >
                          {meta.symbol}
                        </span>
                        {meta.label}
                      </span>
                      <span className="font-mono-tabular font-semibold text-right text-[#e2e8f0]">
                        {bc}
                      </span>
                    </div>
                  );
                })}
              </div>
            </div>
          )}

          {/* Move-by-Move Breakdown */}
          {analysis.length > 0 && (
            <div className="rounded-lg bg-[#161b23] border border-white/8 overflow-hidden">
              <div className="px-4 py-2.5 border-b border-white/8 text-xs font-medium text-[#f3f4f6]">
                Move-by-Move Breakdown
              </div>
              <div className="max-h-[190px] overflow-y-auto chess-scroll p-1.5 space-y-0.5">
                {analysis.map((m) => {
                  const meta = CLASSIFICATION_META[m.classification];
                  const active = currentPly === m.ply && !retryMode;
                  return (
                    <button
                      key={m.ply}
                      type="button"
                      onClick={() => {
                        setAutoPlay(false);
                        setRetryMode(false);
                        setCurrentPly(m.ply);
                      }}
                      className={`w-full flex items-center justify-between px-2.5 py-1.5 rounded text-xs transition-colors cursor-pointer ${
                        active ? 'bg-white/12 text-white' : 'hover:bg-white/6 text-[#e2e8f0]'
                      }`}
                    >
                      <span className="font-mono-tabular">
                        <span className="text-[#667085] mr-1.5">
                          {m.moveNumber}.{m.color === 'b' ? '..' : ''}
                        </span>
                        {m.san}
                      </span>
                      <span className="font-mono-tabular text-[11px]" style={{ color: meta.color }}>
                        {meta.symbol} {formatEvalLabel(m.evalAfter)}
                      </span>
                    </button>
                  );
                })}
              </div>
            </div>
          )}

          {/* Chess.com / Lichess Zero-Account Import */}
          <div className="rounded-lg bg-[#161b23] border border-white/8 p-4 space-y-2.5">
            <div className="flex items-center justify-between gap-2">
              <span className="text-xs font-semibold text-[#f3f4f6]">Import Games (no account)</span>
              <div className="flex items-center p-0.5 bg-[#0b0e12] rounded">
                <button
                  type="button"
                  onClick={() => setImportPlatform('chesscom')}
                  className={`px-2 py-0.5 rounded text-[11px] font-medium cursor-pointer ${
                    importPlatform === 'chesscom' ? 'bg-[#1e2430] text-white' : 'text-[#7f8b9c]'
                  }`}
                >
                  Chess.com
                </button>
                <button
                  type="button"
                  onClick={() => setImportPlatform('lichess')}
                  className={`px-2 py-0.5 rounded text-[11px] font-medium cursor-pointer ${
                    importPlatform === 'lichess' ? 'bg-[#1e2430] text-white' : 'text-[#7f8b9c]'
                  }`}
                >
                  Lichess
                </button>
              </div>
            </div>
            <div className="flex gap-2">
              <input
                type="text"
                value={lichessUser}
                onChange={(e) => setLichessUser(e.target.value)}
                onKeyDown={(e) => e.key === 'Enter' && handleFetchLichess()}
                placeholder={importPlatform === 'chesscom' ? 'Chess.com username (e.g. hikaru)' : 'Lichess username (e.g. DrNykterstein)'}
                className="flex-1 min-w-0 px-3 py-2 rounded-md bg-[#0b0e12] border border-white/10 text-xs text-white placeholder:text-[#667085] focus:outline-none focus:border-[#22c55e]"
              />
              <button
                type="button"
                onClick={handleFetchLichess}
                disabled={lichessLoading}
                className="inline-flex items-center gap-1.5 px-3 py-2 rounded-md bg-[#16a34a] hover:bg-[#15803d] disabled:opacity-60 text-white text-xs font-semibold whitespace-nowrap cursor-pointer"
              >
                <Download className="w-3.5 h-3.5" />
                {lichessLoading ? 'Loading…' : 'Fetch'}
              </button>
            </div>
            {lichessError && <p className="text-xs text-red-400">{lichessError}</p>}

            {lichessGames.length > 0 && (
              <div className="max-h-[140px] overflow-y-auto chess-scroll space-y-1 pt-1">
                {lichessGames.map((g) => (
                  <button
                    key={g.id}
                    type="button"
                    onClick={() => runAnalysis(g)}
                    className="w-full text-left px-2.5 py-2 rounded bg-[#1a1a1f] hover:bg-[#2a2a33] transition-colors cursor-pointer"
                  >
                    <div className="flex items-center justify-between text-xs text-[#f3f4f6]">
                      <span className="truncate">{g.whiteName} vs {g.blackName}</span>
                      <span className="font-mono-tabular text-[#7f8b9c] ml-2 shrink-0">{g.result}</span>
                    </div>
                    <div className="text-[11px] text-[#7f8b9c] truncate">{g.openingName} · {g.date}</div>
                  </button>
                ))}
              </div>
            )}
          </div>

          {/* PGN Paste */}
          <div className="rounded-lg bg-[#161b23] border border-white/8 p-4 space-y-2.5">
            <div className="flex items-center justify-between">
              <span className="text-xs font-semibold text-[#f3f4f6]">Paste PGN to Review</span>
              <button
                type="button"
                onClick={() => setPgnInput(SAMPLE_REVIEW_GAMES[1].pgn)}
                className="text-[11px] text-[#16a34a] hover:underline cursor-pointer"
              >
                Load Opera Game
              </button>
            </div>
            <textarea
              value={pgnInput}
              onChange={(e) => setPgnInput(e.target.value)}
              rows={3}
              className="w-full px-3 py-2 rounded-md bg-[#0e1116] border border-white/10 font-mono-tabular text-[11px] text-[#f3f4f6] focus:outline-none focus:border-[#16a34a]"
              placeholder="1. e4 e5 2. Nf3 Nc6 ..."
            />
            <button
              type="button"
              onClick={handleAnalyzePgn}
              disabled={analyzing}
              className="w-full inline-flex items-center justify-center gap-1.5 px-3 py-2 rounded-md bg-[#16a34a] hover:bg-[#15803d] disabled:opacity-60 text-white text-xs font-semibold cursor-pointer"
            >
              <Play className="w-3.5 h-3.5" />
              {analyzing ? `Analyzing ${progress}%…` : 'Start Game Review'}
            </button>

            {savedGames.length > 0 && (
              <div className="pt-2 border-t border-white/8 space-y-1">
                <div className="text-[11px] text-[#7f8b9c] mb-1">Recent Saved Games</div>
                {savedGames.slice(0, 4).map((g) => (
                  <button
                    key={g.id}
                    type="button"
                    onClick={() => runAnalysis(g)}
                    className="w-full flex items-center justify-between px-2.5 py-1.5 rounded bg-[#1b1b20] hover:bg-[#2a2a33] text-xs text-[#e2e8f0] cursor-pointer"
                  >
                    <span className="truncate">{g.whiteName} vs {g.blackName}</span>
                    <span className="font-mono-tabular text-[11px] text-[#7f8b9c] shrink-0 ml-2">
                      {g.playerColor === 'w' ? g.accuracyWhite ?? '' : g.accuracyBlack ?? ''}{g.analysis ? '%' : ''}
                    </span>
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
