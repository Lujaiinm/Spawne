// Automated checks for firebase/gamification.rules.fragment (Features 7 and 8).
// Run from firebase/tests:  npm install  then  npm test
// Uses the local Firestore emulator only; nothing touches the real project.

import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment
} from '@firebase/rules-unit-testing';
import {
  doc,
  getDoc,
  runTransaction,
  serverTimestamp,
  setDoc,
  updateDoc
} from 'firebase/firestore';

const fragment = readFileSync(new URL('../gamification.rules.fragment', import.meta.url), 'utf8');
const rules = `rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
${fragment}
  }
}`;

const DAY_MS = 86_400_000;
const OFFSET_MS = 3 * 60 * 60 * 1000;
const today = () => Math.floor((Date.now() + OFFSET_MS) / DAY_MS);
const slot = (day) => String(((day % 14) + 14) % 14);

// Mirrors GamificationRules.swift
const base = (n) => n * 40 + (n === 3 ? 30 : 0);
const multiplier = (streak) => 100 + 20 * Math.min(Math.max(streak, 1) - 1, 5);
const score = (n, streak) => (base(n) * multiplier(streak)) / 100;

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-spawne',
    firestore: { rules, host: '127.0.0.1', port: 8080 }
  });
});

after(async () => {
  await env?.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
});

async function seed(path, data) {
  await env.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), path), data);
  });
}

function player(uid = 'noor') {
  return env.authenticatedContext(uid).firestore();
}

async function lock(db, uid, day, answers) {
  return setDoc(doc(db, `users/${uid}/dailyDrops/${day}`), {
    day,
    answers,
    createdAt: serverTimestamp(),
    scored: false
  });
}

/** Scores a locked day the same way DropStore.score(day:) does. */
async function scoreDay(db, uid, day, key, overrides = {}) {
  const userRef = doc(db, `users/${uid}`);
  const dropRef = doc(db, `users/${uid}/dailyDrops/${day}`);
  return runTransaction(db, async (tx) => {
    const user = (await tx.get(userRef)).data() ?? {};
    const drop = (await tx.get(dropRef)).data();
    const correct = drop.answers.map((answer, i) => answer === key[i]);
    const n = correct.filter(Boolean).length;
    const previousDay = user.lastDropDay ?? -100;
    const previousStreak = user.streakCount ?? 0;
    const shields = user.streakShields ?? 0;
    const consecutive = previousDay === day - 1;
    const shieldUsed = !consecutive && previousDay === day - 2 && shields > 0 && previousStreak > 0;
    const streak = consecutive || shieldUsed ? previousStreak + 1 : 1;
    const earned = streak % 7 === 0 ? 1 : 0;
    const points = score(n, streak);

    tx.update(dropRef, {
      scored: true,
      correct,
      correctCount: n,
      score: points,
      streak,
      multiplier: multiplier(streak),
      shieldUsed,
      scoredAt: serverTimestamp(),
      ...overrides.drop
    });
    tx.update(userRef, {
      points: (user.points ?? 0) + points,
      streakCount: streak,
      bestStreakCount: Math.max(user.bestStreakCount ?? 0, streak),
      lastDropDay: day,
      streakShields: Math.min(shields - (shieldUsed ? 1 : 0) + earned, 2),
      dropsPlayed: (user.dropsPlayed ?? 0) + 1,
      perfectDrops: (user.perfectDrops ?? 0) + (n === 3 ? 1 : 0),
      totalCorrect: (user.totalCorrect ?? 0) + n,
      updatedAt: serverTimestamp(),
      ...overrides.user
    });
  });
}

describe('Daily Drop: locking answers (once per day, server clock)', () => {
  test('a player can lock today\'s answers', async () => {
    await assertSucceeds(lock(player(), 'noor', today(), ['A', 'B', 'C']));
  });

  test('cannot lock a different day (changing the phone date does not help)', async () => {
    await assertFails(lock(player(), 'noor', today() + 1, ['A', 'B', 'C']));
    await assertFails(lock(player(), 'noor', today() - 1, ['A', 'B', 'C']));
  });

  test('cannot lock twice or change answers after locking', async () => {
    const db = player();
    await assertSucceeds(lock(db, 'noor', today(), ['A', 'B', 'C']));
    await assertFails(lock(db, 'noor', today(), ['D', 'D', 'D']));
  });

  test('rejects invalid answers or extra fields', async () => {
    const db = player();
    await assertFails(lock(db, 'noor', today(), ['A', 'B']));
    await assertFails(lock(db, 'noor', today(), ['A', 'B', 'E']));
    await assertFails(setDoc(doc(db, `users/noor/dailyDrops/${today()}`), {
      day: today(), answers: ['A', 'B', 'C'], createdAt: serverTimestamp(), scored: true
    }));
  });

  test('cannot lock for another player or edit a locked day', async () => {
    await assertFails(lock(player('someone'), 'noor', today(), ['A', 'B', 'C']));
    const db = player();
    await lock(db, 'noor', today(), ['A', 'B', 'C']);
    await assertFails(updateDoc(doc(db, `users/noor/dailyDrops/${today()}`), { answers: ['B', 'B', 'B'] }));
  });
});

describe('Daily Drop: answer key secrecy', () => {
  test('key is hidden until the player locks their own answers', async () => {
    const key = ['B', 'B', 'C'];
    await seed(`dailyDropKeys/${slot(today())}`, { answers: key });
    const db = player();
    await assertFails(getDoc(doc(db, `dailyDropKeys/${slot(today())}`)));
    await lock(db, 'noor', today(), ['A', 'B', 'C']);
    await assertSucceeds(getDoc(doc(db, `dailyDropKeys/${slot(today())}`)));
  });

  test('tomorrow\'s key stays hidden', async () => {
    await seed(`dailyDropKeys/${slot(today() + 1)}`, { answers: ['A', 'A', 'A'] });
    const db = player();
    await lock(db, 'noor', today(), ['A', 'B', 'C']);
    await assertFails(getDoc(doc(db, `dailyDropKeys/${slot(today() + 1)}`)));
  });

  test('players cannot write keys', async () => {
    await assertFails(setDoc(doc(player(), 'dailyDropKeys/0'), { answers: ['A', 'A', 'A'] }));
  });
});

describe('Daily Drop: scoring', () => {
  const key = ['B', 'B', 'C'];

  beforeEach(async () => {
    await seed(`dailyDropKeys/${slot(today())}`, { answers: key });
  });

  test('correct scoring with a continuing streak is accepted', async () => {
    await seed('users/noor', { points: 100, streakCount: 2, lastDropDay: today() - 1 });
    const db = player();
    await lock(db, 'noor', today(), ['B', 'B', 'A']); // 2 correct
    await assertSucceeds(scoreDay(db, 'noor', today(), key));
    const user = (await getDoc(doc(db, 'users/noor'))).data();
    // 2 correct = 80 SP, day 3 streak = x1.4 -> 112 SP
    if (user.points !== 212 || user.streakCount !== 3) {
      throw new Error(`unexpected result ${JSON.stringify(user)}`);
    }
  });

  test('a perfect first day earns 150 SP', async () => {
    await seed('users/noor', {});
    const db = player();
    await lock(db, 'noor', today(), key);
    await assertSucceeds(scoreDay(db, 'noor', today(), key));
    const user = (await getDoc(doc(db, 'users/noor'))).data();
    if (user.points !== 150 || user.perfectDrops !== 1) throw new Error(JSON.stringify(user));
  });

  test('inflating the points is rejected', async () => {
    await seed('users/noor', { points: 100 });
    const db = player();
    await lock(db, 'noor', today(), ['A', 'A', 'A']);
    await assertFails(scoreDay(db, 'noor', today(), key, { user: { points: 99999 } }));
  });

  test('claiming answers were correct when they were not is rejected', async () => {
    await seed('users/noor', {});
    const db = player();
    await lock(db, 'noor', today(), ['A', 'A', 'A']); // 0 correct
    await assertFails(scoreDay(db, 'noor', today(), key, {
      drop: { correct: [true, true, true], correctCount: 3, score: 150 },
      user: { points: 150, perfectDrops: 1, totalCorrect: 3 }
    }));
  });

  test('faking a longer streak is rejected', async () => {
    await seed('users/noor', { streakCount: 1, lastDropDay: today() - 5 });
    const db = player();
    await lock(db, 'noor', today(), key);
    await assertFails(scoreDay(db, 'noor', today(), key, {
      drop: { streak: 6, multiplier: 200, score: 300 },
      user: { streakCount: 6, bestStreakCount: 6, points: 300 }
    }));
  });

  test('a day can only be scored once', async () => {
    await seed('users/noor', {});
    const db = player();
    await lock(db, 'noor', today(), key);
    await assertSucceeds(scoreDay(db, 'noor', today(), key));
    await assertFails(scoreDay(db, 'noor', today(), key));
  });

  test('a missed day uses a Streak Shield and keeps the streak', async () => {
    await seed('users/noor', { points: 0, streakCount: 5, lastDropDay: today() - 2, streakShields: 1 });
    const db = player();
    await lock(db, 'noor', today(), key);
    await assertSucceeds(scoreDay(db, 'noor', today(), key));
    const user = (await getDoc(doc(db, 'users/noor'))).data();
    // streak 6 -> x2.0, perfect 150 -> 300 SP, shield spent
    if (user.streakCount !== 6 || user.streakShields !== 0 || user.points !== 300) {
      throw new Error(JSON.stringify(user));
    }
  });

  test('reaching a 7-day streak earns a free shield', async () => {
    await seed('users/noor', { streakCount: 6, lastDropDay: today() - 1, streakShields: 0 });
    const db = player();
    await lock(db, 'noor', today(), key);
    await assertSucceeds(scoreDay(db, 'noor', today(), key));
    const user = (await getDoc(doc(db, 'users/noor'))).data();
    if (user.streakCount !== 7 || user.streakShields !== 1) throw new Error(JSON.stringify(user));
  });
});

describe('Player document protection', () => {
  test('points and streaks cannot be edited directly', async () => {
    await seed('users/noor', { points: 10 });
    const db = player();
    await assertFails(updateDoc(doc(db, 'users/noor'), { points: 100000 }));
    await assertFails(updateDoc(doc(db, 'users/noor'), { streakCount: 50 }));
    await assertFails(updateDoc(doc(db, 'users/noor'), { claimedRewards: ['rose_surge'] }));
  });

  test('a new player document cannot start with points', async () => {
    await assertFails(setDoc(doc(player(), 'users/noor'), { points: 5000 }));
    await assertSucceeds(setDoc(doc(player(), 'users/noor'), { gamificationStartedAt: serverTimestamp() }));
  });

  test('other features can still save their own fields', async () => {
    await seed('users/noor', { points: 10 });
    await assertSucceeds(setDoc(doc(player(), 'users/noor'), { status: 'Online', bio: 'hi' }, { merge: true }));
  });

  test('players cannot edit someone else\'s document', async () => {
    await seed('users/noor', { points: 10 });
    await assertFails(updateDoc(doc(player('someone'), 'users/noor'), { bio: 'hacked' }));
  });
});

describe('Rewards', () => {
  const buy = (db, points, owned) => updateDoc(doc(db, 'users/noor'), {
    points, claimedRewards: owned, updatedAt: serverTimestamp()
  });

  test('buying a theme at the right price works', async () => {
    await seed('users/noor', { points: 1000 });
    await assertSucceeds(buy(player(), 100, ['solar_flare']));
  });

  test('paying less than the price is rejected', async () => {
    await seed('users/noor', { points: 1000 });
    await assertFails(buy(player(), 999, ['solar_flare']));
  });

  test('buying without enough points is rejected', async () => {
    await seed('users/noor', { points: 500 });
    await assertFails(buy(player(), -400, ['solar_flare']));
  });

  test('buying twice or adding two themes at once is rejected', async () => {
    await seed('users/noor', { points: 5000, claimedRewards: ['solar_flare'] });
    const db = player();
    await assertFails(buy(db, 4100, ['solar_flare', 'solar_flare']));
    await assertFails(buy(db, 2900, ['solar_flare', 'midnight_grid', 'pearl_diver']));
    await assertFails(buy(db, 5000, ['solar_flare', 'unknown_theme']));
  });

  test('Streak Shields cost 300 SP and you can hold two', async () => {
    await seed('users/noor', { points: 1000, streakShields: 1 });
    const db = player();
    await assertSucceeds(updateDoc(doc(db, 'users/noor'), { points: 700, streakShields: 2 }));
    await assertFails(updateDoc(doc(db, 'users/noor'), { points: 400, streakShields: 3 }));
  });

  test('only owned themes can be equipped', async () => {
    await seed('users/noor', { claimedRewards: ['solar_flare'] });
    const db = player();
    await assertSucceeds(updateDoc(doc(db, 'users/noor'), { equippedCosmetics: { theme: 'solar_flare' } }));
    await assertSucceeds(updateDoc(doc(db, 'users/noor'), { equippedCosmetics: { theme: 'neon_fade' } }));
    await assertFails(updateDoc(doc(db, 'users/noor'), { equippedCosmetics: { theme: 'rose_surge' } }));
  });
});
