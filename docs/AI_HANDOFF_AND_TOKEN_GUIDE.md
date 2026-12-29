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

- **Current Version:** `v1.7.0`
- **Repository:** `https://github.com/shadowblazeFX/ChessMate` (branch `main`; previous web app backed up on `legacy-web-backup`)
- **Android Package ID:** `com.shadowblazefx.chessmate` (independent from official Lichess)
- **App Display Name:** `ChessMate`
- **Latest Release:** `https://github.com/shadowblazeFX/ChessMate/releases/tag/v1.7.0` (built by `Build & Release APK`)
- **Actions Workflow:** `https://github.com/shadowblazeFX/ChessMate/actions/workflows/release_apk.yml`
- **APK Assets:** `ChessMate-v1.7.0-{universal,arm64-v8a,armeabi-v7a,x86_64}.apk` + `SHA256SUMS.txt`
- **Signing Cache Key:** `chessmate-ci-signing-key-v1` (fallback `lichess-mobile-ci-signing-key-v1`), `versionCode = 100000 + run_number`

### Compact File Map (Read ONLY what you need)

| File | Purpose |
| --- | --- |
| `lib/src/view/drills/coach_personas.dart` | **NEW (`v1.7.0`)**: 12 pure flat borderless vector **`FlatReviewBadge`** circles matching Video 1 identically (`#1BACA6` `!!`, `#5C8BB0` `!`, `#95BB4A` `★`, `#81B64C` thumbs-up, `#8FA86A` `✓`, `#A88865` open book, `#96AF8B` `→`, `#9B51E0` `!?`, `#F7C631` `?!`, `#E58F2A` `?`, `#EE6C4D` `✕`, `#CA3431` `??` — pure `#FFFFFF` vector glyphs, ZERO border/ring) + **4 custom-illustrated `CoachPersonality` avatars (`Coach Vishy`, `Coach David`, `Coach Maya`, `Coach Viktor`)** w/ unique colors, greetings & voice cadence factors |
| `lib/src/view/drills/chess_review_board_screen.dart` | Video 1 Game Review using `FlatReviewBadge` & `CoachAvatarWidget`, **strict real-sacrifice detection (`_detectTrueSacrifice` checking defenders & min attacker value, `!isRecapture`, no fake `!!`)**, tighter `great` thresholds, boosted Stockfish depths (`110/260/500/900ms`, real Stockfish eval on last book position + forced moves), **tactical proof line builder (capture + Stockfish refutation starting AFTER Brilliant/Great moves)**, inline **`Show`/`Hide` button & plain-English WHY line inside `_CoachBubble`**, plus Coach Personality switcher & `Save Mistakes` inside the Review menu sheet |
| `lib/src/view/drills/coach_mode_screen.dart` | Video 2 Play Coach using `FlatReviewBadge`, `CoachAvatarWidget` & **inline 4-avatar Coach selector** inside the `Play Coach` setup panel, strict non-fake live `brilliant`/`great` thresholds, per-coach voice rate cadence, bundled Stockfish `MultiPV=2` + 8-tier `100–2400` Elo ladder |
| `lib/src/view/settings/review_analysis_settings_screen.dart` | **Merged `Review, Coach & Board Settings` hub**: Coach Personality avatars, **curated 8-swatch Board Color picker** (`Green`, `Brown`, `Blue`, `Grey`, `Olive`, `Purple`, `Wood`, `Maple`) + All Themes & Piece Style, Stockfish Engine/Speed/Depth/MultiPV, Display & Opening Book toggles, and Voice Studio / NNUE / Sound links |
| `lib/src/view/settings/settings_screen.dart` | Consolidated top `ChessMate Review, Coach & Board` section with redundant duplicate `Voice Coach` and `Chess Engine` rows removed |
| `lib/src/view/more/import_pgn_screen.dart` | Editable PGN paste/editor + `.pgn` file picker with 1-tap **`Review with Coach`** (`ChessReviewBoardScreen`) + `Analysis Board` |
| `lib/src/view/drills/game_import_roadmap_screen.dart` | Lichess & Chess.com online match fetcher feeding into `ChessReviewBoardScreen` + direct PGN Import action |
| `lib/src/view/drills/opening_roadmap_data.dart` | 26 chess.js-verified popular openings & variations (10–11 full moves) |
| `lib/src/view/drills/opening_roadmap_screen.dart` | 3-tab Opening Studio with Popular Openings carousel, deep Move Tree, and speech-synced auto-demo |
| `lib/src/utils/studio_store.dart` | Persistent preferences (Coach personality, 8-tier Elo, Review Engine/Depth/MultiPV/Book/Arrows) + SM-2 Drill Deck |
| `lib/src/utils/voice_coach.dart` & `MainActivity.kt` | Mutually exclusive voice engine (`studio_ai` vs `hd_voice`) with natural cadence & stale-callback guard |
| `.github/workflows/release_apk.yml` | Strict secret scan (0 exclusions), monotonic `versionCode`, persistent CI signing keystore cache, `ChessMate-${TAG}-*.apk` release publisher |
| `docs/AI_HANDOFF_AND_TOKEN_GUIDE.md` | This persistent handoff & low-token guide |

---

## Section 3 [AUTO-UPDATE]

### Chat Summary & Milestone Log

- **`v1.7.0` (Current — Pure Flat Video 1 Vector Badges, Strict Real Brilliants + Proof Lines, 4 Coach Avatars & Merged Settings):**
  - **100% Video 1 Flat Borderless Move Icons (`FlatReviewBadge`):** Replaced all old dark-brown-outlined Flopper PNGs with crisp pure-vector borderless solid circles and pure `#FFFFFF` symbols (matching Video 1 identically on every DPI).
  - **Strict Real-Brilliant & Accurate Engine Review:**
    - Added `_detectTrueSacrifice(...)` checking actual enemy attackers vs friendly defenders, minimum attacker value (`minAtkVal + 120 < moverVal`), `!isRecapture`, and legal opponent capture verification — **eliminates fake `!!` on ordinary defended moves**.
    - Tightened `classify_modern` for both `brilliant` (requires top move, clear `>= 85cp` & `>= 6.5%` gap unless mate sac, `< 88%` prior wp) and `great` (removed loose `>= 3.0%` branches; requires genuine unique move gap).
    - Boosted Stockfish search accuracy (`fast: 110ms`, `balanced: 260ms`, `deep: 500ms`, `ultra: 900ms`, depth timeout `5.5s`) and fixed the **book-boundary eval jump** by evaluating the last book position & forced positions with real Stockfish.
  - **Brilliant / Great Tactical Proof Lines + Inline `Show` Button:** Added an inline `Show`/`Hide` button and plain-English explanation right inside the white Coach speech bubble. For `Brilliant` sacrifices, `Show` starts **after** the move, plays the **opponent's capture**, and demonstrates **Stockfish's winning refutation** step-by-step with plain-English notes. `Best` plays the best line from before the move.
  - **4 Distinct Coach Personalities & Custom Illustrated Avatars (`CoachAvatarWidget`):** Replaced generic `Icons.face_3_rounded` across both Game Review & Play Coach with **Coach Vishy** (`Tactical`), **Coach David** (`Mentor`), **Coach Maya** (`Opening`), and **Coach Viktor** (`Endgame`) — each with a unique illustrated bust portrait, accent color, greeting, and voice cadence factor. Added a 4-avatar picker right inside Play Coach setup and Review Menu.
  - **Bug Fixes & Merged Settings:** Merged duplicate Engine / Voice / Board Color options into one clean **`Review, Coach & Board Settings`** screen featuring a curated **8-swatch Board Color picker** (`Green`, `Brown`, `Blue`, `Grey`, `Olive`, `Purple`, `Wood`, `Maple`), removed duplicate top-level `Voice Coach` and `Chess Engine` rows in `SettingsScreen`, and surfaced `Save Mistakes to Notebook` inside the Review Menu sheet.
- **`v1.6.0` (`1614f90`, green):** Exact frame-by-frame matte dark UI match for both Game Review (Video 1) and Play Coach (Video 2).
- **`v1.5.0` (`7f5bf76`, green):** Borderless review icons, square box highlights, bundled Stockfish Coach with 8-tier Elo `Skill Level`, strict Brilliant check, and natural Coach voice defaults.
- **`v1.4.0` (`1fab645`, green):** Bundled all 12 Flopper PNG icons, exact `sym_order`, `ReviewAnalysisSettingsScreen`, unified `SettingsScreen`, editable `ImportPgnScreen`, Coach `Review Match` & `Share PGN`, and 10–11 move verified openings.
- **`v1.3.0` (`93ff76e`, green):** Bundled native `multistockfish` (MultiPV=2 single-pass), Flopper `classify_modern`, 5-tab `Skills` sheet, voice-conflict fixes, and speech-synced Opening demo.
- **`v1.2.0` (`8566efe`, green):** Ported `Flopper1-1/chess-analyzer`, `vietan0/chess-game-review`, and `Ofir-Kabel/chess-coach`.
- **`v1.1.0` (`bfa80b0`, green):** 30+ open-source chess repo audit, 25+ bug fixes, SM-2 drill scheduler.
- **Security cleanup (`462458b`):** Removed all 4 upstream Lichess public Firebase client keys; strict CI secret scan passes with 0 exclusions.
- **`v1.0.0` (`9ae3cb5`, green):** Standalone Flutter **ChessMate** migrated onto `shadowblazeFX/ChessMate` `main` (`legacy-web-backup` preserved).
