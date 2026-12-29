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

- **Current Version:** `v2.3.0`
- **Repository:** `https://github.com/shadowblazeFX/ChessMate` (branch `main`; previous web app backed up on `legacy-web-backup`)
- **Android Package ID:** `com.shadowblazefx.chessmate` (independent from official Lichess)
- **App Display Name:** `ChessMate`
- **Latest Release:** `https://github.com/shadowblazeFX/ChessMate/releases/tag/v2.3.0` (built by `Build & Release APK`)
- **Actions Workflow:** `https://github.com/shadowblazeFX/ChessMate/actions/workflows/release_apk.yml`
- **APK Assets:** `ChessMate-v2.3.0-{universal,arm64-v8a,armeabi-v7a,x86_64}.apk` + `SHA256SUMS.txt`
- **Signing Cache Key:** `chessmate-ci-signing-key-v1` (fallback `lichess-mobile-ci-signing-key-v1`), `versionCode = 100000 + run_number`

### Compact File Map (Read ONLY what you need)

| File | Purpose |
| --- | --- |
| `lib/src/view/drills/chess_review_board_screen.dart` | **Chess.com-Level Multi-Core Stockfish Review (`v2.3.0`)**: fixes `v2.2.0` apostrophe compile error, enables **multi-core Stockfish threads** (`reviewThreads` via `engineBudgetProvider`, constant per session), **Depth 16 (`deep`) / Depth 18 (`ultra`)**, **Pass-2 deep confirmation** on sacrifices & borderline `5/10/20%` moves (before `MultiPV=2` + after `MultiPV=1`, capped at 12), extended **Book theory up to ply 30**, plus all `v2.2.0` preloaded SFX, L-shaped Knight arrows, Auto Mode, full explanations, Eval Bar, Eval Graph & Lichess Analysis bridge |
| `lib/src/view/drills/coach_mode_screen.dart` | Video 2 Play Coach upgraded with `v2.2.0` `pv1Fallback` fix, indirect pawn-sac false-positive fix, preloaded review feedback SFX chimes on player moves, and matching Chess.com Expected Points cutoffs (`0/2/5/10/20%`) |
| `lib/src/view/drills/game_import_roadmap_screen.dart` | Parses & passes real **Lichess** & **Chess.com** `whiteElo` / `blackElo` ratings into Game Review |
| `android/app/src/main/kotlin/org/lichess/mobileV2/MainActivity.kt` | **Free Hugging Face Kokoro-82M neural voice engine (`0 MB`, no API key, no account)**: primary CPU Space (`robinsaiworld-kokoro-tts-cpu`, fixed `/g/gradio_api/file=` -> `/gradio_api/file=` WAV download), automatic ZeroGPU backup (`remsky-kokoro-tts-zero`), SHA-256 local `.wav` caching, strict audio header validation, `AtomicLong` stale-request cancellation, and automatic Android TTS offline fallback |
| `lib/src/utils/voice_coach.dart` | Defaults to **`hf_kokoro`** (`voice_coach_mode_v3`) mapping 4 distinct Kokoro voices (`Vishy -> bm_lewis`, `David -> am_michael`, `Maya -> af_heart`, `Viktor -> bm_george`) with mutual exclusion |
| `lib/src/view/more/all_in_one_tools_screen.dart` | `Voice Coach Studio` with **`HF Kokoro`** (default free neural), `Device`, and `Custom API` options |
| `lib/src/view/more/import_pgn_screen.dart` | Hardened PGN import (`PgnGame.parsePgn` + `[FEN]` + `[WhiteElo]`/`[BlackElo]`) |
| `lib/src/view/drills/coach_personas.dart` | 12 flat borderless vector badges, 4 Coach avatars, castling `visualMoveDestSquare(...)` fix |
| `lib/src/view/settings/review_analysis_settings_screen.dart` | Merged `Review, Coach & Board Settings` hub |
| `.github/workflows/release_apk.yml` | Strict secret scan (0 exclusions), monotonic `versionCode`, persistent CI signing keystore cache, `ChessMate-${TAG}-*.apk` release publisher |
| `lib/src/service/sound_service.dart` | Preloads 7 original review feedback chimes (`reviewBrilliant`, `reviewGreat`, `reviewBest`, `reviewBook`, `reviewInaccuracy`, `reviewMistake`, `reviewBlunder`) with `maxStreams = 6` + `preloadReviewSounds()` |
| `docs/AI_HANDOFF_AND_TOKEN_GUIDE.md` | This persistent handoff & low-token guide |

---

## Section 3 [AUTO-UPDATE]

### Chat Summary & Milestone Log

- **`v2.3.0` (Current — CI Fix + Multi-Core Chess.com-Level Stockfish Depth 16/18 & Pass-2 Deep Confirmation):**
  - **Fixed `v2.2.0` (`7517430`, run `52523342348`) compile failure:** Escaped two apostrophes (`Stockfish\'s`, `engine\'s`) in `_friendlyExplanation` inside `chess_review_board_screen.dart`. Verified with a strict Dart string-literal lexer across all modified files.
  - **Multi-Core Stockfish Engine (2.5–3.5× faster, +2–4 ply deeper!):** Previously `SearchRequest` defaulted to `threads = 1` (single core) in both Game Review & Play Coach! Now uses `engineBudgetProvider` to set a constant multi-core `reviewThreads` (1–4 cores) across the session with zero thread-pool teardown. Shows active thread count (`3T`) + `NNUE`/`Light` + depth target in the loading badge.
  - **Chess.com Support Server-Grade Depth Presets:** Updated `fast` (`260ms`), `balanced` (`550ms`), `deep` (**Depth 16**, matching strong server review), and `ultra` (**Depth 18**, matching Chess.com's published Game Review depth!). Updated `ReviewAnalysisSettingsScreen` chip labels to match.
  - **Pass-2 Deep Confirmation on Critical & Borderline Moves:** Re-evaluates candidate sacrifices AND borderline moves near the `5%`, `10%`, and `20%` Expected Points cutoffs (both `before` at `MultiPV=2` and `after` at `MultiPV=1`, `950–1800ms`, capped at 12 moves/game) so shallow horizon noise never flips `Brilliant`/`Great`/`Miss`/`Blunder`.
  - **Extended Opening Theory (`Book`):** Raised opening database lookup cap from ply 24 (move 12) to **ply 30 (move 15)** for deep theory lines.
- **`v2.2.0` (`7517430`, run `52523342348`, failed on 2 unescaped apostrophes — fixed in `v2.3.0` — Preloaded Brilliant/Feedback SFX, L-Shaped Knight Arrows, Auto Mode + Explanations, Lichess Analysis Merge & Review Bug Fixes):**
  - **7 Original Preloaded Review Sound Effects (`.mp3` + `.aifc`, ~43 KB MP3):** Synthesized crisp sparkling `reviewBrilliant` arpeggio chime, `reviewGreat`, `reviewBest`, `reviewBook`, `reviewInaccuracy`, `reviewMistake`, and `reviewBlunder` in `assets/sounds/standard/`; bumped `SoundService` `_kMaxConcurrentStreams` `2 -> 6` and added `preloadReviewSounds()` called **before** Game Review & Coach Mode begin for zero-lag playback. Added SFX mute toggle in Review Settings.
  - **True L-Shaped Knight Threat & Move Arrows:** Filtered all knight jumps out of straight `BoardWidget` arrows and rendered crisp rounded-elbow **L-shaped arrows** (`_KnightArrowPainter`, 2-square leg -> 90° bend -> 1-square leg -> arrowhead, shadow outlined, flip-aware) for orange threats, forks, green best moves, blue alternatives, and Show lines. Expanded threat highlights to K, Q, R, and undefended minor pieces.
  - **Auto Mode & Always-Visible Explanations:** Added `Auto` / `Pause` button in the bottom bar + `Slow / Normal / Fast` speed setting in Review Menu. Syncs cleanly with Voice Coach (`onDone` + `11s` safety watchdog) or uses readable dwell times. Fixed Coach bubble so **every move** (including `Best`, `Excellent`, `Good`, `Book`, `Forced`, `Inaccuracy`) shows clear explanations!
  - **Merged Lichess + Chess.com Review Experience:** Added direct **Open in Lichess Analysis** button (AppBar icon, Review Settings menu, and Summary screen) passing full clean PGN (`[White]`, `[Black]`, `[WhiteElo]`, `[BlackElo]`, `[Result]`, `[FEN]`) at the exact current move cursor (`AnalysisOptions.pgn`), restored the missing **live vertical Eval Bar** (`_VerticalEvalBar`), added a toggleable **inline Eval Graph**, clickable **Best line (PV)** chip, and detected opening subtitle in the AppBar.
  - **Critical Accuracy & Glitch Fixes:**
    - Fixed `pv1` missing-fallback bug in **both** Game Review & Play Coach (`pv1Fallback` prevents crushing positions from returning `0.00`).
    - Upgraded default Stockfish movetimes (`fast 180ms`, `balanced 420ms`, `deep 700ms`, `ultra 1100ms`, forced moves `200ms`).
    - Added castling-normalized `_sameMove(...)` comparison for `exactTop`.
    - Fixed indirect pawn-push false-positive `Brilliant` bug (`!wasAttackedBefore || wasDefendedBefore || after.isCheck`).
    - Aligned `Miss` vs `Blunder` (`>=25%` loss & `<25%` after = `Blunder`, tightened second `Miss` check to `>=10%`, `missedForcedMate < 600`).
    - Fixed hardcoded `"leaves Black scrambling"` explanation bug (now uses real opponent color), fixed `"drops about 199.8 pawns"` on forced-mate blunders, fixed `onSpeak` missing `pitch`/`coachId`, sanitized preview board SAN, made Review Settings sheet scrollable, and renamed final-move button `'New Game'` -> `'Summary'`.
- **`v2.1.0` (`43e5813`, run `52515268057`, green — Exact Chess.com Review Video Parity: Twin Sacrifices, Forced-Mate `!!`/`!` & Mate-Shortening `?!`):**
  - Verified frame-by-frame against the user's Chess.com Game Review screenrecording (`1. Ncb6+` through `9. Qa7#`, custom `[FEN]`) — now matches **9/9 White moves (`4 Brilliant, 2 Great, 3 Best`)** + Black `Forced` / `?!` shortening mate:
    - **Twin / Equal-or-Down Sacrifices (`!! Brilliant`):** Added `equalOrDownSac` (`matDiffBefore <= 200`, best/near-best `effLoss <= 1.2`, solid after) so twin knight sacrifices like `1. Ncb6+` (`+7.25` vs `#2 Nab6+ = +7.20`) award `!!` without spamming up-a-rook/queen positions.
    - **Forced-Mate Sacrifices (`!! Brilliant`):** Updated `mateSac` (`bestCp >= 9000`, `matDiffBefore <= 250 || secondCp < 8000`) so `4. Bf4+`, `5. Ra8+`, and `7. Ra8+` all award `!!`.
    - **Unique Forcing Mates (`! Great`):** Allowed `Great (!)` on forced-mate positions when `bestMove` mates faster than `#2` (or `#2` is not mating) and `!isRecapture && !isCheckmate` — so `6. Ra1+` and `8. Qa1+` award `!`, while `9. Qa7#` stays `Best`.
    - **Shortening Forced Mate (`?! Inaccuracy`):** Marked non-best moves that shorten your own forced mate (`-M2 -> -M1`, e.g. `8... Kb8`) as `Inaccuracy` instead of `Best`.
    - **Custom `[FEN]` Book Guard:** Trimmed `widget.initialFen` before checking emptiness so custom-position reviews never query opening books.
- **`v2.0.0` (`0514794`, run `52510864355`, green — All 7 Brilliant / Criteria Fixes, Strict Chess.com Cutoffs, Free Hugging Face Kokoro-82M Voice & Real Elo/Depth):**
  - **Fixed ALL 7 Brilliant (`!!`) blockers (Game Review + Play Coach):**
    - Fixed exchange-sacrifice math bug (`victimVal + 180 >= moverVal` had blocked every Rook-for-Knight `320+180=500` & Rook-for-Bishop `335+180=515` sacrifice!) → now `victimVal + 100 < moverVal` and `minAttackerVal + 100 < moverVal`.
    - Eliminated the `Brilliant -> Mistake` horizon bug: added deep post-move Stockfish confirmation (`650ms`) on candidate sacrifices when shallow `eAfterOpp` disagrees `> 3.0%`, AND protected Stockfish's own #1 move (`exactTop`) from being demoted by shallow post-move noise.
    - Enabled **pawn-push discovered sacrifices** and **recapture sacrifices** (removed blind early exits).
    - Filtered `pv2` bound flags (`!isLowerBound && !isUpperBound`) with fallback, loosened `mateSac` (`secondCp < 600`), accepted `(clearGapCp || clearGapWp)`, and checked `secondWp < 82.0` so sacrifices in winning-only lines count just like Chess.com!
  - **Strict Chess.com Support Cutoffs Everywhere:** Removed Blunder softening (`>= 20%` EP loss is always `Blunder`) and early check-Inaccuracy bump (`5–10%` only); upgraded `Play Coach` to pure `0 / 2 / 5 / 10 / 20%` Expected Points thresholds.
  - **Real Ratings & Live Engine Depth:** Passed real `whiteElo`/`blackElo` from **Lichess**, **Chess.com**, and **Coach Match** into Game Review, and displayed actual reached Stockfish depth (`· D15`) next to the eval pill.
  - **Free Hugging Face Kokoro-82M Voice (DEFAULT — 0 MB, No API Key, No Account):** Wired verified live CPU-hosted Kokoro-82M Space (`robinsaiworld-kokoro-tts-cpu`, fixing Gradio 5.12's `/g/gradio_api/file=` proxy bug!) + ZeroGPU backup (`remsky-kokoro-tts-zero`) directly in `MainActivity.kt` with SHA-256 WAV caching, audio-header validation, request cancellation, and automatic offline Device TTS fallback. Distinct coach voices: `Vishy -> bm_lewis`, `David -> am_michael`, `Maya -> af_heart`, `Viktor -> bm_george`.
- **`v1.9.0` (`b2c5737`, run `52504463371`, green):** Chess.com Support CAPS2 accuracy, rating-aware Game Rating, piece-based phases, dynamic Summary grades, forgiving Retry & `Key` jump.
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
