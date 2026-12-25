import { useEffect, useMemo, useState } from 'react';
import { BookOpen, ClipboardCheck, Dna, GraduationCap, Swords } from 'lucide-react';
import type {
  NavTab,
  OpeningLine,
  OpeningProgress,
  PuzzleStats,
  SavedGame,
  UserSettings,
} from './types/chess';
import {
  clearAllData,
  computePlaystyleDNA,
  deleteCustomOpening,
  loadCompletedLessons,
  loadCustomOpenings,
  loadGames,
  loadOpeningProgress,
  loadPuzzleStats,
  loadSettings,
  markLessonCompleted,
  recordOpeningRun,
  saveCustomOpening,
  savePuzzleStats,
  saveSettings,
  upsertGame,
} from './services/storageService';
import { DEFAULT_SETTINGS } from './types/chess';
import { PlayView } from './views/PlayView';
import { ReviewView } from './views/ReviewView';
import { OpeningsView } from './views/OpeningsView';
import { LessonsView } from './views/LessonsView';
import { ProfileView } from './views/ProfileView';

const NAV_ITEMS: Array<{ id: NavTab; label: string; icon: typeof Swords }> = [
  { id: 'play', label: 'Play', icon: Swords },
  { id: 'lessons', label: 'Lessons', icon: GraduationCap },
  { id: 'review', label: 'Review', icon: ClipboardCheck },
  { id: 'openings', label: 'Openings', icon: BookOpen },
  { id: 'dna', label: 'Style DNA', icon: Dna },
];

export default function App() {
  const [activeTab, setActiveTab] = useState<NavTab>('play');
  const [settings, setSettings] = useState<UserSettings>(() => loadSettings());
  const [savedGames, setSavedGames] = useState<SavedGame[]>(() => loadGames());
  const [customOpenings, setCustomOpenings] = useState<OpeningLine[]>(() => loadCustomOpenings());
  const [openingProgress, setOpeningProgress] = useState<Record<string, OpeningProgress>>(() =>
    loadOpeningProgress(),
  );
  const [puzzleStats, setPuzzleStats] = useState<PuzzleStats>(() => loadPuzzleStats());
  const [completedLessons, setCompletedLessons] = useState<string[]>(() => loadCompletedLessons());
  const [pendingReviewGame, setPendingReviewGame] = useState<SavedGame | null>(null);
  const [newGameSignal, setNewGameSignal] = useState(0);

  useEffect(() => {
    saveSettings(settings);
  }, [settings]);

  const handleUpdateSettings = (patch: Partial<UserSettings>) => {
    setSettings((prev) => ({ ...prev, ...patch }));
  };

  const handleSaveGame = (game: SavedGame) => {
    setSavedGames(upsertGame(game));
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
  };

  const handleCompleteLesson = (lessonId: string) => {
    setCompletedLessons(markLessonCompleted(lessonId));
  };

  const handleResetAllData = () => {
    clearAllData();
    setSettings(DEFAULT_SETTINGS);
    setSavedGames([]);
    setCustomOpenings([]);
    setOpeningProgress({});
    setCompletedLessons([]);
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
    <div className="min-h-screen flex flex-col bg-[#161618] text-[#f4f4f1]">
      {/* Strict 3-Zone Top Bar Contract */}
      <header className="sticky top-0 z-30 border-b border-white/8 bg-[#161618]/95 backdrop-blur">
        <div className="max-w-[1200px] mx-auto px-4 sm:px-6 h-14 flex items-center justify-between gap-8">
          <a
            href="#play"
            onClick={(e) => {
              e.preventDefault();
              setActiveTab('play');
            }}
            className="text-lg font-bold tracking-tight text-[#f4f4f1] whitespace-nowrap shrink-0"
          >
            ChessMate
          </a>

          <nav className="hidden md:flex items-center gap-6 text-sm font-medium">
            {NAV_ITEMS.map((item) => {
              const active = activeTab === item.id;
              return (
                <button
                  key={item.id}
                  type="button"
                  onClick={() => setActiveTab(item.id)}
                  className={`py-1 whitespace-nowrap shrink-0 transition-colors cursor-pointer border-b-2 ${
                    active
                      ? 'text-[#f4f4f1] border-[#81b64c]'
                      : 'text-[#9d9fa9] border-transparent hover:text-[#f4f4f1]'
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
            className="px-4 py-1.5 rounded-md bg-[#81b64c] hover:bg-[#92c85c] text-[#141712] text-xs font-semibold transition-colors whitespace-nowrap shrink-0 cursor-pointer"
          >
            New Game
          </button>
        </div>
      </header>

      {/* Main Content */}
      <main className="flex-1 pb-20 md:pb-8">
        {activeTab === 'play' && (
          <PlayView
            settings={settings}
            onUpdateSettings={handleUpdateSettings}
            onGameSaved={handleSaveGame}
            onSendToReview={handleSendToReview}
            newGameSignal={newGameSignal}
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
        {activeTab === 'dna' && (
          <ProfileView
            dna={dna}
            settings={settings}
            onUpdateSettings={handleUpdateSettings}
            onNavigate={setActiveTab}
            onResetAllData={handleResetAllData}
          />
        )}
      </main>

      {/* Mobile Bottom Navigation (APK-friendly, compact <15% viewport) */}
      <nav className="md:hidden fixed bottom-0 left-0 right-0 z-30 border-t border-white/10 bg-[#18181b]/95 backdrop-blur px-1 pb-[env(safe-area-inset-bottom)]">
        <div className="grid grid-cols-5">
          {NAV_ITEMS.map((item) => {
            const Icon = item.icon;
            const active = activeTab === item.id;
            return (
              <button
                key={item.id}
                type="button"
                onClick={() => setActiveTab(item.id)}
                className={`flex flex-col items-center justify-center gap-0.5 py-2.5 text-[10px] font-medium whitespace-nowrap cursor-pointer ${
                  active ? 'text-[#81b64c]' : 'text-[#8e909b]'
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
