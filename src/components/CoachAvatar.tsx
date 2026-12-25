import { useState } from 'react';
import type { CoachAvatarId } from '../types/chess';
import { COACH_AVATARS } from '../types/chess';
import wolfPortrait from '../assets/images/coach_wolf_1798195188595.jpg';
import gmPortrait from '../assets/images/coach_gm_1798195187958.jpg';
import friendlyPortrait from '../assets/images/coach_friendly_1798195188986.jpg';
import robotPortrait from '../assets/images/coach_robot_1798195188644.jpg';

export type CoachMood = 'idle' | 'happy' | 'shocked' | 'thinking' | 'warning';

const PORTRAITS: Record<CoachAvatarId, string> = {
  wolf: wolfPortrait,
  gm: gmPortrait,
  friendly: friendlyPortrait,
  robot: robotPortrait,
};

interface CoachAvatarProps {
  avatarId: CoachAvatarId;
  mood?: CoachMood;
  size?: number;
  className?: string;
}

/**
 * Editorial studio coach portraits with subtle mood ring indicator and crisp monogram fallback.
 */
export function CoachAvatar({
  avatarId,
  mood = 'idle',
  size = 48,
  className = '',
}: CoachAvatarProps) {
  const [imgFailed, setImgFailed] = useState(false);
  const meta = COACH_AVATARS[avatarId];

  const ringColor =
    mood === 'happy'
      ? '#629924'
      : mood === 'shocked'
      ? '#c33'
      : mood === 'warning'
      ? '#bf811d'
      : mood === 'thinking'
      ? '#3692e7'
      : 'rgba(255,255,255,0.14)';

  return (
    <div
      className={`relative rounded overflow-hidden shrink-0 flex items-center justify-center bg-[#1f1d1a] transition-colors duration-200 ${className}`}
      style={{
        width: size,
        height: size,
        boxShadow: `0 0 0 2px ${ringColor}`,
      }}
      title={`${meta.name}${mood !== 'idle' ? ` · ${mood}` : ''}`}
    >
      {imgFailed ? (
        <span className="text-xs font-semibold text-[#eae8e4] tracking-wide">
          {meta.badge}
        </span>
      ) : (
        <img
          src={PORTRAITS[avatarId]}
          alt={meta.name}
          referrerPolicy="no-referrer"
          onError={() => setImgFailed(true)}
          className="w-full h-full object-cover object-top"
        />
      )}
    </div>
  );
}
