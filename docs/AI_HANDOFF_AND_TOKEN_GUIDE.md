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

- **Current Version:** `v1.2.0`
- **Repository:** `https://github.com/shadowblazeFX/ChessMate` (branch `main`; previous web app backed up on `legacy-web-backup`)
- **Android Package ID:** `com.shadowblazefx.chessmate` (independent from official Lichess)
- **App Display Name:** `ChessMate`
- **Latest Release:** `https://github.com/shadowblazeFX/ChessMate/releases/tag/v1.2.0` (built by `Build & Release APK`)
- **Actions Workflow:** `https://github.com/shadowblazeFX/ChessMate/actions/workflows/release_apk.yml`
- **APK Assets:** `ChessMate-v1.2.0-{universal,arm64-v8a,armeabi-v7a,x86_64}.apk` + `SHA256SUMS.txt`
- **Signing Cache Key:** `chessmate-ci-signing-key-v1` (fallback `lichess-mobile-ci-signing-key-v1`), `versionCode = 100000 + run_number`

### Compact File Map (Read ONLY what you need)
| File | Purpose |
| --- | --- |
| `lib/src/view/drills/chess_review_board_screen.dart` | 11-type Chess.com-style Game Review (incl. purple `Tricky !?`, white-bordered Book icon, pulse-burst animations, 2-ply quiescence engine, toggleable green suggestion arrow, 11-row summary table) |
| `lib/src/view/drills/opening_roadmap_screen.dart` | 3-tab Chessbook/Lotus Opening Studio: `0=Chapters` (5 chapters w/ mastery bars + inline Learn/Drill/Coach), `1=Move Tree` (live board + green arrow + instant Drill/Save/Coach), `2=Explore & Deck` (3,600+ ECO DB + saved Drill Deck) |
| `lib/src/view/drills/opening_roadmap_data.dart` | 26 chess.js-verified roadmap lines across 4 styles (Aggressive, Classical, Dynamic, Positional) |
| `lib/src/view/drills/coach_mode_screen.dart` | Dr. Wolf offline-first Coach Mode (player-move voice by default, square control highlights, blue defense arrow, `Tricky !?` badge, white-bordered Book pill, green Opening Guide arrow, live eval bar, Prev/Next/Live nav) |
| `lib/src/view/drills/game_import_roadmap_screen.dart` | Public Lichess & Chess.com game fetcher feeding into `ChessReviewBoardScreen` & Opening Drill Deck |
| `lib/src/view/more/all_in_one_tools_screen.dart` | `ChessMate Studio` hub organizing Coaching, Openings/Tree, Drills, Media (outside Learn), Board & Style |
| `lib/src/view/more/video_library_screen.dart` | 32 verified YouTube chess lessons + live 8-channel RSS loader using `InAppVideoPlayerScreen` |
| `lib/src/binding/binding_play.dart` | Guarded `Firebase.initializeApp(...)` so standalone `com.shadowblazefx.chessmate` boots cleanly without matching Firebase config |
| `android/app/build.gradle.kts` | `applicationId = "com.shadowblazefx.chessmate"`, `namespace = "org.lichess.mobileV2"`, conditional Firebase/Crashlytics plugins |
| `android/app/src/main/res/values/strings.xml` | `app_name = ChessMate` |
| `.github/workflows/release_apk.yml` | Secret scan, monotonic `versionCode`, persistent CI signing keystore cache, `LICHESS_HOST=lichess.org`, `ChessMate-${TAG}-*.apk` release publisher |
| `docs/AI_HANDOFF_AND_TOKEN_GUIDE.md` | This persistent handoff & low-token guide |

---

## Section 3 [AUTO-UPDATE]

### Chat Summary & Milestone Log
- **`v1.2.0` (Current — Deep Integration of 3 User-Requested Repos):** Read `Flopper1-1/chess-analyzer` (`classify.py`, `accuracy.py`, `ratings.py`), `vietan0/chess-game-review` (`EvalGraph.tsx`), and `Ofir-Kabel/chess-coach` (`explain.py`, `training.py`). Added **Estimated Game Rating (Elo)** for White & Black, **interactive tap-to-jump Evaluation Graph** with move markers, **Opening / Middlegame / Endgame phase accuracy breakdown**, **Chess Principle tag & 1-line lesson** on every reviewed move, **deadzone-dampened eval bar scaling**, **true `fork_targets` detector**, **stricter `Tricky (!?)` archetype detection** (`mate_threat`/`sacrifice`/`fork`/`trap`), **brilliant underpromotion detection**, **1-tap Save All Mistakes to Blunder Notebook**, Coach principle cues, and fixed `_onRetryMove` promotion comparison.
- **`v1.2.0` (Current — 30+ Repo Audit & 28 Real Bug Fixes):** Researched 30+ open-source chess repos (`lila`, `en-croissant`, `open-brilly-finder`, `Chess-Review`, `Brilliant-Chess`, `opening-gym`, `tabia`, `listudy`, `Chessbook`, `flawchess`, `blunderstudy`, `chessgy`, etc.). Fixed **28 real bugs**: official **Lichess Win% logistic accuracy & harmonic blend**, winDrop-based move classification, searched eval bars (not 0-ply static!) in Review & Coach, **2-ply quiescence search in Coach Mode**, exact pawn `promotion` checks everywhere (Review, Coach, Opening Trainer, Move Tree), knight underpromotions in Review, Opening Guide green arrow bound to `_playerSide` (not flipped `_orientation`), `_queryTree` async race guard, Drills Hub board lock during 420ms opponent reply, `Chess.com` `User-Agent`/`429`/draw parser/nested PGN stripper, `mounted` safety fix in importer, `StudioStore` safe `jsonDecode` + **SM-2 spaced-repetition scheduler**, `VoiceCoach` 25s watchdog + speech sanitizer, and `ChessMate Studio` comment polish.
- **`v1.2.0` security cleanup:** Removed all 4 upstream Lichess public Firebase client keys (`lib/firebase_options.dart`, `lib/firebase_options_dev.dart`, `android/app/google-services.json`, `android/app/src/debug/google-services.json`) so GitHub Secret Scanning shows zero alerts; replaced with empty `--dart-define` stubs.
- **`v1.2.0` (Current — `shadowblazeFX/ChessMate`):** Migrated standalone Flutter **ChessMate** app onto **`shadowblazeFX/ChessMate` `main`** (previous web app preserved safely on branch `legacy-web-backup`), updated `docs/AI_HANDOFF_AND_TOKEN_GUIDE.md` Sections 2 & 3 (Section 1 untouched), and triggered official **`v1.2.0`** APK release (`ChessMate-v1.2.0-*.apk`).
- **`v0.34.0` (`ff227dc` on `shadowblazeFX/mobile`):** Rebranded Android app to standalone **`ChessMate`** (`com.shadowblazefx.chessmate`, guarded Firebase plugins). Upgraded `ChessReviewBoardScreen` to **11 Chess.com-style badges** incl. purple **`Tricky` (`!?`)**, white-bordered **Book icon**, **pulse-burst animations** (Brilliant/Great/Tricky), deeper **2-ply quiescence search**, and **green suggestion arrow directly on the board**. Rebuilt `OpeningRoadmapScreen` into **3 integrated tabs** (`Chapters` with mastery bars & inline Learn → Drill → Coach, `Move Tree` with live board + green arrow, `Explore & Deck`). Added `Tricky !?`, white-bordered Book pill, and green Opening Guide arrow to `CoachModeScreen`. Created `docs/AI_HANDOFF_AND_TOKEN_GUIDE.md`.
- **`v0.33.6` (`3ada3ca`, green):** Added `ChessReviewBoardScreen`, Dr. Wolf offline-first Coach Mode, Easy Opening Guide, 32 verified YouTube videos + live 8-channel RSS in `VideoLibraryScreen`, and persistent CI keystore via `actions/cache@v5`.
- **`v0.33.5` (`b17f954`, green):** Fixed Coach voice cutoff (Android `AudioFocusRequest` + queued chunking), added Opening Tree & Lichess/Chess.com game fetcher, kept Learn tab video-free, switched to monotonic `versionCode = 100000 + run_number`.
- **`v0.33.4` (`5ddf55f`, green):** Fixed online Lichess loading (`LICHESS_HOST=lichess.org`, `cronetHttpNoPlay=true`), added 26-line `opening_roadmap_data.dart`, `opening_roadmap_screen.dart`, `coach_mode_screen.dart`, 5-section Studio hub, and CI secret scan.
