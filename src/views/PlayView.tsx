import { useEffect, useMemo, useRef, useState } from 'react';
import { Chess, Move } from 'chess.js';
import {
  FlipVertical2,
  Flag,
  Undo2,
  RefreshCw,
  ClipboardCheck,
  Users,
  Bot,
  Handshake,
} from 'lucide-react';
import {
  BOT_LEVELS,
  type BoardArrow,
  type BotLevelId,
  type CoachMessage,
  type PieceColor,
  type SavedGame,
  type UserSettings,
} from '../types/chess';
import {
  analyzeLocalPosition,
  computeMaterialDiff,
  evaluatePosition,
  moveToUci,
  pickBotMove,
} from '../engine/chessEngine';
import { stockfishEngine } from '../engine/stockfishService';
import {
  buildMoveExplanation,
  buildPreMoveWarning,
  buildWhyMessage,
  classifyMove,
} from '../engine/coachEngine';
import { fetchLichessCloudEval } from '../services/lichessService';
import { playChessSound } from '../services/soundService';
import { speakCoachText, stopSpeaking } from '../services/voiceService';
import { ChessBoard } from '../components/ChessBoard';
import { ChessPieceSvg } from '../components/ChessPieces';
import { CoachPanel } from '../components/CoachPanel';

interface PlayViewProps {
  settings: UserSettings;
  onUpdateSettings: (patch: Partial<UserSettings>) => void;
  onGameSaved: (game: SavedGame) => void;
  onSendToReview: (game: SavedGame) => void;
  newGameSignal: number;
  initialTrainMode?: boolean;
}

function formatGameClock(sec: number): string {
  const s = Math.max(0, sec);
  const m = Math.floor(s / 60);
  const r = s % 60;
  return `${m}:${String(r).padStart(2, '0')}`;
}

function getStockfishBotConfig(levelId: BotLevelId): { skillLevel: number; depth: number; movetimeMs: number } {
  switch (levelId) {
    case 'beginner':
      return { skillLevel: 1, depth: 1, movetimeMs: 140 };
    case 'club':
      return { skillLevel: 5, depth: 3, movetimeMs: 200 };
    case 'intermediate':
      return { skillLevel: 10, depth: 5, movetimeMs: 280 };
    case 'strong':
      return { skillLevel: 15, depth: 7, movetimeMs: 380 };
    case 'master':
    default:
      return { skillLevel: 20, depth: 10, movetimeMs: 520 };
  }
}

interface PendingWarning {
  from: string;
  to: string;
  promotion?: string;
  fenBefore: string;
  warningMessage: CoachMessage;
}

export function PlayView({
  settings,
  onUpdateSettings,
  onGameSaved,
  onSendToReview,
  newGameSignal,
  initialTrainMode = false,
}: PlayViewProps) {
  const chessRef = useRef(new Chess());
  const botTimerRef = useRef<number | null>(null);
  const savedOnceRef = useRef(false);

  const [mode, setMode] = useState<'bot' | 'local'>('bot');
  const [botLevelId, setBotLevelId] = useState<BotLevelId>('club');
  const [playerColor, setPlayerColor] = useState<PieceColor>('w');
  const [orientation, setOrientation] = useState<PieceColor>('w');
  const [fen, setFen] = useState(chessRef.current.fen());
  const [history, setHistory] = useState<Move[]>([]);
  const [evalCp, setEvalCp] = useState(0);
  const [arrows, setArrows] = useState<BoardArrow[]>([]);
  const [botThinking, setBotThinking] = useState(false);
  const [resignedBy, setResignedBy] = useState<PieceColor | null>(null);
  const [drawAgreed, setDrawAgreed] = useState(false);
  const [pendingWarning, setPendingWarning] = useState<PendingWarning | null>(null);
  const [lastSavedGame, setLastSavedGame] = useState<SavedGame | null>(null);
  const [setupOpen, setSetupOpen] = useState(false);
  const [trainMode, setTrainMode] = useState(initialTrainMode);
  const [whiteSec, setWhiteSec] = useState(600);
  const [blackSec, setBlackSec] = useState(600);

  const [coachMsg, setCoachMsg] = useState<CoachMessage>({
    id: 'welcome',
    title: 'Ready when you are',
    text: 'Control the center, develop your knights and bishops early, and remember to castle. I will nudge you gently if a big threat pops up.',
    tone: 'neutral',
    timestamp: Date.now(),
  });

  const activeBot = BOT_LEVELS.find((b) => b.id === botLevelId) ?? BOT_LEVELS[1];

  const speak = (text: string) => {
    if (settings.voiceEnabled && settings.autoSpeak) {
      speakCoachText(text, {
        enabled: true,
        persona: settings.coachPersona,
        voiceName: settings.voiceName,
        rateMultiplier: settings.speechRate,
      });
    }
  };

  const resetGame = (opts?: { color?: PieceColor; nextMode?: 'bot' | 'local'; nextBot?: BotLevelId }) => {
    if (botTimerRef.current) {
      window.clearTimeout(botTimerRef.current);
      botTimerRef.current = null;
    }
    stopSpeaking();
    const chosenColor = opts?.color ?? playerColor;
    const chosenMode = opts?.nextMode ?? mode;
    if (opts?.nextMode) setMode(chosenMode);
    if (opts?.nextBot) setBotLevelId(opts.nextBot);
    setPlayerColor(chosenColor);
    setOrientation(chosenColor);
    chessRef.current = new Chess();
    savedOnceRef.current = false;
    setFen(chessRef.current.fen());
    setHistory([]);
    setEvalCp(0);
    setArrows([]);
    setResignedBy(null);
    setDrawAgreed(false);
    setPendingWarning(null);
    setLastSavedGame(null);
    setBotThinking(false);
    setSetupOpen(false);
    setWhiteSec(600);
    setBlackSec(600);
    setCoachMsg({
      id: `start-${Date.now()}`,
      title: 'New game started',
      text:
        chosenMode === 'bot'
          ? chosenColor === 'w'
            ? 'You have White. Open strongly with e4 or d4 to claim central space.'
            : `You have Black against ${BOT_LEVELS.find((b) => b.id === (opts?.nextBot ?? botLevelId))?.name ?? activeBot.name}. Let’s see how they open.`
          : 'Local two-player mode active. Take turns on the board and ask the coach anytime.',
      tone: 'neutral',
      timestamp: Date.now(),
    });
  };

  useEffect(() => {
    if (newGameSignal > 0) {
      setSetupOpen(true);
    }
  }, [newGameSignal]);

  useEffect(() => {
    return () => {
      if (botTimerRef.current) window.clearTimeout(botTimerRef.current);
      stopSpeaking();
    };
  }, []);

  const gameOver = chessRef.current.isGameOver() || resignedBy !== null || drawAgreed;

  // Live chess clock timer ticking during active play
  useEffect(() => {
    if (gameOver || pendingWarning || history.length === 0) return;
    const id = window.setInterval(() => {
      if (chessRef.current.turn() === 'w') {
        setWhiteSec((s) => Math.max(0, s - 1));
      } else {
        setBlackSec((s) => Math.max(0, s - 1));
      }
    }, 1000);
    return () => window.clearInterval(id);
  }, [gameOver, pendingWarning, history.length]);

  useEffect(() => {
    if (initialTrainMode) {
      setTrainMode(true);
      onUpdateSettings({ coachInterrupts: true, interruptEveryMove: true });
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [initialTrainMode]);

  const finalizeGameIfNeeded = (resigned?: PieceColor | null) => {
    const chess = chessRef.current;
    const ended = chess.isGameOver() || Boolean(resigned);
    if (!ended || savedOnceRef.current) return;
    savedOnceRef.current = true;
    playChessSound('end', settings.soundEnabled);

    let result: SavedGame['result'] = '1/2-1/2';
    if (resigned) {
      result = resigned === 'w' ? '0-1' : '1-0';
    } else if (chess.isCheckmate()) {
      result = chess.turn() === 'w' ? '0-1' : '1-0';
    }

    const firstMove = chess.history()[0] ?? '';
    const openingGuess =
      firstMove === 'e4' ? "King's Pawn Game" : firstMove === 'd4' ? "Queen's Pawn Game" : 'Standard Game';

    const saved: SavedGame = {
      id: `cm-${Date.now()}`,
      date: new Date().toLocaleDateString(),
      whiteName: mode === 'bot' ? (playerColor === 'w' ? 'You' : activeBot.name) : 'White',
      blackName: mode === 'bot' ? (playerColor === 'b' ? 'You' : activeBot.name) : 'Black',
      playerColor,
      result,
      pgn: chess.pgn(),
      openingName: openingGuess,
      movesCount: chess.history().length,
      source: 'chessmate',
    };
    setLastSavedGame(saved);
    onGameSaved(saved);

    const outcomeText = resigned
      ? `${resigned === playerColor ? 'Game resigned.' : 'Your opponent resigned!'} Open Review Game to walk through the key moments.`
      : chess.isCheckmate()
      ? chess.turn() === playerColor
        ? 'Checkmate. Tough finish—let’s inspect the turning point in Review Game.'
        : 'Checkmate! Well played. Tap Review Game to see your accuracy and highlights.'
      : 'Draw! Solid fight. Review Game will highlight any chances you can sharpen next time.';

    const msg: CoachMessage = {
      id: `end-${Date.now()}`,
      title: 'Game Complete',
      text: outcomeText,
      tone: 'positive',
      timestamp: Date.now(),
    };
    setCoachMsg(msg);
    speak(outcomeText);
  };

  const playSoundForMove = (move: Move, chessAfter: Chess) => {
    if (chessAfter.isCheck()) {
      playChessSound('check', settings.soundEnabled);
    } else if (move.promotion) {
      playChessSound('promote', settings.soundEnabled);
    } else if (move.flags.includes('k') || move.flags.includes('q')) {
      playChessSound('castle', settings.soundEnabled);
    } else if (move.captured) {
      playChessSound('capture', settings.soundEnabled);
    } else {
      playChessSound('move', settings.soundEnabled);
    }
  };

  // Trigger Stockfish-powered adaptive bot turn automatically
  useEffect(() => {
    if (mode !== 'bot' || gameOver || pendingWarning) return;
    const chess = chessRef.current;
    if (chess.turn() === playerColor) return;

    let cancelled = false;
    const startFen = chess.fen();
    setBotThinking(true);

    botTimerRef.current = window.setTimeout(async () => {
      let played: Move | null = null;
      let sfEval: number | null = null;

      try {
        const cfg = getStockfishBotConfig(activeBot.id);
        const sfLine = await stockfishEngine.analyzeFen(startFen, {
          depth: cfg.depth,
          movetimeMs: cfg.movetimeMs,
          multiPv: 1,
          skillLevel: cfg.skillLevel,
        });
        if (!cancelled && chessRef.current.fen() === startFen && chessRef.current.turn() !== playerColor && sfLine?.bestMoveUci) {
          const applied = chessRef.current.move({
            from: sfLine.bestMoveUci.slice(0, 2),
            to: sfLine.bestMoveUci.slice(2, 4),
            promotion: sfLine.bestMoveUci[4] || undefined,
          });
          if (applied) {
            played = applied;
            sfEval = sfLine.scoreCp;
          }
        }
      } catch {
        // Fallback to local engine below
      }

      if (!played && !cancelled && chessRef.current.fen() === startFen && chessRef.current.turn() !== playerColor) {
        const fallback = pickBotMove(startFen, activeBot);
        if (fallback) {
          played = chessRef.current.move(fallback.san);
        }
      }

      if (!cancelled && played) {
        playSoundForMove(played, chessRef.current);
        setFen(chessRef.current.fen());
        setHistory(chessRef.current.history({ verbose: true }));
        setEvalCp(sfEval ?? evaluatePosition(chessRef.current));
        setArrows([]);
        if (chessRef.current.isGameOver()) {
          finalizeGameIfNeeded();
        }
      }
      if (!cancelled) setBotThinking(false);
    }, 320);

    return () => {
      cancelled = true;
      if (botTimerRef.current) {
        window.clearTimeout(botTimerRef.current);
        botTimerRef.current = null;
      }
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [fen, mode, playerColor, botLevelId, gameOver, pendingWarning]);

  const commitMove = (
    from: string,
    to: string,
    promotion?: string,
    skipInterrupt = false,
  ): boolean => {
    const chess = chessRef.current;
    if (chess.isGameOver() || resignedBy) return false;
    const fenBefore = chess.fen();

    // Check candidate move legality on a clone first
    const test = new Chess(fenBefore);
    let candidate: Move;
    try {
      candidate = test.move({ from, to, promotion: promotion || 'q' });
    } catch {
      return false;
    }

    const evalBefore = evaluatePosition(chess);
    const bestBefore =
      settings.coachInterrupts && !skipInterrupt && mode === 'bot' && history.length >= 2
        ? analyzeLocalPosition(fenBefore, 2, 220)
        : null;

    const evalAfter = evaluatePosition(test);
    const cpLoss =
      candidate.color === 'w'
        ? Math.max(0, evalBefore - evalAfter)
        : Math.max(0, evalAfter - evalBefore);

    // Dr. Wolf-style pre-move gentle warning / Train With Coach pause
    const pauseThreshold = trainMode || settings.interruptEveryMove ? 35 : 155;
    if (
      (trainMode || settings.coachInterrupts) &&
      !skipInterrupt &&
      mode === 'bot' &&
      candidate.color === playerColor &&
      bestBefore &&
      bestBefore.bestMoveUci !== moveToUci(candidate) &&
      cpLoss >= pauseThreshold
    ) {
      const warning = buildPreMoveWarning(
        fenBefore,
        candidate,
        bestBefore.bestMoveUci,
        bestBefore.bestMoveSan,
        cpLoss,
        settings.coachPersona,
      );
      if (warning) {
        const customText =
          cpLoss >= 150
            ? `Wait! That weakens your position — opponent can punish it! Try ${bestBefore.bestMoveSan} instead.`
            : `Good idea, but ${bestBefore.bestMoveSan} was stronger here. Want to take it back?`;
        const adjusted: CoachMessage = { ...warning, text: customText };
        setPendingWarning({
          from,
          to,
          promotion,
          fenBefore,
          warningMessage: adjusted,
        });
        setCoachMsg(adjusted);
        if (settings.showThreatArrows && adjusted.arrows) {
          setArrows(adjusted.arrows);
        }
        playChessSound('error', settings.soundEnabled);
        speak(customText);
        return false;
      }
    }

    // Commit move for real
    const executed = chess.move({ from, to, promotion: promotion || 'q' });
    playSoundForMove(executed, chess);
    setFen(chess.fen());
    setHistory(chess.history({ verbose: true }));
    setEvalCp(evalAfter);
    setPendingWarning(null);

    const bestSan = bestBefore?.bestMoveSan ?? executed.san;
    const isBook = chess.history().length <= 4;
    const cls = classifyMove(cpLoss, evalBefore, evalAfter, executed.color, isBook);
    const explained = buildMoveExplanation(
      fenBefore,
      executed,
      bestSan,
      cpLoss,
      cls,
      settings.coachPersona,
    );

    const bestPraise =
      cls === 'best' || cls === 'great' || cls === 'brilliant'
        ? `Perfect! That's exactly what I would play! ${explained.text}`
        : explained.text;
    const nextMsg: CoachMessage = {
      id: `mv-${Date.now()}`,
      title: cls === 'best' || cls === 'great' || cls === 'brilliant' ? 'Perfect Move!' : explained.title,
      text: trainMode ? bestPraise : explained.text,
      tone:
        cls === 'blunder'
          ? 'critical'
          : cls === 'mistake' || cls === 'inaccuracy'
          ? 'warning'
          : cls === 'best' || cls === 'great' || cls === 'brilliant'
          ? 'positive'
          : 'neutral',
      moveSan: executed.san,
      classification: cls,
      arrows: explained.arrows,
      timestamp: Date.now(),
    };
    setCoachMsg(nextMsg);
    setArrows(settings.showThreatArrows ? explained.arrows : []);
    speak(explained.text);

    if (chess.isGameOver()) {
      finalizeGameIfNeeded();
    }
    return true;
  };

  const handleHint = async () => {
    const chess = chessRef.current;
    if (chess.isGameOver()) return;
    const currentFen = chess.fen();
    const sf = await stockfishEngine.analyzeFen(currentFen, { depth: 10, movetimeMs: 500, multiPv: 1 });
    const line = sf ?? (await fetchLichessCloudEval(currentFen)) ?? analyzeLocalPosition(currentFen, 3, 400);
    if (!line) return;

    const arrow: BoardArrow = {
      from: line.bestMoveUci.slice(0, 2),
      to: line.bestMoveUci.slice(2, 4),
      color: '#16a34a',
    };
    setArrows([arrow]);
    const sourceLabel =
      line.source === 'stockfish'
        ? ' (Stockfish 10)'
        : line.source === 'lichess'
        ? ' (Lichess Cloud Eval)'
        : '';
    const text = `Take a look at ${line.bestMoveSan}. It keeps your pieces active and improves your position${sourceLabel}.`;
    const msg: CoachMessage = {
      id: `hint-${Date.now()}`,
      title: `Hint · ${line.bestMoveSan}`,
      text,
      tone: 'tip',
      arrows: [arrow],
      timestamp: Date.now(),
    };
    setCoachMsg(msg);
    speak(text);
  };

  const handleAskWhy = async () => {
    const chess = chessRef.current;
    const currentFen = chess.fen();
    const sf = await stockfishEngine.analyzeFen(currentFen, { depth: 9, movetimeMs: 420, multiPv: 1 });
    const local = sf ?? (await fetchLichessCloudEval(currentFen)) ?? analyzeLocalPosition(currentFen, 2, 300);
    const last = history[history.length - 1] ?? null;
    const msg = buildWhyMessage(chess, last, local?.bestMoveSan, settings.coachPersona);
    setCoachMsg(msg);
    if (settings.showThreatArrows && msg.arrows) setArrows(msg.arrows);
    speak(msg.text);
  };

  const handleUndo = () => {
    if (botTimerRef.current) {
      window.clearTimeout(botTimerRef.current);
      botTimerRef.current = null;
    }
    setPendingWarning(null);
    setResignedBy(null);
    const chess = chessRef.current;
    if (mode === 'bot' && history.length >= 2 && chess.turn() === playerColor) {
      chess.undo();
      chess.undo();
    } else if (history.length >= 1) {
      chess.undo();
    }
    savedOnceRef.current = false;
    setLastSavedGame(null);
    setFen(chess.fen());
    setHistory(chess.history({ verbose: true }));
    setEvalCp(evaluatePosition(chess));
    setArrows([]);
    setBotThinking(false);
    setCoachMsg({
      id: `undo-${Date.now()}`,
      title: 'Move taken back',
      text: 'Take your time and look for a cleaner plan.',
      tone: 'neutral',
      timestamp: Date.now(),
    });
  };

  const lastMoveObj = history[history.length - 1] ?? null;
  const material = useMemo(() => computeMaterialDiff(chessRef.current), [fen]);

  // Pair moves into rows: 1. e4 e5
  const moveRows = useMemo(() => {
    const rows: Array<{ num: number; white?: Move; black?: Move }> = [];
    for (let i = 0; i < history.length; i += 2) {
      rows.push({
        num: Math.floor(i / 2) + 1,
        white: history[i],
        black: history[i + 1],
      });
    }
    return rows;
  }, [history]);

  const topColor: PieceColor = orientation === 'w' ? 'b' : 'w';
  const bottomColor: PieceColor = orientation;

  const renderPlayerBar = (side: PieceColor) => {
    const isBotSide = mode === 'bot' && side !== playerColor;
    const label = isBotSide ? `${activeBot.name} (${activeBot.rating})` : mode === 'bot' ? 'You' : side === 'w' ? 'White' : 'Black';
    const captured = side === 'w' ? material.whiteCaptured : material.blackCaptured;
    const adv = side === 'w' ? material.diff : -material.diff;
    const isTurn = chessRef.current.turn() === side && !gameOver;

    return (
      <div className="flex items-center justify-between gap-2 py-2">
        <div className="flex items-center gap-2.5 min-w-0">
          <div className="w-8 h-8 rounded-md bg-[#1e2430] border border-white/10 flex items-center justify-center shrink-0 text-xs font-semibold text-[#f3f4f6]">
            {isBotSide ? activeBot.name[0] : side === 'w' ? 'W' : 'B'}
          </div>
          <div className="min-w-0">
            <div className="flex items-center gap-2">
              <span className="text-sm font-semibold text-[#f3f4f6] truncate">{label}</span>
              {isTurn && (
                <span className="text-xs text-[#16a34a] font-medium whitespace-nowrap">
                  {isBotSide && botThinking ? 'Thinking…' : 'To move'}
                </span>
              )}
            </div>
            <div className="flex items-center gap-0.5 min-h-[16px]">
              {captured.slice(0, 12).map((pt, i) => (
                <div key={`${pt}-${i}`} className="w-3.5 h-3.5 opacity-90">
                  <ChessPieceSvg color={side === 'w' ? 'b' : 'w'} type={pt as 'p' | 'n' | 'b' | 'r' | 'q'} />
                </div>
              ))}
              {adv > 0 && (
                <span className="ml-1 font-mono-tabular text-[11px] text-[#b6c0ce]">+{adv}</span>
              )}
            </div>
          </div>
        </div>
        <div
          className={`px-2.5 py-1 rounded-md font-mono-tabular text-xs font-semibold shrink-0 border ${
            isTurn
              ? 'bg-[#f3f4f6] text-[#141712] border-[#f3f4f6]'
              : 'bg-[#161b23] text-[#b6c0ce] border-white/10'
          }`}
        >
          {formatGameClock(side === 'w' ? whiteSec : blackSec)}
        </div>
      </div>
    );
  };

  return (
    <div className="max-w-[1200px] mx-auto px-4 sm:px-6 py-4 sm:py-6">
      <div className="grid grid-cols-1 lg:grid-cols-[minmax(0,1fr)_360px] gap-6 items-start">
        {/* Left: Board Column */}
        <div className="w-full max-w-[640px] mx-auto lg:mx-0">
          {renderPlayerBar(topColor)}
          <ChessBoard
            fen={fen}
            orientation={orientation}
            themeId={settings.boardTheme}
            pieceSetId={settings.pieceSet}
            interactive={!gameOver && !botThinking && !pendingWarning}
            allowedColor={mode === 'bot' ? playerColor : 'both'}
            lastMove={lastMoveObj ? { from: lastMoveObj.from, to: lastMoveObj.to } : null}
            moveBadge={
              lastMoveObj && coachMsg.classification && coachMsg.moveSan === lastMoveObj.san
                ? { square: lastMoveObj.to, classification: coachMsg.classification }
                : null
            }
            arrows={arrows}
            showCoordinates={settings.showCoordinates}
            showEvalBar={settings.showEvalBar}
            evalCp={evalCp}
            onMove={({ from, to, promotion }) => commitMove(from, to, promotion)}
          />
          {renderPlayerBar(bottomColor)}
        </div>

        {/* Right: Coach + Controls + Move List */}
        <div className="flex flex-col gap-4 w-full">
          {/* Quick Setup Drawer */}
          {setupOpen ? (
            <div className="rounded-lg bg-[#161b23] border border-white/10 p-4 space-y-4">
              <div className="flex items-center justify-between">
                <h2 className="text-sm font-semibold text-[#f3f4f6]">New Game Setup</h2>
                <button
                  type="button"
                  onClick={() => setSetupOpen(false)}
                  className="text-xs text-[#98a2b3] hover:text-white cursor-pointer"
                >
                  Close
                </button>
              </div>

              <div className="grid grid-cols-2 gap-1 p-1 bg-[#0e1116] rounded-md">
                <button
                  type="button"
                  onClick={() => setMode('bot')}
                  className={`flex items-center justify-center gap-1.5 py-2 text-xs font-medium rounded cursor-pointer transition-colors ${
                    mode === 'bot' ? 'bg-[#262e3d] text-white' : 'text-[#98a2b3] hover:text-white'
                  }`}
                >
                  <Bot className="w-3.5 h-3.5" />
                  Coach Bot
                </button>
                <button
                  type="button"
                  onClick={() => setMode('local')}
                  className={`flex items-center justify-center gap-1.5 py-2 text-xs font-medium rounded cursor-pointer transition-colors ${
                    mode === 'local' ? 'bg-[#262e3d] text-white' : 'text-[#98a2b3] hover:text-white'
                  }`}
                >
                  <Users className="w-3.5 h-3.5" />
                  2 Players
                </button>
              </div>

              {mode === 'bot' && (
                <div className="space-y-2">
                  <label className="text-xs text-[#b6c0ce]">Opponent Strength</label>
                  <div className="grid grid-cols-1 gap-1.5">
                    {BOT_LEVELS.map((lvl) => (
                      <button
                        key={lvl.id}
                        type="button"
                        onClick={() => setBotLevelId(lvl.id)}
                        className={`flex items-center justify-between px-3 py-2 rounded-md border text-left transition-colors cursor-pointer ${
                          botLevelId === lvl.id
                            ? 'bg-[#16a34a]/15 border-[#16a34a]/50 text-white'
                            : 'bg-[#0b0e12] border-white/6 text-[#cbd5e1] hover:border-white/15'
                        }`}
                      >
                        <span className="text-xs font-medium">{lvl.name}</span>
                        <span className="font-mono-tabular text-xs text-[#98a2b3]">{lvl.rating}</span>
                      </button>
                    ))}
                  </div>
                </div>
              )}

              <div className="space-y-2">
                <label className="text-xs text-[#b6c0ce]">Play as</label>
                <div className="grid grid-cols-3 gap-1.5">
                  {[
                    { id: 'w' as const, label: 'White' },
                    { id: 'b' as const, label: 'Black' },
                    { id: 'r' as const, label: 'Random' },
                  ].map((opt) => (
                    <button
                      key={opt.id}
                      type="button"
                      onClick={() => {
                        const c: PieceColor =
                          opt.id === 'r' ? (Math.random() > 0.5 ? 'w' : 'b') : opt.id;
                        resetGame({ color: c, nextMode: mode, nextBot: botLevelId });
                      }}
                      className="py-2 rounded-md bg-[#16a34a] hover:bg-[#15803d] text-white text-xs font-semibold transition-colors cursor-pointer"
                    >
                      {opt.label}
                    </button>
                  ))}
                </div>
              </div>
            </div>
          ) : (
            <CoachPanel
              personaId={settings.coachPersona}
              avatarId={settings.coachAvatar}
              personalityId={settings.coachPersonality}
              thinking={botThinking}
              message={coachMsg}
              voiceEnabled={settings.voiceEnabled}
              onToggleVoice={() => onUpdateSettings({ voiceEnabled: !settings.voiceEnabled })}
              onReplayVoice={() =>
                speakCoachText(coachMsg.text, {
                  enabled: true,
                  persona: settings.coachPersona,
                  voiceName: settings.voiceName,
                  rateMultiplier: settings.speechRate,
                })
              }
              onHint={!gameOver && !pendingWarning ? handleHint : undefined}
              onAskWhy={!gameOver && !pendingWarning ? handleAskWhy : undefined}
              pendingWarning={Boolean(pendingWarning)}
              onTryAgain={() => {
                setPendingWarning(null);
                setArrows([]);
                setCoachMsg({
                  id: `retry-${Date.now()}`,
                  title: 'Good catch',
                  text: 'Re-check the board for hanging pieces or a safer developing move.',
                  tone: 'tip',
                  timestamp: Date.now(),
                });
              }}
              onPlayAnyway={() => {
                if (!pendingWarning) return;
                commitMove(pendingWarning.from, pendingWarning.to, pendingWarning.promotion, true);
              }}
            />
          )}

          {/* Game Completed Actions */}
          {gameOver && (
            <div className="rounded-lg bg-[#161b23] border border-[#16a34a]/35 p-4 flex flex-col gap-2.5">
              <div className="text-sm font-semibold text-[#f3f4f6]">
                {drawAgreed
                  ? 'Game drawn by agreement'
                  : resignedBy
                  ? `${resignedBy === 'w' ? 'Black' : 'White'} wins by resignation`
                  : chessRef.current.isCheckmate()
                  ? `${chessRef.current.turn() === 'w' ? 'Black' : 'White'} wins by checkmate`
                  : 'Game drawn'}
              </div>
              <div className="flex items-center gap-2">
                {lastSavedGame && (
                  <button
                    type="button"
                    onClick={() => onSendToReview(lastSavedGame)}
                    className="flex-1 inline-flex items-center justify-center gap-1.5 px-3 py-2 rounded-md bg-[#16a34a] hover:bg-[#15803d] text-white text-xs font-semibold transition-colors cursor-pointer whitespace-nowrap"
                  >
                    <ClipboardCheck className="w-3.5 h-3.5" />
                    Review Game
                  </button>
                )}
                <button
                  type="button"
                  onClick={() => resetGame()}
                  className="flex-1 inline-flex items-center justify-center gap-1.5 px-3 py-2 rounded-md bg-white/10 hover:bg-white/16 text-white text-xs font-medium transition-colors cursor-pointer whitespace-nowrap"
                >
                  <RefreshCw className="w-3.5 h-3.5" />
                  Play Again
                </button>
              </div>
            </div>
          )}

          {/* Compact Action Strip */}
          <div className="grid grid-cols-5 gap-1.5">
            <button
              type="button"
              onClick={handleUndo}
              disabled={history.length === 0}
              className="flex flex-col items-center justify-center gap-1 py-2.5 rounded-md bg-[#161b23] hover:bg-[#222936] disabled:opacity-40 text-[10px] text-[#e2e8f0] transition-colors cursor-pointer"
            >
              <Undo2 className="w-4 h-4" />
              Takeback
            </button>
            <button
              type="button"
              onClick={() => setOrientation((o) => (o === 'w' ? 'b' : 'w'))}
              className="flex flex-col items-center justify-center gap-1 py-2.5 rounded-md bg-[#161b23] hover:bg-[#222936] text-[10px] text-[#e2e8f0] transition-colors cursor-pointer"
            >
              <FlipVertical2 className="w-4 h-4" />
              Flip
            </button>
            <button
              type="button"
              onClick={() => setSetupOpen((s) => !s)}
              className="flex flex-col items-center justify-center gap-1 py-2.5 rounded-md bg-[#161b23] hover:bg-[#222936] text-[10px] text-[#e2e8f0] transition-colors cursor-pointer"
            >
              <RefreshCw className="w-4 h-4" />
              Setup
            </button>
            <button
              type="button"
              onClick={() => {
                if (gameOver || history.length === 0) return;
                setDrawAgreed(true);
                savedOnceRef.current = true;
                const saved: SavedGame = {
                  id: `cm-${Date.now()}`,
                  date: new Date().toLocaleDateString(),
                  whiteName: mode === 'bot' ? (playerColor === 'w' ? 'You' : activeBot.name) : 'White',
                  blackName: mode === 'bot' ? (playerColor === 'b' ? 'You' : activeBot.name) : 'Black',
                  playerColor,
                  result: '1/2-1/2',
                  pgn: chessRef.current.pgn(),
                  openingName: 'Drawn Game',
                  movesCount: chessRef.current.history().length,
                  source: 'chessmate',
                };
                setLastSavedGame(saved);
                onGameSaved(saved);
                setCoachMsg({
                  id: `draw-${Date.now()}`,
                  title: 'Draw Agreed',
                  text: 'Respectable draw! Open Review Game anytime to see where you could push for more.',
                  tone: 'neutral',
                  timestamp: Date.now(),
                });
              }}
              disabled={gameOver || history.length === 0}
              className="flex flex-col items-center justify-center gap-1 py-2.5 rounded-md bg-[#161b23] hover:bg-[#222936] disabled:opacity-40 text-[10px] text-[#e2e8f0] transition-colors cursor-pointer"
            >
              <Handshake className="w-4 h-4" />
              Draw
            </button>
            <button
              type="button"
              onClick={() => {
                if (gameOver || history.length === 0) return;
                setResignedBy(mode === 'bot' ? playerColor : chessRef.current.turn());
                finalizeGameIfNeeded(mode === 'bot' ? playerColor : chessRef.current.turn());
              }}
              disabled={gameOver || history.length === 0}
              className="flex flex-col items-center justify-center gap-1 py-2.5 rounded-md bg-[#161b23] hover:bg-red-500/20 disabled:opacity-40 text-[10px] text-[#e2e8f0] transition-colors cursor-pointer"
            >
              <Flag className="w-4 h-4" />
              Resign
            </button>
          </div>

          {/* Train With Coach toggles */}
          <div className="rounded-md bg-[#13171e] border border-white/6 px-3 py-2 space-y-2 text-xs text-[#cbd5e1]">
            <label className="flex items-center justify-between cursor-pointer">
              <span>Pause before mistakes (Coach mode)</span>
              <input
                type="checkbox"
                checked={settings.coachInterrupts}
                onChange={(e) => onUpdateSettings({ coachInterrupts: e.target.checked })}
                className="accent-[#16a34a] w-4 h-4"
              />
            </label>
            {settings.coachInterrupts && (
              <label className="flex items-center justify-between cursor-pointer text-[11px] text-[#98a2b3]">
                <span>Interrupt every imperfect move</span>
                <input
                  type="checkbox"
                  checked={settings.interruptEveryMove}
                  onChange={(e) => onUpdateSettings({ interruptEveryMove: e.target.checked })}
                  className="accent-[#16a34a] w-3.5 h-3.5"
                />
              </label>
            )}
          </div>

          {/* Move List */}
          <div className="rounded-lg bg-[#161b23] border border-white/8 overflow-hidden">
            <div className="px-4 py-2.5 border-b border-white/8 flex items-center justify-between text-xs text-[#98a2b3]">
              <span className="font-medium text-[#f3f4f6]">Moves</span>
              <span className="font-mono-tabular">{history.length} plies</span>
            </div>
            <div className="max-h-[220px] overflow-y-auto chess-scroll p-2">
              {moveRows.length === 0 ? (
                <p className="text-xs text-[#667085] text-center py-6">
                  Make your first move on the board.
                </p>
              ) : (
                <div className="space-y-0.5 text-xs font-mono-tabular">
                  {moveRows.map((row) => (
                    <div
                      key={row.num}
                      className="grid grid-cols-[32px_1fr_1fr] items-center px-2 py-1 rounded hover:bg-white/5"
                    >
                      <span className="text-[#667085]">{row.num}.</span>
                      <span className="text-[#f3f4f6]">{row.white?.san ?? ''}</span>
                      <span className="text-[#e2e8f0]">{row.black?.san ?? ''}</span>
                    </div>
                  ))}
                </div>
              )}
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}
