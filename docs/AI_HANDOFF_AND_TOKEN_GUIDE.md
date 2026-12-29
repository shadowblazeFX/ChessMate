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

- **Current Version:** `v1.3.0`
- **Repository:** `https://github.com/shadowblazeFX/ChessMate` (branch `main`; previous web app backed up on `legacy-web-backup`)
- **Android Package ID:** `com.shadowblazefx.chessmate` (independent from official Lichess)
- **App Display Name:** `ChessMate`
- **Latest Release:** `https://github.com/shadowblazeFX/ChessMate/releases/tag/v1.3.0` (built by `Build & Release APK`)
- **Actions Workflow:** `https://github.com/shadowblazeFX/ChessMate/actions/workflows/release_apk.yml`
- **APK Assets:** `ChessMate-v1.3.0-{universal,arm64-v8a,armeabi-v7a,x86_64}.apk` + `SHA256SUMS.txt`
- **Signing Cache Key:** `chessmate-ci-signing-key-v1` (fallback `lichess-mobile-ci-signing-key-v1`), `versionCode = 100000 + run_number`

### Compact File Map (Read ONLY what you need)

| File | Purpose |
| --- | --- |
| `lib/src/view/drills/chess_review_board_screen.dart` | Video-matched 12-type Game Review (bundled native **Stockfish NNUE/Light** MultiPV=2 single-pass engine + fallback, exact `Flopper1-1/chess-analyzer` `classify_modern` incl. `Forced →`, Loading Trivia/Summary/Move-by-Move screens, pop-in white-bordered badges, floating label pills, square tint, orange/green/blue arrows, `Show`/`Resume` PV playback, `Retry`/`Best`, `Skills` 5-tab sheet, Eval Graph, Est. Elo) |
| `lib/src/view/drills/opening_roadmap_screen.dart` | 3-tab Chessbook/Lotus Opening Studio with speech-synchronized `OpeningTrainerScreen` auto-demo (waits for voice `onDone` + dynamic fallback timeout), manual-step pause, tab-switch `VoiceCoach.stop()` |
| `lib/src/view/drills/opening_roadmap_data.dart` | 26 chess.js-verified roadmap lines across 4 styles (Aggressive, Classical, Dynamic, Positional) |
| `lib/src/view/drills/coach_mode_screen.dart` | Dr. Wolf offline-first Coach Mode (stops voice cleanly on `dispose()`, player-move voice default, square control highlights, blue defense arrow, `Tricky !?` badge, green Opening Guide arrow, live eval bar, Prev/Next/Live nav) |
| `lib/src/utils/voice_coach.dart` | Mutually exclusive voice coach (`studio_ai` vs `hd_voice`) with `_speakSeq` race guard, clean model switching, and scoped listener ownership |
| `android/app/src/main/kotlin/org/lichess/mobileV2/MainActivity.kt` | Android TTS + Gemini cloud `MediaPlayer` bridge with `activeUtteranceGroup` stale-callback guard, non-clobbering cloud playback check, and immediate TTS stop on cloud speech |
| `lib/src/view/drills/game_import_roadmap_screen.dart` | Public Lichess & Chess.com game fetcher feeding into `ChessReviewBoardScreen` & Opening Drill Deck |
| `lib/src/view/more/all_in_one_tools_screen.dart` | `ChessMate Studio` hub organizing Coaching, Openings/Tree, Drills, Media (outside Learn), Board & Style |
| `lib/src/view/more/video_library_screen.dart` | 32 verified YouTube chess lessons + live 8-channel RSS loader using `InAppVideoPlayerScreen` |
| `lib/src/binding/binding_play.dart` | Guarded `Firebase.initializeApp(...)` so standalone `com.shadowblazefx.chessmate` boots cleanly without matching Firebase config |
| `.github/workflows/release_apk.yml` | Strict secret scan (0 exclusions), monotonic `versionCode`, persistent CI signing keystore cache, `LICHESS_HOST=lichess.org`, `ChessMate-${TAG}-*.apk` release publisher |
| `docs/AI_HANDOFF_AND_TOKEN_GUIDE.md` | This persistent handoff & low-token guide |

---

## Section 3 [AUTO-UPDATE]

### Chat Summary & Milestone Log

- **`v1.3.0` (Current — Real Stockfish Review + Exact Video Animations + Voice Conflict Fixes):**
  - Wired **bundled native `multistockfish` (`StockfishSpec.latest` / `StockfishSpec.light`)** directly into `ChessReviewBoardScreen` with **MultiPV=2 single-pass evaluation** (skipping book & forced single-legal positions, adaptive `55–95ms` movetime, clean fallback to quiescence engine).
  - Ported exact **`Flopper1-1/chess-analyzer` `classify_modern`** (`calibrate_cp`, piecewise `expected_points_pct`, `raw_move_accuracy` anchors, 12 classifications including **`Forced` (`→`)**, `Brilliant` (`!!`), `Great` (`!`), `Best` (`★`), `Excellent`, `Good` (`✓`), `Book`, `Tricky` (`!?`), `Inaccuracy` (`?!`), `Mistake` (`?`), `Miss` (`✕`), `Blunder` (`??`)).
  - Rebuilt `ChessReviewBoardScreen` to match the uploaded **Chess.com Game Review video** (ad-free, zero paywalls): **Loading screen** (Coach trivia bubble + bottom progress bar), **Summary Report** (spoken coach summary, interactive Eval Graph, boxed Accuracy & Est. Elo, expandable 12-row count table, phase checkmarks, Save Mistakes + Coach Mode, big green `Start Review`), **Move-by-Move screen** (top Coach bubble with inline mini badge + verdict + eval pill, colored square tint, pop-in white-bordered badges, expanding radial pulse + animated floating label pills, orange/green/blue arrows, auto-scrolling move strip with `<` / `>` chevrons, bottom bar with **`Show`/`Resume`** live PV playback, **`Retry`/`Best`**, **`Skills`** 5-tab progress sheet, and big green **`Next >`** button).
  - **Fixed 5 voice-model conflicts & opening flow** across `MainActivity.kt`, `voice_coach.dart`, `coach_mode_screen.dart`, and `opening_roadmap_screen.dart`: `activeUtteranceGroup` discards stale flushed-utterance callbacks, mutual exclusion prevents `studio_ai` and `hd_voice` overlapping, `OpeningTrainerScreen` auto-demo now waits for voice `onDone` (+ dynamic fallback timeout) instead of cutting off narration at 3.4s, manual demo buttons pause auto-play, and leaving tabs/screens stops voice immediately.
- **`v1.2.0` (`8566efe`, green):** Ported `Flopper1-1/chess-analyzer`, `vietan0/chess-game-review`, and `Ofir-Kabel/chess-coach` (Est. Elo, interactive Eval Graph, Opening/Middle/Endgame phase accuracy, deadzone eval bar, `fork_targets`, `Tricky !?` geometry guards, brilliant underpromotion, 1-tap Save All Mistakes, `_onRetryMove` promotion fix).
- **`v1.1.0` (`bfa80b0`, green):** 30+ open-source chess repo audit, 25+ bug fixes (Lichess Win% curve, searched eval bars, quiescence Coach, promotion checks, `_querySeq` race guard, Chess.com UA/429/draw fixes, SM-2 drill scheduler).
- **Security cleanup (`462458b`):** Removed all 4 upstream Lichess public Firebase client keys; strict CI secret scan passes with 0 exclusions.
- **`v1.0.0` (`9ae3cb5`, green):** Standalone Flutter **ChessMate** migrated onto `shadowblazeFX/ChessMate` `main` (previous web app preserved safely on branch `legacy-web-backup`).
