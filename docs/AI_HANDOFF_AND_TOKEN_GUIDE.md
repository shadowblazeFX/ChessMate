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

- **Current Version**: `0.0.0-planning`
- **Repository**: `https://github.com/shadowblazeFX/ChessMate` (currently public on GitHub — toggle to private if intended)
- **Dev App URL**: `https://ais-dev-qbroe4ihoyahykddktooxa-892656119489.asia-southeast1.run.app`
- **Shared/Release URL**: `https://ais-pre-qbroe4ihoyahykddktooxa-892656119489.asia-southeast1.run.app`

### File Map
| Path | Purpose |
| --- | --- |
| `metadata.json` | App identity (`ChessMate`) and capabilities |
| `index.html` | HTML entry point, page title & meta tags |
| `package.json` | Dependencies & npm scripts |
| `vite.config.ts` | Vite + Tailwind v4 configuration |
| `tsconfig.json` | TypeScript configuration |
| `src/main.tsx` | React root mount |
| `src/index.css` | Global Tailwind CSS entry |
| `src/App.tsx` | Root application component (initial empty shell pending architecture approval) |
| `docs/AI_HANDOFF_AND_TOKEN_GUIDE.md` | This locked rules + auto-updated handoff & token guide |

---

## Section 3 [AUTO-UPDATE]

### Chat Summary & Milestone Log
- **2026-12-21 — v0.0.0-planning (Day 1 Setup & Discovery)**
  - Initialized `ChessMate` metadata and HTML title/meta tags.
  - Created `docs/AI_HANDOFF_AND_TOKEN_GUIDE.md` with permanent rules, full product backlog, release checklist, and low-token file map.
  - Aligning on MVP architecture, core stack (Lichess APIs, Stockfish WASM, Gemini Coach + TTS), and Phase 1 scope before coding.
