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

- **Current Version**: `7.0.0` (Real Stockfish 10 WASM Offline Engine + Chess.com Win% Game Review + Clean Acoustic Audio & Opt-In Voice)
- **Repository**: `https://github.com/shadowblazeFX/ChessMate`
- **Firebase Project**: `chessmate-d6d99` (Firestore DB: `ai-studio-chessmate-146c991e-9238-47f3-84df-89cfbd9c0a3a`, rules deployed via `/firestore.rules`)
- **Dev App URL**: `https://ais-dev-qbroe4ihoyahykddktooxa-892656119489.asia-southeast1.run.app`
- **Shared/Release URL**: `https://ais-pre-qbroe4ihoyahykddktooxa-892656119489.asia-southeast1.run.app`
- **Android APK/AAB Workflow**: `.github/workflows/build-apk.yml` + GitHub Pages backup `.github/workflows/deploy.yml`

### File Map
| Path | Purpose |
| --- | --- |
| `firebase.json` | Firebase Hosting (`dist`), Firestore rules, and RTDB rules config |
| `firebase-applet-config.json` | Auto-provisioned Firebase config for `chessmate-d6d99` |
| `firebase-blueprint.json` | Intermediate data blueprint for all 7 Firestore collections |
| `firestore.rules` | Hardened Eight-Pillars Firestore rules (deployed to `chessmate-d6d99`) |
| `firebase/database.rules.json` | Realtime Database rules (`liveGames`, `matchmaking`, `presence`) |
| `public/stockfish/` | Offline Stockfish 10 WASM (`stockfish.wasm`, `stockfish.wasm.js`) + pure JS fallback (`stockfish.js`) |
| `public/splash.svg` / `screenshots/README.md` | Play Store splash placeholder & screenshot folder |
| `.github/workflows/build-apk.yml` | Automated GitHub Actions APK & Play Store AAB build & release workflow |
| `.github/workflows/deploy.yml` | GitHub Pages backup web deployment workflow |
| `.github/workflows/deploy-firebase.yml` | Auto-deploy Firebase Hosting, Firestore & RTDB rules via GitHub Secret |
| `src/engine/stockfishService.ts` | Queued Web Worker UCI singleton with White-perspective normalization, MultiPV & SAN PV |
| `src/engine/chessEngine.ts` | Local fallback engine + official Chess.com logistic `cpToWinPercent` & `winPercentLossToAccuracy` |
| `src/engine/coachEngine.ts` | Plain-word coaching + `classifyMoveByWinPct` (win% drop, sacrifice `!!`, only-move `!`) |
| `src/services/soundService.ts` | Warm acoustic wooden thuds & lowpass chimes (no harsh sawtooth tones) |
| `src/services/voiceService.ts` | Strictly opt-in voice with robotic Google/eSpeak TTS penalized out of auto-selection |
| `src/index.css` | Clean Lumichess-inspired dark studio palette (`#0e1116`/`#161b23`/`#16a34a`) + official `chessground` CSS imports |
| `src/components/ChessBoard.tsx` | Official open-source Lichess `chessground` v9.2.1 wrapper (CBurnett pieces, animations, arrows, 20 themes, eval bar, badges) |
| `src/components/CoachAvatar.tsx` | Studio editorial portraits (`src/assets/images/coach_*.jpg`) with subtle mood rings & monogram fallback |
| `src/components/RadarChart.tsx` | Zero-dependency 6-axis Player Profile Radar chart (Opening, Tactics, Attack, Endgame, Control, Accuracy) |
| `src/services/lichessService.ts` | Free public APIs (no key, no account): Lichess games/cloud-eval/explorer/daily puzzle + Chess.com PubAPI games |
| `src/views/HomeView.tsx` | Zero-account studio hero with instant Chess.com/Lichess username importer, live board, Coach strip & 2×2 core modes |
| `src/views/PlayView.tsx` | Stockfish 10 WASM adaptive bots (Skill Level 1–20), Stockfish hints/Ask Why, Train With Coach, live clocks |
| `src/views/PuzzlesView.tsx` | Lichess Daily Puzzle + Offline Bank + 3-min/3-strike Puzzle Rush |
| `src/views/OnlineView.tsx` | Firebase Auth (Google/Guest/+91 Phone OTP), invite rooms, clocks, chat, leaderboard |
| `src/views/LessonsView.tsx` | 18 Dr. Wolf-style lessons + embedded Tactics Puzzles & Rush |
| `src/views/ReviewView.tsx` | Stockfish 10 WASM Chess.com-style game review (MultiPV=2, win% accuracy, turning-point graph, Best Line PV, Retry Mistakes) |
| `src/views/OpeningsView.tsx` | Personal Opening Generator (Aggressive/Safe/Surprise) + Lichess Explorer + Export PGN |
| `src/views/AnalysisView.tsx` | Free Stockfish 10 WASM (depth 12) + Lichess Cloud Eval Analysis Board with FEN/PGN import & export |
| `src/views/ProfileView.tsx` | 6-axis Radar Profile, blind spots, 20 board themes, 10 piece sets, coach voice/avatar/personality settings |
| `src/views/LegalView.tsx` | Privacy Policy, Terms of Service, and Play Store mandatory Delete Account |
| `src/App.tsx` | ErrorBoundary, non-blocking onboarding, 56px studio top bar, mobile bottom nav & `v7.0` footer |
| `docs/AI_HANDOFF_AND_TOKEN_GUIDE.md` | Locked rules + auto-updated handoff & token guide |

---

## Section 3 [AUTO-UPDATE]

### Chat Summary & Milestone Log
- **2026-12-26 — v7.0.0 (Real Stockfish 10 WASM Engine + Chess.com Win% Review + Clean Acoustic Audio)**
  - Fixed root cause of inaccurate evaluations by replacing the depth-2 JS review loop with real offline **Stockfish 10 WASM** (`stockfish.js` v10.0.2, 546 KB single-threaded WASM + JS fallback in `public/stockfish/`, zero COOP/COEP headers) via queued Web Worker `src/engine/stockfishService.ts` with strict White-perspective score normalization, MultiPV (`secondBestScoreCp`), and SAN PV output.
  - Upgraded `src/engine/chessEngine.ts`, `src/engine/coachEngine.ts`, and `src/views/ReviewView.tsx` to official Chess.com logistic Win% math (`cpToWinPercent`, `winPercentLossToAccuracy`, `classifyMoveByWinPct`), consistent-depth `evalAfter` reuse (2× faster), sacrifice `Brilliant (!!)` & only-move `Great (!)` detection, clickable turning-point dots on the Eval Graph, and a live Stockfish Best Line (PV) + Win% strip.
  - Wired `stockfishEngine` into `src/views/AnalysisView.tsx` (depth 12 alongside Lichess Cloud Eval with instant `stop()` cancellation) and `src/views/PlayView.tsx` (adaptive bot `Skill Level` 1–20 + Stockfish hints & Ask Why with safe cancellation and local fallback).
  - Removed irritating auto-played Google TTS by defaulting `voiceEnabled: false` & `autoSpeak: false` and penalizing robotic Google/eSpeak voices (`-120`) in `src/services/voiceService.ts`; rewrote `src/services/soundService.ts` with warm lowpass wooden thuds and pleasant chimes.
  - Verified `compile_applet` and `lint_applet` (`tsc --noEmit`) pass cleanly; bumped footer to `v7.0`.
- **2026-12-25 — v6.0.0 (Zero-Account Lumichess / Audit Chess Studio + Chess.com Import + 6-Axis Radar Profile)**
  - Researched Lumichess, Audit Chess, Chessigma, Noctie, and Lichess: removed the blocking startup onboarding modal so every feature (review, Retry Mistakes, lessons, bots, analysis) opens immediately with **zero account required**.
  - Added `fetchChessComUserGames()` (official free Chess.com PubAPI, no key/account) alongside `fetchLichessUserGames()` in `src/services/lichessService.ts` and wired a `Chess.com | Lichess` instant search bar directly on `HomeView.tsx` and `ReviewView.tsx` (plus 1-click Opera Game demo).
  - Created `src/components/RadarChart.tsx` (zero-dependency 6-axis Player Profile Radar inspired by Lumichess/Aimchess) inside `ProfileView.tsx`.
  - Unified all views to a crisp minimalist dark studio palette (`#0e1116`/`#161b23`/`#1e2430`/`#16a34a`) while retaining the official Lichess `chessground` board and studio editorial coach portraits. Verified `compile_applet` + `lint_applet` pass cleanly.
- **2026-12-25 — v5.0.0 (Official Lichess Chessground Rebuild + Authentic Lichess Dark Theme + Studio Coach Portraits)**
  - Installed the official open-source Lichess **`chessground`** (`v9.2.1`) package and rebuilt `src/components/ChessBoard.tsx` on top of it (silky piece animations, real CBurnett pieces, built-in right-click arrows/circles, all 20 custom board themes, 10 piece sets, eval bar, promotion picker, and move badges).
  - Replaced cartoon SVG avatars in `src/components/CoachAvatar.tsx` with 4 generated studio editorial portraits (`coach_wolf`, `coach_gm`, `coach_friendly`, `coach_robot`) with subtle mood rings.
  - Rebuilt `src/views/HomeView.tsx` as an authentic Lichess 3-column lobby (left mode list, center live Chessground board + compact Coach strip, right 3×3 Quick Pairing grid + Coach portrait/tone selectors).
  - Unified all 10 views + `src/App.tsx` + `src/index.css` + `index.html` to authentic Lichess warm charcoal (`#161512`/`#262421`/`#302e2c`), olive green (`#629924`) with crisp white text, and `Noto Sans` + `JetBrains Mono`.
  - Defaulted `boardTheme` to `walnut` (classic Lichess brown board). Verified `compile_applet` + `lint_applet` pass cleanly.
- **2026-12-25 — v4.0.0 (Warm-Slate Emerald Redesign + Split-Stage Live Home Board + Upgraded Coach Avatars)**
  - Redesigned global styling in `src/index.css` and `index.html` with warm-slate emerald studio depth (`#121514`), 3D tactile Chess.com-style beveled buttons, glass gradient cards, and smooth floating/fade animations.
  - Upgraded `src/components/CoachAvatar.tsx` SVGs with studio rim lighting, expressive eyebrow tilts, wardrobe details, and idle float motion.
  - Rebuilt `src/views/HomeView.tsx` into a split-stage flagship hero featuring a live playable preview chessboard (eval bar, `e2→e4` hint arrow, instant Coach reaction on move) plus a clean 6-card mode grid; polished `src/App.tsx` 3-zone header, knight badge, mobile bottom nav, and `v4.0` footer.
  - Verified `compile_applet` and `lint_applet` (`tsc --noEmit`) pass cleanly; pushed `v4.0.0` tag to trigger APK/AAB build and GitHub Pages backup.
- **2026-12-25 — v3.1.0 (Dr. Wolf Home Centerpiece, Animated Avatars, Pause-Every-Move Train Mode & Puzzle Rush)**
  - Created original reactive SVG `CoachAvatar.tsx` (Wolf, GM, Friendly, Robot) with animated happy/shocked/warning/thinking moods wired into `CoachPanel` and the new `HomeView.tsx` landing screen with speech bubble, voice ON/OFF, avatar/tone switchers, Big `Train With Coach` & `Play a Game` buttons, and 8 mode cards.
  - Upgraded `PlayView.tsx` with true live chess clocks and Train With Coach pause-after-every-imperfect-move spoken verdicts (`"Perfect! That's exactly what I would play!"` / `"Good idea, but [Best Move] was stronger..."` / `"Wait! That weakens your position..."`).
  - Added 3-minute / 3-strike **Puzzle Rush** to `PuzzlesView.tsx`, plus `firebase.json`, `.github/workflows/deploy.yml` (GitHub Pages backup), `public/splash.svg`, and `screenshots/README.md`.
- **2026-12-25 — v3.0.0 (Firebase `chessmate-d6d99` + Complete Play Store Ready Upgrade)**
  - Connected and provisioned Firebase project `chessmate-d6d99` (`ai-studio-chessmate-146c991e-9238-47f3-84df-89cfbd9c0a3a`), authored and deployed hardened `firestore.rules`, created `firebase-blueprint.json`, `firebase/database.rules.json`, `security_spec.md`, `LICENSE` (MIT), `README.md`, and `CONTRIBUTING.md`.
  - Built Google/Guest/Phone OTP (`+91`) Auth, Realtime DB live games/chat/auto-cleanup, cost-saving Firestore PGN sync, Leaderboard, and mandatory Play Store Delete Account + Privacy/Terms pages.
- **2026-12-25 — v2.0.0 (Dr. Wolf Lessons Academy + Chess.com-Style Game Review)**
  - Added 18 verified interactive Dr. Wolf-style lessons and Chess.com-style Game Review with circular move badges.
- **2026-12-21 — v1.0.2 (First Live Android APK Release)**
  - Published `ChessMate-debug.apk` (4.66 MB) and `ChessMate-release-unsigned.apk` (1.17 MB) on GitHub Releases (`v1.0.2`).
- **2026-12-21 — v0.0.0-planning (Day 1 Setup & Discovery)**
  - Initialized `ChessMate` metadata and created `docs/AI_HANDOFF_AND_TOKEN_GUIDE.md`.
