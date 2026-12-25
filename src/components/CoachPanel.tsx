import { Volume2, VolumeX, HelpCircle, RotateCcw, Lightbulb } from 'lucide-react';
import type {
  CoachAvatarId,
  CoachMessage,
  CoachPersonaId,
  CoachPersonalityId,
} from '../types/chess';
import { COACH_PERSONAS, COACH_PERSONALITIES } from '../types/chess';
import { CLASSIFICATION_META } from '../engine/coachEngine';
import { CoachAvatar, type CoachMood } from './CoachAvatar';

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
  const personality = COACH_PERSONALITIES[personalityId];
  const classMeta = message.classification
    ? CLASSIFICATION_META[message.classification]
    : null;

  const toneBorder =
    message.tone === 'critical'
      ? 'border-[#c33]/60'
      : message.tone === 'warning'
      ? 'border-[#bf811d]/60'
      : message.tone === 'positive'
      ? 'border-[#629924]/60'
      : 'border-white/8';

  const mood: CoachMood = thinking
    ? 'thinking'
    : message.tone === 'critical'
    ? 'shocked'
    : message.tone === 'warning'
    ? 'warning'
    : message.tone === 'positive'
    ? 'happy'
    : 'idle';

  return (
    <div className={`rounded bg-[#262421] border ${toneBorder} p-4 transition-colors`}>
      <div className="flex items-start justify-between gap-3">
        <div className="flex items-center gap-3 min-w-0">
          <CoachAvatar avatarId={avatarId} mood={mood} size={48} />
          <div className="min-w-0">
            <div className="flex items-center gap-1.5 text-sm font-semibold text-[#eae8e4] truncate">
              <span>{persona.name}</span>
              <span className="text-[#8c8a87] font-normal">· {personality.name}</span>
            </div>
            <p className="text-xs text-[#bababa] truncate">
              {thinking ? 'Thinking through the position…' : message.title}
            </p>
          </div>
        </div>

        <div className="flex items-center gap-1 shrink-0">
          <button
            type="button"
            onClick={onReplayVoice}
            className="w-8 h-8 rounded flex items-center justify-center text-[#bababa] hover:text-white hover:bg-white/8 transition-colors cursor-pointer"
            title="Speak coach message"
            aria-label="Speak coach message"
          >
            <Volume2 className="w-4 h-4" />
          </button>
          <button
            type="button"
            onClick={onToggleVoice}
            className="w-8 h-8 rounded flex items-center justify-center text-[#bababa] hover:text-white hover:bg-white/8 transition-colors cursor-pointer"
            title={voiceEnabled ? 'Mute voice coach' : 'Enable voice coach'}
            aria-label={voiceEnabled ? 'Mute voice coach' : 'Enable voice coach'}
          >
            {voiceEnabled ? <Volume2 className="w-4 h-4 text-[#629924]" /> : <VolumeX className="w-4 h-4 text-[#8c8a87]" />}
          </button>
        </div>
      </div>

      <p className="mt-3 text-sm leading-relaxed text-[#eae8e4]">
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
            className="flex-1 inline-flex items-center justify-center gap-1.5 px-3 py-2 rounded btn-lichess-primary text-xs font-semibold whitespace-nowrap cursor-pointer"
          >
            <RotateCcw className="w-3.5 h-3.5" />
            Try Again
          </button>
          <button
            type="button"
            onClick={onPlayAnyway}
            className="flex-1 px-3 py-2 rounded btn-lichess-secondary text-xs font-medium whitespace-nowrap cursor-pointer"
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
                className="flex-1 inline-flex items-center justify-center gap-1.5 px-3 py-2 rounded btn-lichess-secondary text-xs font-medium whitespace-nowrap cursor-pointer"
              >
                <Lightbulb className="w-3.5 h-3.5 text-[#bf811d]" />
                Hint
              </button>
            )}
            {onAskWhy && (
              <button
                type="button"
                onClick={onAskWhy}
                className="flex-1 inline-flex items-center justify-center gap-1.5 px-3 py-2 rounded btn-lichess-secondary text-xs font-medium whitespace-nowrap cursor-pointer"
              >
                <HelpCircle className="w-3.5 h-3.5 text-[#3692e7]" />
                Ask Why
              </button>
            )}
          </div>
        )
      )}
    </div>
  );
}
