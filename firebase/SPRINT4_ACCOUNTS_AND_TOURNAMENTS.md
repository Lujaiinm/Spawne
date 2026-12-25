# Sprint 4 accounts and tournaments

## Enable username sign-in

Spawne creates Firebase email/password accounts. The player’s gamertag is their unique sign-in username. They can claim it during registration or in Profile → Account → Gamertag. Changing it updates the private profile and any existing public card, and releases the old login alias. The display name remains a separate editable label. Email remains available for sign-in and password recovery.

1. In the existing Firestore rules, add both matches from `firebase/account-usernames.rules.fragment` inside `match /databases/{database}/documents`. Verify that no overlapping wildcard permits mobile client reads or writes on those collections.
2. In an authenticated Cloud Shell with the branch checked out, run `npm install --prefix functions`, then `npx firebase-tools deploy --only functions:spawne-usernames --project spawne-e3232`. The deployment asks for `SPAWNE_AUTH_WEB_API_KEY`. Use an API key from the same project that permits the Identity Toolkit API from the server runtime. Functions deployment requires the project's billing plan to support Cloud Functions.
3. Test an existing email account and a new account. Try a duplicate username, a wrong password, and changing a username. The new username should work after changing it, the old one should stop working, and email sign-in should keep the same Firebase UID and roles. Accounts that require MFA should use the existing email sign-in flow.

The callable uses Firebase password verification before returning the account's email to the requesting device. The native Firebase SDK then establishes the existing password-authenticated session. The registry stores account UIDs and usernames. The backend does not store user passwords.

## Enable and test tournament management

In the shared project, merge `firebase/tournament-admin.rules.fragment` into the deployed rules. Replace the earlier admin status-only grant. Preserve the existing signed-in reads, Host creation, and Player registration rules. In the existing Player registration update predicate, require an empty `resource.data.get('bracketEntrants', [])` and reject a cancelled event so older app versions cannot change the roster after publication. Review overlapping tournament grants in the rules editor.

1. A Game Host creates a test event and edits its schedule. A regular Player cannot create or edit.
2. At least two players register. Check the withdrawal confirmation and verify that a capacity below the entrant count is rejected.
3. An Admin closes registration, publishes the bracket, and records a non-tied score. Reload as a Player and verify that the result and the next match are saved.
4. Cancel a separate test event and verify that the app shows the cancellation and blocks registration.

The bracket seeds individual registrations. Staff enter results after matches are played outside Spawne.
