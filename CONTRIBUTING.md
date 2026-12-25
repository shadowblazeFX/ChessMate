# Contributing to ChessMate

ChessMate is an open-source, free, offline-first chess coaching app built with TypeScript, React, Tailwind CSS, `chess.js`, Capacitor, and optional Firebase online play.

## Local Setup

```bash
npm install
npm run dev
```

Copy `.env.example` to `.env.local` if you want to connect your own Firebase project for online play, Auth, Firestore sync, and FCM push notifications. The app works 100% offline without login or API keys.

## Rules
- Never commit API secrets, service account private keys, or keystore files.
- Keep modules focused, strongly typed, and fast.
- Run `npm run lint` and `npm run build` before opening a pull request.
