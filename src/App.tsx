import { useEffect, useMemo, useState } from 'react';
import type { User } from 'firebase/auth';
import {
  BookOpen,
  Dna,
  GraduationCap,
  Home,
  Microscope,
  Swords,
  Users,
} from 'lucide-react';
import type {
  NavTab,
  OnboardingProfile,
  OpeningLine,
  OpeningProgress,
  PuzzleStats,
  SavedGame,
  UserSettings,
} from './types/chess';
import { DEFAULT_SETTINGS } from './types/chess';
import {
  clearAllData,
  computePlaystyleDNA,
  deleteCustomOpening,
  loadCompletedLessons,
  loadCustomOpenings,
  loadGames,
  loadOnboarding,
  loadOpeningProgress,
  loadPuzzleStats,
  loadSettings,
  markLessonCompleted,
  recordOpeningRun,
  saveCustomOpening,
  saveOnboarding,
  savePuzzleStats,
  saveSettings,
  upsertGame,
} from './services/storageService';
import { testFirestoreConnection } from './lib/firebase';
import {
  ensureUserDocs,
  saveGameToCloud,
  subscribeAuth,
  syncPuzzleProgressToCloud,
} from './services/firebaseService';
import { ErrorBoundary } from './components/ErrorBoundary';
import { OnboardingModal } from './components/OnboardingModal';
import { HomeView } from './views/HomeView';
import { PlayView } from './views/PlayView';
import { OnlineView } from './views/OnlineView';
import { LessonsView } from './views/LessonsView';
import { ReviewView } from './views/ReviewView';
import { OpeningsView } from './views/OpeningsView';
import { AnalysisView } from './views/AnalysisView';
import { ProfileView } from './views/ProfileView';
import { LegalView } from './views/LegalView';

const DESKTOP_NAV: Array<{ id: NavTab; label: string }> = [
  { id: 'home', label: 'Home' },
  { id: 'play', label: 'Play' },
  { id: 'online', label: 'Online' },
  { id: 'lessons', label: 'Lessons' },
  { id: 'review', label: 'Review' },
  { id: 'openings', label: 'Openings' },
  { id: 'analysis', label: 'Analysis' },
  { id: 'dna', label: 'Style DNA' },
];

const MOBILE_NAV: Array<{ id: NavTab; label: string; icon: typeof Swords }> = [
  { id: 'home', label: 'Home', icon: Home },
  { id: 'play', label: 'Play', icon: Swords },
  { id: 'online', label: 'Online', icon: Users },
  { id: 'lessons', label: 'Lessons', icon: GraduationCap },
  { id: 'dna', label: 'More', icon: Dna },
];

function ChessMateShell() {
  const [activeTab, setActiveTab] = useState<NavTab>('home');
  const [startInTrainMode, setStartInTrainMode] = useState(false);
  const [settings, setSettings] = useState<UserSettings>(() => loadSettings());
  const [savedGames, setSavedGames] = useState<SavedGame[]>(() => loadGames());
  const [customOpenings, setCustomOpenings] = useState<OpeningLine[]>(() => loadCustomOpenings());
  const [openingProgress, setOpeningProgress] = useState<Record<string, OpeningProgress>>(() =>
    loadOpeningProgress(),
  );
  const [puzzleStats, setPuzzleStats] = useState<PuzzleStats>(() => loadPuzzleStats());
  const [completedLessons, setCompletedLessons] = useState<string[]>(() => loadCompletedLessons());
  const [onboarding, setOnboarding] = useState<OnboardingProfile | null>(() => loadOnboarding());
  const [showOnboarding, setShowOnboarding] = useState<boolean>(() => !loadOnboarding()?.completed);
  const [pendingReviewGame, setPendingReviewGame] = useState<SavedGame | null>(null);
  const [newGameSignal, setNewGameSignal] = useState(0);
  const [user, setUser] = useState<User | null>(null);

  useEffect(() => {
    saveSettings(settings);
  }, [settings]);

  useEffect(() => {
    testFirestoreConnection().catch(() => {});
    const unsub = subscribeAuth((nextUser) => {
      setUser(nextUser);
    });
    return unsub;
  }, []);

  const handleUpdateSettings = (patch: Partial<UserSettings>) => {
    setSettings((prev) => ({ ...prev, ...patch }));
  };

  const handleSaveGame = (game: SavedGame) => {
    setSavedGames(upsertGame(game));
    // Cost-saving cloud sync: only final PGN + result + accuracy when signed in
    if (user) {
      saveGameToCloud(game).catch(() => {});
    }
  };

  const handleSendToReview = (game: SavedGame) => {
    setPendingReviewGame(game);
    setActiveTab('review');
  };

  const handleRecordOpeningRun = (openingId: string, perfect: boolean) => {
    setOpeningProgress(recordOpeningRun(openingId, perfect));
  };

  const handleSaveCustomOpening = (opening: OpeningLine) => {
    setCustomOpenings(saveCustomOpening(opening));
  };

  const handleDeleteCustomOpening = (id: string) => {
    setCustomOpenings(deleteCustomOpening(id));
  };

  const handleUpdatePuzzleStats = (next: PuzzleStats) => {
    setPuzzleStats(next);
    savePuzzleStats(next);
    if (user) {
      syncPuzzleProgressToCloud(next).catch(() => {});
    }
  };

  const handleCompleteLesson = (lessonId: string) => {
    setCompletedLessons(markLessonCompleted(lessonId));
  };

  const handleCompleteOnboarding = (
    profile: OnboardingProfile,
    recommended: {
      coachPersona: UserSettings['coachPersona'];
      coachPersonality: UserSettings['coachPersonality'];
    },
  ) => {
    saveOnboarding(profile);
    setOnboarding(profile);
    setShowOnboarding(false);
    setSettings((prev) => ({
      ...prev,
      coachPersona: recommended.coachPersona,
      coachPersonality: recommended.coachPersonality,
      coachInterrupts: true,
    }));
    if (user) {
      ensureUserDocs(user, profile).catch(() => {});
    }
  };

  const handleResetAllData = () => {
    clearAllData();
    setSettings(DEFAULT_SETTINGS);
    setSavedGames([]);
    setCustomOpenings([]);
    setOpeningProgress({});
    setCompletedLessons([]);
    setOnboarding(null);
    setPuzzleStats({
      solvedIds: [],
      failedCount: 0,
      currentStreak: 0,
      bestStreak: 0,
      estimatedRating: 1100,
      themeStats: {},
    });
  };

  const dna = useMemo(
    () => computePlaystyleDNA(savedGames, openingProgress, puzzleStats),
    [savedGames, openingProgress, puzzleStats],
  );

  return (
    <div className="min-h-screen flex flex-col text-[#eae8e4]">
      {showOnboarding && <OnboardingModal onComplete={handleCompleteOnboarding} />}

      {/* Authentic Lichess 3-Zone Top Bar */}
      <header className="sticky top-0 z-30 border-b border-white/8 bg-[#161512]/95 backdrop-blur-sm">
        <div className="max-w-[1260px] mx-auto px-4 sm:px-6 h-[54px] flex items-center justify-between gap-6">
          <a
            href="#home"
            onClick={(e) => {
              e.preventDefault();
              setActiveTab('home');
            }}
            className="inline-flex items-center gap-2 text-[17px] font-bold tracking-tight text-[#eae8e4] hover:text-white whitespace-nowrap shrink-0"
          >
            <span className="text-[#eae8e4] text-xl leading-none" aria-hidden="true">♞</span>
            ChessMate
          </a>

          <nav className="hidden md:flex items-center h-full gap-1 text-[13px] font-medium">
            {DESKTOP_NAV.map((item) => {
              const active = activeTab === item.id;
              return (
                <button
                  key={item.id}
                  type="button"
                  onClick={() => setActiveTab(item.id)}
                  className={`h-full px-3 inline-flex items-center border-b-2 whitespace-nowrap shrink-0 transition-colors cursor-pointer ${
                    active
                      ? 'border-[#629924] text-white'
                      : 'border-transparent text-[#bababa] hover:text-white hover:border-white/25'
                  }`}
                >
                  {item.label}
                </button>
              );
            })}
          </nav>

          <button
            type="button"
            onClick={() => {
              setActiveTab('play');
              setNewGameSignal((n) => n + 1);
            }}
            className="btn-lichess-primary px-3.5 py-1.5 rounded text-xs font-semibold whitespace-nowrap shrink-0 cursor-pointer"
          >
            New Game
          </button>
        </div>
      </header>

      {/* Main Content */}
      <main className="flex-1 pb-20 md:pb-8">
        {activeTab === 'home' && (
          <HomeView
            settings={settings}
            onboarding={onboarding}
            gamesCount={savedGames.length}
            completedLessonsCount={completedLessons.length}
            onStartPlay={(m) => {
              setStartInTrainMode(m === 'train');
              setActiveTab('play');
            }}
            onNavigate={setActiveTab}
            onUpdateSettings={handleUpdateSettings}
          />
        )}
        {activeTab === 'play' && (
          <PlayView
            settings={settings}
            onUpdateSettings={handleUpdateSettings}
            onGameSaved={handleSaveGame}
            onSendToReview={handleSendToReview}
            newGameSignal={newGameSignal}
            initialTrainMode={startInTrainMode}
          />
        )}
        {activeTab === 'online' && (
          <OnlineView settings={settings} user={user} onGameSaved={handleSaveGame} />
        )}
        {activeTab === 'lessons' && (
          <LessonsView
            settings={settings}
            completedLessons={completedLessons}
            puzzleStats={puzzleStats}
            onCompleteLesson={handleCompleteLesson}
            onUpdatePuzzleStats={handleUpdatePuzzleStats}
            onUpdateSettings={handleUpdateSettings}
          />
        )}
        {activeTab === 'review' && (
          <ReviewView
            settings={settings}
            savedGames={savedGames}
            pendingGame={pendingReviewGame}
            onClearPending={() => setPendingReviewGame(null)}
            onSaveGame={handleSaveGame}
            onUpdateSettings={handleUpdateSettings}
          />
        )}
        {activeTab === 'openings' && (
          <OpeningsView
            settings={settings}
            customOpenings={customOpenings}
            progressMap={openingProgress}
            onRecordRun={handleRecordOpeningRun}
            onSaveCustomOpening={handleSaveCustomOpening}
            onDeleteCustomOpening={handleDeleteCustomOpening}
            onUpdateSettings={handleUpdateSettings}
          />
        )}
        {activeTab === 'analysis' && <AnalysisView settings={settings} />}
        {activeTab === 'dna' && (
          <div className="space-y-4">
            <div className="md:hidden max-w-[1040px] mx-auto px-4 pt-4 flex gap-2">
              <button
                type="button"
                onClick={() => setActiveTab('openings')}
                className="flex-1 inline-flex items-center justify-center gap-1.5 py-2 rounded-md bg-[#262421] border border-white/8 text-xs text-white cursor-pointer"
              >
                <BookOpen className="w-3.5 h-3.5 text-[#629924]" />
                Openings
              </button>
              <button
                type="button"
                onClick={() => setActiveTab('analysis')}
                className="flex-1 inline-flex items-center justify-center gap-1.5 py-2 rounded-md bg-[#262421] border border-white/8 text-xs text-white cursor-pointer"
              >
                <Microscope className="w-3.5 h-3.5 text-[#629924]" />
                Analysis
              </button>
            </div>
            <ProfileView
              dna={dna}
              settings={settings}
              onUpdateSettings={handleUpdateSettings}
              onNavigate={setActiveTab}
              onRerunOnboarding={() => setShowOnboarding(true)}
              onResetAllData={handleResetAllData}
            />
          </div>
        )}
        {activeTab === 'legal' && <LegalView user={user} onResetAllData={handleResetAllData} />}
      </main>

      {/* Subtle Footer for Legal & Info */}
      <footer className="hidden md:flex items-center justify-between max-w-[1260px] w-full mx-auto px-6 py-4 border-t border-white/8 text-[11px] text-[#8c8a87]">
        <span>
          ChessMate v5.0 · Powered by Lichess Chessground (GPL/MIT) · Offline-First{onboarding?.playerLevel ? ` · Level: ${onboarding.playerLevel.replace('_', ' ')}` : ''}
        </span>
        <button
          type="button"
          onClick={() => setActiveTab('legal')}
          className="hover:text-[#eae8e4] cursor-pointer"
        >
          Privacy Policy · Terms · Delete Account
        </button>
      </footer>

      {/* Mobile Bottom Navigation */}
      <nav className="md:hidden fixed bottom-0 left-0 right-0 z-30 border-t border-white/10 bg-[#161512]/96 backdrop-blur-sm px-1 pb-[env(safe-area-inset-bottom)]">
        <div className="grid grid-cols-5">
          {MOBILE_NAV.map((item) => {
            const Icon = item.icon;
            const active =
              activeTab === item.id ||
              (item.id === 'dna' && (activeTab === 'openings' || activeTab === 'analysis' || activeTab === 'legal'));
            return (
              <button
                key={item.id}
                type="button"
                onClick={() => setActiveTab(item.id)}
                className={`flex flex-col items-center justify-center gap-0.5 py-2.5 text-[10px] font-medium whitespace-nowrap cursor-pointer ${
                  active ? 'text-[#629924]' : 'text-[#8c8a87]'
                }`}
              >
                <Icon className="w-4 h-4" />
                <span>{item.label}</span>
              </button>
            );
          })}
        </div>
      </nav>
    </div>
  );
}

export default function App() {
  return (
    <ErrorBoundary>
      <ChessMateShell />
    </ErrorBoundary>
  );
}
