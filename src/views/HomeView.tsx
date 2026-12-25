import {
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
  type CoachAvatarId,
  type CoachPersonalityId,
  type NavTab,
  type OnboardingProfile,
  type UserSettings,
} from '../types/chess';
import { speakCoachText } from '../services/voiceService';
import { CoachAvatar } from '../components/CoachAvatar';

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
  action: 'play' | 'train' | NavTab;
}> = [
  { id: 'play', label: 'Play vs Coach', sub: 'Adaptive bots 400–2800', icon: Swords, accent: '#81b64c', action: 'play' },
  { id: 'train', label: 'Train With Coach', sub: 'Pause every move & learn', icon: Sparkles, accent: '#56a3e6', action: 'train' },
  { id: 'online', label: 'Online Play', sub: 'Friends, chat & leaderboard', icon: Users, accent: '#f7c631', action: 'online' },
  { id: 'lessons', label: 'Puzzles & Lessons', sub: '18 lessons, Daily & Rush', icon: Puzzle, accent: '#e6912c', action: 'lessons' },
  { id: 'review', label: 'Game Review', sub: 'Accuracy graph & move badges', icon: ClipboardCheck, accent: '#26c2a3', action: 'review' },
  { id: 'openings', label: 'Openings', sub: 'Personal repertoire generator', icon: BookOpen, accent: '#c084fc', action: 'openings' },
  { id: 'analysis', label: 'Analysis Board', sub: 'Free lines, FEN & PGN', icon: Microscope, accent: '#94a3b8', action: 'analysis' },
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
  const avatar = COACH_AVATARS[settings.coachAvatar];
  const personality = COACH_PERSONALITIES[settings.coachPersonality];

  const greeting =
    settings.coachPersonality === 'strict'
      ? `Focus up. Ready to cut blunders and sharpen every move?`
      : settings.coachPersonality === 'funny'
      ? `Ready to protect our queens and avoid hanging knights today?`
      : `Welcome back! Pick a mode below and let’s play a thoughtful game together.`;

  return (
    <div className="max-w-[1120px] mx-auto px-4 sm:px-6 py-6 sm:py-10 space-y-8">
      {/* Dr. Wolf Style Centerpiece Hero */}
      <section className="rounded-2xl bg-gradient-to-b from-[#262932] to-[#1e1f26] border border-white/10 p-6 sm:p-10 text-center flex flex-col items-center gap-5 shadow-[0_20px_50px_rgba(0,0,0,0.4)]">
        <div className="flex flex-col items-center gap-3">
          <CoachAvatar avatarId={settings.coachAvatar} mood="happy" size={104} />
          <div className="text-xs text-[#9d9fa9]">
            {avatar.name} · {personality.name}
            {onboarding?.playerLevel ? ` · ${onboarding.playerLevel.replace('_', ' ')}` : ''}
          </div>
        </div>

        {/* Speech Bubble */}
        <div className="relative max-w-xl rounded-2xl bg-[#16161b] border border-white/12 px-5 py-3.5 text-sm sm:text-base text-[#f4f4f1] leading-relaxed shadow-inner">
          “{greeting}”
          <div className="mt-2.5 flex items-center justify-center gap-2">
            <button
              type="button"
              onClick={() =>
                speakCoachText(greeting, {
                  enabled: true,
                  persona: settings.coachPersona,
                  voiceName: settings.voiceName,
                  rateMultiplier: settings.speechRate,
                })
              }
              className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-md bg-white/8 hover:bg-white/14 text-[11px] text-[#e4e4e7] cursor-pointer"
            >
              <Volume2 className="w-3.5 h-3.5 text-[#81b64c]" />
              Hear Coach
            </button>
            <button
              type="button"
              onClick={() => onUpdateSettings({ voiceEnabled: !settings.voiceEnabled })}
              className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-md bg-white/8 hover:bg-white/14 text-[11px] text-[#e4e4e7] cursor-pointer"
            >
              {settings.voiceEnabled ? (
                <>
                  <Volume2 className="w-3.5 h-3.5 text-[#81b64c]" />
                  Voice ON
                </>
              ) : (
                <>
                  <VolumeX className="w-3.5 h-3.5 text-[#8e909b]" />
                  Voice OFF
                </>
              )}
            </button>
          </div>
        </div>

        {/* Big Primary Play & Train Buttons */}
        <div className="flex flex-col sm:flex-row items-center gap-3 w-full max-w-md pt-1">
          <button
            type="button"
            onClick={() => onStartPlay('train')}
            className="w-full sm:flex-1 inline-flex items-center justify-center gap-2 px-6 py-4 rounded-xl bg-[#81b64c] hover:bg-[#92c85c] text-[#141712] text-base font-bold shadow-[0_8px_24px_rgba(129,182,76,0.3)] transition-all cursor-pointer"
          >
            <Play className="w-5 h-5 fill-current" />
            Train With Coach
          </button>
          <button
            type="button"
            onClick={() => onStartPlay('play')}
            className="w-full sm:flex-1 inline-flex items-center justify-center gap-2 px-6 py-4 rounded-xl bg-white/10 hover:bg-white/16 text-[#f4f4f1] text-base font-semibold border border-white/10 transition-all cursor-pointer"
          >
            <Swords className="w-5 h-5" />
            Play a Game
          </button>
        </div>

        {/* Quick Avatar & Personality Switchers */}
        <div className="flex flex-wrap items-center justify-center gap-4 pt-2 border-t border-white/8 w-full max-w-2xl text-xs">
          <div className="flex items-center gap-1.5">
            <span className="text-[#8e909b]">Avatar:</span>
            {(Object.keys(COACH_AVATARS) as CoachAvatarId[]).map((aid) => (
              <button
                key={aid}
                type="button"
                onClick={() => onUpdateSettings({ coachAvatar: aid })}
                className={`px-2.5 py-1 rounded-md border cursor-pointer transition-colors ${
                  settings.coachAvatar === aid
                    ? 'bg-[#81b64c]/20 border-[#81b64c] text-white font-medium'
                    : 'bg-[#18181b] border-white/8 text-[#9d9fa9] hover:text-white'
                }`}
              >
                {COACH_AVATARS[aid].name.split(' ')[0]}
              </button>
            ))}
          </div>

          <div className="flex items-center gap-1.5">
            <span className="text-[#8e909b]">Tone:</span>
            {(Object.keys(COACH_PERSONALITIES) as CoachPersonalityId[]).map((pid) => (
              <button
                key={pid}
                type="button"
                onClick={() => onUpdateSettings({ coachPersonality: pid })}
                className={`px-2.5 py-1 rounded-md border cursor-pointer transition-colors ${
                  settings.coachPersonality === pid
                    ? 'bg-[#81b64c]/20 border-[#81b64c] text-white font-medium'
                    : 'bg-[#18181b] border-white/8 text-[#9d9fa9] hover:text-white'
                }`}
              >
                {COACH_PERSONALITIES[pid].name}
              </button>
            ))}
          </div>
        </div>
      </section>

      {/* Modes Grid */}
      <section className="space-y-3">
        <div className="flex items-center justify-between text-xs text-[#8e909b]">
          <span className="font-semibold text-[#e4e4e7] text-sm">Choose Your Mode</span>
          <span className="font-mono-tabular">
            {gamesCount} games saved · {completedLessonsCount}/18 lessons done
          </span>
        </div>

        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-3.5">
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
                className="group text-left rounded-xl bg-[#242429] hover:bg-[#2c2d35] border border-white/8 hover:border-white/18 p-4 transition-all cursor-pointer flex items-start gap-3.5"
              >
                <div
                  className="w-10 h-10 rounded-lg flex items-center justify-center shrink-0"
                  style={{ backgroundColor: `${card.accent}20`, color: card.accent }}
                >
                  <Icon className="w-5 h-5" />
                </div>
                <div className="min-w-0">
                  <div className="text-sm font-semibold text-[#f4f4f1] group-hover:text-white">
                    {card.label}
                  </div>
                  <div className="mt-0.5 text-xs text-[#9d9fa9] leading-snug">
                    {card.sub}
                  </div>
                </div>
              </button>
            );
          })}
          <button
            type="button"
            onClick={() => onNavigate('dna')}
            className="group text-left rounded-xl bg-[#242429] hover:bg-[#2c2d35] border border-white/8 hover:border-white/18 p-4 transition-all cursor-pointer flex items-start gap-3.5"
          >
            <div className="w-10 h-10 rounded-lg flex items-center justify-center shrink-0 bg-[#81b64c]/20 text-[#81b64c]">
              <GraduationCap className="w-5 h-5" />
            </div>
            <div className="min-w-0">
              <div className="text-sm font-semibold text-[#f4f4f1]">Style DNA & Themes</div>
              <div className="mt-0.5 text-xs text-[#9d9fa9] leading-snug">
                20 boards, 10 piece sets, voice
              </div>
            </div>
          </button>
        </div>
      </section>
    </div>
  );
}
