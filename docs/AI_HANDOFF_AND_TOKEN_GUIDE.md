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

- **Current Version:** `v1.8.0`
- **Repository:** `https://github.com/shadowblazeFX/ChessMate` (branch `main`; previous web app backed up on `legacy-web-backup`)
- **Android Package ID:** `com.shadowblazefx.chessmate` (independent from official Lichess)
- **App Display Name:** `ChessMate`
- **Latest Release:** `https://github.com/shadowblazeFX/ChessMate/releases/tag/v1.8.0` (built by `Build & Release APK`)
- **Actions Workflow:** `https://github.com/shadowblazeFX/ChessMate/actions/workflows/release_apk.yml`
- **APK Assets:** `ChessMate-v1.8.0-{universal,arm64-v8a,armeabi-v7a,x86_64}.apk` + `SHA256SUMS.txt`
- **Signing Cache Key:** `chessmate-ci-signing-key-v1` (fallback `lichess-mobile-ci-signing-key-v1`), `versionCode = 100000 + run_number`

### Compact File Map (Read ONLY what you need)

| File | Purpose |
| --- | --- |
| `lib/src/view/drills/coach_personas.dart` | 12 pure flat borderless vector `FlatReviewBadge` circles matching Video 1, 4 custom-illustrated `CoachPersonality` avatars (`Coach Vishy`, `Coach David`, `Coach Maya`, `Coach Viktor`) with distinct `voicePitch` & `voiceRateFactor`, plus **`visualMoveDestSquare(...)`** fixing castling badge/highlight placement (`e1h1 -> g1`, `e1a1 -> c1`) |
| `lib/src/view/drills/chess_review_board_screen.dart` | Video 1 Game Review supporting **`initialFen`** + sanitized PGN moves, **manual step-by-step interactive `Show` mode (NO auto-play!) with clickable move chips + `‹ / ›` buttons inside `_CoachBubble`**, trap/punishment proof lines (**Brilliant** sac capture → refutation, **Tricky** bait capture → punishment, **Blunder/Mistake** opponent's punishment from `after`, **Miss** best tactic from `before`), strict rare `Tricky` criteria, and castling badge fix |
| `lib/src/view/drills/coach_mode_screen.dart` | Video 2 Play Coach with **unlocked pieces during caught blunder** (drag a replacement move anytime OR tap `Retry`/`Continue`), **Retry blunder restores `_lastQuality`** (never mislabels prior move as blunder!), castling badge fix via `visualMoveDestSquare`, rare `Tricky` criteria, and distinct per-coach voice calls |
| `lib/src/view/more/import_pgn_screen.dart` | Hardened PGN import using **`PgnGame.parsePgn`** + fallback stripping BOM/CRLF/`;` comments/`{}`/`()`/NAGs/trailing `!?`/`0-0->O-O` + **`[FEN]` custom position** support |
| `lib/src/utils/voice_coach.dart` & `MainActivity.kt` | **Distinct per-coach neural/network Android voices (zero API key required!)** matching country accent (`en-IN`, `en-US`, `en-GB`), gender (male/female), distinct voice index fallback, and tailored pitch/rate |
| `lib/src/view/settings/review_analysis_settings_screen.dart` | Merged `Review, Coach & Board Settings` hub with 4 Coach avatars, 8-swatch Board Color picker, Piece Style, Engine/Depth/MultiPV, Display & Audio |
| `lib/src/view/settings/settings_screen.dart` | Consolidated top `ChessMate Review, Coach & Board` section |
| `.github/workflows/release_apk.yml` | Strict secret scan (0 exclusions), monotonic `versionCode`, persistent CI signing keystore cache, `ChessMate-${TAG}-*.apk` release publisher |
| `docs/AI_HANDOFF_AND_TOKEN_GUIDE.md` | This persistent handoff & low-token guide |

---

## Section 3 [AUTO-UPDATE]

### Chat Summary & Milestone Log

- **`v1.8.0` (Current — Castling/Retry/Blunder Glitches, Manual Clickable Trap `Show` Dialogue, Hardened PGN Review, Rare `Tricky` & Distinct No-API Coach Voices):**
  - **Fixed Move Feedback Glitches:**
    - **Retry Blunder bug:** `_takeBackPendingBlunder` now restores `_lastQuality = _history.last.quality` (and `_pendingBlunder` never overwrites `_lastQuality` until you tap `Continue`), so retrying a blunder NEVER marks the previous move red.
    - **Pieces locked on blunder bug:** `_canPlayerMove` stays unlocked during a caught blunder so you can drag a better replacement move immediately (clearing `_pendingBlunder` cleanly) OR tap `Retry` / `Continue`.
    - **Castling badge misplacement bug:** Added shared `visualMoveDestSquare(before, move)` mapping dartchess king-to-rook castling moves (`e1h1`/`e1a1`/`e8h8`/`e8a8`) to the real king squares (`g1`/`c1`/`g8`/`c8`) in both Game Review and Play Coach.
  - **Manual Step-by-Step `Show` Dialogue + Trap/Punishment Lines:**
    - Removed auto-advance timer from `Show`; beginners click **move chips (`1. ...`, `2. ...`)** or **`‹` / `›`** buttons right inside the Coach bubble to step through one move at a time with orange arrows and per-step explanations.
    - `Show` now demonstrates **what actually happens**: **Brilliant** (capture → winning refutation), **Tricky** (trap bait capture → punishment), **Blunder / Mistake** (opponent's punishment starting AFTER the blunder — while `Best` shows the stronger move from `before`), and **Miss** (missed tactic from `before`).
  - **Fixed PGN / Custom Game Review:** Upgraded `ImportPgnScreen` to `PgnGame.parsePgn` + hardened fallback (handles BOM, CRLF, `;` comments, `{}`, `()`, NAGs, trailing `!?`, `0-0`/`0-0-0`, and **`[FEN]` custom positions**), wired `initialFen` directly into `ChessReviewBoardScreen` + Stockfish `SearchRequest`, and added clear error notice if a PGN has 0 valid moves.
  - **Tightened `Tricky (!?)` Criteria:** Removed ordinary checks and defended-piece attacks from `Tricky` in both Game Review and Play Coach — now reserved strictly for rare forks, bait sacrifices, or undefended rook/queen traps.
  - **Distinct Per-Coach Voices (No API Key):** `MainActivity.kt` ranks installed Android neural/network voices (no API key needed) and assigns distinct accent/gender/index + pitch/rate profiles to each coach (`Vishy`, `David`, `Maya`, `Viktor`).
- **`v1.7.0` (`523b7ee`, run `52478235208`, green):** Flat Video 1 vector badges, strict Brilliants w/ proof lines, 4 custom Coach avatars & merged settings.
- **`v1.6.0` (`1614f90`, green):** Exact frame-by-frame matte dark UI match for both Game Review and Play Coach videos.
- **`v1.5.0` (`7f5bf76`, green):** Borderless icons, square highlights, bundled Stockfish Coach (`MultiPV=2`, 8-tier Elo), natural voice defaults.
- **`v1.4.0` (`1fab645`, green):** 12 exact Flopper icons, unified settings, editable PGN import, 10–11 move verified openings.
- **`v1.3.0` (`93ff76e`, green):** Bundled native `multistockfish`, Flopper `classify_modern`, 5-tab `Skills` sheet.
- **`v1.2.0` (`8566efe`, green):** Ported `Flopper1-1/chess-analyzer`, `vietan0/chess-game-review`, and `Ofir-Kabel/chess-coach`.
- **`v1.1.0` (`bfa80b0`, green):** 30+ repo audit, 25+ bug fixes, SM-2 drill scheduler.
- **Security cleanup (`462458b`):** Removed all 4 upstream Firebase client keys; strict CI secret scan passes with 0 exclusions.
- **`v1.0.0` (`9ae3cb5`, green):** Standalone Flutter **ChessMate** migrated onto `shadowblazeFX/ChessMate` `main`.
