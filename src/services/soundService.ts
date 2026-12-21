// Zero-asset synthesized wooden chess sound effects via Web Audio API

let audioCtx: AudioContext | null = null;

function getCtx(): AudioContext | null {
  if (typeof window === 'undefined') return null;
  if (!audioCtx) {
    const AudioContextClass = window.AudioContext || (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
    if (!AudioContextClass) return null;
    audioCtx = new AudioContextClass();
  }
  if (audioCtx.state === 'suspended') {
    audioCtx.resume().catch(() => {});
  }
  return audioCtx;
}

function playTone(freq: number, endFreq: number, duration: number, gainPeak: number, type: OscillatorType = 'triangle') {
  const ctx = getCtx();
  if (!ctx) return;
  const now = ctx.currentTime;
  const osc = ctx.createOscillator();
  const gain = ctx.createGain();
  osc.type = type;
  osc.frequency.setValueAtTime(freq, now);
  osc.frequency.exponentialRampToValueAtTime(Math.max(40, endFreq), now + duration);

  gain.gain.setValueAtTime(0.001, now);
  gain.gain.exponentialRampToValueAtTime(gainPeak, now + 0.008);
  gain.gain.exponentialRampToValueAtTime(0.001, now + duration);

  osc.connect(gain);
  gain.connect(ctx.destination);
  osc.start(now);
  osc.stop(now + duration + 0.01);
}

export type ChessSoundType = 'move' | 'capture' | 'check' | 'castle' | 'promote' | 'end' | 'error' | 'success';

export function playChessSound(type: ChessSoundType, enabled: boolean): void {
  if (!enabled) return;
  try {
    switch (type) {
      case 'move':
        playTone(230, 120, 0.065, 0.14, 'triangle');
        break;
      case 'capture':
        playTone(190, 75, 0.095, 0.22, 'sawtooth');
        playTone(340, 140, 0.06, 0.1, 'triangle');
        break;
      case 'check':
        playTone(520, 390, 0.14, 0.14, 'sine');
        break;
      case 'castle':
        playTone(220, 110, 0.06, 0.14, 'triangle');
        window.setTimeout(() => playTone(260, 130, 0.06, 0.12, 'triangle'), 95);
        break;
      case 'promote':
        playTone(440, 660, 0.16, 0.14, 'sine');
        break;
      case 'success':
        playTone(440, 440, 0.1, 0.11, 'sine');
        window.setTimeout(() => playTone(554, 554, 0.12, 0.11, 'sine'), 85);
        window.setTimeout(() => playTone(659, 659, 0.18, 0.12, 'sine'), 175);
        break;
      case 'error':
        playTone(190, 140, 0.16, 0.13, 'sawtooth');
        break;
      case 'end':
        playTone(392, 392, 0.15, 0.11, 'sine');
        window.setTimeout(() => playTone(523, 523, 0.28, 0.12, 'sine'), 140);
        break;
    }
  } catch {
    // ignore audio restrictions
  }
}
