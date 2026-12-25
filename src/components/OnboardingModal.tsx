import { useState } from 'react';
import { ArrowRight, Sparkles } from 'lucide-react';
import type {
  CoachPersonaId,
  CoachPersonalityId,
  OnboardingProfile,
  PlayerGoalId,
  PlayerLevelId,
  PlaystyleChoiceId,
} from '../types/chess';

interface OnboardingModalProps {
  onComplete: (
    profile: OnboardingProfile,
    recommended: {
      coachPersona: CoachPersonaId;
      coachPersonality: CoachPersonalityId;
      botLevel: 'beginner' | 'club' | 'intermediate' | 'strong' | 'master';
    },
  ) => void;
}

const LEVELS: Array<{ id: PlayerLevelId; label: string; sub: string; elo: number }> = [
  { id: 'abs_beginner', label: 'Absolute Beginner', sub: 'Learning how pieces move and basic mates', elo: 450 },
  { id: 'beginner', label: 'Beginner', sub: 'Under 800 rating · building solid habits', elo: 700 },
  { id: 'intermediate', label: 'Intermediate (800–1200)', sub: 'Spotting tactics and learning openings', elo: 1050 },
  { id: 'advanced', label: 'Advanced (1200–1800)', sub: 'Sharpening plans and eliminating blunders', elo: 1450 },
  { id: 'expert', label: 'Expert (1800+)', sub: 'Deep calculation and crisp move reviews', elo: 2050 },
];

const GOALS: Array<{ id: PlayerGoalId; label: string; sub: string }> = [
  { id: 'fun', label: 'Have Fun', sub: 'Relaxed games with friendly tips' },
  { id: 'improve', label: 'Improve Rating', sub: 'Cut blunders and practice weak spots' },
  { id: 'openings', label: 'Learn Openings', sub: 'Build a personal White & Black repertoire' },
  { id: 'master', label: 'Become a Master', sub: 'Strict coaching and sharp lines' },
];

const STYLES: Array<{ id: PlaystyleChoiceId; label: string; sub: string }> = [
  { id: 'aggressive', label: 'Aggressive Attacker', sub: 'King hunts, gambits, active pieces' },
  { id: 'solid', label: 'Solid Positional', sub: 'Safe structures, steady pressure' },
  { id: 'tactical', label: 'Tactical', sub: 'Forks, pins, combinations, sharp play' },
  { id: 'unknown', label: 'I Don’t Know Yet', sub: 'Coach will detect your style automatically' },
];

export function OnboardingModal({ onComplete }: OnboardingModalProps) {
  const [step, setStep] = useState<1 | 2 | 3>(1);
  const [playerLevel, setPlayerLevel] = useState<PlayerLevelId>('intermediate');
  const [goal, setGoal] = useState<PlayerGoalId>('improve');
  const [playstyle, setPlaystyle] = useState<PlaystyleChoiceId>('unknown');

  const finish = () => {
    const levelObj = LEVELS.find((l) => l.id === playerLevel) ?? LEVELS[2];
    const explanationDepth =
      playerLevel === 'abs_beginner' || playerLevel === 'beginner'
        ? 'simple'
        : playerLevel === 'expert'
        ? 'concise'
        : 'balanced';

    const coachPersona: CoachPersonaId =
      goal === 'master' ? 'gm' : playstyle === 'aggressive' || playstyle === 'tactical' ? 'blitz' : 'calm';

    const coachPersonality: CoachPersonalityId =
      goal === 'master' ? 'strict' : goal === 'fun' ? 'funny' : 'friendly';

    const botLevel =
      playerLevel === 'abs_beginner' || playerLevel === 'beginner'
        ? 'beginner'
        : playerLevel === 'intermediate'
        ? 'club'
        : playerLevel === 'advanced'
        ? 'intermediate'
        : 'strong';

    onComplete(
      {
        completed: true,
        playerLevel,
        goal,
        playstyle,
        explanationDepth,
        startingElo: levelObj.elo,
      },
      { coachPersona, coachPersonality, botLevel },
    );
  };

  return (
    <div className="fixed inset-0 z-50 bg-black/75 backdrop-blur-sm flex items-center justify-center p-4">
      <div className="w-full max-w-lg rounded-xl bg-[#202025] border border-white/12 p-6 shadow-2xl space-y-5">
        <div className="flex items-center justify-between">
          <div className="inline-flex items-center gap-2 text-xs font-semibold text-[#81b64c]">
            <Sparkles className="w-4 h-4" />
            Personalize Your ChessMate Coach
          </div>
          <span className="font-mono-tabular text-xs text-[#8e909b]">Step {step} / 3</span>
        </div>

        {step === 1 && (
          <div className="space-y-3">
            <h2 className="text-xl font-bold text-[#f4f4f1]">What describes your level best?</h2>
            <div className="space-y-2">
              {LEVELS.map((l) => (
                <button
                  key={l.id}
                  type="button"
                  onClick={() => setPlayerLevel(l.id)}
                  className={`w-full text-left px-4 py-3 rounded-lg border transition-colors cursor-pointer ${
                    playerLevel === l.id
                      ? 'bg-[#81b64c]/18 border-[#81b64c] text-white'
                      : 'bg-[#17171b] border-white/8 text-[#d4d4dc] hover:border-white/20'
                  }`}
                >
                  <div className="text-sm font-semibold">{l.label}</div>
                  <div className="text-xs text-[#9d9fa9]">{l.sub}</div>
                </button>
              ))}
            </div>
          </div>
        )}

        {step === 2 && (
          <div className="space-y-3">
            <h2 className="text-xl font-bold text-[#f4f4f1]">What is your main goal?</h2>
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
              {GOALS.map((g) => (
                <button
                  key={g.id}
                  type="button"
                  onClick={() => setGoal(g.id)}
                  className={`text-left px-4 py-3.5 rounded-lg border transition-colors cursor-pointer ${
                    goal === g.id
                      ? 'bg-[#81b64c]/18 border-[#81b64c] text-white'
                      : 'bg-[#17171b] border-white/8 text-[#d4d4dc] hover:border-white/20'
                  }`}
                >
                  <div className="text-sm font-semibold">{g.label}</div>
                  <div className="mt-0.5 text-xs text-[#9d9fa9]">{g.sub}</div>
                </button>
              ))}
            </div>
          </div>
        )}

        {step === 3 && (
          <div className="space-y-3">
            <h2 className="text-xl font-bold text-[#f4f4f1]">Which playstyle fits you?</h2>
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
              {STYLES.map((s) => (
                <button
                  key={s.id}
                  type="button"
                  onClick={() => setPlaystyle(s.id)}
                  className={`text-left px-4 py-3.5 rounded-lg border transition-colors cursor-pointer ${
                    playstyle === s.id
                      ? 'bg-[#81b64c]/18 border-[#81b64c] text-white'
                      : 'bg-[#17171b] border-white/8 text-[#d4d4dc] hover:border-white/20'
                  }`}
                >
                  <div className="text-sm font-semibold">{s.label}</div>
                  <div className="mt-0.5 text-xs text-[#9d9fa9]">{s.sub}</div>
                </button>
              ))}
            </div>
          </div>
        )}

        <div className="flex items-center justify-between pt-2">
          {step > 1 ? (
            <button
              type="button"
              onClick={() => setStep((s) => (s - 1) as 1 | 2)}
              className="px-4 py-2 rounded-md bg-white/8 hover:bg-white/14 text-xs text-[#e4e4e7] cursor-pointer"
            >
              Back
            </button>
          ) : (
            <button
              type="button"
              onClick={finish}
              className="text-xs text-[#8e909b] hover:text-white cursor-pointer"
            >
              Skip for now
            </button>
          )}

          {step < 3 ? (
            <button
              type="button"
              onClick={() => setStep((s) => (s + 1) as 2 | 3)}
              className="inline-flex items-center gap-1.5 px-5 py-2.5 rounded-md bg-[#81b64c] hover:bg-[#92c85c] text-[#141712] text-xs font-semibold cursor-pointer"
            >
              Continue
              <ArrowRight className="w-3.5 h-3.5" />
            </button>
          ) : (
            <button
              type="button"
              onClick={finish}
              className="inline-flex items-center gap-1.5 px-5 py-2.5 rounded-md bg-[#81b64c] hover:bg-[#92c85c] text-[#141712] text-xs font-semibold cursor-pointer"
            >
              Start Playing
              <ArrowRight className="w-3.5 h-3.5" />
            </button>
          )}
        </div>
      </div>
    </div>
  );
}
