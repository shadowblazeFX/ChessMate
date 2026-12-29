# ChessMate — AI Handoff & Low-Token Guide

> **Rule for every future AI session:** Read **this file first**. Only open the specific source files listed in **Section 2** for the task you are working on. After completing any build/milestone, update **ONLY Sections 2 & 3** (never alter Section 1), push to GitHub, verify the CI workflow starts cleanly, and delete `/tmp` temporary files.

---

## Section 1 [LOCKED — DO NOT EDIT/DELETE]

### Permanent App Rules
1. **Standalone Identity (Zero Package Conflict):**
   - App display name: **`ChessMate`** (`android/app/src/main/res/values/strings.xml`).
   - Android `applicationId`: **`com.shadowblazefx.chessmate`** (so it installs cleanly alongside official `org.lichess.mobileV2` with zero conflicts).
   - Keep `namespace = "org.lichess.mobileV2"` in `android/app/build.gradle.kts` so existing Kotlin/JNI bindings remain intact.
   - Apply `com.google.gms.google-services` and `com.google.firebase.crashlytics` plugins **only** when `google-services.json` contains `"com.shadowblazefx.chessmate"`.
   - Wrap `Firebase.initializeApp(...)` in `try/catch` inside `lib/src/binding/binding_play.dart`.
2. **UI & Navigation Harmony:**
   - Reuse official `chessground` `BoardWidget`, `boardPreferencesProvider`, `moveFeedbackServiceProvider`, `PlatformScaffold`, `PlatformAppBar`, and `Styles`.
   - **Zero videos inside the Learn tab.** Videos remain strictly in **More** and **ChessMate Studio**.
   - Openings and Drills stay **connected together** (Chapter-wise Chessbook / Lotus Chess style: `Learn (Green Arrow) → Drill → Coach`).
3. **Review & Coach Standards (100% Chess.com-style + Dr. Wolf offline-first):**
   - 11 move classifications including purple **`Tricky` (`!?`)** (`#9B51E0`) and warm-brown **Book** icon badge (`Icons.menu_book_rounded`, `#A88865`) with crisp **white borders**.
   - Pulse-burst celebratory animations for **Brilliant (`!!`)**, **Great (`!`)**, and **Tricky (`!?`)**.
   - Show **green suggestion arrows directly on the board** (not buried at the bottom).
   - Coach Mode works **offline-first** with crisp plain-English explanations (no spoiler next-move dumps), **voice speaks player moves only by default**, square control highlights + blue defense arrow, live eval bar, and Prev/Next/Start/Live navigation.
4. **Security & Repository Hygiene:**
   - **NEVER** commit GitHub PATs, API keys, or private keystore files (`.jks`, `key.properties`).
   - Keep the CI secret scan step active in `.github/workflows/release_apk.yml` (excluding upstream public `firebase_options.dart`).
   - **NEVER** overwrite `shadowblazeFX/ChessMate` (which hosts a separate React/Capacitor web app) unless explicitly instructed.
   - Clean all `/tmp` scratch directories after pushing.
5. **Known Repo API Rules (Saves Build Failures):**
   - `BoardWidget.shapes` expects **`Set<Shape>`** (NOT `ISet<Shape>`).
   - `dartchess 0.15.1` uses top-level `attacks(piece, sq, occupied)` — `Board.attacksFrom` does **not** exist.
   - `moveFeedbackServiceProvider.replayedMove(SanMove? move, {Variant variant = .standard})` has **no** `isCheck` parameter.
   - `InAppWebViewScreen.buildRoute(title:, url:)` has **no** `htmlContent` parameter; use `InAppVideoPlayerScreen.buildRoute(...)` for videos.

### Saved Future Ideas & Backlog
- [ ] Optional Stockfish WASM / bundled native Stockfish binary (`~15-30MB`) for deeper multi-PV analysis inside `ChessReviewBoardScreen` & `CoachModeScreen` (app budget allows up to ~150MB).
- [ ] Spaced-repetition due-date scheduler (SM-2) inside `My Drill Deck` with daily review streak counter.
- [ ] Interactive custom chapter creation (let users group their own PGN imports into named Chapters).
- [ ] Opening repertoire conflict checker (detect duplicate opponent positions mapped to two different responses).
- [ ] Transfer Git history to a dedicated private `ChessMate-Private` GitHub repository once created with repo-create permissions.

### Standard Release Steps
1. Verify modified Dart/Kotlin/YAML files statically (no secrets, no `ISet`, no `attacksFrom`, no `replayedMove(isCheck:)`, balanced braces).
2. Update **Sections 2 & 3** of this file (`docs/AI_HANDOFF_AND_TOKEN_GUIDE.md`).
3. Commit and push atomically to `main`.
4. Dispatch workflow `.github/workflows/release_apk.yml` (`workflow_dispatch`) with:
   - `version`: `vX.Y.Z`
   - `create_release`: `true`
   - `split_per_abi`: `true`
5. Confirm initial job steps pass (Checkout, Security Scan, Resolve Version, JDK).
6. Output the GitHub Actions/Release link and remind user to rotate any token shared in chat.
7. Remove `/tmp` temp files.

### Low-Token Workflow Rules
- Never scan the entire repository when changing one feature.
- Read the exact file(s) listed in **Section 2 File Map**.
- Use surgical edits on existing files and batch pushes via the GitHub Git Data API.
- Always keep `Section 1 [LOCKED]` untouched byte-for-byte.

---

## Section 2 [AUTO-UPDATE]

- **Current Version:** `v1.9.0`
- **Repository:** `https://github.com/shadowblazeFX/ChessMate` (branch `main`; previous web app backed up on `legacy-web-backup`)
- **Android Package ID:** `com.shadowblazefx.chessmate` (independent from official Lichess)
- **App Display Name:** `ChessMate`
- **Latest Release:** `https://github.com/shadowblazeFX/ChessMate/releases/tag/v1.9.0` (built by `Build & Release APK`)
- **Actions Workflow:** `https://github.com/shadowblazeFX/ChessMate/actions/workflows/release_apk.yml`
- **APK Assets:** `ChessMate-v1.9.0-{universal,arm64-v8a,armeabi-v7a,x86_64}.apk` + `SHA256SUMS.txt`
- **Signing Cache Key:** `chessmate-ci-signing-key-v1` (fallback `lichess-mobile-ci-signing-key-v1`), `versionCode = 100000 + run_number`

### Compact File Map (Read ONLY what you need)

| File | Purpose |
| --- | --- |
| `lib/src/view/drills/chess_review_board_screen.dart` | **Chess.com Support–aligned Game Review (`v1.9.0`)**: raw Stockfish cp -> single rating-aware Expected Points curve, CAPS2-style exponential accuracy (50% volatility-weighted + 50% harmonic mean, **excluding Book & Forced moves**), rating-aware **Game Rating** row, separated `wpBefore` vs `oppPrevWp`, piece-based Opening/Middlegame/Endgame phase detection, tied top-move `isBest`, rating-scaled strict `Brilliant`/`Great`/`Miss`, forced `MultiPV>=2` on key moves, dynamic Summary `Opening`/`Tactics`/`Strategy` grades, smooth interior book eval interpolation, `#` checkmate label fix, forgiving `Retry` (accepts tied `secondMove`), and compact **`Key` Moments** jump button |
| `lib/src/view/more/import_pgn_screen.dart` | Hardened PGN import (`PgnGame.parsePgn` + fallback + `[FEN]` custom positions + **`[WhiteElo]` / `[BlackElo]` rating parsing**) |
| `lib/src/view/settings/review_analysis_settings_screen.dart` | Merged `Review, Coach & Board Settings` hub with clear `MultiPV=1` warning note |
| `lib/src/view/drills/coach_personas.dart` | 12 pure flat borderless vector `FlatReviewBadge` circles matching Video 1, 4 custom-illustrated `CoachPersonality` avatars (`Coach Vishy`, `Coach David`, `Coach Maya`, `Coach Viktor`), plus `visualMoveDestSquare(...)` castling fix |
| `lib/src/view/drills/coach_mode_screen.dart` | Video 2 Play Coach with unlocked pieces during caught blunder, Retry blunder `_lastQuality` fix, castling badge fix, rare `Tricky`, and per-coach voices |
| `lib/src/utils/voice_coach.dart` & `MainActivity.kt` | Distinct per-coach neural/network Android voices (zero API key required; ready for offline `sherpa_onnx` Kokoro-82M / Piper upgrade in `v2.0.0`) |
| `lib/src/view/settings/settings_screen.dart` | Consolidated top `ChessMate Review, Coach & Board` section |
| `.github/workflows/release_apk.yml` | Strict secret scan (0 exclusions), monotonic `versionCode`, persistent CI signing keystore cache, `ChessMate-${TAG}-*.apk` release publisher |
| `docs/AI_HANDOFF_AND_TOKEN_GUIDE.md` | This persistent handoff & low-token guide |

---

## Section 3 [AUTO-UPDATE]

### Chat Summary & Milestone Log

- **`v1.9.0` (Current — Chess.com Support–Aligned Review Accuracy, CAPS2 Blending, Dynamic Grades & Key Moments):**
  - **Eliminated double-damped eval math:** Removed pre-compression `_calibrateCp` inside `_searchWithStockfish` so raw Stockfish NNUE centipawns feed cleanly into a single rating-aware Expected Points logistic curve.
  - **CAPS2-style accuracy (no Book/Forced inflation):** Switched to the exponential expected-points accuracy curve blended **50% volatility-weighted average + 50% harmonic mean**, excluding `Book` and `Forced` moves from player & phase averages.
  - **Real `Game Rating` & PGN ratings:** Added `[WhiteElo]` / `[BlackElo]` parsing in `ImportPgnScreen`, added rating-aware `_estimatedGameRating(acc, oppElo, resultScore)`, and displayed the real **Game Rating** row right below **Accuracy** on the Summary screen.
  - **Fixed `wpBefore` vs `oppPrevWp` baseline:** Separated true pre-move eval (`bestWp` / `bestCp`) from opponent-mistake swing detection (`oppPrevWp`) so `Brilliant`, `Great`, and `Miss` classify accurately.
  - **Rating-scaled `Brilliant` / `Great` / `Miss` + tied `isBest`:** Kept strict real-sacrifice requirement (no fake `!!`), allowed nearly-best sacrifices scaled by Elo, accepted tied top-engine moves (`loss <= 0.05 && cpDrop <= 3`), and guaranteed `MultiPV >= 2` on non-forced review positions.
  - **Piece-based Game Phase + real Summary grades:** Replaced `i >= 52` endgame bug with real piece/queen counts and replaced hardcoded green checkmarks on **Opening / Tactics / Strategy** with real dynamic grades (`Great`/`Good`/`Fair`/`Weak`).
  - **Quality-of-life fixes:** Smooth linear interpolation for interior book evals (no graph spikes), `#` checkmate label instead of `*`, forgiving `Retry` (accepts essentially-tied `secondMove`), and compact **`Key`** jump button in the move ticker bar.
  - **Open-source offline voice research completed:** Evaluated zero-API, zero-account models (`Kokoro-82M` and `Piper` via `sherpa_onnx`, plus `VoxSherpa TTS` standalone engine) — awaiting user's choice before wiring into `v2.0.0`.
- **`v1.8.0` (`67995c0`, run `52486619542`, green):** Castling/retry/blunder fixes, manual clickable trap `Show` chips, hardened PGN + FEN review, rare `Tricky`, distinct no-API per-coach voices.
- **`v1.7.0` (`523b7ee`, run `52478235208`, green):** Flat Video 1 vector badges, strict Brilliants w/ proof lines, 4 custom Coach avatars & merged settings.
- **`v1.6.0` (`1614f90`, green):** Exact frame-by-frame matte dark UI match for both Game Review and Play Coach videos.
- **`v1.5.0` (`7f5bf76`, green):** Borderless icons, square highlights, bundled Stockfish Coach (`MultiPV=2`, 8-tier Elo), natural voice defaults.
- **`v1.4.0` (`1fab645`, green):** 12 exact Flopper icons, unified settings, editable PGN import, 10–11 move verified openings.
- **`v1.3.0` (`93ff76e`, green):** Bundled native `multistockfish`, Flopper `classify_modern`, 5-tab `Skills` sheet.
- **`v1.2.0` (`8566efe`, green):** Ported `Flopper1-1/chess-analyzer`, `vietan0/chess-game-review`, and `Ofir-Kabel/chess-coach`.
- **`v1.1.0` (`bfa80b0`, green):** 30+ repo audit, 25+ bug fixes, SM-2 drill scheduler.
- **Security cleanup (`462458b`):** Removed all 4 upstream Firebase client keys; strict CI secret scan passes with 0 exclusions.
- **`v1.0.0` (`9ae3cb5`, green):** Standalone Flutter **ChessMate** migrated onto `shadowblazeFX/ChessMate` `main`.
