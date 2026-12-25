import { useEffect, useMemo, useRef, useState } from 'react';
import { Chess } from 'chess.js';
import { BookOpen, Copy, Lightbulb, Plus, RotateCcw, Sparkles, Trash2 } from 'lucide-react';
import type {
  BoardArrow,
  CoachMessage,
  OpeningLine,
  OpeningProgress,
  UserSettings,
} from '../types/chess';
import { BUILT_IN_OPENINGS } from '../data/openings';
import {
  fetchOpeningExplorer,
  type ExplorerResponse,
} from '../services/lichessService';
import { playChessSound } from '../services/soundService';
import { speakCoachText } from '../services/voiceService';
import { ChessBoard } from '../components/ChessBoard';
import { CoachPanel } from '../components/CoachPanel';

interface OpeningsViewProps {
  settings: UserSettings;
  customOpenings: OpeningLine[];
  progressMap: Record<string, OpeningProgress>;
  onRecordRun: (openingId: string, perfect: boolean) => void;
  onSaveCustomOpening: (opening: OpeningLine) => void;
  onDeleteCustomOpening: (id: string) => void;
  onUpdateSettings: (patch: Partial<UserSettings>) => void;
}

export function OpeningsView({
  settings,
  customOpenings,
  progressMap,
  onRecordRun,
  onSaveCustomOpening,
  onDeleteCustomOpening,
  onUpdateSettings,
}: OpeningsViewProps) {
  const allOpenings = useMemo(
    () => [...customOpenings, ...BUILT_IN_OPENINGS],
    [customOpenings],
  );

  const [selectedId, setSelectedId] = useState<string>(BUILT_IN_OPENINGS[0].id);
  const [filterColor, setFilterColor] = useState<'all' | 'w' | 'b'>('all');
  const [mode, setMode] = useState<'practice' | 'explore'>('practice');
  const [explorerDb, setExplorerDb] = useState<'masters' | 'lichess'>('masters');
  const [explorerData, setExplorerData] = useState<ExplorerResponse | null>(null);
  const [explorerLoading, setExplorerLoading] = useState(false);

  // Practice drill state
  const chessRef = useRef(new Chess());
  const [fen, setFen] = useState(chessRef.current.fen());
  const [ply, setPly] = useState(0);
  const [lastMove, setLastMove] = useState<{ from: string; to: string } | null>(null);
  const [arrows, setArrows] = useState<BoardArrow[]>([]);
  const [mistakesInRun, setMistakesInRun] = useState(0);
  const [completed, setCompleted] = useState(false);
  const [exploreMoves, setExploreMoves] = useState<string[]>([]);
  const [customName, setCustomName] = useState('');
  const [genBanner, setGenBanner] = useState<string>('');
  const [exportedPgn, setExportedPgn] = useState(false);

  const activeOpening = allOpenings.find((o) => o.id === selectedId) ?? allOpenings[0];

  const [coachMsg, setCoachMsg] = useState<CoachMessage>({
    id: 'op-init',
    title: activeOpening.name,
    text: activeOpening.description,
    tone: 'neutral',
    timestamp: Date.now(),
  });

  const filteredOpenings = useMemo(
    () =>
      allOpenings.filter((o) => (filterColor === 'all' ? true : o.color === filterColor)),
    [allOpenings, filterColor],
  );

  const startOpening = (op: OpeningLine, targetMode: 'practice' | 'explore' = mode) => {
    setSelectedId(op.id);
    setMode(targetMode);
    chessRef.current = new Chess();
    setFen(chessRef.current.fen());
    setPly(0);
    setLastMove(null);
    setArrows([]);
    setMistakesInRun(0);
    setCompleted(false);
    setExploreMoves([]);

    if (targetMode === 'practice' && op.color === 'b' && op.moves.length > 0) {
      // Automatically play White's first move so Black user starts immediately
      const first = chessRef.current.move(op.moves[0]);
      setFen(chessRef.current.fen());
      setPly(1);
      if (first) setLastMove({ from: first.from, to: first.to });
      setCoachMsg({
        id: `op-start-${Date.now()}`,
        title: `${op.name} · Play as Black`,
        text: `White opened with ${op.moves[0]}. Play your repertoire reply from memory.`,
        tone: 'tip',
        timestamp: Date.now(),
      });
    } else {
      setCoachMsg({
        id: `op-start-${Date.now()}`,
        title: `${op.name} · ${targetMode === 'practice' ? `Play as ${op.color === 'w' ? 'White' : 'Black'}` : 'Explorer'}`,
        text: op.description,
        tone: 'neutral',
        timestamp: Date.now(),
      });
    }
  };

  useEffect(() => {
    if (mode !== 'explore') return;
    let active = true;
    setExplorerLoading(true);
    fetchOpeningExplorer(fen, explorerDb).then((res) => {
      if (!active) return;
      setExplorerData(res);
      setExplorerLoading(false);
    });
    return () => {
      active = false;
    };
  }, [fen, mode, explorerDb]);

  const handlePracticeMove = ({ from, to, promotion }: { from: string; to: string; promotion?: string }) => {
    if (completed) return false;
    const chess = chessRef.current;
    const expectedSan = activeOpening.moves[ply];
    if (!expectedSan) return false;

    const test = new Chess(chess.fen());
    let attempt;
    try {
      attempt = test.move({ from, to, promotion: promotion || 'q' });
    } catch {
      return false;
    }

    if (attempt.san !== expectedSan) {
      playChessSound('error', settings.soundEnabled);
      setMistakesInRun((m) => m + 1);
      const hintChess = new Chess(chess.fen());
      const expectedMove = hintChess.move(expectedSan);
      const hintArrows: BoardArrow[] = expectedMove
        ? [{ from: expectedMove.from, to: expectedMove.to, color: '#f7c631' }]
        : [];
      setArrows(hintArrows);
      const text = `Not quite — in the ${activeOpening.name}, try ${expectedSan} instead to follow the main plan.`;
      setCoachMsg({
        id: `op-wrong-${Date.now()}`,
        title: 'Try the line move',
        text,
        tone: 'warning',
        arrows: hintArrows,
        timestamp: Date.now(),
      });
      speakCoachText(text, {
        enabled: settings.voiceEnabled && settings.autoSpeak,
        persona: settings.coachPersona,
        voiceName: settings.voiceName,
        rateMultiplier: settings.speechRate,
      });
      return false;
    }

    // Correct move!
    const moved = chess.move(attempt.san);
    playChessSound(moved.captured ? 'capture' : 'move', settings.soundEnabled);
    setFen(chess.fen());
    setLastMove({ from: moved.from, to: moved.to });
    setArrows([]);
    let nextPly = ply + 1;

    if (nextPly >= activeOpening.moves.length) {
      setPly(nextPly);
      setCompleted(true);
      onRecordRun(activeOpening.id, mistakesInRun === 0);
      playChessSound('success', settings.soundEnabled);
      const text =
        mistakesInRun === 0
          ? `Perfect recall! You mastered the ${activeOpening.name}. Next spaced review scheduled automatically.`
          : `Line complete with ${mistakesInRun} hint${mistakesInRun === 1 ? '' : 's'}. Replay once more to lock it in.`;
      setCoachMsg({
        id: `op-done-${Date.now()}`,
        title: mistakesInRun === 0 ? 'Line Mastered' : 'Practice Complete',
        text,
        tone: 'positive',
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

    // Auto-play opponent's book response
    const oppSan = activeOpening.moves[nextPly];
    if (oppSan) {
      window.setTimeout(() => {
        const oppMove = chessRef.current.move(oppSan);
        if (oppMove) {
          playChessSound(oppMove.captured ? 'capture' : 'move', settings.soundEnabled);
          setFen(chessRef.current.fen());
          setLastMove({ from: oppMove.from, to: oppMove.to });
          const updatedPly = nextPly + 1;
          setPly(updatedPly);
          if (updatedPly >= activeOpening.moves.length) {
            setCompleted(true);
            onRecordRun(activeOpening.id, mistakesInRun === 0);
            playChessSound('success', settings.soundEnabled);
            setCoachMsg({
              id: `op-done2-${Date.now()}`,
              title: 'Line Complete',
              text: `Opponent answered ${oppSan}. You reached the key tabiya of the ${activeOpening.name}!`,
              tone: 'positive',
              timestamp: Date.now(),
            });
          } else {
            setCoachMsg({
              id: `op-next-${Date.now()}`,
              title: `Opponent played ${oppSan}`,
              text: `Great recall on ${moved.san}. What’s your next move in this line?`,
              tone: 'neutral',
              timestamp: Date.now(),
            });
          }
        }
      }, 360);
      nextPly += 0; // updated inside timeout
    }
    setPly(nextPly);
    return true;
  };

  const handleExploreMove = ({ from, to, promotion }: { from: string; to: string; promotion?: string }) => {
    const chess = chessRef.current;
    try {
      const moved = chess.move({ from, to, promotion: promotion || 'q' });
      playChessSound(moved.captured ? 'capture' : 'move', settings.soundEnabled);
      setFen(chess.fen());
      setLastMove({ from: moved.from, to: moved.to });
      setExploreMoves(chess.history());
      return true;
    } catch {
      return false;
    }
  };

  const handleHint = () => {
    const expectedSan = activeOpening.moves[ply];
    if (!expectedSan) return;
    const clone = new Chess(chessRef.current.fen());
    const mv = clone.move(expectedSan);
    if (!mv) return;
    setArrows([{ from: mv.from, to: mv.to, color: '#81b64c' }]);
    setMistakesInRun((m) => m + 1);
    setCoachMsg({
      id: `op-hint-${Date.now()}`,
      title: `Hint · ${expectedSan}`,
      text: `The book continuation here is ${expectedSan}.`,
      tone: 'tip',
      arrows: [{ from: mv.from, to: mv.to, color: '#81b64c' }],
      timestamp: Date.now(),
    });
  };

  const handleSaveCustomLine = () => {
    if (exploreMoves.length < 2) return;
    const label = customName.trim() || explorerData?.opening?.name || 'My Custom Line';
    const newOp: OpeningLine = {
      id: `custom-${Date.now()}`,
      name: label,
      eco: explorerData?.opening?.eco || 'VAR',
      color: 'w',
      moves: [...exploreMoves],
      description: 'Custom opening line saved from the Lichess Opening Explorer for spaced-repetition practice.',
      keyPlans: ['Practice this line until you can play every move smoothly from memory.'],
      traps: ['Check Lichess explorer win rates for the trickiest replies.'],
      custom: true,
    };
    onSaveCustomOpening(newOp);
    setCustomName('');
    startOpening(newOp, 'practice');
  };

  const handleGenerateRepertoire = (style: 'aggressive' | 'safe' | 'surprise') => {
    const matchName =
      style === 'aggressive'
        ? { w: 'Italian', b: 'Sicilian', text: 'Aggressive Repertoire: Italian Game + Sicilian Defense — fast piece activity and attacking chances.' }
        : style === 'safe'
        ? { w: 'London', b: 'Caro', text: 'Safe Repertoire: London System + Caro-Kann — rock-solid structure with minimal sharp theory.' }
        : { w: 'Scotch', b: 'French', text: 'Surprise Weapon: Scotch Game + French Defense — practical setups that catch club players off guard.' };
    setGenBanner(matchName.text);
    const pick =
      allOpenings.find((o) => o.name.toLowerCase().includes(matchName.w.toLowerCase())) ??
      allOpenings.find((o) => o.color === 'w') ??
      allOpenings[0];
    startOpening(pick, 'practice');
  };

  const handleExportActivePgn = () => {
    const c = new Chess();
    for (const m of activeOpening.moves) {
      try { c.move(m); } catch { break; }
    }
    navigator.clipboard?.writeText(c.pgn()).catch(() => {});
    setExportedPgn(true);
    window.setTimeout(() => setExportedPgn(false), 1400);
  };

  const progress = progressMap[activeOpening.id];

  return (
    <div className="max-w-[1200px] mx-auto px-4 sm:px-6 py-4 sm:py-6 space-y-4">
      {/* Personal Opening Generator */}
      <div className="rounded-lg bg-[#242429] border border-white/8 p-4 flex flex-col md:flex-row md:items-center justify-between gap-3">
        <div className="space-y-0.5 min-w-0">
          <div className="inline-flex items-center gap-1.5 text-xs font-semibold text-[#81b64c]">
            <Sparkles className="w-3.5 h-3.5" />
            Personal Opening Generator
          </div>
          <p className="text-xs text-[#c4c4cc]">
            {genBanner || 'Pick your style to auto-select a recommended White + Black repertoire tailored to your games.'}
          </p>
        </div>
        <div className="flex flex-wrap items-center gap-2 shrink-0">
          <button
            type="button"
            onClick={() => handleGenerateRepertoire('aggressive')}
            className="px-3 py-1.5 rounded-md bg-white/8 hover:bg-white/14 text-xs text-white cursor-pointer"
          >
            Aggressive
          </button>
          <button
            type="button"
            onClick={() => handleGenerateRepertoire('safe')}
            className="px-3 py-1.5 rounded-md bg-[#81b64c] hover:bg-[#92c85c] text-[#141712] text-xs font-semibold cursor-pointer"
          >
            Safe
          </button>
          <button
            type="button"
            onClick={() => handleGenerateRepertoire('surprise')}
            className="px-3 py-1.5 rounded-md bg-white/8 hover:bg-white/14 text-xs text-white cursor-pointer"
          >
            Surprise Weapon
          </button>
        </div>
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-[minmax(0,1fr)_390px] gap-6 items-start">
        {/* Left: Board + Plans */}
        <div className="w-full max-w-[640px] mx-auto lg:mx-0 space-y-4">
          <div className="flex items-center justify-between gap-2">
            <div className="flex items-center gap-1 p-1 bg-[#242429] rounded-lg border border-white/8">
              <button
                type="button"
                onClick={() => startOpening(activeOpening, 'practice')}
                className={`px-3 py-1.5 text-xs font-medium rounded-md transition-colors cursor-pointer whitespace-nowrap ${
                  mode === 'practice' ? 'bg-[#81b64c] text-[#141712] font-semibold' : 'text-[#b4b4bd] hover:text-white'
                }`}
              >
                Memory Drill
              </button>
              <button
                type="button"
                onClick={() => startOpening(activeOpening, 'explore')}
                className={`px-3 py-1.5 text-xs font-medium rounded-md transition-colors cursor-pointer whitespace-nowrap ${
                  mode === 'explore' ? 'bg-[#81b64c] text-[#141712] font-semibold' : 'text-[#b4b4bd] hover:text-white'
                }`}
              >
                Lichess Explorer
              </button>
            </div>

            <button
              type="button"
              onClick={() => startOpening(activeOpening, mode)}
              className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-md bg-[#242429] hover:bg-[#303038] text-xs text-[#e4e4e7] border border-white/8 cursor-pointer whitespace-nowrap"
            >
              <RotateCcw className="w-3.5 h-3.5" />
              Reset
            </button>
          </div>

          <ChessBoard
            fen={fen}
            orientation={mode === 'practice' ? activeOpening.color : 'w'}
            themeId={settings.boardTheme}
            pieceSetId={settings.pieceSet}
            interactive={!completed}
            allowedColor={mode === 'practice' ? activeOpening.color : 'both'}
            lastMove={lastMove}
            arrows={arrows}
            showCoordinates={settings.showCoordinates}
            onMove={mode === 'practice' ? handlePracticeMove : handleExploreMove}
          />

          {mode === 'practice' && (
            <div className="rounded-lg bg-[#242429] border border-white/8 p-4 space-y-3">
              <div className="flex items-center justify-between text-xs">
                <span className="font-semibold text-[#f4f4f1]">Key Plans · {activeOpening.eco}</span>
                <span className="font-mono-tabular text-[#81b64c]">
                  Mastery {progress?.mastery ?? 0}%
                </span>
              </div>
              <ul className="space-y-1.5 text-xs text-[#c4c4cc] list-disc pl-4">
                {activeOpening.keyPlans.map((plan, idx) => (
                  <li key={idx}>{plan}</li>
                ))}
              </ul>
              {activeOpening.traps.length > 0 && (
                <div className="pt-2 border-t border-white/8 flex items-center justify-between gap-2 text-xs text-[#b4b4bd]">
                  <span>
                    <span className="text-[#f7c631] font-medium">Watch out: </span>
                    {activeOpening.traps[0]}
                  </span>
                  <button
                    type="button"
                    onClick={handleExportActivePgn}
                    className="inline-flex items-center gap-1 px-2.5 py-1 rounded bg-white/8 hover:bg-white/14 text-[11px] text-white shrink-0 cursor-pointer"
                  >
                    <Copy className="w-3 h-3" />
                    {exportedPgn ? 'Copied' : 'Export PGN'}
                  </button>
                </div>
              )}
            </div>
          )}
        </div>

        {/* Right: Coach + Explorer / Repertoire List */}
        <div className="flex flex-col gap-4 w-full">
          <CoachPanel
            personaId={settings.coachPersona}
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
            onHint={mode === 'practice' && !completed ? handleHint : undefined}
          />

          {mode === 'explore' ? (
            <div className="rounded-lg bg-[#242429] border border-white/8 p-4 space-y-3">
              <div className="flex items-center justify-between gap-2">
                <div className="min-w-0">
                  <div className="text-xs font-semibold text-[#f4f4f1] truncate">
                    {explorerData?.opening?.name ?? 'Starting Position'}
                  </div>
                  <div className="text-[11px] text-[#8e909b]">
                    Live Lichess database (no API key)
                  </div>
                </div>
                <div className="flex gap-1 bg-[#18181b] p-0.5 rounded shrink-0">
                  <button
                    type="button"
                    onClick={() => setExplorerDb('masters')}
                    className={`px-2 py-1 text-[11px] rounded cursor-pointer ${
                      explorerDb === 'masters' ? 'bg-[#303038] text-white' : 'text-[#8e909b]'
                    }`}
                  >
                    Masters
                  </button>
                  <button
                    type="button"
                    onClick={() => setExplorerDb('lichess')}
                    className={`px-2 py-1 text-[11px] rounded cursor-pointer ${
                      explorerDb === 'lichess' ? 'bg-[#303038] text-white' : 'text-[#8e909b]'
                    }`}
                  >
                    Club
                  </button>
                </div>
              </div>

              {explorerLoading ? (
                <p className="text-xs text-[#8e909b] py-4 text-center">Loading book moves…</p>
              ) : !explorerData || explorerData.moves.length === 0 ? (
                <p className="text-xs text-[#8e909b] py-4 text-center">
                  No explorer data for this position (offline or out of book).
                </p>
              ) : (
                <div className="space-y-1.5">
                  {explorerData.moves.map((mv) => {
                    const total = Math.max(1, mv.white + mv.draws + mv.black);
                    const wp = Math.round((mv.white / total) * 100);
                    const dp = Math.round((mv.draws / total) * 100);
                    const bp = Math.max(0, 100 - wp - dp);
                    return (
                      <button
                        key={mv.uci}
                        type="button"
                        onClick={() =>
                          handleExploreMove({
                            from: mv.uci.slice(0, 2),
                            to: mv.uci.slice(2, 4),
                            promotion: mv.uci[4],
                          })
                        }
                        className="w-full px-2.5 py-2 rounded bg-[#1b1b20] hover:bg-[#2c2c34] transition-colors cursor-pointer text-left"
                      >
                        <div className="flex items-center justify-between text-xs mb-1">
                          <span className="font-mono-tabular font-semibold text-[#f4f4f1]">{mv.san}</span>
                          <span className="font-mono-tabular text-[11px] text-[#8e909b]">
                            {total.toLocaleString()} games
                          </span>
                        </div>
                        <div className="flex h-2 w-full rounded overflow-hidden bg-[#121215]">
                          <div style={{ width: `${wp}%` }} className="bg-[#f4f4f1]" />
                          <div style={{ width: `${dp}%` }} className="bg-[#71717a]" />
                          <div style={{ width: `${bp}%` }} className="bg-[#27272a]" />
                        </div>
                      </button>
                    );
                  })}
                </div>
              )}

              {exploreMoves.length >= 2 && (
                <div className="pt-3 border-t border-white/8 space-y-2">
                  <div className="font-mono-tabular text-[11px] text-[#9d9fa9] truncate">
                    Line: {exploreMoves.join(' ')}
                  </div>
                  <div className="flex gap-2">
                    <input
                      type="text"
                      value={customName}
                      onChange={(e) => setCustomName(e.target.value)}
                      placeholder="Name this opening line"
                      className="flex-1 min-w-0 px-2.5 py-1.5 rounded bg-[#18181b] border border-white/10 text-xs text-white placeholder:text-[#6f707a] focus:outline-none focus:border-[#81b64c]"
                    />
                    <button
                      type="button"
                      onClick={handleSaveCustomLine}
                      className="inline-flex items-center gap-1 px-3 py-1.5 rounded bg-[#81b64c] hover:bg-[#92c85c] text-[#141712] text-xs font-semibold whitespace-nowrap cursor-pointer"
                    >
                      <Plus className="w-3.5 h-3.5" />
                      Save
                    </button>
                  </div>
                </div>
              )}
            </div>
          ) : (
            <div className="rounded-lg bg-[#242429] border border-white/8 overflow-hidden">
              <div className="px-4 py-3 border-b border-white/8 flex items-center justify-between gap-2">
                <div className="flex items-center gap-2 text-xs font-semibold text-[#f4f4f1]">
                  <BookOpen className="w-3.5 h-3.5 text-[#81b64c]" />
                  Repertoire Trainer
                </div>
                <div className="flex gap-1 bg-[#18181b] p-0.5 rounded">
                  {[
                    { id: 'all' as const, label: 'All' },
                    { id: 'w' as const, label: 'White' },
                    { id: 'b' as const, label: 'Black' },
                  ].map((f) => (
                    <button
                      key={f.id}
                      type="button"
                      onClick={() => setFilterColor(f.id)}
                      className={`px-2 py-1 text-[11px] rounded cursor-pointer ${
                        filterColor === f.id ? 'bg-[#303038] text-white' : 'text-[#8e909b]'
                      }`}
                    >
                      {f.label}
                    </button>
                  ))}
                </div>
              </div>

              <div className="max-h-[420px] overflow-y-auto chess-scroll divide-y divide-white/6">
                {filteredOpenings.map((op) => {
                  const p = progressMap[op.id];
                  const active = op.id === activeOpening.id;
                  const due = p ? p.nextReviewAt <= Date.now() : true;
                  return (
                    <div
                      key={op.id}
                      className={`flex items-center justify-between px-4 py-3 transition-colors ${
                        active ? 'bg-[#81b64c]/12' : 'hover:bg-white/4'
                      }`}
                    >
                      <button
                        type="button"
                        onClick={() => startOpening(op, 'practice')}
                        className="flex-1 min-w-0 text-left cursor-pointer"
                      >
                        <div className="flex items-center gap-2 text-xs font-medium text-[#f4f4f1]">
                          <span className="truncate">{op.name}</span>
                        </div>
                        <div className="mt-0.5 text-[11px] text-[#8e909b] font-mono-tabular">
                          {op.eco} · {op.color === 'w' ? 'White' : 'Black'} · Mastery {p?.mastery ?? 0}%{due ? ' · Due' : ''}
                        </div>
                      </button>
                      {op.custom && (
                        <button
                          type="button"
                          onClick={() => onDeleteCustomOpening(op.id)}
                          className="ml-2 p-1.5 text-[#8e909b] hover:text-red-400 cursor-pointer"
                          aria-label="Delete custom opening"
                        >
                          <Trash2 className="w-3.5 h-3.5" />
                        </button>
                      )}
                    </div>
                  );
                })}
              </div>
            </div>
          )}

          {mode === 'practice' && !completed && (
            <button
              type="button"
              onClick={handleHint}
              className="w-full inline-flex items-center justify-center gap-1.5 px-3 py-2.5 rounded-md bg-[#242429] hover:bg-[#2f2f38] border border-white/8 text-xs text-[#e4e4e7] cursor-pointer"
            >
              <Lightbulb className="w-3.5 h-3.5 text-[#f7c631]" />
              Show Next Move Hint
            </button>
          )}
        </div>
      </div>
    </div>
  );
}
