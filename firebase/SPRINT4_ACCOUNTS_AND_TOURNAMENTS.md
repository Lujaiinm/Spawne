# Sprint 4 accounts and tournaments

## Accounts and gamertags

Spawne signs in with Firebase email and password. A gamertag can be set during registration or changed in Profile → Edit profile → Edit gamertag. The save updates the private player profile and any already-shared player card directly in Firestore. The display name and email are separate.

To verify, sign in by email, change the gamertag, and check the player card search from a second account. A private profile should save the change without publishing it to the player directory.

## Enable and test tournament management

In the shared project, merge `firebase/tournament-admin.rules.fragment` into the deployed rules. Replace the earlier admin status-only grant. Preserve the existing signed-in reads, Host creation, and Player registration rules. In the existing Player registration update predicate, require an empty `resource.data.get('bracketEntrants', [])` and reject a cancelled event so older app versions cannot change the roster after publication. Review overlapping tournament grants in the rules editor.

1. A Game Host creates a test event and edits its schedule. A regular Player cannot create or edit.
2. At least two players register. Check the withdrawal confirmation and verify that a capacity below the entrant count is rejected.
3. An Admin closes registration, publishes the bracket, and records a non-tied score. Reload as a Player and verify that the result and the next match are saved.
4. Cancel a separate test event and verify that the app shows the cancellation and blocks registration.

The bracket seeds individual registrations. Staff enter results after matches are played outside Spawne.
