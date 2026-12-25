# ChessMate Security Spec

## Data Invariants
1. Private account PII (`email`, `phoneNumber`) lives strictly in `/users/{userId}` with owner-only read/write/delete.
2. Public opponent/leaderboard data lives in `/profiles/{userId}` and `/leaderboard/{userId}` with zero PII fields.
3. User-scoped records (`/savedGames`, `/openingRepertoire`, `/friends`) require `ownerId == request.auth.uid` on both writes and `list` queries.
4. All document IDs are validated by `isValidId` (`^[a-zA-Z0-9_\-]+$`, max 128 chars).
5. Cost-saving: `/savedGames` stores final PGN, result, and accuracy only (no per-move engine eval arrays, max 12 KB PGN).
6. All timestamps (`createdAt`, `updatedAt`) are enforced against `request.time`.

## Dirty Dozen Payloads (All Must Yield PERMISSION_DENIED)
1. Unauthenticated write to `/users/u1`
2. Authenticated user `u1` reading `/users/u2` (PII leak)
3. Authenticated user `u1` writing `/users/u1` with extra ghost field `isAdmin: true`
4. Authenticated user `u1` updating `/users/u1` with altered `uid` or `createdAt`
5. Authenticated user `u1` querying `/savedGames` without `where('ownerId', '==', 'u1')`
6. Authenticated user `u1` saving a game with `ownerId: 'u2'` (identity spoofing)
7. Authenticated user `u1` injecting a 20 KB PGN into `/savedGames`
8. Authenticated user `u1` setting `rating: 99999` in `/leaderboard/u1`
9. Authenticated user `u1` injecting invalid doc ID (`a'.repeat(300)`)
10. Authenticated user `u1` updating `/savedGames/g1` to alter `result` after creation
11. Authenticated user `u1` writing `/puzzlesProgress/u2`
12. Authenticated user `u1` writing client-forged `createdAt` not equal to `request.time`
