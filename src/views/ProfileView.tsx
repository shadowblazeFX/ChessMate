import { useEffect, useState } from 'react';
import {
  ArrowRight,
  ExternalLink,
  Smartphone,
  Trash2,
  Volume2,
} from 'lucide-react';
import {
  BOARD_THEMES,
  COACH_AVATARS,
  COACH_PERSONAS,
  COACH_PERSONALITIES,
  PIECE_SETS,
  type BoardThemeId,
  type CoachAvatarId,
  type CoachPersonaId,
  type CoachPersonalityId,
  type NavTab,
  type PieceSetId,
  type PlaystyleDNA,
  type UserSettings,
} from '../types/chess';
import { getRankedEnglishVoices, speakCoachText } from '../services/voiceService';

interface ProfileViewProps {
  dna: PlaystyleDNA;
  settings: UserSettings;
  onUpdateSettings: (patch: Partial<UserSettings>) => void;
  onNavigate: (tab: NavTab) => void;
  onRerunOnboarding?: () => void;
  onResetAllData: () => void;
}

export function ProfileView({
  dna,
  settings,
  onUpdateSettings,
  onNavigate,
  onRerunOnboarding,
  onResetAllData,
}: ProfileViewProps) {
  const [voices, setVoices] = useState<SpeechSynthesisVoice[]>([]);
  const [confirmReset, setConfirmReset] = useState(false);

  useEffect(() => {
    const load = () => setVoices(getRankedEnglishVoices());
    load();
    if (typeof window !== 'undefined' && 'speechSynthesis' in window) {
      window.speechSynthesis.addEventListener?.('voiceschanged', load);
      return () => window.speechSynthesis.removeEventListener?.('voiceschanged', load);
    }
  }, []);

  const dimRows = [
    { label: 'Aggression & Initiative', value: dna.dimensions.aggression },
    { label: 'Tactical Sharpness', value: dna.dimensions.tacticalSharpness },
    { label: 'Opening Knowledge', value: dna.dimensions.openingKnowledge },
    { label: 'Endgame Focus', value: dna.dimensions.endgameFocus },
    { label: 'Blunder Control', value: dna.dimensions.blunderControl },
  ];

  return (
    <div className="max-w-[1040px] mx-auto px-4 sm:px-6 py-6 space-y-6">
      {/* Archetype Hero Summary */}
      <section className="rounded-lg bg-[#262421] border border-white/8 p-6 flex flex-col md:flex-row md:items-center justify-between gap-6">
        <div className="space-y-1.5 max-w-xl">
          <div className="text-xs text-[#8c8a87]">Your Playstyle DNA</div>
          <h1 className="text-2xl font-bold tracking-tight text-[#eae8e4]">{dna.archetype}</h1>
          <p className="text-sm text-[#cfcdc9] leading-relaxed">{dna.archetypeSummary}</p>
          <div className="pt-2 text-xs font-mono-tabular text-[#9b9995]">
            {dna.gamesAnalyzed} games analyzed · {dna.movesAnalyzed} moves tracked · Avg accuracy {dna.averageAccuracy > 0 ? `${dna.averageAccuracy}%` : '—'}
          </div>
        </div>

        <div className="shrink-0">
          <button
            type="button"
            onClick={() => onNavigate(dna.recommendedAction.tab)}
            className="inline-flex items-center gap-2 px-4 py-2.5 rounded-md bg-[#629924] hover:bg-[#71ab2c] text-white text-sm font-semibold transition-colors cursor-pointer whitespace-nowrap"
          >
            {dna.recommendedAction.label}
            <ArrowRight className="w-4 h-4" />
          </button>
          <p className="mt-2 text-xs text-[#8c8a87] max-w-[260px]">
            {dna.recommendedAction.reason}
          </p>
        </div>
      </section>

      <div className="grid grid-cols-1 md:grid-cols-2 gap-6">
        {/* Dimensions */}
        <section className="rounded-lg bg-[#262421] border border-white/8 p-5 space-y-4">
          <h2 className="text-sm font-semibold text-[#eae8e4]">Style Dimensions</h2>
          <div className="space-y-3.5">
            {dimRows.map((d) => (
              <div key={d.label} className="space-y-1">
                <div className="flex items-center justify-between text-xs">
                  <span className="text-[#d8d6d2]">{d.label}</span>
                  <span className="font-mono-tabular text-[#eae8e4]">{d.value}</span>
                </div>
                <div className="h-2 rounded-full bg-[#161618] overflow-hidden">
                  <div
                    className="h-full rounded-full bg-[#629924] transition-all duration-300"
                    style={{ width: `${d.value}%` }}
                  />
                </div>
              </div>
            ))}
          </div>
        </section>

        {/* Blind Spots */}
        <section className="rounded-lg bg-[#262421] border border-white/8 p-5 space-y-4">
          <h2 className="text-sm font-semibold text-[#eae8e4]">Recurring Blind Spots</h2>
          {dna.blindSpots.length === 0 ? (
            <p className="text-xs text-[#8c8a87] leading-relaxed">
              No mistake patterns recorded yet. Review a game or play against the coach bot to automatically uncover your biggest rating leaks.
            </p>
          ) : (
            <div className="space-y-3">
              {dna.blindSpots.map((b) => (
                <div key={b.motif} className="pb-3 border-b border-white/6 last:border-0 last:pb-0">
                  <div className="flex items-center justify-between text-xs">
                    <span className="font-medium text-[#eae8e4]">{b.motif}</span>
                    <span className="font-mono-tabular text-[#e6912c]">{b.count}x</span>
                  </div>
                  <p className="mt-1 text-xs text-[#9b9995]">{b.advice}</p>
                </div>
              ))}
            </div>
          )}
        </section>
      </div>

      {/* Coach Voice & Board Settings */}
      <div className="grid grid-cols-1 md:grid-cols-2 gap-6">
        <section className="rounded-lg bg-[#262421] border border-white/8 p-5 space-y-4">
          <div className="flex items-center justify-between">
            <h2 className="text-sm font-semibold text-[#eae8e4]">Voice Teacher (Zero API Key)</h2>
            <button
              type="button"
              onClick={() =>
                speakCoachText(
                  'Hello! I am your ChessMate coach. Let us find the strongest plan together.',
                  {
                    enabled: true,
                    persona: settings.coachPersona,
                    voiceName: settings.voiceName,
                    rateMultiplier: settings.speechRate,
                  },
                )
              }
              className="inline-flex items-center gap-1.5 px-2.5 py-1.5 rounded bg-white/8 hover:bg-white/14 text-xs text-white cursor-pointer"
            >
              <Volume2 className="w-3.5 h-3.5 text-[#629924]" />
              Test Voice
            </button>
          </div>

          <div className="space-y-2">
            <label className="text-xs text-[#9b9995]">Coach Persona</label>
            <div className="grid grid-cols-3 gap-1.5">
              {(Object.keys(COACH_PERSONAS) as CoachPersonaId[]).map((pid) => {
                const p = COACH_PERSONAS[pid];
                return (
                  <button
                    key={pid}
                    type="button"
                    onClick={() => onUpdateSettings({ coachPersona: pid })}
                    className={`px-2 py-2 rounded-md border text-xs transition-colors cursor-pointer ${
                      settings.coachPersona === pid
                        ? 'bg-[#629924]/18 border-[#629924]/60 text-white font-medium'
                        : 'bg-[#1a1a1f] border-white/8 text-[#bababa] hover:text-white'
                    }`}
                  >
                    {p.name}
                  </button>
                );
              })}
            </div>
          </div>

          <div className="space-y-2">
            <label className="text-xs text-[#9b9995]">Coach Avatar</label>
            <div className="grid grid-cols-4 gap-1.5">
              {(Object.keys(COACH_AVATARS) as CoachAvatarId[]).map((aid) => {
                const av = COACH_AVATARS[aid];
                return (
                  <button
                    key={aid}
                    type="button"
                    onClick={() => onUpdateSettings({ coachAvatar: aid })}
                    className={`px-2 py-2 rounded-md border text-[11px] transition-colors cursor-pointer ${
                      settings.coachAvatar === aid
                        ? 'bg-[#629924]/18 border-[#629924]/60 text-white font-medium'
                        : 'bg-[#1a1a1f] border-white/8 text-[#bababa] hover:text-white'
                    }`}
                  >
                    {av.badge} · {av.name.split(' ')[0]}
                  </button>
                );
              })}
            </div>
          </div>

          <div className="space-y-2">
            <label className="text-xs text-[#9b9995]">Coach Personality</label>
            <div className="grid grid-cols-3 gap-1.5">
              {(Object.keys(COACH_PERSONALITIES) as CoachPersonalityId[]).map((pid) => {
                const pers = COACH_PERSONALITIES[pid];
                return (
                  <button
                    key={pid}
                    type="button"
                    onClick={() => onUpdateSettings({ coachPersonality: pid })}
                    className={`px-2 py-2 rounded-md border text-xs transition-colors cursor-pointer ${
                      settings.coachPersonality === pid
                        ? 'bg-[#629924]/18 border-[#629924]/60 text-white font-medium'
                        : 'bg-[#1a1a1f] border-white/8 text-[#bababa] hover:text-white'
                    }`}
                  >
                    {pers.name}
                  </button>
                );
              })}
            </div>
          </div>

          <div className="space-y-1.5">
            <label className="text-xs text-[#9b9995]">System / Browser Voice</label>
            <select
              value={settings.voiceName}
              onChange={(e) => onUpdateSettings({ voiceName: e.target.value })}
              className="w-full px-3 py-2 rounded-md bg-[#161512] border border-white/10 text-xs text-white focus:outline-none focus:border-[#629924]"
            >
              <option value="">Auto (Best available English voice)</option>
              {voices.map((v) => (
                <option key={v.name} value={v.name}>
                  {v.name} ({v.lang})
                </option>
              ))}
            </select>
          </div>

          <div className="space-y-1.5">
            <div className="flex justify-between text-xs text-[#9b9995]">
              <span>Speech Speed</span>
              <span className="font-mono-tabular">{settings.speechRate.toFixed(2)}x</span>
            </div>
            <input
              type="range"
              min="0.8"
              max="1.25"
              step="0.05"
              value={settings.speechRate}
              onChange={(e) => onUpdateSettings({ speechRate: Number(e.target.value) })}
              className="w-full accent-[#629924]"
            />
          </div>

          <div className="space-y-2 pt-1 text-xs text-[#d8d6d2]">
            <label className="flex items-center justify-between cursor-pointer">
              <span>Auto-read coach feedback</span>
              <input
                type="checkbox"
                checked={settings.autoSpeak}
                onChange={(e) => onUpdateSettings({ autoSpeak: e.target.checked })}
                className="accent-[#629924] w-4 h-4"
              />
            </label>
            <label className="flex items-center justify-between cursor-pointer">
              <span>Sound effects</span>
              <input
                type="checkbox"
                checked={settings.soundEnabled}
                onChange={(e) => onUpdateSettings({ soundEnabled: e.target.checked })}
                className="accent-[#629924] w-4 h-4"
              />
            </label>
          </div>
        </section>

        {/* Board Themes (20+) & Piece Sets (10+) */}
        <section className="rounded-lg bg-[#262421] border border-white/8 p-5 space-y-4">
          <div className="flex items-center justify-between">
            <h2 className="text-sm font-semibold text-[#eae8e4]">Board Themes (20)</h2>
            {onRerunOnboarding && (
              <button
                type="button"
                onClick={onRerunOnboarding}
                className="text-[11px] text-[#629924] hover:underline cursor-pointer"
              >
                Edit Level & Goal
              </button>
            )}
          </div>
          <div className="grid grid-cols-2 sm:grid-cols-3 gap-2 max-h-[210px] overflow-y-auto chess-scroll pr-1">
            {(Object.keys(BOARD_THEMES) as BoardThemeId[]).map((tid) => {
              const t = BOARD_THEMES[tid];
              const active = settings.boardTheme === tid;
              return (
                <button
                  key={tid}
                  type="button"
                  onClick={() => onUpdateSettings({ boardTheme: tid })}
                  className={`flex items-center gap-2 p-2 rounded-md border text-left transition-colors cursor-pointer ${
                    active
                      ? 'bg-[#629924]/15 border-[#629924]/60 text-white'
                      : 'bg-[#1a1a1f] border-white/8 text-[#cfcdc9] hover:border-white/20'
                  }`}
                >
                  <div className="grid grid-cols-2 grid-rows-2 w-6 h-6 rounded overflow-hidden shrink-0">
                    <span style={{ backgroundColor: t.light }} />
                    <span style={{ backgroundColor: t.dark }} />
                    <span style={{ backgroundColor: t.dark }} />
                    <span style={{ backgroundColor: t.light }} />
                  </div>
                  <span className="text-[11px] font-medium truncate">{t.name}</span>
                </button>
              );
            })}
          </div>

          <div className="space-y-2 pt-2 border-t border-white/8">
            <label className="text-xs text-[#9b9995]">Piece Sets (10)</label>
            <div className="grid grid-cols-2 sm:grid-cols-5 gap-1.5">
              {(Object.keys(PIECE_SETS) as PieceSetId[]).map((pid) => {
                const ps = PIECE_SETS[pid];
                return (
                  <button
                    key={pid}
                    type="button"
                    onClick={() => onUpdateSettings({ pieceSet: pid })}
                    className={`px-2 py-1.5 rounded border text-[11px] cursor-pointer truncate ${
                      settings.pieceSet === pid
                        ? 'bg-[#629924]/18 border-[#629924]/60 text-white font-medium'
                        : 'bg-[#1a1a1f] border-white/8 text-[#bababa]'
                    }`}
                  >
                    {ps.name}
                  </button>
                );
              })}
            </div>
          </div>

          <div className="space-y-2 pt-2 text-xs text-[#d8d6d2]">
            <label className="flex items-center justify-between cursor-pointer">
              <span>Show evaluation bar</span>
              <input
                type="checkbox"
                checked={settings.showEvalBar}
                onChange={(e) => onUpdateSettings({ showEvalBar: e.target.checked })}
                className="accent-[#629924] w-4 h-4"
              />
            </label>
            <label className="flex items-center justify-between cursor-pointer">
              <span>Show coordinates (a–h, 1–8)</span>
              <input
                type="checkbox"
                checked={settings.showCoordinates}
                onChange={(e) => onUpdateSettings({ showCoordinates: e.target.checked })}
                className="accent-[#629924] w-4 h-4"
              />
            </label>
            <label className="flex items-center justify-between cursor-pointer">
              <span>Show threat arrows</span>
              <input
                type="checkbox"
                checked={settings.showThreatArrows}
                onChange={(e) => onUpdateSettings({ showThreatArrows: e.target.checked })}
                className="accent-[#629924] w-4 h-4"
              />
            </label>
          </div>
        </section>
      </div>

      {/* Android APK Release Workflow Info */}
      <section className="rounded-lg bg-[#262421] border border-white/8 p-5 flex flex-col sm:flex-row sm:items-center justify-between gap-4">
        <div className="space-y-1">
          <div className="inline-flex items-center gap-2 text-sm font-semibold text-[#eae8e4]">
            <Smartphone className="w-4 h-4 text-[#629924]" />
            Android APK Release Workflow
          </div>
          <p className="text-xs text-[#bababa] max-w-2xl leading-relaxed">
            ChessMate ships with a zero-API-key Capacitor + GitHub Actions workflow (<span className="font-mono-tabular text-[#eae8e4]">.github/workflows/build-apk.yml</span>). Every push to <span className="font-mono-tabular">main</span> builds a downloadable APK artifact; pushing a tag like <span className="font-mono-tabular">v1.0.0</span> automatically publishes a GitHub Release with the APK attached.
          </p>
        </div>

        <a
          href="https://github.com/shadowblazeFX/ChessMate/actions"
          target="_blank"
          rel="noreferrer"
          className="inline-flex items-center justify-center gap-1.5 px-4 py-2 rounded-md bg-white/10 hover:bg-white/16 text-xs font-medium text-white shrink-0 whitespace-nowrap"
        >
          Open GitHub Actions
          <ExternalLink className="w-3.5 h-3.5" />
        </a>
      </section>

      {/* Local Data Reset & Legal */}
      <section className="flex flex-wrap items-center justify-between gap-3 pt-2 border-t border-white/8">
        <div className="flex items-center gap-4 text-xs text-[#7a7875]">
          <span>Connected to Firebase project chessmate-d6d99 · Offline-first.</span>
          <button
            type="button"
            onClick={() => onNavigate('legal')}
            className="text-[#629924] hover:underline cursor-pointer whitespace-nowrap"
          >
            Privacy, Terms & Delete Account
          </button>
        </div>
        {!confirmReset ? (
          <button
            type="button"
            onClick={() => setConfirmReset(true)}
            className="inline-flex items-center gap-1.5 text-xs text-[#9b9995] hover:text-red-400 cursor-pointer shrink-0 ml-4"
          >
            <Trash2 className="w-3.5 h-3.5" />
            Reset local data
          </button>
        ) : (
          <div className="flex items-center gap-2 shrink-0 ml-4">
            <button
              type="button"
              onClick={() => {
                onResetAllData();
                setConfirmReset(false);
              }}
              className="px-3 py-1.5 rounded bg-red-500/80 hover:bg-red-500 text-white text-xs font-medium cursor-pointer"
            >
              Confirm Reset
            </button>
            <button
              type="button"
              onClick={() => setConfirmReset(false)}
              className="px-3 py-1.5 rounded bg-white/8 text-[#cfcdc9] text-xs cursor-pointer"
            >
              Cancel
            </button>
          </div>
        )}
      </section>
    </div>
  );
}
