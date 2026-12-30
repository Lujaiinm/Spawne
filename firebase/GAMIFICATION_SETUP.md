# Daily Drop & Rewards: server setup (Features 7 & 8)

Owner: Noor Al Tooq (202402786)

The app no longer decides how many points a player gets. Every change to points,
streaks, shields and owned themes is checked by Firestore Security Rules on Google's
servers. This works on the free Spark plan; no Cloud Functions are needed.

## How a Daily Drop is scored

1. **Lock.** The app creates `users/{uid}/dailyDrops/{day}` with the player's three answers.
   The rules accept it only if `day` is today on the **server clock** (midnight Bahrain
   time), and only once: the document can never be created again or edited.
2. **Check.** The app asks `dailyDropChecks/{day}/questions/{0-2}`. The rules allow each read
   only if the player's own locked answer is right, so the server says yes or no without
   giving away the correct option.
3. **Score.** One transaction marks the day as scored and updates the player document.
   The rules recompute everything: which answers were right, the streak, the
   multiplier, the score, shields, and the new balance. Any other number is rejected.

Scoring: 40 SP per correct answer, +30 for 3/3, multiplied by the streak bonus
(×1.0 on day 1, +0.2 per day, ×2.0 from day 6). Maximum: 300 SP a day.

4. **Finish.** "Show answers" or a used Second Chance sets `revealed`. Only then does the
   answer key open, so it cannot be used to cheat with a Second Chance.

## Questions from the API

Questions come from the Open Trivia DB API (opentdb.com, free, no key, CC BY-SA 4.0,
category "Video Games", over 1,000 questions). An account with the `admin` claim opens
**Daily Drop > Question bank (admin)** and imports 7, 30 or 90 days (90 days = 270
questions, about 40 seconds because the API allows one request every 5 seconds).

Why an admin import and not a direct call from every phone: the API sends the correct
answers together with the questions, so every player could read them. The import stores
them apart:

| Document | Content | Who can read it |
| --- | --- | --- |
| `dailyDropSets/{day}` | questions and options | players, from that day on |
| `dailyDropKeys/{day}` | correct letters | a player who has finished that day |
| `dailyDropKeys/{day}/hints/{0-2}` | two wrong letters | a player who used a Hint on that question |

A day without a set uses the 42 built-in questions and the 14 original keys. Hints need
an API day.

## Power-ups and the pet

| Item | Price | Effect |
| --- | --- | --- |
| Hint | 50 SP | removes two wrong options, before locking |
| Second Chance | 100 SP | answers one wrong question again, on the same day |
| Double Points | 200 SP | doubles that day's final score |

A player can hold five of each. An item is taken in the same commit as its effect, and
the rules refuse one without the other.

The pet's stage depends only on the streak: egg (day 1), Hatchling (3), Kitten (7),
Prowler (14), Champion (30), Legend (60). When a streak of 3 days or more ends, the pet is
saved to `users/{uid}/pastPets` in the commit that starts the next streak. Other players
read `playerPets/{uid}`, which the rules accept only if it equals the real streak, and
only if the profile is shared and not private.

## Achievements and daily goals

Both pay Spawne Points when the player taps Claim, so there is always a next goal, and the
points lead back to Rewards.

- **18 achievements** pay once, from 50 to 1,000 SP. The claimed ones are in `achievements`.
- **Daily goals** start again at midnight, Bahrain time: log in (10 SP), play the Daily Drop
  (15), get 2 answers right (25), and claim all three (30). Up to 80 SP a day. They are in
  `dailyGoals` `{day, done}`, and `checkIns` counts the days the login was claimed.

The rules check that the goal is really reached, that the reward is exact and that it is paid
only once. Goals and rewards are in `AchievementRules.swift` and in the rules file: change both.

The evening reminder is a local notification. It needs no server and no Firebase setup.

Streak Shields: earned every 7 streak days or bought for 300 SP (max 2). A shield is
used automatically if exactly one day is missed.

## Install (one time, by someone with console access)

If an older version of this fragment is already published, replace all of it. Publish the
new rules and update everyone's app at the same time.

1. Firebase console > Firestore Database > **Rules**.
2. Open `gamification.rules.fragment` and paste the part between the `CUT` lines
   inside `match /databases/{database}/documents { ... }`.
3. In the existing `match /users/{...}` block, delete any `allow write`,
   `allow create` or `allow update` line (keep the read lines). Firestore joins
   `allow` lines with OR, so an old "owner can write" line would bypass every check.
4. Publish. The console shows an error if anything is pasted in the wrong place.
5. Keep the 14 original `dailyDropKeys` documents ("0" to "13"). The answers are kept
   privately by Noor, not in this repo.
6. Sign in with the admin account and import questions (see above).

Nothing else in the app writes the protected fields (`points`, `streakCount`,
`bestStreakCount`, `lastDropDay`, `streakShields`, `dropsPlayed`, `perfectDrops`,
`totalCorrect`, `claimedRewards`, `equippedCosmetics`, `powerUps`, `petItems`, `petOutfit`,
`achievements`, `dailyGoals`, `checkIns`). Profile, status and Guardian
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
equip a theme they do not own. They also check that power-ups are paid for and used
once, that a Second Chance pays exactly the difference, that hidden answers stay hidden,
that the public pet cannot show a fake streak, and that the largest possible request stays
under Firestore's limit of 1,000 expressions.

## Giving test accounts points

Edit `points` on `users/{uid}` in the console. The console is the administrator and
is not limited by the rules; the app is.

## App-wide theme

`Components/PTTheme.swift` now has `ThemeManager`, built on Swift's Observation framework.
Any screen that reads `PT.bg`, `PT.card`, `PT.accent` or `PT.highlight` inside its body
redraws automatically when a reward theme is equipped or previewed. Screens must use
computed properties (`private var background: Color { PT.bg }`), not stored `let` colours.
