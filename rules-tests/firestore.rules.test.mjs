import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, it } from 'node:test';

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  query,
  where,
  serverTimestamp,
  setDoc,
  updateDoc,
} from 'firebase/firestore';

let env;

before(async () => {
  env = await initializeTestEnvironment({
    // Must be the project the emulators run under (see the test command in
    // the README), because Storage rules look up Firestore by project.
    projectId: process.env.GCLOUD_PROJECT || 'demo-fixit-rules',
    firestore: {
      rules: readFileSync('../firestore.rules', 'utf8'),
      // Uses FIRESTORE_EMULATOR_HOST set by `firebase emulators:exec`.
    },
  });
});

after(async () => {
  await env.cleanup();
});

const profile = (uid, role) => ({
  uid,
  fullName: `User ${uid}`,
  email: `${uid}@example.com`,
  phone: '03001234567',
  role,
  profileImage: null,
  isActive: true,
});

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users/alice'), profile('alice', 'customer'));
    await setDoc(doc(db, 'users/bob'), profile('bob', 'provider'));
  });
});

const asUser = (uid, role) =>
  env.authenticatedContext(uid, role ? { role } : {}).firestore();

const aliceDoc = () => doc(asUser('alice', 'customer'), 'users/alice');

const avatarUrl = (uid, host = 'http://127.0.0.1:9199') =>
  `${host}/v0/b/demo.firebasestorage.app/o/profile_images%2F${uid}%2Favatar.jpg` +
  '?alt=media&token=abc-123&v=1700000000000';

describe('users collection: reading', () => {
  it('lets a user read their own profile', async () => {
    await assertSucceeds(getDoc(aliceDoc()));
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
});

describe('users collection: creating and deleting', () => {
  it('blocks clients from creating a user document', async () => {
    await assertFails(
      setDoc(doc(asUser('carol', null), 'users/carol'), profile('carol', 'admin')),
    );
  });
});

describe('users collection: editing the profile', () => {
  it('lets the owner change name and phone', async () => {
    await assertSucceeds(
      updateDoc(aliceDoc(), {
        fullName: 'Alice Khan',
        phone: '+923001234567',
        updatedAt: serverTimestamp(),
      }),
    );
  });

  it('lets the owner set their own avatar URL (emulator and production)', async () => {
    await assertSucceeds(
      updateDoc(aliceDoc(), { profileImage: avatarUrl('alice'), updatedAt: serverTimestamp() }),
    );
    await assertSucceeds(
      updateDoc(aliceDoc(), {
        profileImage: avatarUrl('alice', 'https://firebasestorage.googleapis.com'),
        updatedAt: serverTimestamp(),
      }),
    );
  });

  it('lets the owner remove their avatar', async () => {
    await assertSucceeds(
      updateDoc(aliceDoc(), { profileImage: null, updatedAt: serverTimestamp() }),
    );
  });

  it('blocks changing the role', async () => {
    await assertFails(
      updateDoc(aliceDoc(), { role: 'admin', updatedAt: serverTimestamp() }),
    );
  });

  it('blocks changing email, isActive or uid', async () => {
    for (const change of [
      { email: 'new@example.com' },
      { isActive: false },
      { uid: 'someone-else' },
    ]) {
      await assertFails(updateDoc(aliceDoc(), { ...change, updatedAt: serverTimestamp() }));
    }
  });

  it('blocks adding unknown fields', async () => {
    await assertFails(
      updateDoc(aliceDoc(), { isVerified: true, updatedAt: serverTimestamp() }),
    );
  });

  it("blocks editing someone else's profile", async () => {
    await assertFails(
      updateDoc(doc(asUser('alice', 'customer'), 'users/bob'), {
        fullName: 'Hacked',
        updatedAt: serverTimestamp(),
      }),
    );
  });

  it('blocks a signed-out edit', async () => {
    await assertFails(
      updateDoc(doc(env.unauthenticatedContext().firestore(), 'users/alice'), {
        fullName: 'Hacked',
        updatedAt: serverTimestamp(),
      }),
    );
  });

  it('rejects invalid names and phone numbers', async () => {
    for (const change of [
      { fullName: 'A' },
      { fullName: 'x'.repeat(61) },
      { phone: 'abc' },
      { phone: '123' },
      { phone: '0300 1234567' },
    ]) {
      await assertFails(updateDoc(aliceDoc(), { ...change, updatedAt: serverTimestamp() }));
    }
  });

  it("rejects an avatar URL that is external or someone else's", async () => {
    for (const url of [
      'https://evil.example.com/tracker.png',
      avatarUrl('bob'),
      'x'.repeat(3000),
    ]) {
      await assertFails(
        updateDoc(aliceDoc(), { profileImage: url, updatedAt: serverTimestamp() }),
      );
    }
  });

  it('requires updatedAt to be the server time', async () => {
    await assertFails(updateDoc(aliceDoc(), { fullName: 'Alice Khan' }));
    await assertFails(
      updateDoc(aliceDoc(), { fullName: 'Alice Khan', updatedAt: new Date(2020, 1, 1) }),
    );
  });
});

const providerDoc = (status = 'pending') => ({
  providerId: 'bob',
  skills: [],
  experienceYears: 0,
  description: '',
  serviceAreas: [],
  categoryIds: [],
  verificationStatus: status,
  verificationDocuments: [],
  availability: {},
  averageRating: 0,
  completedJobs: 0,
});

const seedProvider = async (status) =>
  env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'providers/bob'), providerDoc(status));
  });

const bobProvider = () => doc(asUser('bob', 'provider'), 'providers/bob');
const stamp = () => ({ updatedAt: serverTimestamp() });
const docPath = (name) => `verification_documents/bob/${name}`;

describe('providers: reading', () => {
  beforeEach(() => seedProvider('pending'));

  it('lets the owner and admins read', async () => {
    await assertSucceeds(getDoc(bobProvider()));
    await assertSucceeds(getDoc(doc(asUser('root', 'admin'), 'providers/bob')));
  });

  it('blocks other users and signed-out visitors', async () => {
    await assertFails(getDoc(doc(asUser('alice', 'customer'), 'providers/bob')));
    await assertFails(getDoc(doc(asUser('carol', 'provider'), 'providers/bob')));
    await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'providers/bob')));
  });

  it('blocks creating and deleting provider documents', async () => {
    await assertFails(setDoc(doc(asUser('dave', 'provider'), 'providers/dave'), providerDoc()));
    await assertFails(deleteDoc(bobProvider()));
  });
});

describe('providers: editing the profile', () => {
  beforeEach(() => seedProvider('pending'));

  it('lets a pending provider save profile fields', async () => {
    await assertSucceeds(
      updateDoc(bobProvider(), {
        description: 'Ten years of plumbing work in Lahore.',
        experienceYears: 10,
        skills: ['Pipe fitting'],
        serviceAreas: ['Lahore'],
        categoryIds: ['plumbing'],
        ...stamp(),
      }),
    );
  });

  it('lets a pending provider list their document paths', async () => {
    await assertSucceeds(
      updateDoc(bobProvider(), {
        verificationDocuments: [docPath('cnic_front.jpg'), docPath('cnic_back.jpg')],
        ...stamp(),
      }),
    );
  });

  it('blocks changing the verification status (self-approval)', async () => {
    for (const status of ['approved', 'submitted', 'rejected']) {
      await assertFails(updateDoc(bobProvider(), { verificationStatus: status, ...stamp() }));
    }
  });

  it('blocks changing rating, jobs, reviewer fields or unknown fields', async () => {
    for (const change of [
      { averageRating: 5 },
      { completedJobs: 100 },
      { reviewedBy: 'bob' },
      { rejectionReason: null },
      { providerId: 'someone' },
      { isFeatured: true },
    ]) {
      await assertFails(updateDoc(bobProvider(), { ...change, ...stamp() }));
    }
  });

  it("blocks other providers and customers from editing", async () => {
    await assertFails(
      updateDoc(doc(asUser('carol', 'provider'), 'providers/bob'), {
        description: 'hacked',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(asUser('bob', 'customer'), 'providers/bob'), {
        description: 'not a provider token',
        ...stamp(),
      }),
    );
  });

  it('rejects invalid values', async () => {
    for (const change of [
      { description: 'x'.repeat(501) },
      { description: 5 },
      { experienceYears: -1 },
      { experienceYears: 61 },
      { experienceYears: 2.5 },
      { skills: Array(16).fill('skill') },
      { serviceAreas: Array(11).fill('area') },
      { categoryIds: Array(11).fill('plumbing') },
      { skills: 'plumbing' },
    ]) {
      await assertFails(updateDoc(bobProvider(), { ...change, ...stamp() }));
    }
  });

  it('only accepts the provider\'s own document paths', async () => {
    for (const docs of [
      ['verification_documents/alice/cnic_front.jpg'],
      [docPath('passport.jpg')],
      ['https://evil.example.com/x.jpg'],
      [docPath('cnic_front.jpg'), docPath('cnic_back.jpg'), docPath('certificate.jpg'), docPath('cnic_front.jpg')],
    ]) {
      await assertFails(updateDoc(bobProvider(), { verificationDocuments: docs, ...stamp() }));
    }
  });

  it('requires updatedAt to be the server time', async () => {
    await assertFails(updateDoc(bobProvider(), { experienceYears: 3 }));
  });
});

describe('providers: locks by status', () => {
  it('blocks every edit while the profile is under review', async () => {
    await seedProvider('submitted');
    await assertFails(updateDoc(bobProvider(), { description: 'Changed in review', ...stamp() }));
  });

  it('lets a rejected provider fix documents and categories', async () => {
    await seedProvider('rejected');
    await assertSucceeds(
      updateDoc(bobProvider(), {
        categoryIds: ['electrical'],
        verificationDocuments: [docPath('cnic_front.jpg')],
        ...stamp(),
      }),
    );
  });

  it('lets an approved provider edit text fields but not categories or documents', async () => {
    await seedProvider('approved');
    await assertSucceeds(
      updateDoc(bobProvider(), { description: 'Updated description of my work.', ...stamp() }),
    );
    await assertFails(updateDoc(bobProvider(), { categoryIds: ['painting'], ...stamp() }));
    await assertFails(
      updateDoc(bobProvider(), { verificationDocuments: [docPath('cnic_front.jpg')], ...stamp() }),
    );
  });
});

describe('providers: availability (Phase 10)', () => {
  it('lets an approved provider pause and resume new requests', async () => {
    await seedProvider('approved');
    await assertSucceeds(updateDoc(bobProvider(), { isAvailable: false, ...stamp() }));
    await assertSucceeds(updateDoc(bobProvider(), { isAvailable: true, ...stamp() }));
  });

  it('only accepts true or false', async () => {
    await seedProvider('approved');
    await assertFails(updateDoc(bobProvider(), { isAvailable: 'yes', ...stamp() }));
    await assertFails(updateDoc(bobProvider(), { isAvailable: null, ...stamp() }));
  });

  it('blocks other users from changing it', async () => {
    await seedProvider('approved');
    await assertFails(
      updateDoc(doc(asUser('carol', 'provider'), 'providers/bob'), { isAvailable: false, ...stamp() }),
    );
    await assertFails(
      updateDoc(doc(asUser('alice', 'customer'), 'providers/bob'), { isAvailable: false, ...stamp() }),
    );
  });

  it('never lets a provider write their own totals', async () => {
    await seedProvider('approved');
    await assertFails(updateDoc(bobProvider(), { completedJobs: 99, ...stamp() }));
    await assertFails(updateDoc(bobProvider(), { totalEarnings: 999999, ...stamp() }));
    await assertFails(updateDoc(bobProvider(), { averageRating: 5, ...stamp() }));
  });
});

describe('categories and audit logs', () => {
  beforeEach(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, 'categories/plumbing'), { name: 'Plumbing', isActive: true });
      await setDoc(doc(db, 'categories/old'), { name: 'Old', isActive: false });
      await setDoc(doc(db, 'audit_logs/a1'), { action: 'provider_approve' });
    });
  });

  it('lets signed-in users read active categories only', async () => {
    const alice = asUser('alice', 'customer');
    await assertSucceeds(getDoc(doc(alice, 'categories/plumbing')));
    await assertFails(getDoc(doc(alice, 'categories/old')));
    await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'categories/plumbing')));
  });

  it('lets an admin read inactive categories', async () => {
    await assertSucceeds(getDoc(doc(asUser('root', 'admin'), 'categories/old')));
  });

  it('blocks all client writes to categories, even by admins', async () => {
    await assertFails(setDoc(doc(asUser('root', 'admin'), 'categories/new'), { name: 'X', isActive: true }));
    await assertFails(updateDoc(doc(asUser('root', 'admin'), 'categories/plumbing'), { name: 'Hack' }));
  });

  it('lets only admins read audit logs, and nobody write them', async () => {
    await assertSucceeds(getDoc(doc(asUser('root', 'admin'), 'audit_logs/a1')));
    await assertFails(getDoc(doc(asUser('bob', 'provider'), 'audit_logs/a1')));
    await assertFails(setDoc(doc(asUser('root', 'admin'), 'audit_logs/a2'), { action: 'x' }));
  });
});

describe('provider listings', () => {
  beforeEach(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'provider_listings/bob'), {
        providerId: 'bob',
        fullName: 'Bob',
        skills: ['Pipe fitting'],
      });
    });
  });

  it('lets any signed-in user read a listing', async () => {
    await assertSucceeds(getDoc(doc(asUser('alice', 'customer'), 'provider_listings/bob')));
    await assertSucceeds(getDoc(doc(asUser('carol', 'provider'), 'provider_listings/bob')));
    await assertSucceeds(getDoc(doc(asUser('root', 'admin'), 'provider_listings/bob')));
  });

  it('blocks signed-out visitors', async () => {
    await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'provider_listings/bob')));
  });

  it('lets a customer run a category query', async () => {
    await assertSucceeds(
      getDocs(
        query(
          collection(asUser('alice', 'customer'), 'provider_listings'),
          where('categoryIds', 'array-contains', 'plumbing'),
        ),
      ),
    );
  });

  it('blocks every client write, even by the owner or an admin', async () => {
    const forged = { providerId: 'bob', fullName: 'Bob', averageRating: 5 };
    await assertFails(setDoc(doc(asUser('bob', 'provider'), 'provider_listings/bob'), forged));
    await assertFails(updateDoc(doc(asUser('bob', 'provider'), 'provider_listings/bob'), { averageRating: 5 }));
    await assertFails(setDoc(doc(asUser('root', 'admin'), 'provider_listings/new'), forged));
    await assertFails(deleteDoc(doc(asUser('bob', 'provider'), 'provider_listings/bob')));
  });
});

describe('bookings', () => {
  const booking = {
    bookingId: 'b1',
    customerId: 'alice',
    providerId: 'bob',
    status: 'requested',
    description: 'Leaking sink',
  };

  beforeEach(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, 'bookings/b1'), booking);
      await setDoc(doc(db, 'bookings/b1/events/e1'), { status: 'requested' });
    });
  });

  it('lets the customer, the provider and admins read the booking', async () => {
    await assertSucceeds(getDoc(doc(asUser('alice', 'customer'), 'bookings/b1')));
    await assertSucceeds(getDoc(doc(asUser('bob', 'provider'), 'bookings/b1')));
    await assertSucceeds(getDoc(doc(asUser('root', 'admin'), 'bookings/b1')));
  });

  it('blocks other customers, other providers and visitors', async () => {
    await assertFails(getDoc(doc(asUser('carol', 'customer'), 'bookings/b1')));
    await assertFails(getDoc(doc(asUser('dave', 'provider'), 'bookings/b1')));
    await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'bookings/b1')));
  });

  it('lets users list only their own bookings', async () => {
    const col = (uid, role) => collection(asUser(uid, role), 'bookings');
    await assertSucceeds(getDocs(query(col('alice', 'customer'), where('customerId', '==', 'alice'))));
    await assertSucceeds(getDocs(query(col('bob', 'provider'), where('providerId', '==', 'bob'))));
    await assertFails(getDocs(query(col('carol', 'customer'), where('customerId', '==', 'alice'))));
    await assertFails(getDocs(col('alice', 'customer')));
  });

  it('blocks every client write: create, status change, delete', async () => {
    const alice = asUser('alice', 'customer');
    await assertFails(setDoc(doc(alice, 'bookings/new'), { ...booking, bookingId: 'new' }));
    await assertFails(updateDoc(doc(alice, 'bookings/b1'), { status: 'confirmed' }));
    await assertFails(updateDoc(doc(asUser('bob', 'provider'), 'bookings/b1'), { status: 'completed' }));
    await assertFails(updateDoc(doc(asUser('root', 'admin'), 'bookings/b1'), { status: 'completed' }));
    await assertFails(deleteDoc(doc(alice, 'bookings/b1')));
  });

  it('lets only the parties and admins read the history, and nobody write it', async () => {
    await assertSucceeds(getDoc(doc(asUser('alice', 'customer'), 'bookings/b1/events/e1')));
    await assertSucceeds(getDoc(doc(asUser('bob', 'provider'), 'bookings/b1/events/e1')));
    await assertSucceeds(getDoc(doc(asUser('root', 'admin'), 'bookings/b1/events/e1')));
    await assertFails(getDoc(doc(asUser('carol', 'customer'), 'bookings/b1/events/e1')));
    await assertFails(setDoc(doc(asUser('alice', 'customer'), 'bookings/b1/events/e2'), { status: 'confirmed' }));
  });
});

describe('quotations', () => {
  const quotation = {
    quotationId: 'q1',
    bookingId: 'b1',
    customerId: 'alice',
    providerId: 'bob',
    estimatedPrice: 2500,
    status: 'sent',
  };

  beforeEach(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'quotations/q1'), quotation);
    });
  });

  it('lets the customer, the provider and admins read it', async () => {
    await assertSucceeds(getDoc(doc(asUser('alice', 'customer'), 'quotations/q1')));
    await assertSucceeds(getDoc(doc(asUser('bob', 'provider'), 'quotations/q1')));
    await assertSucceeds(getDoc(doc(asUser('root', 'admin'), 'quotations/q1')));
  });

  it('blocks other users and visitors', async () => {
    await assertFails(getDoc(doc(asUser('carol', 'customer'), 'quotations/q1')));
    await assertFails(getDoc(doc(asUser('dave', 'provider'), 'quotations/q1')));
    await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'quotations/q1')));
  });

  it('blocks every client write: price changes, self-acceptance, new quotes, deletes', async () => {
    const alice = asUser('alice', 'customer');
    const bob = asUser('bob', 'provider');
    await assertFails(updateDoc(doc(alice, 'quotations/q1'), { status: 'accepted' }));
    await assertFails(updateDoc(doc(bob, 'quotations/q1'), { estimatedPrice: 1 }));
    await assertFails(setDoc(doc(bob, 'quotations/q2'), { ...quotation, quotationId: 'q2' }));
    await assertFails(updateDoc(doc(asUser('root', 'admin'), 'quotations/q1'), { status: 'accepted' }));
    await assertFails(deleteDoc(doc(alice, 'quotations/q1')));
  });
});

describe('chats (Phase 11)', () => {
  beforeEach(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, 'bookings/b1'), {
        customerId: 'alice', providerId: 'bob', status: 'confirmed',
      });
      await setDoc(doc(db, 'bookings/b2'), {
        customerId: 'alice', providerId: 'bob', status: 'accepted',
      });
      await setDoc(doc(db, 'chats/b1'), {
        bookingId: 'b1', customerId: 'alice', providerId: 'bob', lastMessage: 'hi',
      });
      await setDoc(doc(db, 'chats/b1/messages/m1'), {
        senderId: 'alice', senderRole: 'customer', text: 'hi',
      });
    });
  });

  it('lets the two parties and admins read the chat and its messages', async () => {
    for (const ctx of [
      asUser('alice', 'customer'), asUser('bob', 'provider'), asUser('root', 'admin'),
    ]) {
      await assertSucceeds(getDoc(doc(ctx, 'chats/b1')));
      await assertSucceeds(getDoc(doc(ctx, 'chats/b1/messages/m1')));
      await assertSucceeds(getDocs(collection(ctx, 'chats/b1/messages')));
    }
  });

  it('lets the parties open a chat that has no messages yet', async () => {
    for (const uid of ['alice', 'bob']) {
      const ctx = asUser(uid, uid === 'alice' ? 'customer' : 'provider');
      await assertSucceeds(getDoc(doc(ctx, 'chats/b2')));
      await assertSucceeds(getDocs(collection(ctx, 'chats/b2/messages')));
    }
    // ...but not someone else, and not a chat of a booking that does not exist.
    await assertFails(getDoc(doc(asUser('carol', 'customer'), 'chats/b2')));
    await assertFails(getDoc(doc(asUser('alice', 'customer'), 'chats/nobooking')));
  });

  it('blocks other users and visitors from reading', async () => {
    for (const ctx of [
      asUser('carol', 'customer'), asUser('dave', 'provider'),
      env.unauthenticatedContext().firestore(),
    ]) {
      await assertFails(getDoc(doc(ctx, 'chats/b1')));
      await assertFails(getDoc(doc(ctx, 'chats/b1/messages/m1')));
      await assertFails(getDocs(collection(ctx, 'chats/b1/messages')));
    }
  });

  it('blocks every client write, including by the two parties and admins', async () => {
    for (const ctx of [
      asUser('alice', 'customer'), asUser('bob', 'provider'), asUser('root', 'admin'),
    ]) {
      await assertFails(setDoc(doc(ctx, 'chats/b1/messages/m2'), {
        senderId: 'alice', senderRole: 'customer', text: 'forged',
      }));
      await assertFails(updateDoc(doc(ctx, 'chats/b1/messages/m1'), { text: 'edited' }));
      await assertFails(deleteDoc(doc(ctx, 'chats/b1/messages/m1')));
      await assertFails(updateDoc(doc(ctx, 'chats/b1'), { customerUnread: 0 }));
      await assertFails(setDoc(doc(ctx, 'chats/b2'), { customerId: 'alice', providerId: 'bob' }));
      await assertFails(deleteDoc(doc(ctx, 'chats/b1')));
    }
  });
});

describe('notifications and device tokens (Phase 11)', () => {
  beforeEach(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, 'notifications/alice/items/n1'), {
        title: 'Job started', body: 'Started', type: 'booking', bookingId: 'b1', isRead: false,
      });
      await setDoc(doc(db, 'device_tokens/alice/tokens/t1'), { token: 'x'.repeat(30) });
    });
  });

  it('lets only the owner read their notifications', async () => {
    await assertSucceeds(getDoc(doc(asUser('alice', 'customer'), 'notifications/alice/items/n1')));
    await assertSucceeds(getDocs(collection(asUser('alice', 'customer'), 'notifications/alice/items')));
    for (const ctx of [
      asUser('bob', 'provider'), asUser('root', 'admin'), env.unauthenticatedContext().firestore(),
    ]) {
      await assertFails(getDoc(doc(ctx, 'notifications/alice/items/n1')));
      await assertFails(getDocs(collection(ctx, 'notifications/alice/items')));
    }
  });

  it('lets the owner mark a notification read, and nothing else', async () => {
    const alice = asUser('alice', 'customer');
    const ref = doc(alice, 'notifications/alice/items/n1');
    await assertSucceeds(updateDoc(ref, { isRead: true }));
    await assertFails(updateDoc(ref, { isRead: 'yes' }));
    await assertFails(updateDoc(ref, { title: 'Hacked' }));
    await assertFails(updateDoc(ref, { isRead: true, body: 'Hacked' }));
    await assertFails(updateDoc(ref, { bookingId: 'b2' }));
  });

  it('blocks other users from changing it, and everyone from creating or deleting', async () => {
    const alice = asUser('alice', 'customer');
    await assertFails(updateDoc(doc(asUser('bob', 'provider'), 'notifications/alice/items/n1'), { isRead: true }));
    await assertFails(setDoc(doc(alice, 'notifications/alice/items/n2'), {
      title: 'Fake', body: 'Fake', type: 'booking', bookingId: 'b1', isRead: false,
    }));
    await assertFails(setDoc(doc(asUser('bob', 'provider'), 'notifications/alice/items/n3'), { title: 'x' }));
    await assertFails(deleteDoc(doc(alice, 'notifications/alice/items/n1')));
  });

  it('keeps device tokens away from every client', async () => {
    for (const ctx of [
      asUser('alice', 'customer'), asUser('bob', 'provider'), asUser('root', 'admin'),
    ]) {
      await assertFails(getDoc(doc(ctx, 'device_tokens/alice/tokens/t1')));
      await assertFails(setDoc(doc(ctx, 'device_tokens/alice/tokens/t2'), { token: 'y'.repeat(30) }));
      await assertFails(deleteDoc(doc(ctx, 'device_tokens/alice/tokens/t1')));
    }
  });
});

describe('admin dashboard access (Phase 12)', () => {
  beforeEach(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, 'providers/bob'), { verificationStatus: 'submitted' });
      await setDoc(doc(db, 'bookings/b1'), { customerId: 'alice', providerId: 'bob', status: 'requested' });
      await setDoc(doc(db, 'categories/old'), { name: 'Old', isActive: false, sortOrder: 9 });
      await setDoc(doc(db, 'audit_logs/l1'), { action: 'user_suspended', adminId: 'root' });
    });
  });

  it('lets an admin read what the dashboard shows', async () => {
    const root = asUser('root', 'admin');
    for (const path of [
      'users/alice', 'providers/bob', 'bookings/b1', 'categories/old', 'audit_logs/l1',
    ]) {
      await assertSucceeds(getDoc(doc(root, path)));
    }
    await assertSucceeds(getDocs(collection(root, 'users')));
    await assertSucceeds(getDocs(collection(root, 'bookings')));
    await assertSucceeds(getDocs(query(collection(root, 'providers'), where('verificationStatus', '==', 'submitted'))));
  });

  it('keeps those lists closed to everyone else', async () => {
    for (const ctx of [asUser('alice', 'customer'), asUser('bob', 'provider')]) {
      await assertFails(getDocs(collection(ctx, 'users')));
      await assertFails(getDocs(collection(ctx, 'bookings')));
      await assertFails(getDocs(collection(ctx, 'audit_logs')));
      await assertFails(getDoc(doc(ctx, 'categories/old'))); // inactive: admin only
    }
  });

  it('gives an admin no direct write access: changes go through functions', async () => {
    const root = asUser('root', 'admin');
    await assertFails(updateDoc(doc(root, 'users/alice'), { isActive: false }));
    await assertFails(updateDoc(doc(root, 'providers/bob'), { verificationStatus: 'approved' }));
    await assertFails(updateDoc(doc(root, 'bookings/b1'), { status: 'completed' }));
    await assertFails(setDoc(doc(root, 'categories/new'), { name: 'New', isActive: true, sortOrder: 1 }));
    await assertFails(updateDoc(doc(root, 'categories/old'), { isActive: true }));
    await assertFails(setDoc(doc(root, 'audit_logs/l2'), { action: 'forged' }));
    await assertFails(deleteDoc(doc(root, 'audit_logs/l1')));
  });
});

describe('everything else', () => {
  it('denies unknown collections by default', async () => {
    await assertFails(getDoc(doc(asUser('alice', 'customer'), 'bookings/b1')));
    await assertFails(setDoc(doc(asUser('root', 'admin'), 'bookings/b1'), { x: 1 }));
  });
});

describe('assistant usage counters (Phase 13)', () => {
  it('are closed to every client; only the backend uses them', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'ai_usage/alice_20261205'), { uid: 'alice', count: 3 });
    });
    for (const ctx of [
      asUser('alice', 'customer'), asUser('bob', 'provider'), asUser('root', 'admin'),
      env.unauthenticatedContext().firestore(),
    ]) {
      await assertFails(getDoc(doc(ctx, 'ai_usage/alice_20261205')));
      await assertFails(setDoc(doc(ctx, 'ai_usage/alice_20261205'), { uid: 'alice', count: 0 }));
    }
  });
});

describe('reviews and complaints (Phase 14)', () => {
  beforeEach(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, 'reviews/b1'), {
        bookingId: 'b1', customerId: 'alice', providerId: 'bob', rating: 5, customerName: 'Alice',
      });
      await setDoc(doc(db, 'complaints/b1_alice'), {
        bookingId: 'b1', reporterId: 'alice', reporterRole: 'customer', againstId: 'bob',
        reason: 'no_show', description: 'Did not come', status: 'open',
      });
    });
  });

  it('lets every signed-in user read reviews, but not write them', async () => {
    for (const ctx of [asUser('alice', 'customer'), asUser('bob', 'provider'),
                       asUser('zed', 'customer'), asUser('root', 'admin')]) {
      await assertSucceeds(getDoc(doc(ctx, 'reviews/b1')));
      await assertSucceeds(getDocs(query(collection(ctx, 'reviews'), where('providerId', '==', 'bob'))));
      await assertFails(setDoc(doc(ctx, 'reviews/b2'), { rating: 5, providerId: 'bob' }));
      await assertFails(updateDoc(doc(ctx, 'reviews/b1'), { rating: 1 }));
      await assertFails(deleteDoc(doc(ctx, 'reviews/b1')));
    }
    await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'reviews/b1')));
  });

  it('shows a complaint only to the person who filed it and admins', async () => {
    await assertSucceeds(getDoc(doc(asUser('alice', 'customer'), 'complaints/b1_alice')));
    await assertSucceeds(getDoc(doc(asUser('root', 'admin'), 'complaints/b1_alice')));
    await assertSucceeds(getDocs(query(
      collection(asUser('alice', 'customer'), 'complaints'), where('reporterId', '==', 'alice'))));
    // The provider it is about, other users and signed-out visitors cannot.
    for (const ctx of [asUser('bob', 'provider'), asUser('zed', 'customer'),
                       env.unauthenticatedContext().firestore()]) {
      await assertFails(getDoc(doc(ctx, 'complaints/b1_alice')));
    }
    // Reading everyone's complaints is refused.
    await assertFails(getDocs(collection(asUser('alice', 'customer'), 'complaints')));
  });

  it('never lets a client write or change a complaint', async () => {
    for (const ctx of [asUser('alice', 'customer'), asUser('bob', 'provider'), asUser('root', 'admin')]) {
      await assertFails(setDoc(doc(ctx, 'complaints/new_one'), { reporterId: ctx === null ? '' : 'alice', status: 'open' }));
      await assertFails(updateDoc(doc(ctx, 'complaints/b1_alice'), { status: 'resolved' }));
      await assertFails(deleteDoc(doc(ctx, 'complaints/b1_alice')));
    }
  });
});

// ---- Phase 15: a sweep over every collection the backend uses ---------------
const ALL_PATHS = [
  'users/alice', 'providers/bob', 'provider_listings/bob', 'categories/plumbing',
  'bookings/b1', 'bookings/b1/events/e1', 'quotations/q1', 'chats/b1', 'chats/b1/messages/m1',
  'notifications/alice/items/n1', 'device_tokens/alice/tokens/t1', 'device_owners/h1',
  'audit_logs/l1', 'reviews/b1', 'complaints/b1_alice', 'ai_usage/alice_20261206',
  'rate_limits/alice_create_booking_1', 'some_new_collection/x',
];

describe('every collection is closed to signed-out visitors (Phase 15)', () => {
  it('refuses reads and writes for all known and unknown paths', async () => {
    const anon = env.unauthenticatedContext().firestore();
    for (const path of ALL_PATHS) {
      await assertFails(getDoc(doc(anon, path)));
      await assertFails(setDoc(doc(anon, path), { x: 1 }));
      await assertFails(deleteDoc(doc(anon, path)));
    }
  });
});

describe('the app can never write business data directly (Phase 15)', () => {
  it('refuses writes from customers, providers and admins to backend-owned paths', async () => {
    const BACKEND_OWNED = ALL_PATHS.filter(
      (p) => !p.startsWith('users/') && !p.startsWith('providers/') && !p.startsWith('notifications/'),
    );
    for (const ctx of [asUser('alice', 'customer'), asUser('bob', 'provider'), asUser('root', 'admin')]) {
      for (const path of BACKEND_OWNED) {
        await assertFails(setDoc(doc(ctx, path), { x: 1 }));
        await assertFails(deleteDoc(doc(ctx, path)));
      }
    }
  });

  it('keeps internal counters unreadable, even for admins', async () => {
    for (const path of ['ai_usage/alice_20261206', 'rate_limits/alice_create_booking_1',
                        'device_tokens/alice/tokens/t1', 'device_owners/h1']) {
      for (const ctx of [asUser('alice', 'customer'), asUser('root', 'admin')]) {
        await assertFails(getDoc(doc(ctx, path)));
      }
    }
  });

  it('cannot create or delete accounts or provider profiles from the app', async () => {
    for (const ctx of [asUser('alice', 'customer'), asUser('bob', 'provider'), asUser('root', 'admin')]) {
      await assertFails(setDoc(doc(ctx, 'users/brand-new'), { role: 'admin' }));
      await assertFails(setDoc(doc(ctx, 'providers/brand-new'), { status: 'approved' }));
      await assertFails(deleteDoc(doc(ctx, 'users/alice')));
    }
  });
});
