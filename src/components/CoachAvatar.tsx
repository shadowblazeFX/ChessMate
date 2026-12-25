import type { CoachAvatarId } from '../types/chess';

export type CoachMood = 'idle' | 'happy' | 'shocked' | 'thinking' | 'warning';

interface CoachAvatarProps {
  avatarId: CoachAvatarId;
  mood?: CoachMood;
  size?: number;
  className?: string;
}

/**
 * Handcrafted original vector coach avatars (Wolf, GM, Friendly, Robot) with warm studio lighting
 * and reactive facial expressions.
 */
export function CoachAvatar({
  avatarId,
  mood = 'idle',
  size = 64,
  className = '',
}: CoachAvatarProps) {
  const ringColor =
    mood === 'happy'
      ? '#8ec456'
      : mood === 'shocked'
      ? '#e85a5a'
      : mood === 'warning'
      ? '#f5b041'
      : mood === 'thinking'
      ? '#5eb5f7'
      : 'rgba(255,255,255,0.16)';

  const moodClass =
    mood === 'happy'
      ? 'animate-bounce'
      : mood === 'thinking'
      ? 'animate-pulse'
      : 'coach-float';

  const eyeY = mood === 'shocked' ? 43 : 45;
  const browTilt = mood === 'warning' ? 3 : mood === 'thinking' ? -2 : 0;
  const mouthPath =
    mood === 'happy'
      ? 'M38 61 Q50 73 62 61'
      : mood === 'shocked'
      ? 'M45 64 A5.2 5.2 0 1 0 55 64 A5.2 5.2 0 1 0 45 64'
      : mood === 'warning'
      ? 'M41 65 Q50 58 59 65'
      : mood === 'thinking'
      ? 'M42 63 L58 60'
      : 'M42 61 Q50 66 58 61';

  return (
    <div
      className={`relative rounded-full shrink-0 flex items-center justify-center transition-all duration-300 ${moodClass} ${className}`}
      style={{
        width: size,
        height: size,
        boxShadow: `0 0 0 3px ${ringColor}, 0 0 24px ${ringColor}33, 0 10px 26px rgba(0,0,0,0.45)`,
        background: '#1c221f',
      }}
    >
      <svg
        viewBox="0 0 100 100"
        width={size}
        height={size}
        className="rounded-full"
        aria-hidden="true"
      >
        <defs>
          <radialGradient id={`studio-${avatarId}`} cx="42%" cy="28%" r="75%">
            <stop
              offset="0%"
              stopColor={
                avatarId === 'wolf'
                  ? '#44536b'
                  : avatarId === 'gm'
                  ? '#5b4e3e'
                  : avatarId === 'robot'
                  ? '#2e5163'
                  : '#3d6342'
              }
            />
            <stop offset="100%" stopColor="#141817" />
          </radialGradient>
        </defs>
        <circle cx="50" cy="50" r="50" fill={`url(#studio-${avatarId})`} />

        {/* Subtle rim glow */}
        <circle cx="50" cy="50" r="48" fill="none" stroke="rgba(255,255,255,0.1)" strokeWidth="1.5" />

        {avatarId === 'wolf' && (
          <>
            {/* Coat shoulders + emerald scarf */}
            <path d="M18 96 Q24 77 50 77 Q76 77 82 96Z" fill="#2c3340" />
            <path d="M36 78 Q50 85 64 78 L60 88 Q50 93 40 88Z" fill="#81b64c" />
            {/* Ears */}
            <polygon points="22,40 16,11 41,25" fill="#7d899d" />
            <polygon points="25,35 20,17 36,27" fill="#e2a8b6" opacity="0.58" />
            <polygon points="78,40 84,11 59,25" fill="#7d899d" />
            <polygon points="75,35 80,17 64,27" fill="#e2a8b6" opacity="0.58" />
            {/* Head */}
            <ellipse cx="50" cy="53" rx="28" ry="26" fill="#94a1b5" />
            <ellipse cx="50" cy="60" rx="16.5" ry="13.5" fill="#edf1f6" />
            {/* Scholarly glasses */}
            <circle cx="38" cy={eyeY} r="8.2" fill="rgba(255,255,255,0.08)" stroke="#1a1d24" strokeWidth="2.4" />
            <circle cx="62" cy={eyeY} r="8.2" fill="rgba(255,255,255,0.08)" stroke="#1a1d24" strokeWidth="2.4" />
            <line x1="46.2" y1={eyeY} x2="53.8" y2={eyeY} stroke="#1a1d24" strokeWidth="2.4" />
            {/* Eyes */}
            <circle cx="38" cy={eyeY} r={mood === 'shocked' ? 3.8 : 2.9} fill="#121418" />
            <circle cx="62" cy={eyeY} r={mood === 'shocked' ? 3.8 : 2.9} fill="#121418" />
            <circle cx="39.3" cy={eyeY - 1.1} r="1.1" fill="#ffffff" />
            <circle cx="63.3" cy={eyeY - 1.1} r="1.1" fill="#ffffff" />
            {/* Eyebrows */}
            <path d={`M32 ${34 + browTilt} Q38 31 44 ${35 - browTilt}`} fill="none" stroke="#4f5968" strokeWidth="2.2" strokeLinecap="round" />
            <path d={`M56 ${35 - browTilt} Q62 31 68 ${34 + browTilt}`} fill="none" stroke="#4f5968" strokeWidth="2.2" strokeLinecap="round" />
            <ellipse cx="50" cy="54" rx="4.6" ry="3.2" fill="#1a1d24" />
          </>
        )}

        {avatarId === 'gm' && (
          <>
            {/* Jacket + shirt + emerald bow tie */}
            <path d="M18 96 Q24 76 50 76 Q76 76 82 96Z" fill="#2a2d33" />
            <polygon points="40,78 50,94 60,78" fill="#f1f1ed" />
            <polygon points="41,80 50,84 41,88" fill="#81b64c" />
            <polygon points="59,80 50,84 59,88" fill="#81b64c" />
            {/* Hair + head */}
            <path d="M22 47 Q24 16 50 16 Q76 16 78 47 Q72 29 50 27 Q28 29 22 47Z" fill="#e2e2e0" />
            <ellipse cx="50" cy="54" rx="25" ry="26.5" fill="#ecc8a4" />
            <path d="M35 57 Q44 52.5 50 56 Q56 52.5 65 57 Q56 62 50 59 Q44 62 35 57Z" fill="#d5d5d2" />
            <circle cx="40" cy={eyeY} r={mood === 'shocked' ? 3.5 : 2.7} fill="#181a1d" />
            <circle cx="60" cy={eyeY} r={mood === 'shocked' ? 3.5 : 2.7} fill="#181a1d" />
            <circle cx="41.2" cy={eyeY - 1} r="1" fill="#ffffff" />
            <circle cx="61.2" cy={eyeY - 1} r="1" fill="#ffffff" />
            <path d={`M33 ${37 + browTilt} Q40 34 46 ${38 - browTilt}`} fill="none" stroke="#c8c8c5" strokeWidth="2.8" strokeLinecap="round" />
            <path d={`M54 ${38 - browTilt} Q60 34 67 ${37 + browTilt}`} fill="none" stroke="#c8c8c5" strokeWidth="2.8" strokeLinecap="round" />
          </>
        )}

        {avatarId === 'friendly' && (
          <>
            <path d="M20 96 Q28 79 50 79 Q72 79 80 96Z" fill="#2c4431" />
            <circle cx="50" cy="52" r="28" fill="#89be52" />
            <ellipse cx="40" cy="34" rx="12" ry="5.5" fill="#ffffff" opacity="0.22" />
            <circle cx="39" cy={eyeY} r={mood === 'shocked' ? 4.4 : 3.5} fill="#141812" />
            <circle cx="61" cy={eyeY} r={mood === 'shocked' ? 4.4 : 3.5} fill="#141812" />
            <circle cx="40.5" cy={eyeY - 1.2} r="1.4" fill="#ffffff" />
            <circle cx="62.5" cy={eyeY - 1.2} r="1.4" fill="#ffffff" />
            <circle cx="30" cy="56" r="4.5" fill="#ff9e9e" opacity="0.4" />
            <circle cx="70" cy="56" r="4.5" fill="#ff9e9e" opacity="0.4" />
          </>
        )}

        {avatarId === 'robot' && (
          <>
            <path d="M22 96 Q30 78 50 78 Q70 78 78 96Z" fill="#2b3d4a" />
            <line x1="50" y1="23" x2="50" y2="11" stroke="#8ad1f5" strokeWidth="3" strokeLinecap="round" />
            <circle cx="50" cy="10" r="4.2" fill={mood === 'shocked' ? '#ff6b6b' : '#8ec456'} />
            <rect x="21" y="25" width="58" height="50" rx="15" fill="#4f6c7f" stroke="#8ad1f5" strokeWidth="2" />
            <rect x="28" y="34" width="44" height="32" rx="9" fill="#101820" />
            <circle cx="40" cy={eyeY} r={mood === 'shocked' ? 5 : 4.2} fill={mood === 'shocked' ? '#ff6b6b' : '#8ec456'} />
            <circle cx="60" cy={eyeY} r={mood === 'shocked' ? 5 : 4.2} fill={mood === 'shocked' ? '#ff6b6b' : '#8ec456'} />
            <circle cx="41.4" cy={eyeY - 1.2} r="1.2" fill="#e8ffdc" />
            <circle cx="61.4" cy={eyeY - 1.2} r="1.2" fill="#e8ffdc" />
          </>
        )}

        <path
          d={mouthPath}
          fill={mood === 'shocked' ? '#1e2026' : 'none'}
          stroke={avatarId === 'robot' ? '#8ad1f5' : '#1a1d24'}
          strokeWidth="3"
          strokeLinecap="round"
        />

        {mood === 'thinking' && (
          <g fill="#5eb5f7">
            <circle cx="72" cy="24" r="3" />
            <circle cx="81" cy="17" r="4" />
          </g>
        )}
      </svg>
    </div>
  );
}
