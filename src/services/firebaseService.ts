import {
  GoogleAuthProvider,
  RecaptchaVerifier,
  deleteUser,
  onAuthStateChanged,
  signInAnonymously,
  signInWithPhoneNumber,
  signInWithPopup,
  signOut,
  type ConfirmationResult,
  type User,
} from 'firebase/auth';
import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  limit,
  orderBy,
  query,
  serverTimestamp,
  setDoc,
  where,
} from 'firebase/firestore';
import {
  onValue,
  push,
  ref,
  remove,
  set,
  update,
  type Unsubscribe,
} from 'firebase/database';
import {
  OperationType,
  auth,
  db,
  handleFirestoreError,
  rtdb,
} from '../lib/firebase';
import type {
  OnboardingProfile,
  PieceColor,
  PuzzleStats,
  SavedGame,
} from '../types/chess';

export interface LeaderboardRow {
  uid: string;
  displayName: string;
  rating: number;
  wins: number;
  losses: number;
  draws: number;
}

export interface LiveChatMessage {
  id: string;
  uid: string;
  name: string;
  text: string;
  ts: number;
}

export interface LiveGameState {
  roomId: string;
  inviteCode: string;
  timeControl: number; // minutes
  whiteUid: string;
  whiteName: string;
  blackUid: string;
  blackName: string;
  fen: string;
  pgn: string;
  turn: PieceColor;
  status: 'waiting' | 'active' | 'finished';
  whiteMs: number;
  blackMs: number;
  lastMoveFrom?: string;
  lastMoveTo?: string;
  lastMoveSan?: string;
  lastMoveAt: number;
  winner?: 'w' | 'b' | 'draw';
  reason?: string;
  chat?: Record<string, Omit<LiveChatMessage, 'id'>>;
}

function safeId(raw: string): string {
  return raw.replace(/[^a-zA-Z0-9_-]/g, '_').slice(0, 128) || 'id';
}

export function subscribeAuth(cb: (user: User | null) => void): () => void {
  return onAuthStateChanged(auth, cb);
}

export async function signInWithGooglePopup(): Promise<User> {
  const provider = new GoogleAuthProvider();
  const res = await signInWithPopup(auth, provider);
  await ensureUserDocs(res.user);
  return res.user;
}

export async function signInAsGuest(): Promise<User> {
  const res = await signInAnonymously(auth);
  await ensureUserDocs(res.user);
  return res.user;
}

export async function startPhoneOtp(
  phoneE164: string,
  containerId: string,
): Promise<ConfirmationResult> {
  const verifier = new RecaptchaVerifier(auth, containerId, { size: 'invisible' });
  return signInWithPhoneNumber(auth, phoneE164, verifier);
}

export async function signOutUser(): Promise<void> {
  await signOut(auth);
}

export async function ensureUserDocs(
  user: User,
  onboarding?: OnboardingProfile | null,
): Promise<void> {
  const uid = safeId(user.uid);
  const displayName = (user.displayName || (user.isAnonymous ? 'Guest Player' : 'ChessMate Player')).slice(0, 64);
  const userRef = doc(db, 'users', uid);

  try {
    const existingSnap = await getDoc(userRef);
    if (!existingSnap.exists()) {
      const payload: Record<string, unknown> = {
        uid,
        displayName,
        onboardingCompleted: Boolean(onboarding?.completed),
        createdAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      };
      if (user.email) payload.email = user.email.slice(0, 160);
      if (user.phoneNumber) payload.phoneNumber = user.phoneNumber.slice(0, 24);
      if (user.photoURL) payload.photoUrl = user.photoURL.slice(0, 500);
      if (onboarding) {
        payload.playerLevel = onboarding.playerLevel;
        payload.goal = onboarding.goal;
        payload.playstyle = onboarding.playstyle;
      }
      await setDoc(userRef, payload);
    } else if (onboarding) {
      await setDoc(
        userRef,
        {
          displayName,
          playerLevel: onboarding.playerLevel,
          goal: onboarding.goal,
          playstyle: onboarding.playstyle,
          onboardingCompleted: onboarding.completed,
          updatedAt: serverTimestamp(),
        },
        { merge: true },
      );
    }
  } catch (err) {
    handleFirestoreError(err, OperationType.WRITE, `users/${uid}`);
  }

  // Ensure public non-PII profile & leaderboard entry exist
  const profileRef = doc(db, 'profiles', uid);
  const lbRef = doc(db, 'leaderboard', uid);
  try {
    const pSnap = await getDoc(profileRef);
    if (!pSnap.exists()) {
      const startRating =
        onboarding?.playerLevel === 'expert'
          ? 1850
          : onboarding?.playerLevel === 'advanced'
          ? 1450
          : onboarding?.playerLevel === 'intermediate'
          ? 1050
          : 800;
      await setDoc(profileRef, {
        uid,
        displayName,
        photoUrl: (user.photoURL || '').slice(0, 500),
        archetype: 'Developing Player',
        playstyle: onboarding?.playstyle ?? 'unknown',
        ratingRapid: startRating,
        ratingBlitz: startRating,
        ratingBullet: startRating,
        wins: 0,
        losses: 0,
        draws: 0,
        updatedAt: serverTimestamp(),
      });
      await setDoc(lbRef, {
        uid,
        displayName,
        rating: startRating,
        wins: 0,
        losses: 0,
        draws: 0,
        updatedAt: serverTimestamp(),
      });
    }
  } catch (err) {
    handleFirestoreError(err, OperationType.WRITE, `profiles/${uid}`);
  }
}

/**
 * Cost-saving sync: saves ONLY final PGN + result + accuracy (never per-move eval arrays).
 */
export async function saveGameToCloud(game: SavedGame): Promise<void> {
  const user = auth.currentUser;
  if (!user) return;
  const uid = safeId(user.uid);
  const gid = safeId(game.id);
  const path = `savedGames/${gid}`;
  try {
    const payload: Record<string, unknown> = {
      ownerId: uid,
      gameId: gid,
      date: (game.date || new Date().toLocaleDateString()).slice(0, 40),
      whiteName: (game.whiteName || 'White').slice(0, 64),
      blackName: (game.blackName || 'Black').slice(0, 64),
      playerColor: game.playerColor,
      result: game.result,
      pgn: (game.pgn || '').slice(0, 12000),
      openingName: (game.openingName || 'Standard Game').slice(0, 120),
      movesCount: Math.max(0, Math.min(1000, Math.round(game.movesCount || 0))),
      source: game.source === 'online' ? 'online' : game.source,
      createdAt: serverTimestamp(),
    };
    if (typeof game.accuracyWhite === 'number') {
      payload.accuracyWhite = Math.max(0, Math.min(100, game.accuracyWhite));
    }
    if (typeof game.accuracyBlack === 'number') {
      payload.accuracyBlack = Math.max(0, Math.min(100, game.accuracyBlack));
    }
    await setDoc(doc(db, 'savedGames', gid), payload);
  } catch (err) {
    handleFirestoreError(err, OperationType.CREATE, path);
  }
}

export async function syncPuzzleProgressToCloud(stats: PuzzleStats): Promise<void> {
  const user = auth.currentUser;
  if (!user) return;
  const uid = safeId(user.uid);
  try {
    await setDoc(doc(db, 'puzzlesProgress', uid), {
      ownerId: uid,
      estimatedRating: Math.max(100, Math.min(3500, Math.round(stats.estimatedRating))),
      currentStreak: Math.max(0, Math.round(stats.currentStreak)),
      bestStreak: Math.max(0, Math.round(stats.bestStreak)),
      solvedCount: Math.max(0, stats.solvedIds.length),
      failedCount: Math.max(0, Math.round(stats.failedCount)),
      updatedAt: serverTimestamp(),
    });
  } catch (err) {
    handleFirestoreError(err, OperationType.WRITE, `puzzlesProgress/${uid}`);
  }
}

export async function fetchLeaderboardTop(maxRows = 20): Promise<LeaderboardRow[]> {
  if (!auth.currentUser) return [];
  try {
    const q = query(
      collection(db, 'leaderboard'),
      where('rating', '>=', 100),
      where('rating', '<=', 3500),
      orderBy('rating', 'desc'),
      limit(maxRows),
    );
    const snap = await getDocs(q);
    return snap.docs.map((d) => {
      const data = d.data();
      return {
        uid: String(data.uid ?? d.id),
        displayName: String(data.displayName ?? 'Player'),
        rating: Number(data.rating ?? 1000),
        wins: Number(data.wins ?? 0),
        losses: Number(data.losses ?? 0),
        draws: Number(data.draws ?? 0),
      };
    });
  } catch (err) {
    handleFirestoreError(err, OperationType.LIST, 'leaderboard');
  }
}

/**
 * Play Store mandatory Delete Account flow: removes user-owned Firestore records and deletes Firebase Auth account.
 */
export async function deleteCurrentAccount(): Promise<void> {
  const user = auth.currentUser;
  if (!user) throw new Error('Not signed in.');
  const uid = safeId(user.uid);

  const ownedGames = await getDocs(
    query(collection(db, 'savedGames'), where('ownerId', '==', uid), limit(100)),
  );
  await Promise.all(ownedGames.docs.map((d) => deleteDoc(d.ref)));

  const ownedOpenings = await getDocs(
    query(collection(db, 'openingRepertoire'), where('ownerId', '==', uid), limit(100)),
  );
  await Promise.all(ownedOpenings.docs.map((d) => deleteDoc(d.ref)));

  const ownedFriends = await getDocs(
    query(collection(db, 'friends'), where('ownerId', '==', uid), limit(100)),
  );
  await Promise.all(ownedFriends.docs.map((d) => deleteDoc(d.ref)));

  await Promise.allSettled([
    deleteDoc(doc(db, 'users', uid)),
    deleteDoc(doc(db, 'profiles', uid)),
    deleteDoc(doc(db, 'leaderboard', uid)),
    deleteDoc(doc(db, 'puzzlesProgress', uid)),
  ]);

  await deleteUser(user);
}

// ============================================================
// Realtime Database: Live Games, Matchmaking & Chat
// (Live game node is deleted once finished to keep cost minimal)
// ============================================================

export function generateInviteCode(): string {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  let code = '';
  for (let i = 0; i < 6; i++) {
    code += chars[Math.floor(Math.random() * chars.length)];
  }
  return code;
}

export async function createLiveRoom(
  timeControlMin: number,
  inviteCode?: string,
): Promise<LiveGameState> {
  if (!rtdb) throw new Error('Realtime Database is not configured yet.');
  const user = auth.currentUser;
  if (!user) throw new Error('Sign in first to create an online game.');

  const code = (inviteCode || generateInviteCode()).toUpperCase();
  const roomId = `room-${code}`;
  const state: LiveGameState = {
    roomId,
    inviteCode: code,
    timeControl: timeControlMin,
    whiteUid: user.uid,
    whiteName: (user.displayName || 'White Player').slice(0, 40),
    blackUid: '',
    blackName: '',
    fen: 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1',
    pgn: '',
    turn: 'w',
    status: 'waiting',
    whiteMs: timeControlMin * 60 * 1000,
    blackMs: timeControlMin * 60 * 1000,
    lastMoveAt: Date.now(),
  };
  await set(ref(rtdb, `liveGames/${roomId}`), state);
  return state;
}

export async function joinLiveRoom(inviteCode: string): Promise<string> {
  if (!rtdb) throw new Error('Realtime Database is not configured yet.');
  const user = auth.currentUser;
  if (!user) throw new Error('Sign in first to join an online game.');

  const roomId = `room-${inviteCode.trim().toUpperCase()}`;
  await update(ref(rtdb, `liveGames/${roomId}`), {
    blackUid: user.uid,
    blackName: (user.displayName || 'Black Player').slice(0, 40),
    status: 'active',
    lastMoveAt: Date.now(),
  });
  return roomId;
}

export function subscribeLiveRoom(
  roomId: string,
  cb: (state: LiveGameState | null) => void,
): Unsubscribe {
  if (!rtdb) return () => {};
  return onValue(ref(rtdb, `liveGames/${roomId}`), (snap) => {
    cb(snap.exists() ? (snap.val() as LiveGameState) : null);
  });
}

export async function pushLiveMove(
  roomId: string,
  patch: Partial<LiveGameState>,
): Promise<void> {
  if (!rtdb) return;
  await update(ref(rtdb, `liveGames/${roomId}`), {
    ...patch,
    lastMoveAt: Date.now(),
  });
}

export async function sendLiveChatMessage(roomId: string, text: string): Promise<void> {
  if (!rtdb || !auth.currentUser) return;
  const clean = text.trim().slice(0, 280);
  if (!clean) return;
  await push(ref(rtdb, `liveGames/${roomId}/chat`), {
    uid: auth.currentUser.uid,
    name: (auth.currentUser.displayName || 'Player').slice(0, 32),
    text: clean,
    ts: Date.now(),
  });
}

/**
 * Cost-saving cleanup: delete finished live game from Realtime Database after saving PGN to Firestore.
 */
export async function deleteLiveRoom(roomId: string): Promise<void> {
  if (!rtdb) return;
  try {
    await remove(ref(rtdb, `liveGames/${roomId}`));
  } catch {
    // ignore if already deleted
  }
}

export async function enqueueMatchmaking(timeControlMin: number): Promise<void> {
  if (!rtdb || !auth.currentUser) return;
  await set(ref(rtdb, `matchmaking/${timeControlMin}/${auth.currentUser.uid}`), {
    uid: auth.currentUser.uid,
    name: (auth.currentUser.displayName || 'Player').slice(0, 32),
    rating: 1100,
    ts: Date.now(),
  });
}

export async function leaveMatchmaking(timeControlMin: number): Promise<void> {
  if (!rtdb || !auth.currentUser) return;
  try {
    await remove(ref(rtdb, `matchmaking/${timeControlMin}/${auth.currentUser.uid}`));
  } catch {
    // ignore
  }
}
