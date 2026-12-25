import type { CoachAvatarId } from '../types/chess';

export type CoachMood = 'idle' | 'happy' | 'shocked' | 'thinking' | 'warning';

interface CoachAvatarProps {
  avatarId: CoachAvatarId;
  mood?: CoachMood;
  size?: number;
  className?: string;
}

/**
 * Original vector coach avatars (Wolf, GM, Friendly, Robot) with live reactive expressions.
 */
export function CoachAvatar({
  avatarId,
  mood = 'idle',
  size = 64,
  className = '',
}: CoachAvatarProps) {
  const ringColor =
    mood === 'happy'
      ? '#81b64c'
      : mood === 'shocked'
      ? '#e04f4f'
      : mood === 'warning'
      ? '#f0a63a'
      : mood === 'thinking'
      ? '#56a3e6'
      : 'rgba(255,255,255,0.14)';

  const moodClass =
    mood === 'happy'
      ? 'animate-bounce'
      : mood === 'thinking'
      ? 'animate-pulse'
      : '';

  const eyeY = mood === 'shocked' ? 43 : 45;
  const mouthPath =
    mood === 'happy'
      ? 'M39 60 Q50 71 61 60'
      : mood === 'shocked'
      ? 'M45 63 A5 5 0 1 0 55 63 A5 5 0 1 0 45 63'
      : mood === 'warning'
      ? 'M41 64 Q50 58 59 64'
      : mood === 'thinking'
      ? 'M42 62 L57 60'
      : 'M42 60 Q50 65 58 60';

  return (
    <div
      className={`relative rounded-full shrink-0 flex items-center justify-center transition-all duration-300 ${moodClass} ${className}`}
      style={{
        width: size,
        height: size,
        boxShadow: `0 0 0 3px ${ringColor}, 0 8px 24px rgba(0,0,0,0.35)`,
        background: '#22242a',
      }}
    >
      <svg
        viewBox="0 0 100 100"
        width={size}
        height={size}
        className="rounded-full"
        aria-hidden="true"
      >
        {/* Background gradient */}
        <defs>
          <radialGradient id={`bg-${avatarId}`} cx="50%" cy="35%" r="70%">
            <stop
              offset="0%"
              stopColor={
                avatarId === 'wolf'
                  ? '#3f4b5e'
                  : avatarId === 'gm'
                  ? '#4f4638'
                  : avatarId === 'robot'
                  ? '#2c4654'
                  : '#38523d'
              }
            />
            <stop offset="100%" stopColor="#1b1d22" />
          </radialGradient>
        </defs>
        <circle cx="50" cy="50" r="50" fill={`url(#bg-${avatarId})`} />

        {avatarId === 'wolf' && (
          <>
            {/* Ears */}
            <polygon points="22,40 16,12 40,26" fill="#7c8799" />
            <polygon points="24,35 20,18 35,27" fill="#d9a5b3" opacity="0.55" />
            <polygon points="78,40 84,12 60,26" fill="#7c8799" />
            <polygon points="76,35 80,18 65,27" fill="#d9a5b3" opacity="0.55" />
            {/* Face */}
            <ellipse cx="50" cy="54" rx="28" ry="26" fill="#8f9bae" />
            {/* Snout patch */}
            <ellipse cx="50" cy="61" rx="16" ry="13" fill="#e6eaf0" />
            {/* Glasses for scholarly mentor feel */}
            <circle cx="38" cy={eyeY} r="8" fill="none" stroke="#1e2026" strokeWidth="2.4" />
            <circle cx="62" cy={eyeY} r="8" fill="none" stroke="#1e2026" strokeWidth="2.4" />
            <line x1="46" y1={eyeY} x2="54" y2={eyeY} stroke="#1e2026" strokeWidth="2.4" />
            {/* Eyes */}
            <circle cx="38" cy={eyeY} r={mood === 'shocked' ? 3.8 : 2.8} fill="#14161a" />
            <circle cx="62" cy={eyeY} r={mood === 'shocked' ? 3.8 : 2.8} fill="#14161a" />
            <circle cx="39.2" cy={eyeY - 1} r="1" fill="#ffffff" />
            <circle cx="63.2" cy={eyeY - 1} r="1" fill="#ffffff" />
            {/* Nose */}
            <ellipse cx="50" cy="54" rx="4.5" ry="3" fill="#1e2026" />
          </>
        )}

        {avatarId === 'gm' && (
          <>
            {/* Hair */}
            <path d="M22 46 Q25 18 50 18 Q75 18 78 46 Q72 30 50 28 Q28 30 22 46Z" fill="#d9d9d9" />
            {/* Head */}
            <ellipse cx="50" cy="54" rx="25" ry="27" fill="#e9c7a6" />
            {/* Classic mustache */}
            <path d="M36 57 Q44 53 50 56 Q56 53 64 57 Q56 61 50 59 Q44 61 36 57Z" fill="#cfcfcf" />
            {/* Eyes */}
            <circle cx="40" cy={eyeY} r={mood === 'shocked' ? 3.6 : 2.6} fill="#1b1c20" />
            <circle cx="60" cy={eyeY} r={mood === 'shocked' ? 3.6 : 2.6} fill="#1b1c20" />
            {/* Eyebrows */}
            <path d="M33 38 Q40 35 46 39" fill="none" stroke="#c4c4c4" strokeWidth="2.8" strokeLinecap="round" />
            <path d="M54 39 Q60 35 67 38" fill="none" stroke="#c4c4c4" strokeWidth="2.8" strokeLinecap="round" />
            {/* Bow tie */}
            <polygon points="40,86 50,82 50,90" fill="#81b64c" />
            <polygon points="60,86 50,82 50,90" fill="#81b64c" />
          </>
        )}

        {avatarId === 'friendly' && (
          <>
            {/* Head */}
            <circle cx="50" cy="52" r="28" fill="#81b64c" />
            {/* Subtle highlight */}
            <ellipse cx="42" cy="34" rx="11" ry="5" fill="#ffffff" opacity="0.2" />
            {/* Eyes */}
            <circle cx="39" cy={eyeY} r={mood === 'shocked' ? 4.4 : 3.4} fill="#141712" />
            <circle cx="61" cy={eyeY} r={mood === 'shocked' ? 4.4 : 3.4} fill="#141712" />
            <circle cx="40.5" cy={eyeY - 1.2} r="1.3" fill="#ffffff" />
            <circle cx="62.5" cy={eyeY - 1.2} r="1.3" fill="#ffffff" />
            {/* Rosy cheeks */}
            <circle cx="30" cy="56" r="4" fill="#ff9e9e" opacity="0.35" />
            <circle cx="70" cy="56" r="4" fill="#ff9e9e" opacity="0.35" />
          </>
        )}

        {avatarId === 'robot' && (
          <>
            {/* Antenna */}
            <line x1="50" y1="22" x2="50" y2="12" stroke="#8ad1f5" strokeWidth="3" strokeLinecap="round" />
            <circle cx="50" cy="11" r="4" fill={mood === 'shocked' ? '#e04f4f' : '#81b64c'} />
            {/* Head shell */}
            <rect x="22" y="25" width="56" height="50" rx="14" fill="#4b6475" stroke="#8ad1f5" strokeWidth="2" />
            {/* Screen visor */}
            <rect x="29" y="34" width="42" height="32" rx="8" fill="#131c24" />
            {/* Glowing eyes */}
            <circle cx="40" cy={eyeY} r={mood === 'shocked' ? 5 : 4} fill={mood === 'shocked' ? '#ff6b6b' : '#81b64c'} />
            <circle cx="60" cy={eyeY} r={mood === 'shocked' ? 5 : 4} fill={mood === 'shocked' ? '#ff6b6b' : '#81b64c'} />
          </>
        )}

        {/* Reactive Mouth */}
        <path
          d={mouthPath}
          fill={mood === 'shocked' ? '#1e2026' : 'none'}
          stroke={avatarId === 'robot' ? '#8ad1f5' : '#1e2026'}
          strokeWidth="3"
          strokeLinecap="round"
        />

        {/* Thinking dots */}
        {mood === 'thinking' && (
          <g fill="#56a3e6">
            <circle cx="72" cy="24" r="2.8" />
            <circle cx="80" cy="18" r="3.6" />
          </g>
        )}
      </svg>
    </div>
  );
}
