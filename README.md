# ChessMate

Open-source, free, offline-first + online chess coaching app for Web and Android (Capacitor).

- **Offline-first**: Play vs adaptive Coach Bot, Train With Coach, 18 interactive Opening/Middlegame/Endgame lessons, Tactics Puzzles, Chess.com-style Game Review, Opening Generator, and Free Analysis Board work 100% offline with zero login.
- **Online (Firebase project `chessmate-d6d99`)**: Optional Google, Guest, or Phone OTP (`+91` default) sign-in for live friend-invite games with clocks & chat (Realtime Database, auto-deleted on finish to save cost), cloud PGN saves (Firestore), and leaderboard.
- **Play Store ready**: Capacitor Android config (`com.chessmate.app`), Privacy Policy, Terms of Service, Delete Account option, AdMob-ready stub (no ads in v1), and GitHub Actions APK/AAB workflow.

## Run Locally

```bash
npm install
npm run dev
```

## Firebase Console Steps (One-Time for `chessmate-d6d99`)
1. **Authentication → Sign-in method**: Enable **Google**, **Anonymous** (for Guest play), and **Phone** (if you want `+91` OTP login).
2. **Realtime Database**: Click **Create Database** and paste rules from `firebase/database.rules.json`.
3. **Firestore Rules**: Already provisioned and deployed via `/firestore.rules` (review and harden before broad launch).
4. **Custom domain later**: Set `NEXT_PUBLIC_SITE_URL` / `VITE_SITE_URL` when connecting your domain on Firebase Hosting.

## License
MIT License — see `LICENSE`.
