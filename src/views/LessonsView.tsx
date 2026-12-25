import { useMemo, useRef, useState } from 'react';
import { Chess } from 'chess.js';
import {
  ArrowRight,
  CheckCircle2,
  Eye,
  GraduationCap,
  Lightbulb,
  Puzzle,
  RotateCcw,
} from 'lucide-react';
import type {
  BoardArrow,
  ChessLesson,
  CoachMessage,
  LessonCategory,
  PuzzleStats,
  UserSettings,
} from '../types/chess';
import { CHESS_LESSONS } from '../data/lessons';
import { playChessSound } from '../services/soundService';
import { speakCoachText } from '../services/voiceService';
import { ChessBoard } from '../components/ChessBoard';
import { CoachPanel } from '../components/CoachPanel';
import { PuzzlesView } from './PuzzlesView';

type AcademyFilter = 'all' | LessonCategory | 'puzzles';

interface LessonsViewProps {
  settings: UserSettings;
  completedLessons: string[];
  puzzleStats: PuzzleStats;
  onCompleteLesson: (lessonId: string) => void;
  onUpdatePuzzleStats: (next: PuzzleStats) => void;
  onUpdateSettings: (patch: Partial<UserSettings>) => void;
}

const CATEGORY_LABELS: Record<LessonCategory, string> = {
  opening: 'Opening',
  middlegame: 'Middlegame',
  endgame: 'Endgame',
};

export function LessonsView({
  settings,
  completedLessons,
  puzzleStats,
  onCompleteLesson,
  onUpdatePuzzleStats,
  onUpdateSettings,
}: LessonsViewProps) {
  const [filter, setFilter] = useState<AcademyFilter>('all');
  const [activeLessonId, setActiveLessonId] = useState<string>(CHESS_LESSONS[0].id);
  const [stepIdx, setStepIdx] = useState(0);
  const [stepDone, setStepDone] = useState(false);
  const [lessonDone, setLessonDone] = useState(false);
  const [lastMove, setLastMove] = useState<{ from: string; to: string } | null>(null);
  const [arrows, setArrows] = useState<BoardArrow[]>([]);
  const [showAnswerArrow, setShowAnswerArrow] = useState(false);
  const chessRef = useRef(new Chess(CHESS_LESSONS[0].steps[0].fen));
  const [fen, setFen] = useState(CHESS_LESSONS[0].steps[0].fen);
  const [moveBadge, setMoveBadge] = useState<{ square: string; classification: 'best' | 'mistake' } | null>(null);

  const activeLesson = useMemo(
    () => CHESS_LESSONS.find((l) => l.id === activeLessonId) ?? CHESS_LESSONS[0],
    [activeLessonId],
  );
  const activeStep = activeLesson.steps[stepIdx] ?? activeLesson.steps[0];

  const [coachMsg, setCoachMsg] = useState<CoachMessage>({
    id: 'lesson-init',
    title: activeStep.promptTitle,
    text: activeStep.coachPrompt,
    tone: 'tip',
    timestamp: Date.now(),
  });

  const speak = (text: string) => {
    speakCoachText(text, {
      enabled: settings.voiceEnabled && settings.autoSpeak,
      persona: settings.coachPersona,
      voiceName: settings.voiceName,
      rateMultiplier: settings.speechRate,
    });
  };

  const loadLessonStep = (lesson: ChessLesson, nextIdx: number, shouldSpeak = true) => {
    const step = lesson.steps[nextIdx];
    if (!step) return;
    chessRef.current = new Chess(step.fen);
    setActiveLessonId(lesson.id);
    setStepIdx(nextIdx);
    setFen(step.fen);
    setLastMove(null);
    setArrows([]);
    setShowAnswerArrow(false);
    setStepDone(false);
    setLessonDone(false);
    setMoveBadge(null);
    setCoachMsg({
      id: `l-${lesson.id}-${nextIdx}-${Date.now()}`,
      title: `${lesson.title} · ${step.promptTitle}`,
      text: step.coachPrompt,
      tone: 'tip',
      timestamp: Date.now(),
    });
    if (shouldSpeak) speak(step.coachPrompt);
  };

  const filteredLessons = useMemo(
    () =>
      filter === 'all' || filter === 'puzzles'
        ? CHESS_LESSONS
        : CHESS_LESSONS.filter((l) => l.category === filter),
    [filter],
  );

  const handleLessonMove = ({ from, to, promotion }: { from: string; to: string; promotion?: string }) => {
    if (stepDone || lessonDone) return false;
    const chess = chessRef.current;
    const test = new Chess(chess.fen());
    let attempt;
    try {
      attempt = test.move({ from, to, promotion: promotion || 'q' });
    } catch {
      return false;
    }

    const accepted = activeStep.expectedMoves.includes(attempt.san);
    if (!accepted) {
      playChessSound('error', settings.soundEnabled);
      setMoveBadge({ square: attempt.to, classification: 'mistake' });
      const nudge = `Not quite ${attempt.san} — ${activeStep.hintText}`;
      setCoachMsg({
        id: `l-miss-${Date.now()}`,
        title: 'Good try · Look closer',
        text: nudge,
        tone: 'warning',
        classification: 'mistake',
        timestamp: Date.now(),
      });
      speak(nudge);
      return false;
    }

    // Correct move!
    const moved = chess.move(attempt.san);
    playChessSound(moved.captured ? 'capture' : 'move', settings.soundEnabled);
    setFen(chess.fen());
    setLastMove({ from: moved.from, to: moved.to });
    setMoveBadge({ square: moved.to, classification: 'best' });
    setArrows([]);
    setShowAnswerArrow(false);

    const finishStep = () => {
      const isLast = stepIdx + 1 >= activeLesson.steps.length;
      if (isLast) {
        setStepDone(true);
        setLessonDone(true);
        onCompleteLesson(activeLesson.id);
        playChessSound('success', settings.soundEnabled);
        const doneText = `${activeStep.successText} Lesson complete! Key takeaway: ${activeLesson.takeaway}`;
        setCoachMsg({
          id: `l-done-${Date.now()}`,
          title: 'Lesson Complete',
          text: doneText,
          tone: 'positive',
          classification: 'best',
          timestamp: Date.now(),
        });
        speak(doneText);
      } else {
        setStepDone(true);
        playChessSound('success', settings.soundEnabled);
        setCoachMsg({
          id: `l-ok-${Date.now()}`,
          title: 'Well played!',
          text: activeStep.successText,
          tone: 'positive',
          classification: 'best',
          timestamp: Date.now(),
        });
        speak(activeStep.successText);
      }
    };

    if (activeStep.replyMove) {
      window.setTimeout(() => {
        const reply = chessRef.current.move(activeStep.replyMove!);
        if (reply) {
          playChessSound(reply.captured ? 'capture' : 'move', settings.soundEnabled);
          setFen(chessRef.current.fen());
          setLastMove({ from: reply.from, to: reply.to });
        }
        finishStep();
      }, 420);
    } else {
      finishStep();
    }
    return true;
  };

  const handleHint = () => {
    setCoachMsg({
      id: `l-hint-${Date.now()}`,
      title: 'Coach Hint',
      text: activeStep.hintText,
      tone: 'tip',
      timestamp: Date.now(),
    });
    if (activeStep.arrows && activeStep.arrows.length > 0) {
      setArrows(activeStep.arrows);
    }
    speak(activeStep.hintText);
  };

  const handleShowMove = () => {
    const primary = activeStep.expectedMoves[0];
    if (!primary) return;
    const c = new Chess(activeStep.fen);
    const mv = c.move(primary);
    if (!mv) return;
    setArrows([{ from: mv.from, to: mv.to, color: '#81b64c' }]);
    setShowAnswerArrow(true);
    setCoachMsg({
      id: `l-show-${Date.now()}`,
      title: `Play ${mv.san}`,
      text: `Move your piece from ${mv.from} to ${mv.to} (${mv.san}). ${activeStep.hintText}`,
      tone: 'tip',
      timestamp: Date.now(),
    });
  };

  const nextLesson = () => {
    const idx = CHESS_LESSONS.findIndex((l) => l.id === activeLesson.id);
    const next = CHESS_LESSONS[(idx + 1) % CHESS_LESSONS.length];
    loadLessonStep(next, 0, true);
  };

  const completedPct = Math.round((completedLessons.length / CHESS_LESSONS.length) * 100);

  return (
    <div className="max-w-[1200px] mx-auto px-4 sm:px-6 py-4 sm:py-6 space-y-5">
      {/* Academy Sub-Navigation */}
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div className="flex items-center gap-1 p-1 bg-[#242429] rounded-lg border border-white/8 overflow-x-auto">
          {[
            { id: 'all' as const, label: 'All Lessons' },
            { id: 'opening' as const, label: 'Opening' },
            { id: 'middlegame' as const, label: 'Middlegame' },
            { id: 'endgame' as const, label: 'Endgame' },
            { id: 'puzzles' as const, label: 'Tactics Puzzles' },
          ].map((tab) => (
            <button
              key={tab.id}
              type="button"
              onClick={() => {
                setFilter(tab.id);
                if (tab.id !== 'all' && tab.id !== 'puzzles') {
                  const first = CHESS_LESSONS.find((l) => l.category === tab.id);
                  if (first) loadLessonStep(first, 0, false);
                }
              }}
              className={`px-3 py-1.5 rounded-md text-xs font-medium whitespace-nowrap shrink-0 transition-colors cursor-pointer inline-flex items-center gap-1.5 ${
                filter === tab.id
                  ? 'bg-[#81b64c] text-[#141712] font-semibold'
                  : 'text-[#b4b4bd] hover:text-white'
              }`}
            >
              {tab.id === 'puzzles' && <Puzzle className="w-3.5 h-3.5" />}
              {tab.label}
            </button>
          ))}
        </div>

        <div className="flex items-center gap-3 text-xs text-[#b4b4bd] font-mono-tabular">
          <span>
            {completedLessons.length} / {CHESS_LESSONS.length} lessons done ({completedPct}%)
          </span>
          <div className="w-24 h-2 rounded-full bg-[#242429] overflow-hidden">
            <div
              className="h-full bg-[#81b64c] transition-all duration-300"
              style={{ width: `${completedPct}%` }}
            />
          </div>
        </div>
      </div>

      {filter === 'puzzles' ? (
        <div className="-mx-4 sm:-mx-6">
          <PuzzlesView
            settings={settings}
            stats={puzzleStats}
            onUpdateStats={onUpdatePuzzleStats}
            onUpdateSettings={onUpdateSettings}
          />
        </div>
      ) : (
        <div className="grid grid-cols-1 lg:grid-cols-[minmax(0,1fr)_390px] gap-6 items-start">
          {/* Left: Interactive Lesson Board */}
          <div className="w-full max-w-[640px] mx-auto lg:mx-0 space-y-3">
            <div className="flex items-center justify-between gap-2 text-xs">
              <div className="min-w-0">
                <span className="text-sm font-semibold text-[#f4f4f1] mr-2">
                  {activeLesson.title}
                </span>
                <span className="text-[#8e909b]">
                  {CATEGORY_LABELS[activeLesson.category]} · {activeLesson.level} · Step {stepIdx + 1}/{activeLesson.steps.length}
                </span>
              </div>
              <button
                type="button"
                onClick={() => loadLessonStep(activeLesson, stepIdx, false)}
                className="inline-flex items-center gap-1 px-2.5 py-1 rounded bg-[#242429] hover:bg-[#303038] text-[#d4d4dc] border border-white/8 cursor-pointer shrink-0"
              >
                <RotateCcw className="w-3 h-3" />
                Reset
              </button>
            </div>

            <ChessBoard
              fen={fen}
              orientation={activeLesson.orientation}
              themeId={settings.boardTheme}
              interactive={!stepDone && !lessonDone}
              allowedColor={chessRef.current.turn()}
              lastMove={lastMove}
              arrows={arrows}
              moveBadge={moveBadge}
              showCoordinates={settings.showCoordinates}
              onMove={handleLessonMove}
            />

            <div className="rounded-lg bg-[#242429] border border-white/8 px-4 py-3 text-xs text-[#c4c4cc]">
              <span className="text-[#f4f4f1] font-semibold">Key Takeaway: </span>
              {activeLesson.takeaway}
            </div>
          </div>

          {/* Right: Dr. Wolf Coach + Controls + Curriculum List */}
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
              onHint={!stepDone && !lessonDone ? handleHint : undefined}
            />

            {/* Step / Lesson Action Bar */}
            {lessonDone ? (
              <button
                type="button"
                onClick={nextLesson}
                className="w-full inline-flex items-center justify-center gap-2 px-4 py-2.5 rounded-md bg-[#81b64c] hover:bg-[#92c85c] text-[#141712] text-sm font-semibold cursor-pointer"
              >
                Next Lesson
                <ArrowRight className="w-4 h-4" />
              </button>
            ) : stepDone ? (
              <button
                type="button"
                onClick={() => loadLessonStep(activeLesson, stepIdx + 1, true)}
                className="w-full inline-flex items-center justify-center gap-2 px-4 py-2.5 rounded-md bg-[#81b64c] hover:bg-[#92c85c] text-[#141712] text-sm font-semibold cursor-pointer"
              >
                Continue to Step {stepIdx + 2}
                <ArrowRight className="w-4 h-4" />
              </button>
            ) : (
              <div className="grid grid-cols-2 gap-2">
                <button
                  type="button"
                  onClick={handleHint}
                  className="inline-flex items-center justify-center gap-1.5 px-3 py-2 rounded-md bg-[#242429] hover:bg-[#2f2f38] border border-white/8 text-xs text-[#e4e4e7] cursor-pointer"
                >
                  <Lightbulb className="w-3.5 h-3.5 text-[#f7c631]" />
                  Hint
                </button>
                <button
                  type="button"
                  onClick={handleShowMove}
                  className="inline-flex items-center justify-center gap-1.5 px-3 py-2 rounded-md bg-[#242429] hover:bg-[#2f2f38] border border-white/8 text-xs text-[#e4e4e7] cursor-pointer"
                >
                  <Eye className="w-3.5 h-3.5 text-[#81b64c]" />
                  {showAnswerArrow ? 'Arrow Shown' : 'Show Move'}
                </button>
              </div>
            )}

            {/* Curriculum List */}
            <div className="rounded-lg bg-[#242429] border border-white/8 overflow-hidden">
              <div className="px-4 py-3 border-b border-white/8 flex items-center justify-between text-xs font-semibold text-[#f4f4f1]">
                <span className="inline-flex items-center gap-2">
                  <GraduationCap className="w-4 h-4 text-[#81b64c]" />
                  Dr. Wolf Curriculum
                </span>
                <span className="font-mono-tabular text-[#8e909b]">{filteredLessons.length} lessons</span>
              </div>
              <div className="max-h-[410px] overflow-y-auto chess-scroll divide-y divide-white/6">
                {filteredLessons.map((lesson) => {
                  const isActive = lesson.id === activeLesson.id;
                  const isDone = completedLessons.includes(lesson.id);
                  return (
                    <button
                      key={lesson.id}
                      type="button"
                      onClick={() => loadLessonStep(lesson, 0, true)}
                      className={`w-full flex items-start justify-between gap-3 px-4 py-3 text-left transition-colors cursor-pointer ${
                        isActive ? 'bg-[#81b64c]/12' : 'hover:bg-white/4'
                      }`}
                    >
                      <div className="min-w-0">
                        <div className="text-xs font-medium text-[#f4f4f1] truncate">
                          {lesson.title}
                        </div>
                        <div className="mt-0.5 text-[11px] text-[#8e909b]">
                          {CATEGORY_LABELS[lesson.category]} · {lesson.level} · {lesson.duration}
                        </div>
                      </div>
                      {isDone && (
                        <CheckCircle2 className="w-4 h-4 text-[#81b64c] shrink-0 mt-0.5" />
                      )}
                    </button>
                  );
                })}
              </div>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
