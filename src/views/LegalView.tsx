import { useState } from 'react';
import { ShieldCheck, Trash2 } from 'lucide-react';
import type { User } from 'firebase/auth';
import { deleteCurrentAccount } from '../services/firebaseService';

interface LegalViewProps {
  user: User | null;
  onResetAllData: () => void;
}

export function LegalView({ user, onResetAllData }: LegalViewProps) {
  const [section, setSection] = useState<'privacy' | 'terms'>('privacy');
  const [confirmDelete, setConfirmDelete] = useState(false);
  const [status, setStatus] = useState('');

  const handleDeleteAccount = async () => {
    try {
      await deleteCurrentAccount();
      onResetAllData();
      setConfirmDelete(false);
      setStatus('Your cloud account and local data have been deleted.');
    } catch (e) {
      setStatus(e instanceof Error ? e.message : 'Please re-authenticate before deleting your account.');
    }
  };

  return (
    <div className="max-w-[820px] mx-auto px-4 sm:px-6 py-6 space-y-6">
      <div className="flex items-center justify-between gap-3">
        <div className="inline-flex items-center gap-2 text-lg font-bold text-[#f4f4f1]">
          <ShieldCheck className="w-5 h-5 text-[#81b64c]" />
          Legal & Account Controls
        </div>
        <div className="flex gap-1 bg-[#242429] p-1 rounded-lg border border-white/8">
          <button
            type="button"
            onClick={() => setSection('privacy')}
            className={`px-3 py-1.5 text-xs rounded-md cursor-pointer ${
              section === 'privacy' ? 'bg-[#81b64c] text-[#141712] font-semibold' : 'text-[#b4b4bd]'
            }`}
          >
            Privacy Policy
          </button>
          <button
            type="button"
            onClick={() => setSection('terms')}
            className={`px-3 py-1.5 text-xs rounded-md cursor-pointer ${
              section === 'terms' ? 'bg-[#81b64c] text-[#141712] font-semibold' : 'text-[#b4b4bd]'
            }`}
          >
            Terms of Service
          </button>
        </div>
      </div>

      {section === 'privacy' ? (
        <article className="rounded-lg bg-[#242429] border border-white/8 p-6 space-y-3 text-xs leading-relaxed text-[#c4c4cc]">
          <h1 className="text-base font-bold text-[#f4f4f1]">ChessMate Privacy Policy</h1>
          <p>Effective date: December 2026. ChessMate is free, open-source (MIT License), and built to run offline-first.</p>
          <p><strong className="text-white">Offline Data:</strong> Games, opening mastery, lesson progress, and board preferences are stored locally in your browser/device storage. No account is required for offline play or coaching.</p>
          <p><strong className="text-white">Online Accounts (Firebase):</strong> If you optionally sign in with Google, Guest, or Phone OTP for online games, we store only your display name, public ratings, final game PGNs, and puzzle counts in Firebase (`chessmate-d6d99`). Private contact fields (`email`, `phoneNumber`) are strictly owner-only. Temporary live game nodes are deleted after games finish.</p>
          <p><strong className="text-white">No Ads in v1:</strong> ChessMate displays no third-party ads in v1 and never sells user data.</p>
          <p><strong className="text-white">Account Deletion:</strong> You can permanently delete your cloud account and local data anytime below, meeting Google Play Store requirements.</p>
        </article>
      ) : (
        <article className="rounded-lg bg-[#242429] border border-white/8 p-6 space-y-3 text-xs leading-relaxed text-[#c4c4cc]">
          <h1 className="text-base font-bold text-[#f4f4f1]">ChessMate Terms of Service</h1>
          <p>ChessMate is provided free and open-source under the MIT License without warranty of any kind.</p>
          <p>Play fairly in online matches. Abusive chat, rating manipulation, or automated engine use during rated human games is not allowed.</p>
          <p>Open-source credits: `chess.js`, CBurnett-style SVG vector pieces, Capacitor, and optional keyless Lichess public APIs.</p>
        </article>
      )}

      {/* Mandatory Play Store Delete Account Option */}
      <section className="rounded-lg bg-[#242429] border border-red-400/25 p-5 space-y-3">
        <h2 className="text-sm font-semibold text-[#f4f4f1]">Delete Account & Data</h2>
        <p className="text-xs text-[#b4b4bd]">
          {user
            ? 'Permanently delete your Firebase account, saved cloud games, leaderboard entry, and local device data.'
            : 'You are playing offline. Use this button to wipe all locally saved games, lessons, and preferences.'}
        </p>
        {!confirmDelete ? (
          <button
            type="button"
            onClick={() => setConfirmDelete(true)}
            className="inline-flex items-center gap-1.5 px-4 py-2 rounded-md bg-red-500/20 hover:bg-red-500/35 text-xs font-medium text-red-200 cursor-pointer"
          >
            <Trash2 className="w-3.5 h-3.5" />
            {user ? 'Delete My Account' : 'Delete Local Data'}
          </button>
        ) : (
          <div className="flex items-center gap-2">
            <button
              type="button"
              onClick={user ? handleDeleteAccount : () => { onResetAllData(); setConfirmDelete(false); setStatus('Local data deleted.'); }}
              className="px-4 py-2 rounded-md bg-red-500 hover:bg-red-600 text-xs font-semibold text-white cursor-pointer"
            >
              Confirm Permanent Deletion
            </button>
            <button
              type="button"
              onClick={() => setConfirmDelete(false)}
              className="px-4 py-2 rounded-md bg-white/10 text-xs text-white cursor-pointer"
            >
              Cancel
            </button>
          </div>
        )}
        {status && <p className="text-xs text-[#81b64c]">{status}</p>}
      </section>
    </div>
  );
}
