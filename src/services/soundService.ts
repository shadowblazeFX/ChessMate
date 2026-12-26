// Zero-asset warm wooden chess sound effects via Web Audio API (no harsh buzzes)

let audioCtx: AudioContext | null = null;

function getCtx(): AudioContext | null {
  if (typeof window === 'undefined') return null;
  if (!audioCtx) {
    const AudioContextClass =
      window.AudioContext ||
      (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
    if (!AudioContextClass) return null;
    audioCtx = new AudioContextClass();
  }
  if (audioCtx.state === 'suspended') {
    audioCtx.resume().catch(() => {});
  }
  return audioCtx;
}

function playSoftWood(freq: number, endFreq: number, duration: number, gainPeak: number) {
  const ctx = getCtx();
  if (!ctx) return;
  const now = ctx.currentTime;
  const osc = ctx.createOscillator();
  const filter = ctx.createBiquadFilter();
  const gain = ctx.createGain();

  osc.type = 'sine';
  osc.frequency.setValueAtTime(freq, now);
  osc.frequency.exponentialRampToValueAtTime(Math.max(45, endFreq), now + duration);

  filter.type = 'lowpass';
  filter.frequency.setValueAtTime(920, now);

  gain.gain.setValueAtTime(0.001, now);
  gain.gain.exponentialRampToValueAtTime(gainPeak, now + 0.006);
  gain.gain.exponentialRampToValueAtTime(0.001, now + duration);

  osc.connect(filter);
  filter.connect(gain);
  gain.connect(ctx.destination);
  osc.start(now);
  osc.stop(now + duration + 0.015);
}

function playChime(freq: number, duration: number, gainPeak: number) {
  const ctx = getCtx();
  if (!ctx) return;
  const now = ctx.currentTime;
  const osc = ctx.createOscillator();
  const gain = ctx.createGain();
  osc.type = 'triangle';
  osc.frequency.setValueAtTime(freq, now);

  gain.gain.setValueAtTime(0.001, now);
  gain.gain.exponentialRampToValueAtTime(gainPeak, now + 0.012);
  gain.gain.exponentialRampToValueAtTime(0.001, now + duration);

  osc.connect(gain);
  gain.connect(ctx.destination);
  osc.start(now);
  osc.stop(now + duration + 0.015);
}

export type ChessSoundType =
  | 'move'
  | 'capture'
  | 'check'
  | 'castle'
  | 'promote'
  | 'end'
  | 'error'
  | 'success';

export function playChessSound(type: ChessSoundType, enabled: boolean): void {
  if (!enabled) return;
  try {
    switch (type) {
      case 'move':
        playSoftWood(185, 88, 0.055, 0.16);
        break;
      case 'capture':
        playSoftWood(145, 62, 0.08, 0.24);
        window.setTimeout(() => playSoftWood(260, 110, 0.045, 0.09), 18);
        break;
      case 'check':
        playSoftWood(240, 120, 0.07, 0.15);
        playChime(523.25, 0.16, 0.07);
        break;
      case 'castle':
        playSoftWood(175, 85, 0.05, 0.14);
        window.setTimeout(() => playSoftWood(210, 98, 0.055, 0.14), 85);
        break;
      case 'promote':
        playChime(440, 0.12, 0.09);
        window.setTimeout(() => playChime(659.25, 0.2, 0.1), 90);
        break;
      case 'success':
        // Warm Dr. Wolf / Chess.com-style positive triad
        playChime(523.25, 0.12, 0.08);
        window.setTimeout(() => playChime(659.25, 0.14, 0.085), 85);
        window.setTimeout(() => playChime(783.99, 0.22, 0.09), 170);
        break;
      case 'error':
        // Soft low wooden warning thud (never harsh buzz)
        playSoftWood(165, 92, 0.14, 0.16);
        break;
      case 'end':
        playChime(392, 0.16, 0.085);
        window.setTimeout(() => playChime(523.25, 0.28, 0.095), 140);
        break;
    }
  } catch {
    // ignore Web Audio restrictions
  }
}
