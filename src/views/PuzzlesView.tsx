import { useEffect, useRef, useState } from 'react';
import { Chess } from 'chess.js';
import { ArrowRight, Flame, Lightbulb, RefreshCw, Zap } from 'lucide-react';
import type {
  BoardArrow,
  ChessPuzzle,
  CoachMessage,
  PieceColor,
  PuzzleStats,
  UserSettings,
} from '../types/chess';
import { BUILT_IN_PUZZLES } from '../data/puzzles';
import { fetchLichessDailyPuzzle } from '../services/lichessService';
import { playChessSound } from '../services/soundService';
import { speakCoachText } from '../services/voiceService';
import { ChessBoard } from '../components/ChessBoard';
import { CoachPanel } from '../components/CoachPanel';

interface PuzzlesViewProps {
  settings: UserSettings;
  stats: PuzzleStats;
  onUpdateStats: (next: PuzzleStats) => void;
  onUpdateSettings: (patch: Partial<UserSettings>) => void;
}

export function PuzzlesView({
  settings,
  stats,
  onUpdateStats,
  onUpdateSettings,
}: PuzzlesViewProps) {
  const [puzzles, setPuzzles] = useState<ChessPuzzle[]>(BUILT_IN_PUZZLES);
  const [index, setIndex] = useState(0);
  const [dailyLoaded, setDailyLoaded] = useState(false);

  const activePuzzle = puzzles[index % puzzles.length];
  const chessRef = useRef(new Chess(activePuzzle.fen));
  const [fen, setFen] = useState(activePuzzle.fen);
  const [step, setStep] = useState(0);
  const [orientation, setOrientation] = useState<PieceColor>(chessRef.current.turn());
  const [lastMove, setLastMove] = useState<{ from: string; to: string } | null>(null);
  const [arrows, setArrows] = useState<BoardArrow[]>([]);
  const [status, setStatus] = useState<'solving' | 'solved' | 'failed'>('solving');
  const [rushActive, setRushActive] = useState(false);
  const [rushScore, setRushScore] = useState(0);
  const [rushStrikes, setRushStrikes] = useState(0);
  const [rushSec, setRushSec] = useState(180);
  const [rushBest, setRushBest] = useState(0);

  useEffect(() => {
    if (!rushActive) return;
    const t = window.setInterval(() => {
      setRushSec((s) => {
        if (s <= 1) {
          setRushActive(false);
          return 0;
        }
        return s - 1;
      });
    }, 1000);
    return () => window.clearInterval(t);
  }, [rushActive]);

  const [coachMsg, setCoachMsg] = useState<CoachMessage>({
    id: 'puz-start',
    title: `${activePuzzle.title} · ${activePuzzle.theme}`,
    text: `It’s ${chessRef.current.turn() === 'w' ? 'White' : 'Black'} to move. Look for checks, captures, and forcing threats.`,
    tone: 'tip',
    timestamp: Date.now(),
  });

  const loadPuzzle = (p: ChessPuzzle) => {
    const c = new Chess(p.fen);
    chessRef.current = c;
    setFen(p.fen);
    setStep(0);
    setOrientation(c.turn());
    setLastMove(null);
    setArrows([]);
    setStatus('solving');
    setCoachMsg({
      id: `puz-${p.id}-${Date.now()}`,
      title: `${p.title} · ${p.theme}`,
      text: `Find the best move for ${c.turn() === 'w' ? 'White' : 'Black'}.`,
      tone: 'tip',
      timestamp: Date.now(),
    });
  };

  useEffect(() => {
    if (dailyLoaded) return;
    setDailyLoaded(true);
    fetchLichessDailyPuzzle().then((daily) => {
      if (!daily) return;
      setPuzzles((prev) => {
        if (prev.some((x) => x.id === daily.id)) return prev;
        return [daily, ...prev];
      });
      setIndex(0);
      loadPuzzle(daily);
    });
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const handleMove = ({ from, to, promotion }: { from: string; to: string; promotion?: string }) => {
    if (status === 'solved') return false;
    const chess = chessRef.current;
    const expected = activePuzzle.solutionSan[step];
    if (!expected) return false;

    const test = new Chess(chess.fen());
    let attempt;
    try {
      attempt = test.move({ from, to, promotion: promotion || 'q' });
    } catch {
      return false;
    }

    if (attempt.san !== expected) {
      playChessSound('error', settings.soundEnabled);
      setStatus('failed');
      if (rushActive) {
        const nextStrikes = rushStrikes + 1;
        setRushStrikes(nextStrikes);
        if (nextStrikes >= 3) {
          setRushActive(false);
          setRushBest((b) => Math.max(b, rushScore));
        } else {
          window.setTimeout(() => {
            const ni = (index + 1) % puzzles.length;
            setIndex(ni);
            loadPuzzle(puzzles[ni]);
          }, 420);
        }
      }
      const prevTheme = stats.themeStats[activePuzzle.theme] ?? { solved: 0, failed: 0 };
      onUpdateStats({
        ...stats,
        failedCount: stats.failedCount + 1,
        currentStreak: 0,
        estimatedRating: Math.max(700, stats.estimatedRating - 12),
        themeStats: {
          ...stats.themeStats,
          [activePuzzle.theme]: { ...prevTheme, failed: prevTheme.failed + 1 },
        },
      });
      const text = `${attempt.san} isn’t the sharpest try. Look for a forcing move that attacks immediately.`;
      setCoachMsg({
        id: `puz-miss-${Date.now()}`,
        title: rushActive ? `Strike ${rushStrikes + 1}/3` : 'Not quite — try again',
        text,
        tone: 'warning',
        timestamp: Date.now(),
      });
      return false;
    }

    const executed = chess.move(attempt.san);
    playChessSound(executed.captured ? 'capture' : 'move', settings.soundEnabled);
    setFen(chess.fen());
    setLastMove({ from: executed.from, to: executed.to });
    setArrows([]);

    const nextStep = step + 1;
    if (nextStep >= activePuzzle.solutionSan.length) {
      setStep(nextStep);
      setStatus('solved');
      playChessSound('success', settings.soundEnabled);
      const alreadySolved = stats.solvedIds.includes(activePuzzle.id);
      const newStreak = stats.currentStreak + 1;
      const prevTheme = stats.themeStats[activePuzzle.theme] ?? { solved: 0, failed: 0 };
      onUpdateStats({
        ...stats,
        solvedIds: alreadySolved ? stats.solvedIds : [...stats.solvedIds, activePuzzle.id],
        currentStreak: newStreak,
        bestStreak: Math.max(stats.bestStreak, newStreak),
        estimatedRating: stats.estimatedRating + (alreadySolved ? 4 : 18),
        themeStats: {
          ...stats.themeStats,
          [activePuzzle.theme]: { ...prevTheme, solved: prevTheme.solved + 1 },
        },
      });
      setCoachMsg({
        id: `puz-ok-${Date.now()}`,
        title: 'Solved!',
        text: activePuzzle.explanation,
        tone: 'positive',
        timestamp: Date.now(),
      });
      speakCoachText(activePuzzle.explanation, {
        enabled: settings.voiceEnabled && settings.autoSpeak && !rushActive,
        persona: settings.coachPersona,
        voiceName: settings.voiceName,
        rateMultiplier: settings.speechRate,
      });
      if (rushActive) {
        const nextScore = rushScore + 1;
        setRushScore(nextScore);
        setRushBest((b) => Math.max(b, nextScore));
        window.setTimeout(() => {
          const ni = (index + 1) % puzzles.length;
          setIndex(ni);
          loadPuzzle(puzzles[ni]);
        }, 480);
      }
      return true;
    }

    // Play forced opponent reply
    const oppSan = activePuzzle.solutionSan[nextStep];
    setStep(nextStep);
    window.setTimeout(() => {
      const oppMove = chessRef.current.move(oppSan);
      if (oppMove) {
        playChessSound(oppMove.captured ? 'capture' : 'move', settings.soundEnabled);
        setFen(chessRef.current.fen());
        setLastMove({ from: oppMove.from, to: oppMove.to });
        setStep(nextStep + 1);
        setCoachMsg({
          id: `puz-cont-${Date.now()}`,
          title: 'Keep going!',
          text: `Nice move! After ${oppSan}, find the follow-up.`,
          tone: 'positive',
          timestamp: Date.now(),
        });
      }
    }, 360);
    return true;
  };

  const handleHint = () => {
    const expected = activePuzzle.solutionSan[step];
    if (!expected) return;
    const c = new Chess(chessRef.current.fen());
    const mv = c.move(expected);
    if (!mv) return;
    setArrows([{ from: mv.from, to: mv.to, color: '#81b64c' }]);
    setCoachMsg({
      id: `puz-hint-${Date.now()}`,
      title: `Hint · Move from ${mv.from}`,
      text: `Try the piece on ${mv.from} toward ${mv.to}.`,
      tone: 'tip',
      arrows: [{ from: mv.from, to: mv.to, color: '#81b64c' }],
      timestamp: Date.now(),
    });
  };

  const nextPuzzle = () => {
    const nextIdx = (index + 1) % puzzles.length;
    setIndex(nextIdx);
    loadPuzzle(puzzles[nextIdx]);
  };

  const startRush = () => {
    setRushActive(true);
    setRushScore(0);
    setRushStrikes(0);
    setRushSec(180);
    setIndex(0);
    loadPuzzle(puzzles[0]);
  };

  const rushClock = `${Math.floor(rushSec / 60)}:${String(rushSec % 60).padStart(2, '0')}`;

  return (
    <div className="max-w-[1200px] mx-auto px-4 sm:px-6 py-4 sm:py-6 space-y-4">
      <div className="rounded-lg bg-[#242429] border border-white/8 px-4 py-3 flex flex-wrap items-center justify-between gap-3">
        <div className="flex items-center gap-3 text-xs">
          <span className="inline-flex items-center gap-1.5 font-semibold text-[#f7c631]">
            <Zap className="w-4 h-4" />
            Puzzle Rush (3 min · 3 strikes)
          </span>
          <span className="font-mono-tabular text-[#d4d4dc]">
            Score {rushScore} · Best {rushBest} · Strikes {rushStrikes}/3
          </span>
        </div>
        {rushActive ? (
          <div className="flex items-center gap-2">
            <span className="font-mono-tabular text-sm font-bold text-white bg-[#18181b] px-2.5 py-1 rounded">
              {rushClock}
            </span>
            <button
              type="button"
              onClick={() => setRushActive(false)}
              className="px-3 py-1.5 rounded bg-white/10 hover:bg-white/18 text-xs text-white cursor-pointer"
            >
              Stop Rush
            </button>
          </div>
        ) : (
          <button
            type="button"
            onClick={startRush}
            className="inline-flex items-center gap-1.5 px-3.5 py-1.5 rounded bg-[#f7c631] hover:bg-[#fbd14b] text-[#141712] text-xs font-bold cursor-pointer"
          >
            <Zap className="w-3.5 h-3.5" />
            Start Puzzle Rush
          </button>
        )}
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-[minmax(0,1fr)_360px] gap-6 items-start">
        <div className="w-full max-w-[640px] mx-auto lg:mx-0 space-y-3">
          <div className="flex items-center justify-between text-xs text-[#b4b4bd]">
            <div>
              <span className="text-sm font-semibold text-[#f4f4f1] mr-2">
                {activePuzzle.title}
              </span>
              <span className="font-mono-tabular">
                {activePuzzle.theme} · {activePuzzle.rating} · {activePuzzle.source === 'lichess' ? 'Lichess Daily' : 'Offline Bank'}
              </span>
            </div>
            <span className="inline-flex items-center gap-1 font-mono-tabular text-[#f7c631]">
              <Flame className="w-3.5 h-3.5" />
              {stats.currentStreak}
            </span>
          </div>

          <ChessBoard
            fen={fen}
            orientation={orientation}
            themeId={settings.boardTheme}
            pieceSetId={settings.pieceSet}
            interactive={status !== 'solved'}
            allowedColor={orientation}
            lastMove={lastMove}
            arrows={arrows}
            showCoordinates={settings.showCoordinates}
            onMove={handleMove}
          />
        </div>

        <div className="flex flex-col gap-4 w-full">
          <CoachPanel
            personaId={settings.coachPersona}
            avatarId={settings.coachAvatar}
            personalityId={settings.coachPersonality}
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
            onHint={status !== 'solved' ? handleHint : undefined}
          />

          <div className="flex gap-2">
            {status === 'solved' ? (
              <button
                type="button"
                onClick={nextPuzzle}
                className="flex-1 inline-flex items-center justify-center gap-1.5 px-4 py-2.5 rounded-md bg-[#81b64c] hover:bg-[#92c85c] text-[#141712] text-xs font-semibold cursor-pointer"
              >
                Next Puzzle
                <ArrowRight className="w-4 h-4" />
              </button>
            ) : (
              <>
                <button
                  type="button"
                  onClick={handleHint}
                  className="flex-1 inline-flex items-center justify-center gap-1.5 px-3 py-2.5 rounded-md bg-[#242429] hover:bg-[#303039] border border-white/8 text-xs text-[#e4e4e7] cursor-pointer"
                >
                  <Lightbulb className="w-3.5 h-3.5 text-[#f7c631]" />
                  Hint
                </button>
                <button
                  type="button"
                  onClick={() => loadPuzzle(activePuzzle)}
                  className="flex-1 inline-flex items-center justify-center gap-1.5 px-3 py-2.5 rounded-md bg-[#242429] hover:bg-[#303039] border border-white/8 text-xs text-[#e4e4e7] cursor-pointer"
                >
                  <RefreshCw className="w-3.5 h-3.5" />
                  Retry
                </button>
                <button
                  type="button"
                  onClick={nextPuzzle}
                  className="px-3 py-2.5 rounded-md bg-[#242429] hover:bg-[#303039] border border-white/8 text-xs text-[#b4b4bd] cursor-pointer"
                >
                  Skip
                </button>
              </>
            )}
          </div>

          <div className="rounded-lg bg-[#242429] border border-white/8 p-4 grid grid-cols-3 gap-3 text-center">
            <div>
              <div className="font-mono-tabular text-lg font-semibold text-[#f4f4f1]">
                {stats.estimatedRating}
              </div>
              <div className="text-[11px] text-[#8e909b]">Puzzle Rating</div>
            </div>
            <div>
              <div className="font-mono-tabular text-lg font-semibold text-[#81b64c]">
                {stats.solvedIds.length}
              </div>
              <div className="text-[11px] text-[#8e909b]">Solved</div>
            </div>
            <div>
              <div className="font-mono-tabular text-lg font-semibold text-[#f7c631]">
                {stats.bestStreak}
              </div>
              <div className="text-[11px] text-[#8e909b]">Best Streak</div>
            </div>
          </div>

          <div className="rounded-lg bg-[#242429] border border-white/8 overflow-hidden">
            <div className="px-4 py-2.5 border-b border-white/8 text-xs font-medium text-[#e4e4e7]">
              Tactical Queue
            </div>
            <div className="max-h-[260px] overflow-y-auto chess-scroll divide-y divide-white/6">
              {puzzles.map((p, i) => {
                const isSolved = stats.solvedIds.includes(p.id);
                return (
                  <button
                    key={p.id}
                    type="button"
                    onClick={() => {
                      setIndex(i);
                      loadPuzzle(p);
                    }}
                    className={`w-full flex items-center justify-between px-4 py-2.5 text-left text-xs transition-colors cursor-pointer ${
                      i === index ? 'bg-[#81b64c]/12 text-white' : 'hover:bg-white/4 text-[#d4d4dc]'
                    }`}
                  >
                    <span className="truncate">{p.title}</span>
                    <span className="font-mono-tabular text-[11px] text-[#8e909b] shrink-0 ml-2">
                      {isSolved ? 'Solved · ' : ''}{p.rating}
                    </span>
                  </button>
                );
              })}
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}
