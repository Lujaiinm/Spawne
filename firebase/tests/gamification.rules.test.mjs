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
  arrayUnion,
  collection,
  doc,
  getDoc,
  getDocs,
  increment,
  limit,
  orderBy,
  query,
  runTransaction,
  serverTimestamp,
  setDoc,
  updateDoc,
  writeBatch
} from 'firebase/firestore';

const fragment = readFileSync(new URL('../gamification.rules.fragment', import.meta.url), 'utf8');
const rules = `rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    // Stands in for the read line in the group's own users block (see step 2 of the install notes).
    match /users/{uid} { allow get: if request.auth != null && request.auth.uid == uid; }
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

// ---------------------------------------------------------------------------
// Second set of features: API questions, power-ups, Second Chance, pet, past pets
// ---------------------------------------------------------------------------

const KEY = ['B', 'B', 'C'];
const admin = () => env.authenticatedContext('boss', { admin: true }).firestore();
const question = (n) => ({ category: 'Video Games', prompt: `Question ${n}?`, options: ['a', 'b', 'c', 'd'] });
const set = (day) => ({
  day, source: 'Open Trivia DB', questions: [question(1), question(2), question(3)], createdAt: serverTimestamp()
});

async function seedApiDay(day = today()) {
  await seed(`dailyDropSets/${day}`, set(day));
  await seed(`dailyDropKeys/${day}`, { answers: KEY });
  for (const q of [0, 1, 2]) await seed(`dailyDropKeys/${day}/hints/${q}`, { remove: ['A', 'D'] });
}

const dropRef = (db, day = today()) => doc(db, `users/noor/dailyDrops/${day}`);
const userRef = (db) => doc(db, 'users/noor');
const read = async (db, path) => (await getDoc(doc(db, path))).data();
const check = (db, q, day = today()) => getDoc(doc(db, `dailyDropChecks/${day}/questions/${q}`));

function lockApi(db, answers, extra = {}, user = null) {
  const batch = writeBatch(db);
  batch.set(dropRef(db), {
    day: today(), answers, createdAt: serverTimestamp(), scored: false, source: 'api', doublePoints: false, ...extra
  });
  if (user) batch.update(userRef(db), user);
  return batch.commit();
}

function useHint(db, questions, held) {
  const batch = writeBatch(db);
  batch.set(doc(db, `users/noor/dropHints/${today()}`), { day: today(), questions });
  if (held !== null) batch.update(userRef(db), { powerUps: { hint: held }, updatedAt: serverTimestamp() });
  return batch.commit();
}

function startRetry(db, q, letter, held = 0) {
  const batch = writeBatch(db);
  batch.update(dropRef(db), { retryQuestion: q, retryAnswer: letter });
  if (held !== null) batch.update(userRef(db), { powerUps: { secondChance: held }, updatedAt: serverTimestamp() });
  return batch.commit();
}

function settleRetry(db, drop, user) {
  const batch = writeBatch(db);
  batch.update(dropRef(db), { revealed: true, ...drop });
  if (user) batch.update(userRef(db), { ...user, updatedAt: serverTimestamp() });
  return batch.commit();
}

describe('API questions', () => {
  const publish = (db, day) => {
    const batch = writeBatch(db);
    batch.set(doc(db, `dailyDropSets/${day}`), set(day));
    batch.set(doc(db, `dailyDropKeys/${day}`), { answers: KEY });
    for (const q of [0, 1, 2]) batch.set(doc(db, `dailyDropKeys/${day}/hints/${q}`), { remove: ['A', 'D'] });
    return batch.commit();
  };

  test('an admin can publish a month in one batch, a player cannot publish', async () => {
    const db = admin();
    const batch = writeBatch(db);
    for (let day = today(); day < today() + 30; day += 1) {
      batch.set(doc(db, `dailyDropSets/${day}`), set(day));
      batch.set(doc(db, `dailyDropKeys/${day}`), { answers: KEY });
      for (const q of [0, 1, 2]) batch.set(doc(db, `dailyDropKeys/${day}/hints/${q}`), { remove: ['A', 'D'] });
    }
    await assertSucceeds(batch.commit());
    await assertFails(publish(player(), today() + 40));
  });

  test('a published day cannot be changed, and past days cannot be added', async () => {
    const db = admin();
    await publish(db, today());
    await assertFails(publish(db, today()));
    await assertFails(publish(db, today() - 1));
  });

  test('players see today\'s questions but not tomorrow\'s, and never the list', async () => {
    await seedApiDay();
    await seedApiDay(today() + 1);
    await assertSucceeds(getDoc(doc(player(), `dailyDropSets/${today()}`)));
    await assertFails(getDoc(doc(player(), `dailyDropSets/${today() + 1}`)));
    await assertFails(getDocs(collection(player(), 'dailyDropSets')));
    await assertSucceeds(getDocs(collection(admin(), 'dailyDropSets')));
  });

  test('answers must be locked for the question set that is really live', async () => {
    await seed('users/noor', {});
    await assertFails(lockApi(player(), KEY)); // no API set today
    await seedApiDay();
    await assertFails(lockApi(player(), KEY, { source: 'bank' }));
    await assertFails(lock(player(), 'noor', today(), KEY)); // old app without a source
    await assertSucceeds(lockApi(player(), KEY));
  });

  test('checks reveal only whether my own answer is right, and the key stays shut', async () => {
    await seedApiDay();
    await seed('users/noor', {});
    const db = player();
    await assertFails(check(db, 0)); // nothing locked yet
    await lockApi(db, ['B', 'A', 'C']);
    await assertSucceeds(check(db, 0));
    await assertFails(check(db, 1));
    await assertSucceeds(check(db, 2));
    await assertFails(getDoc(doc(db, `dailyDropKeys/${today()}`)));
    await assertSucceeds(scoreDay(db, 'noor', today(), KEY));
    await assertFails(getDoc(doc(db, `dailyDropKeys/${today()}`)));
    await assertSucceeds(updateDoc(dropRef(db), { revealed: true }));
    await assertSucceeds(getDoc(doc(db, `dailyDropKeys/${today()}`)));
  });

  test('the built-in bank still works on days without an API set', async () => {
    await seed(`dailyDropKeys/${slot(today())}`, { answers: KEY });
    await seed('users/noor', {});
    const db = player();
    await assertSucceeds(lockApi(db, ['B', 'A', 'C'], { source: 'bank' }));
    await assertSucceeds(check(db, 0));
    await assertFails(check(db, 1));
    await assertSucceeds(scoreDay(db, 'noor', today(), KEY));
    await assertFails(getDoc(doc(db, `dailyDropKeys/${slot(today())}`)));
  });
});

describe('Power-ups', () => {
  const buy = (db, points, powerUps) => updateDoc(userRef(db), { points, powerUps, updatedAt: serverTimestamp() });

  test('each power-up costs its exact price, five at most, one at a time', async () => {
    await seed('users/noor', { points: 1000 });
    const db = player();
    await assertFails(buy(db, 960, { hint: 1 }));
    await assertFails(buy(db, 900, { hint: 2 }));
    await assertFails(buy(db, 850, { hint: 1, secondChance: 1 }));
    await assertFails(buy(db, 1000, { cheat: 1 }));
    await assertSucceeds(buy(db, 950, { hint: 1 }));
    await assertSucceeds(buy(db, 850, { hint: 1, secondChance: 1 }));
    await assertSucceeds(buy(db, 650, { hint: 1, secondChance: 1, doublePoints: 1 }));
    await seed('users/noor', { points: 1000, powerUps: { hint: 5 } });
    await assertFails(buy(db, 950, { hint: 6 }));
    await seed('users/noor', { points: 40 });
    await assertFails(buy(db, -10, { hint: 1 }));
  });

  test('a player cannot give themselves power-ups', async () => {
    await seed('users/noor', { points: 0, powerUps: { hint: 1 } });
    await assertFails(updateDoc(userRef(player()), { powerUps: { hint: 5 } }));
    await assertFails(updateDoc(userRef(player()), { powerUps: { hint: 0, doublePoints: 1 } }));
    await assertFails(setDoc(doc(player('new'), 'users/new'), { powerUps: { hint: 5 } }));
  });

  test('a hint opens only the paid question, and only before locking', async () => {
    await seedApiDay();
    await seed('users/noor', { powerUps: { hint: 2 } });
    const db = player();
    const hint = (q) => getDoc(doc(db, `dailyDropKeys/${today()}/hints/${q}`));
    await assertFails(hint(1));
    await assertFails(useHint(db, [1], null)); // not paid
    await assertFails(useHint(db, [0, 1], 1)); // two for one
    await assertSucceeds(useHint(db, [1], 1));
    await assertSucceeds(hint(1));
    await assertFails(hint(0));
    await assertFails(useHint(db, [1, 1], 0));
    await assertSucceeds(useHint(db, [1, 2], 0));
    await assertFails(useHint(db, [1, 2, 0], -1));
    await seed('users/noor', { powerUps: { hint: 1 } });
    await lockApi(db, KEY);
    await assertFails(useHint(db, [1, 2, 0], 0));
  });

  test('Double Points must be paid for, and doubles the score exactly', async () => {
    await seedApiDay();
    await seed('users/noor', { points: 0, powerUps: { doublePoints: 1 }, streakCount: 5, lastDropDay: today() - 1 });
    const db = player();
    await assertFails(lockApi(db, KEY, { doublePoints: true }));
    await assertSucceeds(lockApi(db, KEY, { doublePoints: true }, { powerUps: { doublePoints: 0 } }));
    await assertFails(scoreDay(db, 'noor', today(), KEY)); // single points
    await assertFails(scoreDay(db, 'noor', today(), KEY, { drop: { score: 900 }, user: { points: 900 } }));
    await assertSucceeds(scoreDay(db, 'noor', today(), KEY, { drop: { score: 600 }, user: { points: 600 } }));
  });

  test('double points are refused without the item', async () => {
    await seedApiDay();
    await seed('users/noor', { points: 0 });
    const db = player();
    await lockApi(db, KEY);
    await assertFails(scoreDay(db, 'noor', today(), KEY, { drop: { score: 300 }, user: { points: 300 } }));
  });
});

describe('Second Chance', () => {
  beforeEach(async () => {
    await seedApiDay();
    await seed('users/noor', { points: 0, powerUps: { secondChance: 1 } });
    const db = player();
    await lockApi(db, ['B', 'A', 'C']);
    await scoreDay(db, 'noor', today(), KEY); // 2 correct, 80 SP
  });

  test('a right retry pays exactly the difference, once', async () => {
    const db = player();
    await assertFails(startRetry(db, 1, 'B', null)); // not paid
    await assertFails(startRetry(db, 0, 'C')); // that answer was already right
    await assertFails(startRetry(db, 1, 'A')); // same answer again
    await assertSucceeds(startRetry(db, 1, 'B'));
    await assertFails(startRetry(db, 1, 'C', -1));
    await assertFails(getDoc(doc(db, `dailyDropKeys/${today()}`)));
    await assertSucceeds(check(db, 1));
    const right = { retryCorrect: true, correct: [true, true, true], correctCount: 3, score: 150 };
    await assertFails(settleRetry(db, right, { points: 500, perfectDrops: 1, totalCorrect: 3 }));
    await assertFails(settleRetry(db, { ...right, score: 300 }, { points: 300, perfectDrops: 1, totalCorrect: 3 }));
    await assertSucceeds(settleRetry(db, right, { points: 150, perfectDrops: 1, totalCorrect: 3 }));
    await assertFails(settleRetry(db, right, { points: 220, perfectDrops: 2, totalCorrect: 4 }));
    await assertSucceeds(getDoc(doc(db, `dailyDropKeys/${today()}`)));
  });

  test('a wrong retry earns nothing and cannot be claimed as right', async () => {
    const db = player();
    await assertSucceeds(startRetry(db, 1, 'D'));
    await assertFails(check(db, 1));
    await assertFails(settleRetry(db,
      { retryCorrect: true, correct: [true, true, true], correctCount: 3, score: 150 },
      { points: 150, perfectDrops: 1, totalCorrect: 3 }));
    await assertSucceeds(settleRetry(db, { retryCorrect: false }));
    if ((await read(db, 'users/noor')).points !== 80) throw new Error('points changed');
  });

  test('no Second Chance after the answers were shown', async () => {
    const db = player();
    await assertSucceeds(updateDoc(dropRef(db), { revealed: true }));
    await assertFails(startRetry(db, 1, 'B'));
  });
});

describe('Streak pet', () => {
  const card = (extra = {}) => ({
    streakCount: 9, bestStreakCount: 9, lastDropDay: today(), streakShields: 0, petOutfit: {}, ...extra
  });
  const owner = { streakCount: 9, bestStreakCount: 9, lastDropDay: today() };

  test('accessories cost their price and go in their own slot', async () => {
    await seed('users/noor', { points: 5000 });
    const db = player();
    const buy = (points, petItems) => updateDoc(userRef(db), { points, petItems, updatedAt: serverTimestamp() });
    const wear = (petOutfit) => updateDoc(userRef(db), { petOutfit, updatedAt: serverTimestamp() });
    await assertFails(wear({ head: 'head_crown' }));
    await assertFails(buy(4999, ['head_crown']));
    await assertFails(buy(5000, ['head_fake']));
    await assertSucceeds(buy(2000, ['head_crown']));
    await assertFails(buy(2000, ['head_crown', 'head_crown']));
    await assertSucceeds(buy(1750, ['head_crown', 'neck_bowtie']));
    await assertFails(wear({ face: 'head_crown' }));
    await assertFails(wear({ tail: 'head_crown' }));
    await assertSucceeds(wear({ head: 'head_crown', neck: 'neck_bowtie' }));
    await assertSucceeds(wear({}));
  });

  test('the public pet must match the real streak', async () => {
    await seed('users/noor', owner);
    const db = player();
    await assertFails(setDoc(doc(db, 'playerPets/noor'), card({ streakCount: 100 })));
    await assertFails(setDoc(doc(player('someone'), 'playerPets/noor'), card()));
    await assertSucceeds(setDoc(doc(db, 'playerPets/noor'), card()));
  });

  test('others see the pet and past pets only on a shared, public profile', async () => {
    await seed('users/noor', owner);
    await seed('playerPets/noor', card());
    await seed('users/noor/pastPets/5', { endedDay: 5, days: 4, outfit: {}, savedAt: serverTimestamp() });
    const friend = player('friend');
    const pets = (db) => getDocs(query(collection(db, 'users/noor/pastPets'), orderBy('endedDay', 'desc'), limit(10)));
    await assertFails(getDoc(doc(friend, 'playerPets/noor')));
    await seed('spawnePlayersPublic/noor', { name: 'Noor' });
    await assertSucceeds(getDoc(doc(friend, 'playerPets/noor')));
    await assertSucceeds(pets(friend));
    await seed('users/noor', { ...owner, isPrivate: true });
    await assertFails(getDoc(doc(friend, 'playerPets/noor')));
    await assertFails(pets(friend));
    await assertSucceeds(pets(player()));
  });

  test('a past pet is saved only with the commit that really ended the streak', async () => {
    await seedApiDay();
    const ended = today() - 4;
    await seed('users/noor', { points: 0, streakCount: 8, bestStreakCount: 8, lastDropDay: ended });
    const db = player();
    const pet = (days) => ({ endedDay: ended, days, outfit: {}, savedAt: serverTimestamp() });
    const petRef = doc(db, `users/noor/pastPets/${ended}`);
    await assertFails(setDoc(petRef, pet(8))); // no new streak started
    await lockApi(db, KEY);
    const score = (days) => {
      const batch = writeBatch(db);
      batch.set(petRef, pet(days));
      batch.update(dropRef(db), {
        scored: true, correct: [true, true, true], correctCount: 3, score: 150, streak: 1,
        multiplier: 100, shieldUsed: false, scoredAt: serverTimestamp()
      });
      batch.update(userRef(db), {
        points: 150, streakCount: 1, bestStreakCount: 8, lastDropDay: today(), streakShields: 0,
        dropsPlayed: 1, perfectDrops: 1, totalCorrect: 3, updatedAt: serverTimestamp()
      });
      return batch.commit();
    };
    await assertFails(score(50));
    await assertSucceeds(score(8));
    await assertFails(setDoc(petRef, pet(8)));
  });
});

describe('Largest possible request', () => {
  test('shield, seven-day reward, Double Points and a full account stay under Firestore\'s limits', async () => {
    await seedApiDay();
    const all = ['neck_bowtie', 'head_party', 'face_glasses', 'neck_scarf', 'head_headset', 'face_shades', 'head_ghutra', 'neck_medal', 'head_crown'];
    const outfit = { head: 'head_crown', face: 'face_shades', neck: 'neck_medal' };
    await seed('users/noor', {
      points: 9000, streakCount: 20, bestStreakCount: 40, lastDropDay: today() - 2, streakShields: 1,
      dropsPlayed: 80, perfectDrops: 9, totalCorrect: 150, petItems: all, petOutfit: outfit,
      claimedRewards: ['solar_flare', 'midnight_grid', 'pearl_diver', 'aqua_pulse', 'rose_surge'],
      equippedCosmetics: { theme: 'rose_surge' }, powerUps: { hint: 5, secondChance: 5, doublePoints: 5 },
      displayName: 'Noor', status: 'Online', isPrivate: false
    });
    const db = player();
    const held = { hint: 5, secondChance: 5, doublePoints: 4 };
    await assertSucceeds(lockApi(db, ['B', 'A', 'C'], { doublePoints: true }, { powerUps: held, updatedAt: serverTimestamp() }));
    // 80 base x2.0 streak x2 Double Points
    await assertSucceeds(scoreDay(db, 'noor', today(), KEY, { drop: { score: 320 }, user: { points: 9320 } }));
    const batch = writeBatch(db);
    batch.update(dropRef(db), { retryQuestion: 1, retryAnswer: 'B' });
    batch.update(userRef(db), { powerUps: { ...held, secondChance: 4 }, updatedAt: serverTimestamp() });
    await assertSucceeds(batch.commit());
    await assertSucceeds(settleRetry(db,
      { retryCorrect: true, correct: [true, true, true], correctCount: 3, score: 600 },
      { points: 9600, perfectDrops: 10, totalCorrect: 153 }));
    await assertSucceeds(updateDoc(userRef(db), { petOutfit: { head: 'head_ghutra' }, updatedAt: serverTimestamp() }));
  });
});

describe('Exact write formats used by DropStore.swift', () => {
  const spend = (kind) => ({ [`powerUps.${kind}`]: increment(-1), updatedAt: serverTimestamp() });

  test('hint, Double Points lock, Second Chance and show answers', async () => {
    await seedApiDay();
    await seed('users/noor', { points: 0, powerUps: { hint: 2, secondChance: 1, doublePoints: 1 } });
    const db = player();
    const hint = (q) => {
      const batch = writeBatch(db);
      batch.set(doc(db, `users/noor/dropHints/${today()}`), { day: today(), questions: arrayUnion(q) }, { merge: true });
      batch.update(userRef(db), spend('hint'));
      return batch.commit();
    };
    await assertSucceeds(hint(2));
    await assertSucceeds(hint(0));
    await assertFails(hint(1)); // none left
    const lockBatch = writeBatch(db);
    lockBatch.set(dropRef(db), {
      day: today(), answers: ['B', 'A', 'C'], createdAt: serverTimestamp(), scored: false, source: 'api', doublePoints: true
    });
    lockBatch.update(userRef(db), spend('doublePoints'));
    await assertSucceeds(lockBatch.commit());
    await assertSucceeds(scoreDay(db, 'noor', today(), KEY, { drop: { score: 160 }, user: { points: 160 } }));
    const retry = writeBatch(db);
    retry.update(dropRef(db), { retryQuestion: 1, retryAnswer: 'C' });
    retry.update(userRef(db), spend('secondChance'));
    await assertSucceeds(retry.commit());
    await assertSucceeds(settleRetry(db, { retryCorrect: false }));
    const user = await read(db, 'users/noor');
    if (Object.values(user.powerUps).some((held) => held !== 0) || user.points !== 160) {
      throw new Error(JSON.stringify(user));
    }
  });

  test('buying the first power-up creates the map, and buying items keeps their order', async () => {
    await seed('users/noor', { points: 1000 });
    const db = player();
    await assertSucceeds(updateDoc(userRef(db), { 'powerUps.hint': 1, points: 950, updatedAt: serverTimestamp() }));
    await assertSucceeds(updateDoc(userRef(db), { petItems: ['neck_bowtie'], points: 700, updatedAt: serverTimestamp() }));
    await assertSucceeds(updateDoc(userRef(db), { petOutfit: { neck: 'neck_bowtie' }, updatedAt: serverTimestamp() }));
    await assertSucceeds(setDoc(doc(db, 'playerPets/noor'), {
      streakCount: 0, bestStreakCount: 0, lastDropDay: -100, streakShields: 0, petOutfit: { neck: 'neck_bowtie' }
    }));
  });
});

describe('Achievements and daily goals', () => {
  const claim = (db, achievements, points, extra = {}) =>
    updateDoc(userRef(db), { achievements, points, updatedAt: serverTimestamp(), ...extra });
  const goal = (db, done, points, extra = {}, day = today()) =>
    updateDoc(userRef(db), { dailyGoals: { day, done }, points, updatedAt: serverTimestamp(), ...extra });

  test('an achievement pays its exact points, once, and only when reached', async () => {
    await seed('users/noor', { points: 100, bestStreakCount: 7, totalCorrect: 29 });
    const db = player();
    await assertFails(claim(db, ['on_a_roll'], 9999));
    await assertFails(claim(db, ['twelve_day_legend'], 300)); // streak too short
    await assertFails(claim(db, ['sharp_shooter'], 250)); // 29 of 30
    await assertFails(claim(db, ['made_up'], 150));
    await assertFails(claim(db, ['first_pulse', 'on_a_roll'], 300)); // two at once
    await assertFails(claim(db, ['on_a_roll'], 250, { bestStreakCount: 60 }));
    await assertFails(claim(player('someone'), ['on_a_roll'], 250));
    await assertSucceeds(claim(db, ['on_a_roll'], 250));
    await assertFails(claim(db, ['on_a_roll', 'on_a_roll'], 400));
    await assertFails(claim(db, [], 250)); // cannot be reset and claimed again
    await assertSucceeds(claim(db, ['on_a_roll', 'first_pulse'], 300));
  });

  test('collection achievements count what the player really owns', async () => {
    await seed('users/noor', {
      points: 0, claimedRewards: ['neon_fade', 'solar_flare', 'midnight_grid'],
      petItems: ['head_crown', 'face_shades', 'neck_medal'], petOutfit: { head: 'head_crown', face: 'face_shades' }
    });
    const db = player();
    await assertFails(claim(db, ['theme_collector'], 300)); // the free theme does not count
    await assertFails(claim(db, ['full_look'], 150));
    await assertFails(claim(db, ['full_wardrobe'], 750));
    await assertSucceeds(claim(db, ['dressed_up'], 50));
    await assertSucceeds(updateDoc(userRef(db), {
      petOutfit: { head: 'head_crown', face: 'face_shades', neck: 'neck_medal' }, updatedAt: serverTimestamp()
    }));
    await assertSucceeds(claim(db, ['dressed_up', 'full_look'], 200));
    await seed('users/noor', { points: 0, claimedRewards: ['solar_flare', 'midnight_grid', 'aqua_pulse'] });
    await assertSucceeds(claim(db, ['theme_collector'], 300));
  });

  test('daily login pays once a day and counts the day', async () => {
    await seed('users/noor', { points: 0, checkIns: 4, dailyGoals: { day: today() - 1, done: ['login', 'play'] } });
    const db = player();
    await assertFails(goal(db, ['login'], 10)); // the day must be counted
    await assertFails(goal(db, ['login'], 10, { checkIns: 6 }));
    await assertFails(goal(db, ['login'], 10, { checkIns: 5 }, today() + 1)); // phone date changed
    await assertFails(goal(db, ['login'], 50, { checkIns: 5 }));
    await assertSucceeds(goal(db, ['login'], 10, { checkIns: 5 }));
    await assertFails(goal(db, ['login', 'login'], 20, { checkIns: 6 }));
    await assertFails(goal(db, ['login'], 20, { checkIns: 6 }));
    await assertFails(updateDoc(userRef(db), { checkIns: 30 }));
  });

  test('play, two right and the bonus need the real result', async () => {
    await seedApiDay();
    await seed('users/noor', { points: 0 });
    const db = player();
    await assertSucceeds(goal(db, ['login'], 10, { checkIns: 1 }));
    await assertFails(goal(db, ['login', 'play'], 25));
    await assertFails(goal(db, ['login', 'two_right'], 35));
    await assertFails(goal(db, ['login', 'all_done'], 40));
    await lockApi(db, ['B', 'A', 'C']);
    await assertFails(goal(db, ['login', 'two_right'], 35)); // locked but not scored
    await assertSucceeds(scoreDay(db, 'noor', today(), KEY)); // 80 SP
    await assertSucceeds(goal(db, ['login', 'play'], 105));
    await assertFails(goal(db, ['login', 'play', 'all_done'], 135));
    await assertSucceeds(goal(db, ['login', 'play', 'two_right'], 130));
    await assertSucceeds(goal(db, ['login', 'play', 'two_right', 'all_done'], 160));
  });

  test('one right answer is not enough for the two-right goal', async () => {
    await seedApiDay();
    await seed('users/noor', { points: 0 });
    const db = player();
    await lockApi(db, ['B', 'A', 'A']);
    await assertSucceeds(scoreDay(db, 'noor', today(), KEY)); // 40 SP
    await assertFails(goal(db, ['two_right'], 65));
    await assertSucceeds(goal(db, ['play'], 55));
  });

  test('a new account cannot start with claimed goals or check-ins', async () => {
    await assertFails(setDoc(userRef(player()), { checkIns: 30 }));
    await assertFails(setDoc(userRef(player()), { achievements: [] }));
  });
});
