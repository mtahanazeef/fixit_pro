import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, it } from 'node:test';

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc, updateDoc } from 'firebase/firestore';

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-fixit-rules',
    firestore: {
      rules: readFileSync('../firestore.rules', 'utf8'),
      // Uses FIRESTORE_EMULATOR_HOST set by `firebase emulators:exec`.
    },
  });
});

after(async () => {
  await env.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users/alice'), { uid: 'alice', role: 'customer' });
    await setDoc(doc(db, 'users/bob'), { uid: 'bob', role: 'provider' });
  });
});

const asUser = (uid, role) =>
  env.authenticatedContext(uid, role ? { role } : {}).firestore();

describe('users collection', () => {
  it('lets a user read their own profile', async () => {
    await assertSucceeds(getDoc(doc(asUser('alice', 'customer'), 'users/alice')));
  });

  it("blocks reading another user's profile", async () => {
    await assertFails(getDoc(doc(asUser('alice', 'customer'), 'users/bob')));
  });

  it('blocks signed-out reads', async () => {
    await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'users/alice')));
  });

  it('lets an admin read any profile', async () => {
    await assertSucceeds(getDoc(doc(asUser('root', 'admin'), 'users/alice')));
  });

  it('blocks a user from changing their own role', async () => {
    await assertFails(
      updateDoc(doc(asUser('alice', 'customer'), 'users/alice'), { role: 'admin' }),
    );
  });

  it('blocks clients from creating a user document', async () => {
    await assertFails(
      setDoc(doc(asUser('carol', null), 'users/carol'), { uid: 'carol', role: 'admin' }),
    );
  });
});

describe('everything else', () => {
  it('denies unknown collections by default', async () => {
    await assertFails(getDoc(doc(asUser('alice', 'customer'), 'bookings/b1')));
    await assertFails(setDoc(doc(asUser('root', 'admin'), 'bookings/b1'), { x: 1 }));
  });
});
