import { useEffect, useMemo, useState } from 'react';
import { Chess } from 'chess.js';
import type { ConfirmationResult, User } from 'firebase/auth';
import {
  Copy,
  Flag,
  LogIn,
  LogOut,
  Phone,
  Send,
  Trophy,
  UserCircle2,
  Users,
} from 'lucide-react';
import type { PieceColor, SavedGame, UserSettings } from '../types/chess';
import {
  createLiveRoom,
  deleteLiveRoom,
  fetchLeaderboardTop,
  joinLiveRoom,
  pushLiveMove,
  saveGameToCloud,
  sendLiveChatMessage,
  signInAsGuest,
  signInWithGooglePopup,
  signOutUser,
  startPhoneOtp,
  subscribeLiveRoom,
  type LeaderboardRow,
  type LiveGameState,
} from '../services/firebaseService';
import { playChessSound } from '../services/soundService';
import { ChessBoard } from '../components/ChessBoard';

interface OnlineViewProps {
  settings: UserSettings;
  user: User | null;
  onGameSaved: (game: SavedGame) => void;
}

const TIME_CONTROLS = [1, 3, 5, 10];

function formatClock(ms: number): string {
  const s = Math.max(0, Math.floor(ms / 1000));
  const m = Math.floor(s / 60);
  const rem = s % 60;
  return `${m}:${String(rem).padStart(2, '0')}`;
}

export function OnlineView({ settings, user, onGameSaved }: OnlineViewProps) {
  const [timeControl, setTimeControl] = useState(5);
  const [inviteInput, setInviteInput] = useState('');
  const [roomId, setRoomId] = useState<string | null>(null);
  const [room, setRoom] = useState<LiveGameState | null>(null);
  const [chatText, setChatText] = useState('');
  const [leaderboard, setLeaderboard] = useState<LeaderboardRow[]>([]);
  const [statusMsg, setStatusMsg] = useState('');
  const [errorMsg, setErrorMsg] = useState('');
  const [copiedCode, setCopiedCode] = useState(false);

  // Phone OTP (+91 default)
  const [showPhoneForm, setShowPhoneForm] = useState(false);
  const [phoneInput, setPhoneInput] = useState('+91');
  const [otpCode, setOtpCode] = useState('');
  const [confirmation, setConfirmation] = useState<ConfirmationResult | null>(null);

  useEffect(() => {
    if (!user) return;
    fetchLeaderboardTop(15)
      .then(setLeaderboard)
      .catch(() => {});
  }, [user]);

  useEffect(() => {
    if (!roomId) return;
    const unsub = subscribeLiveRoom(roomId, (next) => {
      setRoom(next);
    });
    return unsub;
  }, [roomId]);

  const myColor: PieceColor | null = useMemo(() => {
    if (!user || !room) return null;
    if (room.whiteUid === user.uid) return 'w';
    if (room.blackUid === user.uid) return 'b';
    return null;
  }, [user, room]);

  const chatMessages = useMemo(() => {
    if (!room?.chat) return [];
    return Object.entries(room.chat)
      .map(([id, m]) => ({ id, ...m }))
      .sort((a, b) => a.ts - b.ts)
      .slice(-40);
  }, [room?.chat]);

  const handleGoogleSignIn = async () => {
    setErrorMsg('');
    try {
      await signInWithGooglePopup();
    } catch (e) {
      setErrorMsg(e instanceof Error ? e.message : 'Google sign-in failed.');
    }
  };

  const handleGuestSignIn = async () => {
    setErrorMsg('');
    try {
      await signInAsGuest();
    } catch (e) {
      setErrorMsg(
        'Enable Anonymous Sign-In in Firebase Console → Authentication → Sign-in method (chessmate-d6d99). ' +
          (e instanceof Error ? e.message : ''),
      );
    }
  };

  const handleSendOtp = async () => {
    setErrorMsg('');
    try {
      const res = await startPhoneOtp(phoneInput.trim(), 'recaptcha-container');
      setConfirmation(res);
      setStatusMsg('OTP sent! Check your phone.');
    } catch (e) {
      setErrorMsg(
        'Enable Phone Auth in Firebase Console → Authentication → Sign-in method. ' +
          (e instanceof Error ? e.message : ''),
      );
    }
  };

  const handleVerifyOtp = async () => {
    if (!confirmation) return;
    setErrorMsg('');
    try {
      await confirmation.confirm(otpCode.trim());
      setShowPhoneForm(false);
      setConfirmation(null);
      setOtpCode('');
    } catch (e) {
      setErrorMsg(e instanceof Error ? e.message : 'Invalid OTP code.');
    }
  };

  const handleCreateRoom = async () => {
    setErrorMsg('');
    try {
      const created = await createLiveRoom(timeControl);
      setRoomId(created.roomId);
      setRoom(created);
      setStatusMsg(`Share code ${created.inviteCode} with a friend to start!`);
    } catch (e) {
      setErrorMsg(
        'Ensure Firebase Realtime Database is created in chessmate-d6d99 and rules from firebase/database.rules.json are applied.',
      );
      console.error(e);
    }
  };

  const handleJoinRoom = async () => {
    if (!inviteInput.trim()) return;
    setErrorMsg('');
    try {
      const id = await joinLiveRoom(inviteInput);
      setRoomId(id);
      setInviteInput('');
    } catch (e) {
      setErrorMsg(e instanceof Error ? e.message : 'Could not join room.');
    }
  };

  const handleLiveMove = async ({ from, to, promotion }: { from: string; to: string; promotion?: string }) => {
    if (!room || !roomId || !myColor || room.status !== 'active') return false;
    if (room.turn !== myColor) return false;
    const chess = new Chess(room.fen);
    try {
      const move = chess.move({ from, to, promotion: promotion || 'q' });
      playChessSound(chess.isCheck() ? 'check' : move.captured ? 'capture' : 'move', settings.soundEnabled);
      const elapsed = Math.max(0, Date.now() - (room.lastMoveAt || Date.now()));
      const nextWhiteMs = myColor === 'w' ? Math.max(0, room.whiteMs - elapsed) : room.whiteMs;
      const nextBlackMs = myColor === 'b' ? Math.max(0, room.blackMs - elapsed) : room.blackMs;
      const gameOver = chess.isGameOver();
      const winner = gameOver
        ? chess.isCheckmate()
          ? myColor
          : 'draw'
        : undefined;

      await pushLiveMove(roomId, {
        fen: chess.fen(),
        pgn: chess.pgn(),
        turn: chess.turn(),
        whiteMs: nextWhiteMs,
        blackMs: nextBlackMs,
        lastMoveFrom: move.from,
        lastMoveTo: move.to,
        lastMoveSan: move.san,
        status: gameOver ? 'finished' : 'active',
        ...(winner ? { winner, reason: chess.isCheckmate() ? 'checkmate' : 'draw' } : {}),
      });

      if (gameOver) {
        const result: SavedGame['result'] = winner === 'w' ? '1-0' : winner === 'b' ? '0-1' : '1/2-1/2';
        const saved: SavedGame = {
          id: `online-${Date.now()}`,
          date: new Date().toLocaleDateString(),
          whiteName: room.whiteName,
          blackName: room.blackName,
          playerColor: myColor,
          result,
          pgn: chess.pgn(),
          openingName: 'Online Game',
          movesCount: chess.history().length,
          source: 'online',
        };
        onGameSaved(saved);
        await saveGameToCloud(saved).catch(() => {});
        // Cost-saving rule: delete finished live game from Realtime Database
        window.setTimeout(() => deleteLiveRoom(roomId), 4000);
      }
      return true;
    } catch {
      return false;
    }
  };

  const handleResign = async () => {
    if (!room || !roomId || !myColor || room.status !== 'active') return;
    const winner = myColor === 'w' ? 'b' : 'w';
    await pushLiveMove(roomId, { status: 'finished', winner, reason: 'resignation' });
    const saved: SavedGame = {
      id: `online-${Date.now()}`,
      date: new Date().toLocaleDateString(),
      whiteName: room.whiteName,
      blackName: room.blackName,
      playerColor: myColor,
      result: winner === 'w' ? '1-0' : '0-1',
      pgn: room.pgn,
      openingName: 'Online Game',
      movesCount: 0,
      source: 'online',
    };
    onGameSaved(saved);
    await saveGameToCloud(saved).catch(() => {});
    window.setTimeout(() => deleteLiveRoom(roomId), 4000);
  };

  const handleSendChat = async () => {
    if (!roomId || !chatText.trim()) return;
    await sendLiveChatMessage(roomId, chatText);
    setChatText('');
  };

  if (!user) {
    return (
      <div className="max-w-[780px] mx-auto px-4 sm:px-6 py-8 space-y-6">
        <div className="rounded-xl bg-[#242429] border border-white/10 p-6 sm:p-8 space-y-5">
          <div className="space-y-1.5">
            <div className="inline-flex items-center gap-2 text-xs font-semibold text-[#81b64c]">
              <Users className="w-4 h-4" />
              Online Multiplayer · Firebase chessmate-d6d99
            </div>
            <h1 className="text-2xl font-bold text-[#f4f4f1]">Play Friends & Climb the Leaderboard</h1>
            <p className="text-sm text-[#b4b4bd] leading-relaxed">
              ChessMate stays 100% playable offline without login. Sign in only when you want live online games, cloud PGN saves, and leaderboard rankings.
            </p>
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
            <button
              type="button"
              onClick={handleGoogleSignIn}
              className="inline-flex items-center justify-center gap-2 px-4 py-3 rounded-lg bg-[#81b64c] hover:bg-[#92c85c] text-[#141712] text-sm font-semibold cursor-pointer"
            >
              <LogIn className="w-4 h-4" />
              Google Sign-In
            </button>
            <button
              type="button"
              onClick={handleGuestSignIn}
              className="inline-flex items-center justify-center gap-2 px-4 py-3 rounded-lg bg-white/10 hover:bg-white/16 text-white text-sm font-medium cursor-pointer"
            >
              <UserCircle2 className="w-4 h-4" />
              Play as Guest
            </button>
            <button
              type="button"
              onClick={() => setShowPhoneForm((s) => !s)}
              className="inline-flex items-center justify-center gap-2 px-4 py-3 rounded-lg bg-white/10 hover:bg-white/16 text-white text-sm font-medium cursor-pointer"
            >
              <Phone className="w-4 h-4" />
              Phone OTP (+91)
            </button>
          </div>

          {showPhoneForm && (
            <div className="rounded-lg bg-[#18181b] border border-white/10 p-4 space-y-3">
              <div id="recaptcha-container" />
              {!confirmation ? (
                <div className="flex gap-2">
                  <input
                    type="tel"
                    value={phoneInput}
                    onChange={(e) => setPhoneInput(e.target.value)}
                    placeholder="+919876543210"
                    className="flex-1 px-3 py-2 rounded bg-[#242429] border border-white/10 text-xs text-white"
                  />
                  <button
                    type="button"
                    onClick={handleSendOtp}
                    className="px-4 py-2 rounded bg-[#81b64c] text-[#141712] text-xs font-semibold cursor-pointer"
                  >
                    Send OTP
                  </button>
                </div>
              ) : (
                <div className="flex gap-2">
                  <input
                    type="text"
                    value={otpCode}
                    onChange={(e) => setOtpCode(e.target.value)}
                    placeholder="Enter 6-digit OTP"
                    className="flex-1 px-3 py-2 rounded bg-[#242429] border border-white/10 text-xs text-white"
                  />
                  <button
                    type="button"
                    onClick={handleVerifyOtp}
                    className="px-4 py-2 rounded bg-[#81b64c] text-[#141712] text-xs font-semibold cursor-pointer"
                  >
                    Verify
                  </button>
                </div>
              )}
            </div>
          )}

          {errorMsg && <p className="text-xs text-amber-300 leading-relaxed">{errorMsg}</p>}
          {statusMsg && <p className="text-xs text-[#81b64c]">{statusMsg}</p>}
        </div>
      </div>
    );
  }

  return (
    <div className="max-w-[1200px] mx-auto px-4 sm:px-6 py-4 sm:py-6 space-y-5">
      <div className="flex flex-wrap items-center justify-between gap-3 rounded-lg bg-[#242429] border border-white/8 px-4 py-3">
        <div className="text-xs text-[#e4e4e7]">
          Signed in as <span className="font-semibold text-white">{user.displayName || (user.isAnonymous ? 'Guest Player' : user.phoneNumber || 'Player')}</span>
          <span className="text-[#8e909b] ml-2">· Connected to chessmate-d6d99</span>
        </div>
        <button
          type="button"
          onClick={() => signOutUser()}
          className="inline-flex items-center gap-1.5 text-xs text-[#9d9fa9] hover:text-white cursor-pointer"
        >
          <LogOut className="w-3.5 h-3.5" />
          Sign out
        </button>
      </div>

      {!room ? (
        <div className="grid grid-cols-1 lg:grid-cols-[minmax(0,1fr)_360px] gap-6">
          <div className="rounded-lg bg-[#242429] border border-white/8 p-5 space-y-5">
            <h1 className="text-lg font-bold text-[#f4f4f1]">Create or Join a Live Match</h1>

            <div className="space-y-2">
              <label className="text-xs text-[#9d9fa9]">Time Control (minutes)</label>
              <div className="grid grid-cols-4 gap-2">
                {TIME_CONTROLS.map((tc) => (
                  <button
                    key={tc}
                    type="button"
                    onClick={() => setTimeControl(tc)}
                    className={`py-2.5 rounded-md border font-mono-tabular text-xs font-semibold cursor-pointer ${
                      timeControl === tc
                        ? 'bg-[#81b64c]/20 border-[#81b64c] text-white'
                        : 'bg-[#18181b] border-white/8 text-[#b4b4bd]'
                    }`}
                  >
                    {tc} min
                  </button>
                ))}
              </div>
            </div>

            <button
              type="button"
              onClick={handleCreateRoom}
              className="w-full py-3 rounded-lg bg-[#81b64c] hover:bg-[#92c85c] text-[#141712] text-sm font-semibold cursor-pointer"
            >
              Create Friend Invite Room
            </button>

            <div className="pt-3 border-t border-white/8 space-y-2">
              <label className="text-xs text-[#9d9fa9]">Have an invite code?</label>
              <div className="flex gap-2">
                <input
                  type="text"
                  value={inviteInput}
                  onChange={(e) => setInviteInput(e.target.value.toUpperCase())}
                  placeholder="Enter 6-letter code"
                  className="flex-1 px-3 py-2 rounded bg-[#18181b] border border-white/10 text-xs font-mono-tabular text-white"
                />
                <button
                  type="button"
                  onClick={handleJoinRoom}
                  className="px-4 py-2 rounded bg-white/12 hover:bg-white/20 text-xs font-semibold text-white cursor-pointer"
                >
                  Join Game
                </button>
              </div>
            </div>

            {errorMsg && <p className="text-xs text-amber-300 leading-relaxed">{errorMsg}</p>}
            {statusMsg && <p className="text-xs text-[#81b64c]">{statusMsg}</p>}
          </div>

          {/* Leaderboard */}
          <div className="rounded-lg bg-[#242429] border border-white/8 p-5 space-y-3">
            <div className="flex items-center gap-2 text-sm font-semibold text-[#f4f4f1]">
              <Trophy className="w-4 h-4 text-[#f7c631]" />
              Leaderboard
            </div>
            {leaderboard.length === 0 ? (
              <p className="text-xs text-[#8e909b]">No ranked players yet — play a game to appear here!</p>
            ) : (
              <div className="space-y-1.5 text-xs">
                {leaderboard.map((row, idx) => (
                  <div
                    key={row.uid}
                    className="flex items-center justify-between px-3 py-2 rounded bg-[#18181b]"
                  >
                    <div className="flex items-center gap-2 min-w-0">
                      <span className="font-mono-tabular text-[#8e909b] w-5">#{idx + 1}</span>
                      <span className="text-[#f4f4f1] truncate">{row.displayName}</span>
                    </div>
                    <span className="font-mono-tabular font-semibold text-[#81b64c]">{row.rating}</span>
                  </div>
                ))}
              </div>
            )}
          </div>
        </div>
      ) : (
        <div className="grid grid-cols-1 lg:grid-cols-[minmax(0,1fr)_360px] gap-6 items-start">
          <div className="w-full max-w-[640px] mx-auto lg:mx-0 space-y-2">
            <div className="flex items-center justify-between text-xs px-1">
              <span className="font-semibold text-[#f4f4f1]">
                {myColor === 'b' ? room.whiteName : room.blackName || 'Waiting for opponent…'}
              </span>
              <span className="font-mono-tabular px-2 py-0.5 rounded bg-[#242429] text-[#f4f4f1]">
                {formatClock(myColor === 'b' ? room.whiteMs : room.blackMs)}
              </span>
            </div>

            <ChessBoard
              fen={room.fen}
              orientation={myColor ?? 'w'}
              themeId={settings.boardTheme}
              pieceSetId={settings.pieceSet}
              interactive={room.status === 'active' && Boolean(myColor)}
              allowedColor={myColor ?? 'both'}
              lastMove={room.lastMoveFrom && room.lastMoveTo ? { from: room.lastMoveFrom, to: room.lastMoveTo } : null}
              showCoordinates={settings.showCoordinates}
              onMove={(m) => { void handleLiveMove(m); }}
            />

            <div className="flex items-center justify-between text-xs px-1">
              <span className="font-semibold text-[#f4f4f1]">
                {myColor === 'b' ? room.blackName : room.whiteName} (You)
              </span>
              <span className="font-mono-tabular px-2 py-0.5 rounded bg-[#242429] text-[#81b64c]">
                {formatClock(myColor === 'b' ? room.blackMs : room.whiteMs)}
              </span>
            </div>
          </div>

          <div className="flex flex-col gap-4 w-full">
            <div className="rounded-lg bg-[#242429] border border-white/10 p-4 space-y-3">
              <div className="flex items-center justify-between text-xs">
                <span className="text-[#9d9fa9]">Room Invite Code</span>
                <button
                  type="button"
                  onClick={() => {
                    navigator.clipboard?.writeText(room.inviteCode).catch(() => {});
                    setCopiedCode(true);
                    window.setTimeout(() => setCopiedCode(false), 1200);
                  }}
                  className="inline-flex items-center gap-1 font-mono-tabular font-bold text-[#81b64c] cursor-pointer"
                >
                  {room.inviteCode}
                  <Copy className="w-3.5 h-3.5" />
                  {copiedCode ? 'Copied' : ''}
                </button>
              </div>
              <div className="text-xs text-[#e4e4e7]">
                Status: <span className="font-semibold text-white capitalize">{room.status}</span>
                {room.winner && ` · Winner: ${room.winner === 'draw' ? 'Draw' : room.winner === 'w' ? 'White' : 'Black'}`}
              </div>
              <div className="flex gap-2">
                {room.status === 'active' && (
                  <button
                    type="button"
                    onClick={handleResign}
                    className="flex-1 inline-flex items-center justify-center gap-1.5 py-2 rounded bg-red-500/20 hover:bg-red-500/35 text-xs text-red-200 cursor-pointer"
                  >
                    <Flag className="w-3.5 h-3.5" />
                    Resign
                  </button>
                )}
                <button
                  type="button"
                  onClick={() => {
                    setRoomId(null);
                    setRoom(null);
                  }}
                  className="flex-1 py-2 rounded bg-white/10 hover:bg-white/16 text-xs text-white cursor-pointer"
                >
                  Leave Room
                </button>
              </div>
            </div>

            {/* Live Chat */}
            <div className="rounded-lg bg-[#242429] border border-white/10 p-4 flex flex-col gap-3">
              <h2 className="text-xs font-semibold text-[#f4f4f1]">Live Game Chat</h2>
              <div className="h-[180px] overflow-y-auto chess-scroll space-y-1.5 text-xs">
                {chatMessages.length === 0 ? (
                  <p className="text-[#7f808a] text-center py-8">Say good luck!</p>
                ) : (
                  chatMessages.map((m) => (
                    <div key={m.id} className="bg-[#18181b] rounded px-2.5 py-1.5">
                      <span className="font-semibold text-[#81b64c] mr-1.5">{m.name}:</span>
                      <span className="text-[#e4e4e7]">{m.text}</span>
                    </div>
                  ))
                )}
              </div>
              <div className="flex gap-2">
                <input
                  type="text"
                  value={chatText}
                  onChange={(e) => setChatText(e.target.value)}
                  onKeyDown={(e) => e.key === 'Enter' && handleSendChat()}
                  placeholder="Type a message…"
                  className="flex-1 px-2.5 py-1.5 rounded bg-[#18181b] border border-white/10 text-xs text-white"
                />
                <button
                  type="button"
                  onClick={handleSendChat}
                  className="px-3 py-1.5 rounded bg-[#81b64c] text-[#141712] cursor-pointer"
                >
                  <Send className="w-3.5 h-3.5" />
                </button>
              </div>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
