import { useRef, useState } from 'react';
import { Chess } from 'chess.js';
import {
  BookOpen,
  Bot,
  ChevronRight,
  ClipboardCheck,
  GraduationCap,
  Microscope,
  Play,
  Puzzle,
  RotateCcw,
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

const LOBBY_ACTIONS: Array<{
  id: string;
  label: string;
  sub: string;
  icon: typeof Play;
  action: NavTab | 'train' | 'play';
  primary?: boolean;
}> = [
  { id: 'train', label: 'Train With Coach', sub: 'Pause & learn every move', icon: Play, action: 'train', primary: true },
  { id: 'play', label: 'Play vs Computer', sub: 'Adaptive bots 650–2050', icon: Bot, action: 'play' },
  { id: 'online', label: 'Play Online', sub: 'Live clocks & friend rooms', icon: Users, action: 'online' },
  { id: 'lessons', label: 'Lessons & Puzzles', sub: '18 lessons · Daily & Rush', icon: Puzzle, action: 'lessons' },
  { id: 'review', label: 'Game Review', sub: 'Accuracy & move badges', icon: ClipboardCheck, action: 'review' },
  { id: 'openings', label: 'Opening Trainer', sub: 'Lichess DB & repertoire', icon: BookOpen, action: 'openings' },
  { id: 'analysis', label: 'Analysis Board', sub: 'FEN / PGN & cloud eval', icon: Microscope, action: 'analysis' },
  { id: 'dna', label: 'Settings & Style DNA', sub: '20 boards · voice & stats', icon: GraduationCap, action: 'dna' },
];

const QUICK_PAIRING: Array<{
  label: string;
  cat: string;
  target: NavTab | 'play' | 'train';
}> = [
  { label: '1+0', cat: 'Bullet', target: 'online' },
  { label: '2+1', cat: 'Bullet', target: 'online' },
  { label: '3+0', cat: 'Blitz', target: 'online' },
  { label: '3+2', cat: 'Blitz', target: 'online' },
  { label: '5+0', cat: 'Blitz', target: 'online' },
  { label: '10+0', cat: 'Rapid', target: 'online' },
  { label: '15+10', cat: 'Classical', target: 'online' },
  { label: 'Bot', cat: 'Offline', target: 'play' },
  { label: 'Coach', cat: 'Guided', target: 'train' },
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
  const [mood, setMood] = useState<CoachMood>('idle');
  const [speech, setSpeech] = useState(
    settings.coachPersonality === 'strict'
      ? 'Play a sharp opening move on the board, or choose a time control on the right.'
      : settings.coachPersonality === 'funny'
      ? 'Make your opening move on the board. I promise to be polite about it.'
      : 'Try your first move on the board here, or pick a mode to start a full coached game.',
  );

  const avatar = COACH_AVATARS[settings.coachAvatar];
  const personality = COACH_PERSONALITIES[settings.coachPersonality];

  const previewArrows: BoardArrow[] = previewLast
    ? []
    : [{ from: 'e2', to: 'e4', color: '#629924' }];

  const handleAction = (target: NavTab | 'train' | 'play') => {
    if (target === 'play' || target === 'train') {
      onStartPlay(target);
    } else {
      onNavigate(target);
    }
  };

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
          ? '1. e4 — Strong central claim. Opens diagonals for your bishop and queen immediately.'
          : m.san === 'd4'
          ? '1. d4 — Solid central stake, already supported by your queen.'
          : m.san === 'Nf3' || m.san === 'c4'
          ? `1. ${m.san} — Flexible opening fighting for d5 and keeping options open.`
          : `${m.san} played. Choose Train With Coach to continue with move-by-move guidance.`;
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
    setMood('idle');
  };

  return (
    <div className="max-w-[1260px] mx-auto px-4 sm:px-6 py-5 sm:py-6 fade-up">
      <div className="grid grid-cols-1 lg:grid-cols-[248px_minmax(0,490px)_minmax(0,1fr)] gap-5 items-start">
        {/* Left Column: Lichess Lobby Mode List */}
        <aside className="space-y-3 order-2 lg:order-1">
          <div className="lichess-panel rounded overflow-hidden divide-y divide-white/6">
            {LOBBY_ACTIONS.map((item) => {
              const Icon = item.icon;
              return (
                <button
                  key={item.id}
                  type="button"
                  onClick={() => handleAction(item.action)}
                  className={`w-full px-3.5 py-2.5 flex items-center justify-between gap-3 text-left transition-colors cursor-pointer ${
                    item.primary
                      ? 'bg-[#629924]/18 hover:bg-[#629924]/28 text-white'
                      : 'hover:bg-[#302e2c] text-[#eae8e4]'
                  }`}
                >
                  <div className="flex items-center gap-3 min-w-0">
                    <Icon
                      className={`w-4 h-4 shrink-0 ${
                        item.primary ? 'text-[#8ec456]' : 'text-[#8c8a87]'
                      }`}
                    />
                    <div className="min-w-0">
                      <div className="text-[13px] font-semibold leading-tight truncate">
                        {item.label}
                      </div>
                      <div className="text-[11px] text-[#9b9995] truncate">
                        {item.sub}
                      </div>
                    </div>
                  </div>
                  <ChevronRight className="w-3.5 h-3.5 text-[#6f6d69] shrink-0" />
                </button>
              );
            })}
          </div>

          <div className="px-1 flex items-center justify-between text-[11px] text-[#8c8a87] font-mono-tabular">
            <span>{gamesCount} games</span>
            <span>{completedLessonsCount}/18 lessons</span>
            <span>Offline ready</span>
          </div>
        </aside>

        {/* Center Column: Official Lichess Chessground Live Board */}
        <section className="w-full max-w-[490px] mx-auto space-y-2.5 order-1 lg:order-2">
          <div className="flex items-center justify-between text-xs px-0.5">
            <span className="font-semibold text-[#eae8e4]">
              Interactive Preview Board
            </span>
            <div className="flex items-center gap-3">
              <span className="text-[#8c8a87]">Lichess Chessground</span>
              {previewLast && (
                <button
                  type="button"
                  onClick={resetPreview}
                  className="inline-flex items-center gap-1 text-[#3692e7] hover:underline cursor-pointer"
                >
                  <RotateCcw className="w-3 h-3" />
                  Reset
                </button>
              )}
            </div>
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

          {/* Compact Editorial Coach Strip */}
          <div className="lichess-panel rounded p-3.5 flex items-start gap-3">
            <CoachAvatar avatarId={settings.coachAvatar} mood={mood} size={52} />
            <div className="flex-1 min-w-0">
              <div className="flex items-center justify-between gap-2">
                <div className="text-xs font-semibold text-[#eae8e4] truncate">
                  {avatar.name}
                  <span className="font-normal text-[#8c8a87]"> · {personality.name}</span>
                </div>
                <div className="flex items-center gap-1 shrink-0">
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
                    className="p-1.5 rounded text-[#bababa] hover:text-white hover:bg-white/8 cursor-pointer"
                    aria-label="Speak coach tip"
                    title="Hear coach"
                  >
                    <Volume2 className="w-3.5 h-3.5" />
                  </button>
                  <button
                    type="button"
                    onClick={() => onUpdateSettings({ voiceEnabled: !settings.voiceEnabled })}
                    className="p-1.5 rounded text-[#bababa] hover:text-white hover:bg-white/8 cursor-pointer"
                    aria-label={settings.voiceEnabled ? 'Mute voice' : 'Enable voice'}
                    title={settings.voiceEnabled ? 'Voice ON' : 'Voice OFF'}
                  >
                    {settings.voiceEnabled ? (
                      <Volume2 className="w-3.5 h-3.5 text-[#629924]" />
                    ) : (
                      <VolumeX className="w-3.5 h-3.5 text-[#8c8a87]" />
                    )}
                  </button>
                </div>
              </div>
              <p className="mt-1 text-[13px] leading-snug text-[#d4d2ce]">
                {speech}
              </p>
            </div>
          </div>
        </section>

        {/* Right Column: Lichess Quick Pairing Grid + Coach Setup */}
        <aside className="space-y-4 order-3">
          {/* Quick Pairing Grid (iconic Lichess lobby layout) */}
          <div className="space-y-2">
            <div className="flex items-center justify-between text-xs px-0.5">
              <span className="font-semibold text-[#eae8e4]">Quick Start</span>
              {onboarding?.playerLevel && (
                <span className="text-[#8c8a87] capitalize">
                  {onboarding.playerLevel.replace('_', ' ')}
                </span>
              )}
            </div>
            <div className="grid grid-cols-3 gap-2">
              {QUICK_PAIRING.map((tile) => (
                <button
                  key={tile.label}
                  type="button"
                  onClick={() => handleAction(tile.target)}
                  className="lichess-panel rounded py-4 px-2 flex flex-col items-center justify-center gap-0.5 hover:bg-[#302e2c] hover:border-[#629924]/70 transition-colors cursor-pointer"
                >
                  <span className="font-mono-tabular text-lg font-semibold text-[#eae8e4] leading-tight">
                    {tile.label}
                  </span>
                  <span className="text-[11px] text-[#9b9995]">
                    {tile.cat}
                  </span>
                </button>
              ))}
            </div>
          </div>

          {/* Primary Play CTAs */}
          <div className="grid grid-cols-2 gap-2">
            <button
              type="button"
              onClick={() => onStartPlay('train')}
              className="btn-lichess-primary py-2.5 px-3 rounded text-xs font-semibold cursor-pointer whitespace-nowrap"
            >
              Start Coached Game
            </button>
            <button
              type="button"
              onClick={() => onStartPlay('play')}
              className="btn-lichess-secondary py-2.5 px-3 rounded text-xs font-semibold cursor-pointer whitespace-nowrap"
            >
              Play Stockfish Bot
            </button>
          </div>

          {/* Coach Portrait & Tone Selector */}
          <div className="lichess-panel rounded p-3.5 space-y-3">
            <div className="space-y-1.5">
              <div className="text-[11px] font-medium text-[#9b9995]">Coach Portrait</div>
              <div className="grid grid-cols-4 gap-1.5">
                {(Object.keys(COACH_AVATARS) as CoachAvatarId[]).map((aid) => {
                  const active = settings.coachAvatar === aid;
                  return (
                    <button
                      key={aid}
                      type="button"
                      onClick={() => {
                        onUpdateSettings({ coachAvatar: aid });
                        setMood('idle');
                      }}
                      className={`flex flex-col items-center gap-1.5 p-2 rounded border transition-colors cursor-pointer ${
                        active
                          ? 'bg-[#302e2c] border-[#629924] text-white'
                          : 'bg-[#1f1d1a] border-white/6 text-[#9b9995] hover:border-white/18 hover:text-white'
                      }`}
                    >
                      <CoachAvatar avatarId={aid} size={38} />
                      <span className="text-[10px] font-medium truncate w-full text-center">
                        {COACH_AVATARS[aid].name.split(' ')[0]}
                      </span>
                    </button>
                  );
                })}
              </div>
            </div>

            <div className="space-y-1.5">
              <div className="text-[11px] font-medium text-[#9b9995]">Coaching Style</div>
              <div className="grid grid-cols-3 gap-1.5">
                {(Object.keys(COACH_PERSONALITIES) as CoachPersonalityId[]).map((pid) => {
                  const active = settings.coachPersonality === pid;
                  return (
                    <button
                      key={pid}
                      type="button"
                      onClick={() => onUpdateSettings({ coachPersonality: pid })}
                      className={`py-1.5 rounded border text-xs font-medium transition-colors cursor-pointer ${
                        active
                          ? 'bg-[#302e2c] border-[#629924] text-white'
                          : 'bg-[#1f1d1a] border-white/6 text-[#9b9995] hover:text-white'
                      }`}
                    >
                      {COACH_PERSONALITIES[pid].name}
                    </button>
                  );
                })}
              </div>
            </div>
          </div>
        </aside>
      </div>
    </div>
  );
}
