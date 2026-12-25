import { initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { getFirestore } from "firebase-admin/firestore";
import { defineString } from "firebase-functions/params";
import { HttpsError, onCall } from "firebase-functions/v2/https";

initializeApp();
const apiKey = defineString("SPAWNE_AUTH_WEB_API_KEY");
const options = { region: "us-central1", maxInstances: 4, timeoutSeconds: 20 };
const auth = getAuth();
const db = getFirestore();
const aliases = db.collection("spawneLoginAliases");
const owners = db.collection("spawneLoginAliasOwners");

function normalizeUsername(value) {
  const name = typeof value === "string" ? value.trim().replace(/^@/, "").toLowerCase() : "";
  return /^[a-z0-9_]{3,24}$/.test(name) ? name : null;
}

export const spawneAccountUsername = onCall(options, async ({ auth: session, data }) => {
  if (!session) throw new HttpsError("unauthenticated", "Sign in first.");
  const uid = session.uid;
  const user = await auth.getUser(uid);
  if (user.disabled || !user.email || !user.providerData.some(p => p.providerId === "password")) {
    throw new HttpsError("failed-precondition", "Add an email and password before claiming a gamertag.");
  }

  const owner = owners.doc(uid);
  const profile = db.collection("users").doc(uid);
  const publicCard = db.collection("spawnePlayersPublic").doc(uid);
  if (data?.username === undefined) {
    const claimed = (await owner.get()).get("username");
    if (claimed) return { username: claimed };
    const existing = (await profile.get()).get("gamertag");
    return { username: typeof existing === "string" ? existing : "" };
  }
  const username = normalizeUsername(data.username);
  if (!username) throw new HttpsError("invalid-argument", "Use 3–24 letters, numbers or underscores.");

  await db.runTransaction(async tx => {
    const previous = (await tx.get(owner)).get("username");
    const next = aliases.doc(username);
    const current = await tx.get(next);
    if (current.exists && current.get("uid") !== uid) {
      throw new HttpsError("already-exists", "That gamertag is taken.");
    }

    const profileRecord = await tx.get(profile);
    const card = await tx.get(publicCard);
    const old = previous && previous !== username ? aliases.doc(previous) : null;
    const oldRecord = old ? await tx.get(old) : null;

    if (oldRecord?.get("uid") === uid) tx.delete(old);
    tx.set(next, { uid });
    tx.set(owner, { username });
    tx.set(profile, { gamertag: username, username }, { merge: true });
    if (card.exists && profileRecord.get("isPrivate") !== true) {
      tx.update(publicCard, { handle: username });
    }
  });
  return { username };
});

export const spawneResolveLogin = onCall(options, async ({ data }) => {
  const username = normalizeUsername(data?.username);
  const password = data?.password;
  const invalid = () => new HttpsError("unauthenticated", "That gamertag and password didn’t match.");
  if (!username || typeof password !== "string" || !password || password.length > 4096) throw invalid();

  const uid = (await aliases.doc(username).get()).get("uid");
  if (!uid) throw invalid();

  let user;
  try {
    user = await auth.getUser(uid);
  } catch (error) {
    if (error.code === "auth/user-not-found") throw invalid();
    throw error;
  }
  if (user.disabled || !user.email || !user.providerData.some(p => p.providerId === "password")) {
    throw invalid();
  }

  const endpoint = new URL("https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword");
  endpoint.searchParams.set("key", apiKey.value());
  let response;
  try {
    response = await fetch(endpoint, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ email: user.email, password, returnSecureToken: true }),
      signal: AbortSignal.timeout(8000)
    });
  } catch {
    throw new HttpsError("unavailable", "Gamertag sign-in is unavailable. Try again or use your email.");
  }
  if (response.status >= 500) {
    throw new HttpsError("unavailable", "Gamertag sign-in is unavailable. Try again or use your email.");
  }
  if (!response.ok) throw invalid();
  const result = await response.json();
  if (result.mfaPendingCredential || result.localId !== uid || !result.idToken) throw invalid();

  // Release the account address only after Firebase validates this account's password.
  // The iOS app then uses normal Firebase password sign-in to establish the session.
  return { email: user.email };
});
