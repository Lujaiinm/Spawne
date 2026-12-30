# Live demo guide: Features 7 and 8

Owner: Noor Al Tooq (202402786)

Pets grow over weeks, so for a live demo you set the starting point in the Firebase console
(Firestore > `users/{your uid}`). The console is the administrator, so the rules do not block
it, and the app updates by itself while it is open. Practise the whole list once before the day.

## Before the demo

- [ ] New rules published (see `GAMIFICATION_SETUP.md`).
- [ ] Questions imported for today and after, from the admin account.
- [ ] Two accounts: yours (player card shared, profile not private) and a friend's.
- [ ] Your account has `points` = 9000 (type **number**).
- [ ] Notifications allowed for Spawne.

## Day numbers

`lastDropDay` counts days since 1 January 1970, Bahrain time. **30 December 2026 is 20817**; add 1
for each day after it (31 Dec = 20818, 1 Jan 2027 = 20819, 10 Jan = 20828).
Below, TODAY means the number of the demo day. All values must be of type **number**.

**To play again on the same day:** delete `users/{uid}/dailyDrops/TODAY` and
`users/{uid}/dropHints/TODAY`, then set `lastDropDay` as the scene needs.

## Scenes

1. **API questions.** As admin: Daily Drop > Question bank (admin) > 7 days > Import. The counter
   shows the download and "days ready" goes up. In the console, show that `dailyDropSets/TODAY` has no
   answers and `dailyDropKeys/TODAY` is separate.
2. **Sleepy pet, power-ups, hatching.** Set `streakCount` = 2, `lastDropDay` = TODAY - 1. The egg is
   sleepy (sad in the last 6 hours before midnight). In Rewards buy a Hint, a Second Chance and Double
   Points. In the Daily Drop use the Hint, turn on Double Points, and answer one question wrong on purpose.
   Lock in: the egg hatches, the pet is happy, and the score is doubled.
3. **Second Chance.** On the result, tap Retry on the wrong question. The correct answer is still hidden.
   A right retry adds the missing points; a wrong one shows the answers.
4. **Accessories.** In Rewards tap the Royal Crown to try it on, then tap the Ghutra to compare. Buy the
   Ghutra: the pet wears it for real. Then buy the
   Cool Shades and the Bow Tie: all three are worn together. Tap one again to take it off.
   **Daily goals and achievements.** Open them from the Daily Drop. Claim "Log in today", "Play the Daily
   Drop" and "Get 2 answers right", then the bonus. Claim "It Hatched!" and "Full Look". The balance goes up
   each time. To show the daily goals again, delete the `dailyGoals` field.
5. **Profile and friends.** Show your profile, then open your profile from the friend's account: same
   pet, same streak number.
6. **Later stages.** Set `streakCount` to 7, 14, 30 and 60 one after the other. The pet and flame change live.
7. **Reminder.** Reset the day, set `streakCount` = 5, `lastDropDay` = TODAY - 1, `streakShields` = 0. In the Daily Drop
   set the reminder to two minutes from now (Bahrain time) and lock the phone. Tap the notification: it
   opens the Daily Drop. Play, and explain that the reminder moves to tomorrow.
8. **Losing the pet.** Reset the day, set `streakCount` = 8, `lastDropDay` = TODAY - 4. The profile shows the Kitten under
   Past pets and an empty egg. Play: a new egg starts at day 1 and the Kitten is saved for good.

## Questions you may be asked

- **Why not call the API from every phone?** It returns the correct answers with the questions, so
  players could read them. The admin import keeps the answers on the server.
- **Can someone change their points or streak?** No. The Firestore rules recalculate every change. There
  are 53 automated tests for this in `firebase/tests`.
- **Why would users come back?** The pet grows for 60 days and can be lost, others can see it, and
  power-ups are used up, so points always have a purpose.
- **What are achievements for?** They pay Spawne Points, which buy power-ups, accessories and themes. Daily
  goals give a reason to open the app every day, and achievements give long-term goals.
- **What if the API is down?** Questions are already saved for months, and there are 42 built-in ones.
- **Is the reminder a push notification?** It is a local notification scheduled on the phone, so it works
  offline and with the app closed. It is cancelled or moved when you play.
