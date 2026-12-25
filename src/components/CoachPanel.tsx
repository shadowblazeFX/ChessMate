import { Volume2, VolumeX, HelpCircle, RotateCcw, Lightbulb } from 'lucide-react';
import type {
  CoachAvatarId,
  CoachMessage,
  CoachPersonaId,
  CoachPersonalityId,
} from '../types/chess';
import { COACH_AVATARS, COACH_PERSONAS, COACH_PERSONALITIES } from '../types/chess';
import { CLASSIFICATION_META } from '../engine/coachEngine';

interface CoachPanelProps {
  personaId: CoachPersonaId;
  avatarId?: CoachAvatarId;
  personalityId?: CoachPersonalityId;
  thinking?: boolean;
  message: CoachMessage;
  voiceEnabled: boolean;
  onToggleVoice: () => void;
  onReplayVoice: () => void;
  onHint?: () => void;
  onAskWhy?: () => void;
  onTryAgain?: () => void;
  onPlayAnyway?: () => void;
  pendingWarning?: boolean;
}

export function CoachPanel({
  personaId,
  avatarId = 'wolf',
  personalityId = 'friendly',
  thinking = false,
  message,
  voiceEnabled,
  onToggleVoice,
  onReplayVoice,
  onHint,
  onAskWhy,
  onTryAgain,
  onPlayAnyway,
  pendingWarning = false,
}: CoachPanelProps) {
  const persona = COACH_PERSONAS[personaId];
  const avatar = COACH_AVATARS[avatarId];
  const personality = COACH_PERSONALITIES[personalityId];
  const classMeta = message.classification
    ? CLASSIFICATION_META[message.classification]
    : null;

  const toneBorder =
    message.tone === 'critical'
      ? 'border-red-400/45'
      : message.tone === 'warning'
      ? 'border-amber-400/45'
      : message.tone === 'positive'
      ? 'border-[#81b64c]/45'
      : 'border-white/10';

  const avatarAccent =
    thinking
      ? 'bg-sky-500/20 border-sky-400/60 text-sky-200 animate-pulse'
      : message.tone === 'critical'
      ? 'bg-red-500/20 border-red-400/60 text-red-200'
      : message.tone === 'warning'
      ? 'bg-amber-500/20 border-amber-400/60 text-amber-200'
      : message.tone === 'positive'
      ? 'bg-[#81b64c]/25 border-[#81b64c]/60 text-[#e4f7cf]'
      : 'bg-[#303239] border-white/10 text-[#d6f0ba]';

  return (
    <div className={`rounded-lg bg-[#242429] border ${toneBorder} p-4 transition-colors`}>
      <div className="flex items-start justify-between gap-3">
        <div className="flex items-center gap-3 min-w-0">
          <div
            className={`w-10 h-10 rounded-full border flex items-center justify-center text-xs font-bold shrink-0 transition-all ${avatarAccent}`}
            title={`${avatar.name} · ${personality.name}`}
          >
            {avatar.badge}
          </div>
          <div className="min-w-0">
            <div className="flex items-center gap-2 text-sm font-semibold text-[#f4f4f1] truncate">
              <span>{persona.name}</span>
              <span className="text-xs font-normal text-[#8e909b]">{personality.name}</span>
            </div>
            <p className="text-xs text-[#9d9fa9] truncate">
              {thinking ? 'Thinking through the position…' : message.title}
            </p>
          </div>
        </div>

        <div className="flex items-center gap-1 shrink-0">
          <button
            type="button"
            onClick={onReplayVoice}
            className="w-8 h-8 rounded-md flex items-center justify-center text-[#b4b4bd] hover:text-white hover:bg-white/8 transition-colors cursor-pointer"
            title="Speak coach message"
            aria-label="Speak coach message"
          >
            <Volume2 className="w-4 h-4" />
          </button>
          <button
            type="button"
            onClick={onToggleVoice}
            className="w-8 h-8 rounded-md flex items-center justify-center text-[#b4b4bd] hover:text-white hover:bg-white/8 transition-colors cursor-pointer"
            title={voiceEnabled ? 'Mute voice coach' : 'Enable voice coach'}
            aria-label={voiceEnabled ? 'Mute voice coach' : 'Enable voice coach'}
          >
            {voiceEnabled ? <Volume2 className="w-4 h-4 text-[#81b64c]" /> : <VolumeX className="w-4 h-4 text-[#8e909b]" />}
          </button>
        </div>
      </div>

      <p className="mt-3 text-sm leading-relaxed text-[#e6e6eb]">
        {classMeta && (
          <span
            className="font-mono-tabular font-semibold mr-2"
            style={{ color: classMeta.color }}
          >
            {classMeta.symbol}
          </span>
        )}
        {message.text}
      </p>

      {pendingWarning && onTryAgain && onPlayAnyway ? (
        <div className="mt-3.5 flex items-center gap-2">
          <button
            type="button"
            onClick={onTryAgain}
            className="flex-1 inline-flex items-center justify-center gap-1.5 px-3 py-2 rounded-md bg-[#81b64c] hover:bg-[#92c85c] text-[#141712] text-xs font-semibold transition-colors whitespace-nowrap cursor-pointer"
          >
            <RotateCcw className="w-3.5 h-3.5" />
            Try Again
          </button>
          <button
            type="button"
            onClick={onPlayAnyway}
            className="flex-1 px-3 py-2 rounded-md bg-white/8 hover:bg-white/14 text-[#e4e4e7] text-xs font-medium transition-colors whitespace-nowrap cursor-pointer"
          >
            Play Anyway
          </button>
        </div>
      ) : (
        (onHint || onAskWhy) && (
          <div className="mt-3.5 flex items-center gap-2">
            {onHint && (
              <button
                type="button"
                onClick={onHint}
                className="flex-1 inline-flex items-center justify-center gap-1.5 px-3 py-2 rounded-md bg-white/7 hover:bg-white/12 text-[#e4e4e7] text-xs font-medium transition-colors whitespace-nowrap cursor-pointer"
              >
                <Lightbulb className="w-3.5 h-3.5 text-[#f7c631]" />
                Hint
              </button>
            )}
            {onAskWhy && (
              <button
                type="button"
                onClick={onAskWhy}
                className="flex-1 inline-flex items-center justify-center gap-1.5 px-3 py-2 rounded-md bg-white/7 hover:bg-white/12 text-[#e4e4e7] text-xs font-medium transition-colors whitespace-nowrap cursor-pointer"
              >
                <HelpCircle className="w-3.5 h-3.5 text-[#81b64c]" />
                Ask Why
              </button>
            )}
          </div>
        )
      )}
    </div>
  );
}
