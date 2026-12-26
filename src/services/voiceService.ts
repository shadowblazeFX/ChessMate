import type { CoachPersonaId } from '../types/chess';
import { COACH_PERSONAS } from '../types/chess';

const VOICE_PREFERENCE_KEYWORDS = [
  'natural',
  'neural',
  'enhanced',
  'premium',
  'samantha',
  'daniel',
  'oliver',
  'karen',
  'moira',
  'arthur',
  'serena',
  'ava',
  'allison',
  'tom',
];

const BLOCKED_AUTO_KEYWORDS = [
  'google us english',
  'google uk english',
  'espeak',
  'festival',
];

function scoreVoice(v: SpeechSynthesisVoice): number {
  const name = v.name.toLowerCase();
  const lang = v.lang.toLowerCase();
  let score = 0;
  if (lang.startsWith('en-gb')) score += 40;
  else if (lang.startsWith('en-us')) score += 35;
  else if (lang.startsWith('en')) score += 20;
  else score -= 50;

  if (BLOCKED_AUTO_KEYWORDS.some((kw) => name.includes(kw))) {
    score -= 120;
  }

  VOICE_PREFERENCE_KEYWORDS.forEach((kw, idx) => {
    if (name.includes(kw)) {
      score += 50 - idx;
    }
  });
  return score;
}

export function isSpeechSupported(): boolean {
  return typeof window !== 'undefined' && 'speechSynthesis' in window;
}

export function getRankedEnglishVoices(): SpeechSynthesisVoice[] {
  if (!isSpeechSupported()) return [];
  const all = window.speechSynthesis.getVoices();
  const english = all.filter((v) => v.lang.toLowerCase().startsWith('en'));
  const list = english.length > 0 ? english : all;
  return [...list].sort((a, b) => scoreVoice(b) - scoreVoice(a));
}

export function stopSpeaking(): void {
  if (!isSpeechSupported()) return;
  try {
    window.speechSynthesis.cancel();
  } catch {
    // ignore WebView edge cases
  }
}

function cleanChessTextForSpeech(text: string): string {
  // Make algebraic chess moves sound natural when spoken aloud
  return text
    .replace(/\bO-O-O\b/g, 'castles queenside')
    .replace(/\bO-O\b/g, 'castles kingside')
    .replace(/·/g, '. ')
    .replace(/#/g, ' checkmate')
    .replace(/\+/g, ' check');
}

export function speakCoachText(
  text: string,
  options: {
    enabled: boolean;
    persona: CoachPersonaId;
    voiceName?: string;
    rateMultiplier?: number;
  },
): void {
  if (!options.enabled || !isSpeechSupported() || !text.trim()) return;
  try {
    window.speechSynthesis.cancel();
    const utterance = new SpeechSynthesisUtterance(cleanChessTextForSpeech(text));
    const persona = COACH_PERSONAS[options.persona];
    const voices = getRankedEnglishVoices();
    const selected = options.voiceName
      ? voices.find((v) => v.name === options.voiceName) ?? voices[0]
      : voices[0];

    if (selected) utterance.voice = selected;
    utterance.rate = Math.max(0.75, Math.min(1.4, persona.rate * (options.rateMultiplier ?? 1)));
    utterance.pitch = persona.pitch;
    utterance.volume = 1;
    window.speechSynthesis.speak(utterance);
  } catch {
    // gracefully ignore blocked autoplay
  }
}
