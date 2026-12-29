# Sprint 4 accounts and tournaments

## Accounts and gamertags

Spawne signs in with Firebase email and password. A gamertag can be set during registration or changed in Profile → Edit profile → Edit gamertag. The save updates the private player profile and any already-shared player card directly in Firestore. The display name and email are separate.

To verify, sign in by email, change the gamertag, and check the player card search from a second account. A private profile should save the change without publishing it to the player directory.

## Enable and test tournament management

Replace the existing tournament match with `firebase/tournament-admin.rules.fragment` when updating the shared rules. Review any overlapping tournament grants before publishing.

1. Sign in as Game Host and create a test event using the calendar and time picker. Confirm that the document has a `scheduledAt` timestamp.
2. As a Player on a second simulator, check Home and Play → Tournaments, then register. Confirm that edits appear on both accounts. A Player should only be able to change their own registration.
3. With at least two registrations, sign in as Admin, close registration, publish the bracket, and record a score. Verify the next match from the Player account.
4. Cancel a separate test event and verify that the app shows the cancellation and blocks registration.
5. Delete a separate event with no registrations or bracket. Use Cancel to preserve the history of events that already have entries.

The bracket seeds individual registrations. Staff enter results after matches are played outside Spawne.
