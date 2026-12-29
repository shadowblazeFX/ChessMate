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

- **Current Version:** `v1.6.0`
- **Repository:** `https://github.com/shadowblazeFX/ChessMate` (branch `main`; previous web app backed up on `legacy-web-backup`)
- **Android Package ID:** `com.shadowblazefx.chessmate` (independent from official Lichess)
- **App Display Name:** `ChessMate`
- **Latest Release:** `https://github.com/shadowblazeFX/ChessMate/releases/tag/v1.6.0` (built by `Build & Release APK`)
- **Actions Workflow:** `https://github.com/shadowblazeFX/ChessMate/actions/workflows/release_apk.yml`
- **APK Assets:** `ChessMate-v1.6.0-{universal,arm64-v8a,armeabi-v7a,x86_64}.apk` + `SHA256SUMS.txt`
- **Signing Cache Key:** `chessmate-ci-signing-key-v1` (fallback `lichess-mobile-ci-signing-key-v1`), `versionCode = 100000 + run_number`

### Compact File Map (Read ONLY what you need)

| File | Purpose |
| --- | --- |
| `assets/images/review/*.png` | Exact 12 512x512 icons copied from `Flopper1-1/chess-analyzer` (`brilliant`, `great_find`, `tricky`, `best`, `excellent`, `good`, `book`, `incorrect` [miss], `inaccuracy`, `mistake`, `blunder`, `forced`) |
| `lib/src/view/drills/chess_review_board_screen.dart` | **Video 1 100% layout match** — matte dark `#302E2B` / `#262421` theme, Loading screen (trivia bubble + **full-width board** + flat white progress bar), Summary screen (eval graph, Players avatar boxes, **white vs dark Accuracy boxes**, 6 compact rows expandable via chevron `⌄` to all 12 Flopper rows, Opening/Tactics/Strategy checkmarks, `Start Review`/`Continue Review`), Move-by-Move screen (**full-width edge-to-edge board**, NO vertical eval bar, flat square box highlights, borderless Flopper icons + label popup, white bubble w/ left tail pointer, white-underlined move ticker, `Show`/`Hide` \| `Best` \| `Skills` \| `Retry` \| green `Next`/`Resume`/`New Game`) |
| `lib/src/view/drills/coach_mode_screen.dart` | **Video 2 100% layout match** + **real bundled Stockfish Latest/Light** (`MultiPV=2` full-strength analyst + `Skill Level` 0–20 across 8-tier `100–2400` Elo ladder): inline **`Play Coach` setup screen** over board (Elo dropdown + White/Random/Black piece buttons + green `Play`), **horizontal slim Eval Bar**, **2 stacked Coach speech bubbles** (faded previous + crisp white newest w/ tail), **top blunder action bar (`Continue` / green `Retry`)** + orange threat arrow, **full-width edge-to-edge board** w/ flat square highlights & borderless Flopper badge, material diff strip, white-underlined move ticker, 4-button bottom bar (`Options` \| `Abort`/`Resign` \| 3-stage `Hint` \| `Undo`), and Video 2 **Match Complete card** (`You Beat Coach!`, 3 Flopper counts, green `Game Review`, `New Game` / `Rematch`) |
| `lib/src/view/settings/review_analysis_settings_screen.dart` | Unified Review Engine (`Auto`/`Latest`/`Light`/`Fast`), Depth/Speed (`Fast`/`Balanced`/`Deep`/`Ultra`/`Fixed Depth 8–18`), MultiPV (`1–3`), Eval Bar, Badges, Green Arrow, Book & Voice toggles + links to Lichess Engine/Sound/Board |
| `lib/src/view/settings/settings_screen.dart` | Combined Lichess Settings + top `ChessMate Review, Coach & Analysis` section |
| `lib/src/view/more/import_pgn_screen.dart` | Editable PGN paste/editor + `.pgn` file picker with 1-tap **`Review with Coach`** (`ChessReviewBoardScreen`) + `Analysis Board` |
| `lib/src/view/drills/game_import_roadmap_screen.dart` | Lichess & Chess.com online match fetcher feeding into `ChessReviewBoardScreen` + direct PGN Import action (`initialTab: 2` fix) |
| `lib/src/view/drills/opening_roadmap_data.dart` | 26 chess.js-verified popular openings & variations extended to **10–11 full moves (20–22 plies!)** + 4 new classic mainlines |
| `lib/src/view/drills/opening_roadmap_screen.dart` | 3-tab Opening Studio with **Popular Openings & Variations (10–11 moves)** carousel + Move Tree deep 10–11m starter chips & clickable loaded-line move strip + speech-synced auto-demo |
| `lib/src/utils/studio_store.dart` | Persistent preferences (incl. Coach 8-tier Elo `getCoachLevelId`, Review Engine, Depth Mode, Fixed Depth, MultiPV, Book, Green Arrow) + SM-2 Drill Deck |
| `lib/src/utils/voice_coach.dart` & `MainActivity.kt` | Mutually exclusive voice engine (`studio_ai` vs `hd_voice`) with natural cadence defaults (`rate: 0.98`, `pitch: 1.0`, em-dash pauses) & `activeUtteranceGroup` stale-callback guard |
| `.github/workflows/release_apk.yml` | Strict secret scan (0 exclusions), monotonic `versionCode`, persistent CI signing keystore cache, `ChessMate-${TAG}-*.apk` release publisher |
| `docs/AI_HANDOFF_AND_TOKEN_GUIDE.md` | This persistent handoff & low-token guide |

---

## Section 3 [AUTO-UPDATE]

### Chat Summary & Milestone Log

- **`v1.6.0` (Current — Exact Frame-by-Frame Match for Both Reference Videos):**
  - Rebuilt **`ChessReviewBoardScreen`** (`Game Review`) directly from extracted frames of Video 1 (`#302E2B` / `#262421` matte dark theme):
    - **Loading Screen:** Coach trivia bubble w/ tail pointer + **full-width edge-to-edge board** showing the game's final position + flat white progress bar (`0% → 100%`).
    - **Summary Screen:** Eval graph + `Players` avatar boxes + **white vs dark `Accuracy` boxes** + default 6-row table (`Brilliant`, `Great`, `Best`, `Mistake`, `Miss`, `Blunder`) expandable via chevron `⌄` to all 12 exact Flopper rows + `Opening` / `Tactics` / `Strategy` green checkmarks + full-width green **`Start Review` / `Continue Review`**.
    - **Move-by-Move Screen:** **Full-width edge-to-edge board** (no vertical eval bar!), flat translucent square highlights on both `from` & `to`, borderless Flopper PNG badges + square `Brilliant` / `Great Move` pop-up label, single-line white speech bubble w/ tail pointer + eval pill, white-underlined move ticker, and exact bottom bar (`Show`/`Hide` \| `Best` \| `Skills` \| `Retry` \| green `Next`/`Resume`/`New Game`).
  - Rebuilt **`CoachModeScreen`** (`Play Coach`) directly from extracted frames of Video 2 while keeping bundled **Stockfish Latest/Light** + **8-tier Elo `Skill Level`**:
    - Inline **`Play Coach` setup screen** right over the chessboard (Elo dropdown `100–2400` + White/Random/Black piece buttons + green `Play`).
    - **Horizontal slim Eval Bar** below the header + **2 stacked Coach speech bubbles** (previous faded grey + newest crisp white w/ left tail pointer).
    - **Top blunder bar** flipping cleanly to **`Continue` / green `Retry`** + orange threat arrow + `??` badge.
    - **Full-width edge-to-edge board** + flat square highlights + borderless Flopper badge + material diff strip + white-underlined move ticker + fixed 4-button bottom bar (`Options` \| `Abort`/`Resign` \| **3-stage progressive `Hint`** \| `Undo`).
    - Video 2 **Match Complete card** (`You Beat Coach!`, share/audio icons, Coach bubble, 3 Flopper PNG counts, green `★ Game Review`, `New Game` / `Rematch` — zero paywall/ads).
- **`v1.5.0` (`7f5bf76`, green):** Borderless review icons, square box highlights, bundled Stockfish Coach with 8-tier Elo `Skill Level`, strict Brilliant check, and natural Coach voice defaults.
- **`v1.4.0` (`1fab645`, green):** Bundled all 12 exact 512x512 Flopper PNG icons, exact `sym_order`, `ReviewAnalysisSettingsScreen`, unified `SettingsScreen`, editable `ImportPgnScreen`, Coach `Review Match` & `Share PGN`, and 10–11 move verified openings.
- **`v1.3.0` (`93ff76e`, green):** Bundled native `multistockfish` (MultiPV=2 single-pass), Flopper `classify_modern`, 5-tab `Skills` sheet, voice-conflict fixes, and speech-synced Opening demo.
- **`v1.2.0` (`8566efe`, green):** Ported `Flopper1-1/chess-analyzer`, `vietan0/chess-game-review`, and `Ofir-Kabel/chess-coach`.
- **`v1.1.0` (`bfa80b0`, green):** 30+ open-source chess repo audit, 25+ bug fixes, SM-2 drill scheduler.
- **Security cleanup (`462458b`):** Removed all 4 upstream Lichess public Firebase client keys; strict CI secret scan passes with 0 exclusions.
- **`v1.0.0` (`9ae3cb5`, green):** Standalone Flutter **ChessMate** migrated onto `shadowblazeFX/ChessMate` `main` (`legacy-web-backup` preserved).
