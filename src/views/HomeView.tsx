import { useRef, useState } from 'react';
import { Chess } from 'chess.js';
import {
  ArrowRight,
  BookOpen,
  ClipboardCheck,
  GraduationCap,
  Microscope,
  Play,
  Puzzle,
  Sparkles,
  Swords,
  Users,
  Volume2,
  VolumeX,
} from 'lucide-react';
import {
  COACH_AVATARS,
  COACH_PERSONALITIES,
  type BoardArrow,
  type CoachAvatarId,
  type CoachPersonalityId,
  type NavTab,
  type OnboardingProfile,
  type UserSettings,
} from '../types/chess';
import { evaluatePosition } from '../engine/chessEngine';
import { speakCoachText } from '../services/voiceService';
import { playChessSound } from '../services/soundService';
import { ChessBoard } from '../components/ChessBoard';
import { CoachAvatar, type CoachMood } from '../components/CoachAvatar';

interface HomeViewProps {
  settings: UserSettings;
  onboarding: OnboardingProfile | null;
  gamesCount: number;
  completedLessonsCount: number;
  onStartPlay: (mode: 'play' | 'train') => void;
  onNavigate: (tab: NavTab) => void;
  onUpdateSettings: (patch: Partial<UserSettings>) => void;
}

const MODE_CARDS: Array<{
  id: string;
  label: string;
  sub: string;
  icon: typeof Swords;
  accent: string;
  action: NavTab | 'train' | 'play';
}> = [
  { id: 'online', label: 'Online Play', sub: 'Friends, clocks & live chat', icon: Users, accent: '#f5c542', action: 'online' },
  { id: 'lessons', label: 'Academy & Rush', sub: '18 lessons, Daily & Puzzle Rush', icon: Puzzle, accent: '#e6912c', action: 'lessons' },
  { id: 'review', label: 'Game Review', sub: 'Accuracy graph & move badges', icon: ClipboardCheck, accent: '#26c2a3', action: 'review' },
  { id: 'openings', label: 'Openings', sub: 'Personal repertoire generator', icon: BookOpen, accent: '#c084fc', action: 'openings' },
  { id: 'analysis', label: 'Analysis Board', sub: 'Engine lines, FEN & PGN', icon: Microscope, accent: '#60a5fa', action: 'analysis' },
  { id: 'dna', label: 'Style DNA', sub: '20 boards, 10 piece sets, voice', icon: GraduationCap, accent: '#81b64c', action: 'dna' },
];

export function HomeView({
  settings,
  onboarding,
  gamesCount,
  completedLessonsCount,
  onStartPlay,
  onNavigate,
  onUpdateSettings,
}: HomeViewProps) {
  const previewRef = useRef(new Chess());
  const [previewFen, setPreviewFen] = useState(previewRef.current.fen());
  const [previewLast, setPreviewLast] = useState<{ from: string; to: string } | null>(null);
  const [previewEval, setPreviewEval] = useState(18);
  const [mood, setMood] = useState<CoachMood>('happy');
  const [speech, setSpeech] = useState(
    settings.coachPersonality === 'strict'
      ? 'Make a sharp opening move on the board — or jump straight into a coached match.'
      : settings.coachPersonality === 'funny'
      ? 'Try moving a pawn on this board! Promise I will not judge your first move… much.'
      : 'Welcome back! Try your favorite first move here, or start a full coached game.',
  );

  const avatar = COACH_AVATARS[settings.coachAvatar];
  const personality = COACH_PERSONALITIES[settings.coachPersonality];

  const previewArrows: BoardArrow[] = previewLast
    ? []
    : [{ from: 'e2', to: 'e4', color: '#81b64c' }];

  const handlePreviewMove = ({ from, to, promotion }: { from: string; to: string; promotion?: string }) => {
    const c = previewRef.current;
    try {
      const m = c.move({ from, to, promotion: promotion || 'q' });
      playChessSound(m.captured ? 'capture' : 'move', settings.soundEnabled);
      setPreviewFen(c.fen());
      setPreviewLast({ from: m.from, to: m.to });
      setPreviewEval(evaluatePosition(c));
      setMood('happy');
      const replyText =
        m.san === 'e4'
          ? '1. e4! Classic central control — opens lines for your queen and bishop right away.'
          : m.san === 'd4'
          ? '1. d4! Solid and ambitious. You claim the center with protection from your queen.'
          : `${m.san} played! Hit Train With Coach to keep going with instant move-by-move guidance.`;
      setSpeech(replyText);
      if (settings.voiceEnabled && settings.autoSpeak) {
        speakCoachText(replyText, {
          enabled: true,
          persona: settings.coachPersona,
          voiceName: settings.voiceName,
          rateMultiplier: settings.speechRate,
        });
      }
      return true;
    } catch {
      return false;
    }
  };

  const resetPreview = () => {
    previewRef.current = new Chess();
    setPreviewFen(previewRef.current.fen());
    setPreviewLast(null);
    setPreviewEval(18);
  };

  return (
    <div className="max-w-[1200px] mx-auto px-4 sm:px-6 py-6 sm:py-10 space-y-8 fade-up">
      {/* Split-Stage Flagship Hero: Live Board + Dr. Wolf Coach */}
      <section className="surface-card rounded-2xl p-5 sm:p-8 lg:p-10 grid grid-cols-1 lg:grid-cols-[minmax(0,440px)_minmax(0,1fr)] gap-8 lg:gap-10 items-center">
        {/* Left: Live Interactive Chessboard Stage */}
        <div className="w-full max-w-[440px] mx-auto space-y-2.5">
          <div className="flex items-center justify-between text-xs px-0.5">
            <span className="font-medium text-[#b7beb9]">
              Try a move right here
            </span>
            {previewLast && (
              <button
                type="button"
                onClick={resetPreview}
                className="text-[#8ec456] hover:underline cursor-pointer"
              >
                Reset board
              </button>
            )}
          </div>
          <ChessBoard
            fen={previewFen}
            themeId={settings.boardTheme}
            pieceSetId={settings.pieceSet}
            interactive
            allowedColor="both"
            lastMove={previewLast}
            arrows={previewArrows}
            showCoordinates={settings.showCoordinates}
            showEvalBar={settings.showEvalBar}
            evalCp={previewEval}
            onMove={handlePreviewMove}
          />
        </div>

        {/* Right: Animated Coach + Big Tactile CTAs */}
        <div className="flex flex-col items-start gap-5">
          <div className="flex items-center gap-4">
            <CoachAvatar avatarId={settings.coachAvatar} mood={mood} size={82} />
            <div className="space-y-1">
              <div className="text-xs font-semibold tracking-wide text-[#8ec456] uppercase">
                {avatar.name} · {personality.name}
              </div>
              <h1 className="text-2xl sm:text-4xl font-extrabold tracking-tight text-[#f6f6f2] leading-tight">
                Play Smarter.<br />Learn Every Move.
              </h1>
            </div>
          </div>

          {/* Speech Bubble */}
          <div className="relative w-full rounded-2xl bg-[#121614]/90 border border-white/10 p-4 sm:p-5 text-sm sm:text-[15px] text-[#e6ebe8] leading-relaxed">
            <p>“{speech}”</p>
            <div className="mt-3 flex flex-wrap items-center gap-2">
              <button
                type="button"
                onClick={() =>
                  speakCoachText(speech, {
                    enabled: true,
                    persona: settings.coachPersona,
                    voiceName: settings.voiceName,
                    rateMultiplier: settings.speechRate,
                  })
                }
                className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-white/8 hover:bg-white/14 text-xs text-white cursor-pointer"
              >
                <Volume2 className="w-3.5 h-3.5 text-[#8ec456]" />
                Hear Coach
              </button>
              <button
                type="button"
                onClick={() => onUpdateSettings({ voiceEnabled: !settings.voiceEnabled })}
                className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-white/8 hover:bg-white/14 text-xs text-white cursor-pointer"
              >
                {settings.voiceEnabled ? (
                  <>
                    <Volume2 className="w-3.5 h-3.5 text-[#8ec456]" />
                    Voice ON
                  </>
                ) : (
                  <>
                    <VolumeX className="w-3.5 h-3.5 text-[#88928c]" />
                    Voice OFF
                  </>
                )}
              </button>
              {onboarding?.playerLevel && (
                <span className="text-[11px] font-mono-tabular text-[#88928c] ml-auto">
                  Level: {onboarding.playerLevel.replace('_', ' ')}
                </span>
              )}
            </div>
          </div>

          {/* Big Tactile Primary Actions */}
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-3 w-full">
            <button
              type="button"
              onClick={() => onStartPlay('train')}
              className="btn-chess-primary inline-flex items-center justify-center gap-2.5 px-6 py-4 rounded-xl text-base font-bold cursor-pointer"
            >
              <Play className="w-5 h-5 fill-current" />
              Train With Coach
            </button>
            <button
              type="button"
              onClick={() => onStartPlay('play')}
              className="btn-chess-secondary inline-flex items-center justify-center gap-2.5 px-6 py-4 rounded-xl text-base font-semibold cursor-pointer"
            >
              <Swords className="w-5 h-5 text-[#8ec456]" />
              Play vs Bot
            </button>
          </div>

          {/* Inline Coach Switchers */}
          <div className="flex flex-wrap items-center gap-x-5 gap-y-2.5 pt-2 border-t border-white/8 w-full text-xs">
            <div className="flex items-center gap-1.5">
              <span className="text-[#7f8983]">Coach:</span>
              {(Object.keys(COACH_AVATARS) as CoachAvatarId[]).map((aid) => (
                <button
                  key={aid}
                  type="button"
                  onClick={() => {
                    onUpdateSettings({ coachAvatar: aid });
                    setMood('happy');
                  }}
                  className={`px-2.5 py-1 rounded-md border cursor-pointer transition-colors ${
                    settings.coachAvatar === aid
                      ? 'bg-[#81b64c]/20 border-[#81b64c] text-white font-semibold'
                      : 'bg-[#121614] border-white/8 text-[#9da8a1] hover:text-white'
                  }`}
                >
                  {COACH_AVATARS[aid].name.split(' ')[0]}
                </button>
              ))}
            </div>

            <div className="flex items-center gap-1.5">
              <span className="text-[#7f8983]">Tone:</span>
              {(Object.keys(COACH_PERSONALITIES) as CoachPersonalityId[]).map((pid) => (
                <button
                  key={pid}
                  type="button"
                  onClick={() => onUpdateSettings({ coachPersonality: pid })}
                  className={`px-2.5 py-1 rounded-md border cursor-pointer transition-colors ${
                    settings.coachPersonality === pid
                      ? 'bg-[#81b64c]/20 border-[#81b64c] text-white font-semibold'
                      : 'bg-[#121614] border-white/8 text-[#9da8a1] hover:text-white'
                  }`}
                >
                  {COACH_PERSONALITIES[pid].name}
                </button>
              ))}
            </div>
          </div>
        </div>
      </section>

      {/* Modes Grid */}
      <section className="space-y-4">
        <div className="flex flex-wrap items-center justify-between gap-2 px-1">
          <div className="inline-flex items-center gap-2 text-sm font-bold text-[#f6f6f2]">
            <Sparkles className="w-4 h-4 text-[#8ec456]" />
            Explore All Modes
          </div>
          <span className="font-mono-tabular text-xs text-[#88928c]">
            {gamesCount} saved games · {completedLessonsCount}/18 lessons · Offline ready
          </span>
        </div>

        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-4">
          {MODE_CARDS.map((card) => {
            const Icon = card.icon;
            return (
              <button
                key={card.id}
                type="button"
                onClick={() => {
                  if (card.action === 'play' || card.action === 'train') {
                    onStartPlay(card.action);
                  } else {
                    onNavigate(card.action);
                  }
                }}
                className="group surface-card rounded-xl p-5 text-left transition-all duration-150 hover:-translate-y-0.5 hover:border-white/18 cursor-pointer flex items-center justify-between gap-4"
              >
                <div className="flex items-center gap-4 min-w-0">
                  <div
                    className="w-12 h-12 rounded-xl flex items-center justify-center shrink-0 border border-white/8"
                    style={{ backgroundColor: `${card.accent}1f`, color: card.accent }}
                  >
                    <Icon className="w-5 h-5" />
                  </div>
                  <div className="min-w-0">
                    <div className="text-[15px] font-bold text-[#f6f6f2] group-hover:text-white">
                      {card.label}
                    </div>
                    <div className="mt-0.5 text-xs text-[#9da8a1] truncate">{card.sub}</div>
                  </div>
                </div>
                <ArrowRight className="w-4 h-4 text-[#6f7973] group-hover:text-[#8ec456] group-hover:translate-x-0.5 transition-all shrink-0" />
              </button>
            );
          })}
        </div>
      </section>
    </div>
  );
}
