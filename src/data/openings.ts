import type { OpeningLine } from '../types/chess';

export const BUILT_IN_OPENINGS: OpeningLine[] = [
  {
    id: 'italian-game',
    name: 'Italian Game (Giuoco Piano)',
    eco: 'C50',
    color: 'w',
    moves: ['e4', 'e5', 'Nf3', 'Nc6', 'Bc4', 'Bc5', 'c3', 'Nf6', 'd3'],
    description: 'One of the oldest and cleanest openings in chess. Rapidly develops the bishop toward f7 and fights for the center.',
    keyPlans: [
      'Prepare a central d4 break supported by the c3 pawn.',
      'Castle kingside early and maneuver Nbd2–f1–g3.',
      'Keep pressure on the e5 pawn and the weak f7 square.',
    ],
    traps: [
      'Watch out for Black’s Ng4 tricks against f2 if your bishop leaves without protection.',
      'Always answer ...d5 counterplay by staying calm and maintaining central tension.',
    ],
  },
  {
    id: 'london-system',
    name: 'London System',
    eco: 'D02',
    color: 'w',
    moves: ['d4', 'd5', 'Bf4', 'Nf6', 'e3', 'c5', 'c3', 'Nc6', 'Nf3'],
    description: 'A rock-solid universal system with simple piece placement that lets you focus on middlegame plans over memorizing theory.',
    keyPlans: [
      'Build the sturdy d4–e3–c3 pawn pyramid before pushing Nd2.',
      'Plant a knight on e5 supported by f4 when Black allows it.',
      'Trade off dark-squared bishops only on your terms.',
    ],
    traps: [
      'If Black plays ...Qb6 early attacking b2, meet it solidly with Qb3 or Qc2.',
      'Don’t play mechanically against ...c4 without checking kingside counterplay.',
    ],
  },
  {
    id: 'queens-gambit',
    name: 'Queen’s Gambit Declined',
    eco: 'D30',
    color: 'w',
    moves: ['d4', 'd5', 'c4', 'e6', 'Nc3', 'Nf6', 'Bg5', 'Be7', 'e3'],
    description: 'Classical positional chess at its finest. White fights directly for central supremacy and lasting space.',
    keyPlans: [
      'Keep pressure on the d5 pawn while developing behind it.',
      'Challenge Black’s cramped light-squared bishop on c8.',
      'Consider a minority attack (b4–b5) on the queenside later.',
    ],
    traps: [
      'In the classic trap after ...Nbd7, cxd5 exd5, Nxd5?? fails to ...Nxd5 only if Bg5 is undefended—actually Qxd8! Watch the pin on f6.',
    ],
  },
  {
    id: 'ruy-lopez',
    name: 'Ruy Lopez (Spanish Game)',
    eco: 'C65',
    color: 'w',
    moves: ['e4', 'e5', 'Nf3', 'Nc6', 'Bb5', 'a6', 'Ba4', 'Nf6', 'O-O'],
    description: 'Trusted by World Champions for centuries. Pressures Black’s defender of e5 to build a deep positional squeeze.',
    keyPlans: [
      'Castle quickly, play Re1, and prepare c3 + d4.',
      'Keep the light-squared bishop alive via Ba4–b3–c2.',
      'Gradually increase pressure along the e-file and center.',
    ],
    traps: [
      'After ...Nxe4 (Open Defense) or ...b5, keep your cool—e5 is indirectly targeted by Re1.',
    ],
  },
  {
    id: 'vienna-game',
    name: 'Vienna Game',
    eco: 'C25',
    color: 'w',
    moves: ['e4', 'e5', 'Nc3', 'Nf6', 'Bc4', 'Nc6', 'd3', 'Bb4', 'Ne2'],
    description: 'Flexible and slightly deceptive opening that preserves the option of an aggressive f4 push.',
    keyPlans: [
      'Develop Nc3 first to keep the f-pawn unblocked.',
      'Use f4 when Black plays slowly or symmetrically.',
      'Exploit rapid kingside activity against unprepared defenders.',
    ],
    traps: [
      'If Black grabs ...Nxe4, know the dangerous response Qh5 or Bxf7+ ideas.',
    ],
  },
  {
    id: 'sicilian-defense',
    name: 'Sicilian Defense (Open)',
    eco: 'B20',
    color: 'b',
    moves: ['e4', 'c5', 'Nf3', 'd6', 'd4', 'cxd4', 'Nxd4', 'Nf6', 'Nc3'],
    description: 'The sharpest and highest-scoring reply to 1.e4. Creates immediate asymmetry and dynamic counterplay.',
    keyPlans: [
      'Use the half-open c-file for your rook and queenside pressure.',
      'Fight against White’s central bind with ...a6, ...e5, or ...d5.',
      'Trade a wing pawn (c) for White’s center pawn (d).',
    ],
    traps: [
      'Avoid moving the queen too early before developing minor pieces and castling.',
    ],
  },
  {
    id: 'caro-kann',
    name: 'Caro-Kann Defense',
    eco: 'B12',
    color: 'b',
    moves: ['e4', 'c6', 'd4', 'd5', 'Nc3', 'dxe4', 'Nxe4', 'Bf5', 'Ng3', 'Bg6'],
    description: 'Reliable, solid, and forgiving. Gives Black a strong pawn structure and keeps the light-squared bishop outside the chain.',
    keyPlans: [
      'Develop ...Bf5 before playing ...e6 so the bishop isn’t trapped.',
      'Prepare ...c5 later to challenge White’s center.',
      'Aim for favorable endgames thanks to a healthy pawn structure.',
    ],
    traps: [
      'In the Advance Variation, immediately hit d4 with ...c5 after ...Bf5.',
    ],
  },
  {
    id: 'french-defense',
    name: 'French Defense',
    eco: 'C00',
    color: 'b',
    moves: ['e4', 'e6', 'd4', 'd5', 'e5', 'c5', 'c3', 'Nc6', 'Nf3', 'Qb6'],
    description: 'Resilient counterattacking defense that dares White to overextend their pawn chain.',
    keyPlans: [
      'Attack the base of White’s chain (d4) with ...c5, ...Nc6, and ...Qb6.',
      'Challenge e5 later with ...f6 if White locks the center.',
      'Keep queenside pressure humming before castling.',
    ],
    traps: [
      'Never leave your light-squared bishop permanently passive—look for ...b6 and ...Ba6 trades.',
    ],
  },
  {
    id: 'kings-indian',
    name: 'King’s Indian Defense',
    eco: 'E62',
    color: 'b',
    moves: ['d4', 'Nf6', 'c4', 'g6', 'Nc3', 'Bg7', 'e4', 'd6', 'Nf3', 'O-O'],
    description: 'Fierce counterattacking defense where Black invites White to build a big center, then blasts it open.',
    keyPlans: [
      'Fianchetto the dark-squared bishop and castle swiftly.',
      'Strike the center with ...e5 or ...c5.',
      'When the center closes, launch a kingside pawn storm (...f5–f4).',
    ],
    traps: [
      'Always keep an eye on e5 breaks before White finishes coordinating on the queenside.',
    ],
  },
  {
    id: 'scandinavian',
    name: 'Scandinavian Defense',
    eco: 'B01',
    color: 'b',
    moves: ['e4', 'd5', 'exd5', 'Qxd5', 'Nc3', 'Qa5', 'd4', 'Nf6', 'Nf3', 'c6'],
    description: 'Simple, direct answer to 1.e4 that forces an early central resolution and minimizes theory.',
    keyPlans: [
      'Retreat the queen safely to a5 (or d6) and open ...c6 as a shelter.',
      'Develop ...Bf5 or ...Bg4 outside the pawn chain before ...e6.',
      'Build a Caro-Kann-like solid pawn structure.',
    ],
    traps: [
      'Avoid leaving your queen hanging on exposed diagonals when Nc3/Bd2 tempo moves arrive.',
    ],
  },
];

export const SAMPLE_REVIEW_GAMES = [
  {
    title: 'Sample: Italian Attack vs Hanging Knight',
    pgn: `[Event "Club Rapid"]
[White "Player"]
[Black "Opponent"]
[Result "1-0"]

1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5 4. c3 Nf6 5. d3 d6 6. O-O O-O 7. Bb3 h6 8. Nbd2 a6 9. Re1 Ba7 10. Nf1 Be6 11. Ng3 Bxb3 12. axb3 Qd7 13. Nh4 Ne7 14. Qf3 Kh7 15. Nhf5 Nxf5 16. Nxf5 Ng8 17. Qg3 g6 18. Nxh6 Nxh6 19. Qh4 Kg7 20. Bxh6+ Kg8 21. Qf6 1-0`,
    playerColor: 'w' as const,
  },
  {
    title: 'Sample: Opera Game (Paul Morphy, 1858)',
    pgn: `[Event "Paris Opera"]
[White "Paul Morphy"]
[Black "Duke Karl / Count Isouard"]
[Result "1-0"]

1. e4 e5 2. Nf3 d6 3. d4 Bg4 4. dxe5 Bxf3 5. Qxf3 dxe5 6. Bc4 Nf6 7. Qb3 Qe7 8. Nc3 c6 9. Bg5 b5 10. Nxb5 cxb5 11. Bxb5+ Nbd7 12. O-O-O Rd8 13. Rxd7 Rxd7 14. Rd1 Qe6 15. Bxd7+ Nxd7 16. Qb8+ Nxb8 17. Rd8# 1-0`,
    playerColor: 'w' as const,
  },
];
