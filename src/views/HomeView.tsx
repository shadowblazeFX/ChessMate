import { useRef, useState } from 'react';
import { Chess } from 'chess.js';
import {
  ArrowRight,
  BookOpen,
  ClipboardCheck,
  GraduationCap,
  Microscope,
  Play,
  RotateCcw,
  Search,
  Swords,
  Target,
  Users,
  Volume2,
  VolumeX,
} from 'lucide-react';
import {
  COACH_AVATARS,
  COACH_PERSONALITIES,
  type BoardArrow,
  type NavTab,
  type SavedGame,
  type UserSettings,
} from '../types/chess';
import { evaluatePosition } from '../engine/chessEngine';
import { fetchChessComUserGames, fetchLichessUserGames } from '../services/lichessService';
import { SAMPLE_REVIEW_GAMES } from '../data/openings';
import { speakCoachText } from '../services/voiceService';
import { playChessSound } from '../services/soundService';
import { ChessBoard } from '../components/ChessBoard';
import { CoachAvatar, type CoachMood } from '../components/CoachAvatar';

interface HomeViewProps {
  settings: UserSettings;
  gamesCount: number;
  completedLessonsCount: number;
  onStartPlay: (mode: 'play' | 'train') => void;
  onNavigate: (tab: NavTab) => void;
  onOpenReviewGame: (game: SavedGame) => void;
  onUpdateSettings: (patch: Partial<UserSettings>) => void;
}

const STUDIO_MODES: Array<{
  id: string;
  label: string;
  sub: string;
  icon: typeof Play;
  action: NavTab | 'train' | 'play';
  accent: string;
}> = [
  { id: 'review', label: 'Unlimited Game Review', sub: 'Accuracy, phase scores & Retry Mistakes', icon: ClipboardCheck, action: 'review', accent: '#22c55e' },
  { id: 'train', label: 'Train With Coach', sub: 'Pauses before blunders with voice tips', icon: Target, action: 'train', accent: '#38bdf8' },
  { id: 'play', label: 'Play vs Adaptive Bot', sub: 'Offline bots 650–2050 with clocks', icon: Swords, action: 'play', accent: '#f59e0b' },
  { id: 'lessons', label: 'Lessons & Puzzle Rush', sub: '18 interactive lessons + Daily Puzzle', icon: GraduationCap, action: 'lessons', accent: '#a78bfa' },
];

export function HomeView({
  settings,
  gamesCount,
  completedLessonsCount,
  onStartPlay,
  onNavigate,
  onOpenReviewGame,
  onUpdateSettings,
}: HomeViewProps) {
  const [platform, setPlatform] = useState<'lichess' | 'chesscom'>('chesscom');
  const [username, setUsername] = useState(settings.lichessUsername || '');
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');
  const [fetchedGames, setFetchedGames] = useState<SavedGame[]>([]);

  const previewRef = useRef(new Chess());
  const [previewFen, setPreviewFen] = useState(previewRef.current.fen());
  const [previewLast, setPreviewLast] = useState<{ from: string; to: string } | null>(null);
  const [previewEval, setPreviewEval] = useState(18);
  const [mood, setMood] = useState<CoachMood>('idle');
  const [speech, setSpeech] = useState(
    'Move a piece here to see live coaching — or type any Chess.com or Lichess username above to review real games instantly.',
  );

  const avatar = COACH_AVATARS[settings.coachAvatar];
  const personality = COACH_PERSONALITIES[settings.coachPersonality];
  const previewArrows: BoardArrow[] = previewLast ? [] : [{ from: 'e2', to: 'e4', color: '#22c55e' }];

  const handleLoadGames = async () => {
    setError('');
    const trimmed = username.trim();
    if (!trimmed) {
      setError(`Enter a ${platform === 'chesscom' ? 'Chess.com' : 'Lichess'} username to load games.`);
      return;
    }
    setLoading(true);
    if (platform === 'lichess') onUpdateSettings({ lichessUsername: trimmed });
    try {
      const list =
        platform === 'chesscom'
          ? await fetchChessComUserGames(trimmed, 8)
          : await fetchLichessUserGames(trimmed, 8);
      setFetchedGames(list);
      if (list.length === 0) {
        setError(`No public standard games found for "${trimmed}".`);
      }
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Unable to fetch games right now.');
    } finally {
      setLoading(false);
    }
  };

  const handleSampleGame = (index = 1) => {
    const sample = SAMPLE_REVIEW_GAMES[index] ?? SAMPLE_REVIEW_GAMES[0];
    const tmp = new Chess();
    try {
      tmp.loadPgn(sample.pgn);
    } catch {
      // fallback to defaults
    }
    const headers = tmp.getHeaders();
    onOpenReviewGame({
      id: `sample-${index}-${Date.now()}`,
      date: headers.Date || 'Classic',
      whiteName: headers.White || 'White',
      blackName: headers.Black || 'Black',
      playerColor: sample.playerColor,
      result: (headers.Result === '1-0' || headers.Result === '0-1' || headers.Result === '1/2-1/2') ? headers.Result : '1-0',
      pgn: sample.pgn,
      openingName: headers.Opening || sample.title,
      movesCount: tmp.history().length || 34,
      source: 'pgn',
    });
  };

  const handlePreviewMove = ({ from, to, promotion }: { from: string; to: string; promotion?: string }) => {
    const c = previewRef.current;
    try {
      const m = c.move({ from, to, promotion: promotion || 'q' });
      playChessSound(m.captured ? 'capture' : 'move', settings.soundEnabled);
      setPreviewFen(c.fen());
      setPreviewLast({ from: m.from, to: m.to });
      setPreviewEval(evaluatePosition(c));
      setMood('happy');
      const reply =
        m.san === 'e4'
          ? '1. e4 claims central space and frees your queen and light-squared bishop immediately.'
          : m.san === 'd4'
          ? '1. d4 controls the center right away with queen protection already behind the pawn.'
          : m.san === 'Nf3' || m.san === 'c4'
          ? `1. ${m.san} stays flexible and fights for d5 without committing your pawn structure early.`
          : `${m.san} played. Open Train With Coach to keep playing with instant mistake warnings and plain-word advice.`;
      setSpeech(reply);
      if (settings.voiceEnabled && settings.autoSpeak) {
        speakCoachText(reply, {
          enabled: true,
          persona: settings.coachPersona,
          voiceName: settings.voiceName,
          rateMultiplier: settings.speechRate,
        });
      }
      return true;
    } catch {
      return false;
    }
  };

  const resetPreview = () => {
    previewRef.current = new Chess();
    setPreviewFen(previewRef.current.fen());
    setPreviewLast(null);
    setPreviewEval(18);
    setMood('idle');
  };

  const handleAction = (target: NavTab | 'train' | 'play') => {
    if (target === 'play' || target === 'train') onStartPlay(target);
    else onNavigate(target);
  };

  return (
    <div className="max-w-[1160px] mx-auto px-4 sm:px-6 py-8 sm:py-10 space-y-10 fade-up">
      {/* Zero-Account Instant Game Review Hero (Lumichess / Audit Chess style) */}
      <section className="max-w-3xl mx-auto text-center space-y-5">
        <div className="space-y-2.5">
          <h1 className="text-3xl sm:text-4xl font-bold tracking-tight text-[#f3f4f6] text-balance">
            Free Chess Review &amp; Coach. No Account Needed.
          </h1>
          <p className="text-sm sm:text-base text-[#98a2b3] max-w-2xl mx-auto leading-relaxed">
            Paste any Chess.com or Lichess username to unlock unlimited game reviews, plain-word explanations, and interactive Retry Mistakes drills — 100% free in your browser.
          </p>
        </div>

        {/* Instant Username Import Bar */}
        <div className="studio-card rounded-xl p-2 sm:p-2.5 flex flex-col sm:flex-row items-stretch sm:items-center gap-2 max-w-2xl mx-auto">
          <div className="flex items-center p-1 bg-[#0b0e12] rounded-lg shrink-0">
            <button
              type="button"
              onClick={() => setPlatform('chesscom')}
              className={`px-3 py-1.5 rounded-md text-xs font-medium transition-colors cursor-pointer whitespace-nowrap ${
                platform === 'chesscom' ? 'bg-[#1e2430] text-white' : 'text-[#7f8b9c] hover:text-white'
              }`}
            >
              Chess.com
            </button>
            <button
              type="button"
              onClick={() => setPlatform('lichess')}
              className={`px-3 py-1.5 rounded-md text-xs font-medium transition-colors cursor-pointer whitespace-nowrap ${
                platform === 'lichess' ? 'bg-[#1e2430] text-white' : 'text-[#7f8b9c] hover:text-white'
              }`}
            >
              Lichess
            </button>
          </div>

          <div className="relative flex-1 min-w-0">
            <Search className="w-4 h-4 text-[#7f8b9c] absolute left-3 top-1/2 -translate-y-1/2 pointer-events-none" />
            <input
              type="text"
              value={username}
              onChange={(e) => setUsername(e.target.value)}
              onKeyDown={(e) => e.key === 'Enter' && handleLoadGames()}
              placeholder={platform === 'chesscom' ? 'e.g. MagnusCarlsen or hikaru' : 'e.g. DrNykterstein'}
              className="w-full pl-9 pr-3 py-2 rounded-lg bg-[#0b0e12] border border-transparent focus:border-[#22c55e]/60 text-sm text-white placeholder:text-[#667085] focus:outline-none"
            />
          </div>

          <button
            type="button"
            onClick={handleLoadGames}
            disabled={loading}
            className="btn-studio-primary px-5 py-2 rounded-lg text-sm font-semibold whitespace-nowrap shrink-0 cursor-pointer disabled:opacity-60"
          >
            {loading ? 'Loading…' : 'Review Games'}
          </button>
        </div>

        <div className="flex flex-wrap items-center justify-center gap-x-5 gap-y-2 text-xs text-[#98a2b3]">
          <button
            type="button"
            onClick={() => handleSampleGame(1)}
            className="text-[#22c55e] hover:underline cursor-pointer"
          >
            Try Opera Game review →
          </button>
          <span aria-hidden="true">·</span>
          <button
            type="button"
            onClick={() => onNavigate('review')}
            className="hover:text-white cursor-pointer"
          >
            Paste a PGN
          </button>
          <span aria-hidden="true">·</span>
          <button
            type="button"
            onClick={() => onStartPlay('train')}
            className="hover:text-white cursor-pointer"
          >
            Play coached game
          </button>
        </div>

        {error && <p className="text-xs text-[#ef4444]">{error}</p>}

        {/* Instant Loaded Games List */}
        {fetchedGames.length > 0 && (
          <div className="studio-card rounded-xl p-3 text-left max-w-2xl mx-auto space-y-1.5">
            <div className="flex items-center justify-between px-2 py-1 text-xs text-[#98a2b3]">
              <span>Select any game to review free</span>
              <span className="font-mono-tabular">{fetchedGames.length} loaded</span>
            </div>
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-1.5 max-h-[220px] overflow-y-auto chess-scroll">
              {fetchedGames.map((g) => (
                <button
                  key={g.id}
                  type="button"
                  onClick={() => onOpenReviewGame(g)}
                  className="p-2.5 rounded-lg bg-[#0b0e12] hover:bg-[#1e2430] border border-white/6 hover:border-[#22c55e]/50 text-left transition-colors cursor-pointer"
                >
                  <div className="flex items-center justify-between gap-2 text-xs font-medium text-[#f3f4f6]">
                    <span className="truncate">{g.whiteName} vs {g.blackName}</span>
                    <span className="font-mono-tabular text-[#98a2b3] shrink-0">{g.result}</span>
                  </div>
                  <div className="mt-0.5 text-[11px] text-[#7f8b9c] truncate">
                    {g.openingName} · {g.date}
                  </div>
                </button>
              ))}
            </div>
          </div>
        )}
      </section>

      {/* Main 2-Column Workspace: Interactive Board + Core Modes */}
      <section className="grid grid-cols-1 lg:grid-cols-[minmax(0,440px)_minmax(0,1fr)] gap-8 items-start">
        {/* Left: Live Interactive Chessground Board + Plain-Word Coach */}
        <div className="w-full max-w-[440px] mx-auto lg:mx-0 space-y-3">
          <div className="flex items-center justify-between text-xs px-0.5">
            <span className="font-medium text-[#cbd5e1]">Try live coaching right here</span>
            {previewLast && (
              <button
                type="button"
                onClick={resetPreview}
                className="inline-flex items-center gap-1 text-[#38bdf8] hover:underline cursor-pointer"
              >
                <RotateCcw className="w-3 h-3" />
                Reset
              </button>
            )}
          </div>

          <ChessBoard
            fen={previewFen}
            themeId={settings.boardTheme}
            pieceSetId={settings.pieceSet}
            interactive
            allowedColor="both"
            lastMove={previewLast}
            arrows={previewArrows}
            showCoordinates={settings.showCoordinates}
            showEvalBar={settings.showEvalBar}
            evalCp={previewEval}
            onMove={handlePreviewMove}
          />

          <div className="studio-card rounded-lg p-3.5 flex items-start gap-3">
            <CoachAvatar avatarId={settings.coachAvatar} mood={mood} size={44} />
            <div className="flex-1 min-w-0">
              <div className="flex items-center justify-between gap-2">
                <span className="text-xs font-semibold text-[#f3f4f6]">
                  {avatar.name}
                  <span className="font-normal text-[#7f8b9c]"> · {personality.name}</span>
                </span>
                <div className="flex items-center gap-1">
                  <button
                    type="button"
                    onClick={() =>
                      speakCoachText(speech, {
                        enabled: true,
                        persona: settings.coachPersona,
                        voiceName: settings.voiceName,
                        rateMultiplier: settings.speechRate,
                      })
                    }
                    className="p-1 rounded text-[#98a2b3] hover:text-white cursor-pointer"
                    aria-label="Hear coach explanation"
                  >
                    <Volume2 className="w-3.5 h-3.5" />
                  </button>
                  <button
                    type="button"
                    onClick={() => onUpdateSettings({ voiceEnabled: !settings.voiceEnabled })}
                    className="p-1 rounded text-[#98a2b3] hover:text-white cursor-pointer"
                    aria-label="Toggle voice coach"
                  >
                    {settings.voiceEnabled ? (
                      <Volume2 className="w-3.5 h-3.5 text-[#22c55e]" />
                    ) : (
                      <VolumeX className="w-3.5 h-3.5 text-[#7f8b9c]" />
                    )}
                  </button>
                </div>
              </div>
              <p className="mt-1 text-[13px] leading-snug text-[#cbd5e1]">{speech}</p>
            </div>
          </div>
        </div>

        {/* Right: Clean 2x2 Core Modes + Tools Strip */}
        <div className="space-y-5">
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-3.5">
            {STUDIO_MODES.map((m) => {
              const Icon = m.icon;
              return (
                <button
                  key={m.id}
                  type="button"
                  onClick={() => handleAction(m.action)}
                  className="group studio-card rounded-xl p-5 text-left hover:bg-[#1e2430] hover:border-white/16 transition-colors cursor-pointer flex flex-col justify-between gap-4"
                >
                  <div className="flex items-center justify-between">
                    <div
                      className="w-10 h-10 rounded-lg flex items-center justify-center"
                      style={{ backgroundColor: `${m.accent}1a`, color: m.accent }}
                    >
                      <Icon className="w-5 h-5" />
                    </div>
                    <ArrowRight className="w-4 h-4 text-[#667085] group-hover:text-white group-hover:translate-x-0.5 transition-all" />
                  </div>
                  <div>
                    <div className="text-[15px] font-semibold text-[#f3f4f6]">{m.label}</div>
                    <div className="mt-1 text-xs text-[#98a2b3] leading-relaxed">{m.sub}</div>
                  </div>
                </button>
              );
            })}
          </div>

          {/* Compact Secondary Tools Row */}
          <div className="studio-card rounded-xl p-4 grid grid-cols-2 sm:grid-cols-4 gap-2">
            <button
              type="button"
              onClick={() => onNavigate('online')}
              className="flex items-center justify-center gap-2 py-2.5 px-3 rounded-lg bg-[#0b0e12] hover:bg-[#1e2430] text-xs font-medium text-[#e5e7eb] cursor-pointer"
            >
              <Users className="w-3.5 h-3.5 text-[#38bdf8]" />
              Online Play
            </button>
            <button
              type="button"
              onClick={() => onNavigate('openings')}
              className="flex items-center justify-center gap-2 py-2.5 px-3 rounded-lg bg-[#0b0e12] hover:bg-[#1e2430] text-xs font-medium text-[#e5e7eb] cursor-pointer"
            >
              <BookOpen className="w-3.5 h-3.5 text-[#f59e0b]" />
              Openings
            </button>
            <button
              type="button"
              onClick={() => onNavigate('analysis')}
              className="flex items-center justify-center gap-2 py-2.5 px-3 rounded-lg bg-[#0b0e12] hover:bg-[#1e2430] text-xs font-medium text-[#e5e7eb] cursor-pointer"
            >
              <Microscope className="w-3.5 h-3.5 text-[#a78bfa]" />
              Analysis
            </button>
            <button
              type="button"
              onClick={() => onNavigate('dna')}
              className="flex items-center justify-center gap-2 py-2.5 px-3 rounded-lg bg-[#0b0e12] hover:bg-[#1e2430] text-xs font-medium text-[#e5e7eb] cursor-pointer"
            >
              <Play className="w-3.5 h-3.5 text-[#22c55e]" />
              6-Axis Profile
            </button>
          </div>

          <div className="flex flex-wrap items-center justify-between gap-2 px-1 text-xs text-[#7f8b9c] font-mono-tabular">
            <span>{gamesCount} reviewed/saved locally · {completedLessonsCount}/18 lessons</span>
            <span>No login needed · Powered by Lichess Chessground</span>
          </div>
        </div>
      </section>
    </div>
  );
}
