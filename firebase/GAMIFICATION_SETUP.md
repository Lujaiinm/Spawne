# Daily Drop & Rewards: server setup (Features 7 & 8, Sprint 4)

Owner: Noor Al Tooq (202402786)

The app no longer decides how many points a player gets. Every change to points,
streaks, shields and owned themes is checked by Firestore Security Rules on Google's
servers. This works on the free Spark plan; no Cloud Functions are needed.

## How a Daily Drop is scored

1. **Lock.** The app creates `users/{uid}/dailyDrops/{day}` with the player's three answers.
   The rules accept it only if `day` is today on the **server clock** (midnight Bahrain
   time), and only once: the document can never be created again or edited.
2. **Reveal.** Only now may the player read `dailyDropKeys/{day % 14}`, the answer key.
   Before the answers are locked, the key is hidden, so it cannot be peeked at.
3. **Score.** One transaction marks the day as scored and updates the player document.
   The rules recompute everything: which answers were right, the streak, the
   multiplier, the score, shields, and the new balance. Any other number is rejected.

Scoring: 40 SP per correct answer, +30 for 3/3, multiplied by the streak bonus
(×1.0 on day 1, +0.2 per day, ×2.0 from day 6). Maximum: 300 SP a day.

Streak Shields: earned every 7 streak days or bought for 300 SP (max 2). A shield is
used automatically if exactly one day is missed.

## Install (one time, by someone with console access)

1. Firebase console > Firestore Database > **Rules**.
2. Open `gamification.rules.fragment` and paste the part between the `CUT` lines
   inside `match /databases/{database}/documents { ... }`.
3. In the existing `match /users/{...}` block, delete any `allow write`,
   `allow create` or `allow update` line (keep the read lines). Firestore joins
   `allow` lines with OR, so an old "owner can write" line would bypass every check.
4. Publish. The console shows an error if anything is pasted in the wrong place.
5. Create the 14 `dailyDropKeys` documents. The answers are kept privately by Noor,
   not in this repo.

Nothing else in the app writes the protected fields (`points`, `streakCount`,
`bestStreakCount`, `lastDropDay`, `streakShields`, `dropsPlayed`, `perfectDrops`,
`totalCorrect`, `claimedRewards`, `equippedCosmetics`). Profile, status and Guardian
writes are unaffected.

## Testing the rules

`tests/` contains automated checks that run against the local Firestore emulator
(never the real project). They need Node.js and Java 21 or newer.

```
cd firebase/tests
npm install
npm test
```

They check, among other things, that a player cannot: play twice in one day, play
"tomorrow" by changing the phone date, read the answers before answering, inflate
points or streaks, pay less than a reward's price, buy without enough points, or
equip a theme they do not own.

## Giving test accounts points

Edit `points` on `users/{uid}` in the console. The console is the administrator and
is not limited by the rules; the app is.

## App-wide theme

`Components/PTTheme.swift` now has `ThemeManager`, built on Swift's Observation framework.
Any screen that reads `PT.bg`, `PT.card`, `PT.accent` or `PT.highlight` inside its body
redraws automatically when a reward theme is equipped or previewed. Screens must use
computed properties (`private var background: Color { PT.bg }`), not stored `let` colours.
