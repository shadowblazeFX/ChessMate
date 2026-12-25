# ChessMate — AI Handoff & Low-Token Guide

> Private repository guide for keeping ChessMate fast, clean, modular, and token-efficient across sessions.

---

## Section 1 [LOCKED — DO NOT EDIT/DELETE]

### Permanent App Rules
1. **Fast, clean, modular**: No bloat, dead code, or unused dependencies. Keep modules focused and well-typed.
2. **Real integrations & privacy**:
   - Never hardcode secrets, tokens, or API keys in source code, `.env.example`, or git history.
   - Server-side proxy (`/api/*`) for all Gemini API calls (`@google/genai` via Interactions API).
   - Leverage free open-source chess standards & Lichess public APIs/data wherever possible.
3. **UI & UX principles**:
   - Familiar, crisp, distraction-free chess interface inspired by Chess.com.
   - Friendly, conversational, mistake-focused coaching inspired by Learn Chess with Dr. Wolf.
   - Zero telemetry, system logs, or raw debug clutter in the UI.
4. **Handoff hygiene**:
   - Never modify or delete Section 1.
   - Update ONLY Sections 2 & 3 at the end of every build/milestone.
   - Push to GitHub, verify build (`compile_applet` + `lint_applet`), and clean `/tmp` temp files after each milestone.
5. **Low-token workflow rules**:
   - Read Section 2's file map first; open ONLY the files relevant to the current task.
   - Prefer targeted edits over full-file rewrites for existing files.
   - Avoid re-scanning `node_modules/`, `dist/`, or unrelated components.
   - Keep milestone summaries terse and factual (what changed, version, next step).

### Release Steps
1. Verify TypeScript, build (`npm run build`), and lint pass with zero errors.
2. Update Section 2 (version, release link, file map) and Section 3 (milestone log).
3. Clean any temporary files in `/tmp`.
4. Commit with a clear milestone message and push to `https://github.com/shadowblazeFX/ChessMate`.
5. Publish/update the AI Studio deployment URL and record it in Section 2.

### Saved Future Ideas & Backlog
- **Core Play & Interface (Chess.com-style)**:
  - Responsive board with drag-and-drop + click-to-move, premoves, legal move dots, last-move highlight, arrows/circles (right-click), board themes, piece sets, sound effects, eval bar, and move list.
  - Play vs Adaptive Coach Bot (scales to user rating & weaknesses), local pass-and-play, and online play via Lichess API integration / multiplayer rooms.
- **Dr. Wolf-Style Interactive Coach & Professional Voice Teacher**:
  - Real-time move-by-move coaching ("Wait — notice what happens to your knight", "Good idea, and here's why...") instead of cold engine numbers.
  - Natural, professional voice playback (Gemini TTS `gemini-3.8-flash-lite-tts` / `gemini-3.8-flash-tts` with Web Speech fallback) + optional voice Q&A.
  - Interruptible hints, "Ask Coach Why?", takebacks with explanation, and gentle threat arrows on the board.
- **Personalized Playstyle DNA**:
  - Tracks user games to build a living profile (Aggressive vs Positional, Tactical vs Endgame, Time Trouble tendency, Favorite Openings, Blind-Spot Patterns like hanging forks or back-rank mates).
  - Tailors recommended moves, puzzle drills, and opening repertoires to fit the user's *own* style rather than forcing robotic Stockfish lines.
- **Free Game Review & Mistake Lab**:
  - Client-side Stockfish WASM evaluation (zero server cost, fast, free) classifying moves: Brilliant, Great, Best, Good, Inaccuracy, Mistake, Blunder, Missed Win.
  - Interactive "Retry Your Mistakes" drill where the user replays their own blunders until they solve them.
  - Import PGN or fetch recent games directly from a Lichess username.
- **Opening Memory Trainer (Spaced Repetition)**:
  - Powered by Lichess Opening Explorer (Masters & Lichess DB stats).
  - Interactive repertoire builder & spaced-repetition drills for memorizing key lines and typical plans—not just rote moves.
- **Open-Source Lichess Leverage**:
  - `chess.js` / `chessops` for move legality & PGN/FEN.
  - Stockfish WASM (Web Worker) for free in-browser analysis & adaptive bots.
  - Lichess public REST API (user games, Opening Explorer, Cloud Eval, Daily/Themed Puzzles, optional Lichess OAuth for online play).
  - Lichess Puzzle DB themes (forks, pins, skewers, endgame, etc.) targeted to user weaknesses.
- **Persistence & Cloud Sync**:
  - `localStorage` for instant zero-friction guest mode + board preferences.
  - Firebase Firestore + Auth (future milestone) for cross-device playstyle DNA, opening memory SRS queue, saved reviews, and mistake streaks.

---

## Section 2 [AUTO-UPDATE]

- **Current Version**: `3.0.0` (Offline-First + Firebase `chessmate-d6d99` Online Play + Play Store Ready)
- **Repository**: `https://github.com/shadowblazeFX/ChessMate`
- **Firebase Project**: `chessmate-d6d99` (Firestore DB: `ai-studio-chessmate-146c991e-9238-47f3-84df-89cfbd9c0a3a`, rules deployed via `/firestore.rules`)
- **Dev App URL**: `https://ais-dev-qbroe4ihoyahykddktooxa-892656119489.asia-southeast1.run.app`
- **Shared/Release URL**: `https://ais-pre-qbroe4ihoyahykddktooxa-892656119489.asia-southeast1.run.app`
- **Android APK Release**: `https://github.com/shadowblazeFX/ChessMate/releases/tag/v1.0.2` (tag `v3.0.0` builds APK + Play Store AAB)
- **APK/AAB Workflow**: `.github/workflows/build-apk.yml` (runs on push to `main`, `v*` tags, or manual dispatch)

### File Map
| Path | Purpose |
| --- | --- |
| `firebase-applet-config.json` | Auto-provisioned Firebase config for `chessmate-d6d99` |
| `firebase-blueprint.json` | Intermediate data blueprint for all 7 Firestore collections |
| `firestore.rules` | Hardened Eight-Pillars Firestore rules (deployed to `chessmate-d6d99`) |
| `firebase/database.rules.json` | Realtime Database rules (`liveGames`, `matchmaking`, `presence`) |
| `security_spec.md` | Data invariants & Dirty Dozen security test specs |
| `README.md` / `LICENSE` / `CONTRIBUTING.md` | MIT open-source docs & Firebase console setup steps |
| `.env.example` | Placeholder env vars (`NEXT_PUBLIC_SITE_URL`, `VITE_SITE_URL`, Firebase vars) |
| `capacitor.config.ts` | Capacitor Android APK/AAB config (`com.chessmate.app`) |
| `.github/workflows/build-apk.yml` | Automated GitHub Actions APK & Play Store AAB build & release workflow |
| `src/lib/firebase.ts` | Firebase SDK init (explicit `firestoreDatabaseId`), `testConnection`, structured error handler |
| `src/services/firebaseService.ts` | Auth (Google/Guest/Phone OTP +91), cost-saving Firestore sync, delete account, RTDB live rooms/chat |
| `src/services/adMobService.ts` | No-ads-in-v1 AdMob-ready placeholder structure |
| `src/types/chess.ts` | 20 board themes, 10 piece sets, coach avatars/personalities, onboarding types |
| `src/components/ErrorBoundary.tsx` | React ErrorBoundary for runtime safety |
| `src/components/OnboardingModal.tsx` | First-launch 3-step onboarding (Level / Goal / Playstyle) |
| `src/components/ChessBoard.tsx` | Interactive board with 20 themes, 10 piece sets, arrows, eval bar, move badges |
| `src/components/CoachPanel.tsx` | Reactive coach card (Wolf/GM/Friendly/Bot avatars, personalities, voice controls) |
| `src/views/PlayView.tsx` | Play vs Bot / Train With Coach (interrupt every move), Draw/Takeback/Resign |
| `src/views/OnlineView.tsx` | Firebase Auth, friend invite rooms, live timers, live chat, leaderboard |
| `src/views/LessonsView.tsx` | 18 Dr. Wolf-style lessons + embedded Tactics Puzzles |
| `src/views/ReviewView.tsx` | Chess.com-style Game Review (accuracy/ratings, phase breakdown, 10-tier badges, auto-play) |
| `src/views/OpeningsView.tsx` | Personal Opening Generator (Aggressive/Safe/Surprise) + Lichess Explorer + Export PGN |
| `src/views/AnalysisView.tsx` | Free offline + Lichess Cloud Eval Analysis Board with FEN/PGN import & export |
| `src/views/ProfileView.tsx` | Playstyle DNA, 20 themes, 10 piece sets, coach voice/avatar/personality settings |
| `src/views/LegalView.tsx` | Privacy Policy, Terms of Service, and Play Store mandatory Delete Account |
| `src/App.tsx` | ErrorBoundary, OnboardingModal, Firebase Auth sync, responsive desktop/mobile nav |
| `docs/AI_HANDOFF_AND_TOKEN_GUIDE.md` | Locked rules + auto-updated handoff & token guide |

---

## Section 3 [AUTO-UPDATE]

### Chat Summary & Milestone Log
- **2026-12-25 — v3.0.0 (Firebase `chessmate-d6d99` + Complete Play Store Ready Upgrade)**
  - Connected and provisioned Firebase project `chessmate-d6d99` (`ai-studio-chessmate-146c991e-9238-47f3-84df-89cfbd9c0a3a`), authored and deployed hardened `firestore.rules`, created `firebase-blueprint.json`, `firebase/database.rules.json`, `security_spec.md`, `LICENSE` (MIT), `README.md`, and `CONTRIBUTING.md`.
  - Built Google/Guest/Phone OTP (`+91`) Auth, Realtime DB live games/chat/auto-cleanup, cost-saving Firestore PGN sync, Leaderboard, and mandatory Play Store Delete Account + Privacy/Terms pages.
  - Added First-Launch Onboarding, 20 board themes, 10 piece sets, Coach avatars & personalities, Train With Coach (`Interrupt every imperfect move` + Draw button), Free Analysis Board (FEN/PGN import/export), Personal Opening Generator (Aggressive/Safe/Surprise + Export PGN), ErrorBoundary, AdMob-ready v1-off stub, and AAB bundle build in GitHub Actions.
- **2026-12-25 — v2.0.0 (Dr. Wolf Lessons Academy + Chess.com-Style Game Review)**
  - Added 18 verified interactive Dr. Wolf-style lessons (`src/data/lessons.ts`, 28 steps across 6 Opening, 6 Middlegame, and 6 Endgame lessons) in `LessonsView.tsx` with spoken coaching, hint arrows, gentle nudges, automatic opponent replies, progress persistence, and embedded Tactics Puzzles sub-tab.
  - Upgraded `ReviewView.tsx` and `PlayView.tsx` with Chess.com-style circular on-board move classification badges (`brilliant` through `blunder`), White vs. Black accuracy & estimated rating cards, Opening/Middlegame/Endgame phase breakdown, full 10-tier comparison table, Key Moment jumper, and voice-narrated Auto-Play walkthrough.
  - Updated `App.tsx` navigation to `Play · Lessons · Review · Openings · Style DNA`; verified 18 lessons / 28 steps (0 errors), `compile_applet`, and `tsc --noEmit`.
- **2026-12-21 — v1.0.2 (First Live Android APK Release)**
  - Fixed Android SDK step by using `ubuntu-latest`'s preinstalled `ANDROID_HOME` directly instead of `android-actions/setup-android@v3`.
  - GitHub Actions run `50825256640` succeeded end-to-end and published `ChessMate-debug.apk` (4.66 MB) and `ChessMate-release-unsigned.apk` (1.17 MB) on GitHub Releases (`v1.0.2`).
- **2026-12-21 — v1.0.1 (Dev Server & APK Workflow Fix)**
  - Fixed dev server boot by restoring missing `node_modules/.bin` via dependency install and restarting on port 3000 (`HTTP 200`).
  - Removed missing `cache: 'npm'` (repo uses `bun.lock`) and upgraded CI runner to Node 24 for `@capacitor/cli` v9 compatibility.
- **2026-12-21 — v1.0.0 (Zero-API-Key Full App + Android APK Workflow)**
  - Built complete zero-API-key, open-source, offline-capable ChessMate app across Play, Review, Openings, Puzzles, and Style DNA with Lichess public APIs, offline CBurnett pieces, Dr. Wolf-style coaching, Web Speech voice teacher, Capacitor config, and GitHub Actions APK workflow.
- **2026-12-21 — v0.0.0-planning (Day 1 Setup & Discovery)**
  - Initialized `ChessMate` metadata and created `docs/AI_HANDOFF_AND_TOKEN_GUIDE.md`.
