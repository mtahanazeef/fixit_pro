import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, it } from 'node:test';

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import { doc, setDoc } from 'firebase/firestore';
import { deleteObject, getBytes, ref, uploadBytes } from 'firebase/storage';

let env;

before(async () => {
  env = await initializeTestEnvironment({
    // Must match the project the emulators run under: the booking photo
    // rules look the booking up in that project's Firestore.
    projectId: process.env.GCLOUD_PROJECT || 'demo-fixit-rules',
    storage: {
      rules: readFileSync('../storage.rules', 'utf8'),
      // Uses STORAGE_EMULATOR_HOST set by `firebase emulators:exec`.
    },
    // Booking photo rules look up the booking in Firestore.
    firestore: {
      rules: readFileSync('../firestore.rules', 'utf8'),
    },
  });
});

after(async () => {
  await env.cleanup();
});

const smallImage = new Uint8Array([1, 2, 3, 4]);
const jpeg = { contentType: 'image/jpeg' };

beforeEach(async () => {
  await env.clearStorage();
  await env.withSecurityRulesDisabled(async (ctx) => {
    await uploadBytes(
      ref(ctx.storage(), 'profile_images/alice/avatar.jpg'),
      smallImage,
      jpeg,
    );
  });
});

const storageFor = (uid) => env.authenticatedContext(uid).storage();
const avatar = (storage, uid) => ref(storage, `profile_images/${uid}/avatar.jpg`);

describe('profile photos', () => {
  it('lets the owner upload their avatar', async () => {
    await assertSucceeds(uploadBytes(avatar(storageFor('alice'), 'alice'), smallImage, jpeg));
    await assertSucceeds(
      uploadBytes(avatar(storageFor('alice'), 'alice'), smallImage, { contentType: 'image/png' }),
    );
  });

  it("blocks uploading into someone else's folder", async () => {
    await assertFails(uploadBytes(avatar(storageFor('alice'), 'bob'), smallImage, jpeg));
  });

  it('blocks signed-out uploads', async () => {
    const storage = env.unauthenticatedContext().storage();
    await assertFails(uploadBytes(avatar(storage, 'alice'), smallImage, jpeg));
  });

  it('only allows the fixed file name', async () => {
    const other = ref(storageFor('alice'), 'profile_images/alice/other.jpg');
    await assertFails(uploadBytes(other, smallImage, jpeg));
  });

  it('only allows images', async () => {
    await assertFails(
      uploadBytes(avatar(storageFor('alice'), 'alice'), smallImage, { contentType: 'text/html' }),
    );
  });

  it('rejects files of 2 MB or more', async () => {
    const big = new Uint8Array(2 * 1024 * 1024);
    await assertFails(uploadBytes(avatar(storageFor('alice'), 'alice'), big, jpeg));
  });

  it('lets any signed-in user read an avatar, but not signed-out visitors', async () => {
    await assertSucceeds(getBytes(avatar(storageFor('bob'), 'alice')));
    await assertFails(getBytes(avatar(env.unauthenticatedContext().storage(), 'alice')));
  });

  it('lets the owner delete their avatar, but not other users', async () => {
    await assertFails(deleteObject(avatar(storageFor('bob'), 'alice')));
    await assertSucceeds(deleteObject(avatar(storageFor('alice'), 'alice')));
  });
});

const proStorage = (uid, role = 'provider') =>
  env.authenticatedContext(uid, role ? { role } : {}).storage();
const idDoc = (storage, uid, name = 'cnic_front.jpg') =>
  ref(storage, `verification_documents/${uid}/${name}`);

describe('verification documents', () => {
  beforeEach(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await uploadBytes(
        ref(ctx.storage(), 'verification_documents/bob/cnic_front.jpg'),
        smallImage,
        jpeg,
      );
    });
  });

  it('lets the provider upload the three allowed files', async () => {
    for (const name of ['cnic_front.jpg', 'cnic_back.jpg', 'certificate.jpg']) {
      await assertSucceeds(uploadBytes(idDoc(proStorage('bob'), 'bob', name), smallImage, jpeg));
    }
  });

  it('blocks customers and admins from uploading', async () => {
    await assertFails(uploadBytes(idDoc(proStorage('bob', 'customer'), 'bob'), smallImage, jpeg));
    await assertFails(uploadBytes(idDoc(proStorage('bob', null), 'bob'), smallImage, jpeg));
  });

  it("blocks uploading into another provider's folder", async () => {
    await assertFails(uploadBytes(idDoc(proStorage('carol'), 'bob'), smallImage, jpeg));
  });

  it('blocks other file names, non-images and files of 5 MB or more', async () => {
    await assertFails(uploadBytes(idDoc(proStorage('bob'), 'bob', 'passport.jpg'), smallImage, jpeg));
    await assertFails(uploadBytes(idDoc(proStorage('bob'), 'bob'), smallImage, { contentType: 'application/pdf' }));
    await assertFails(uploadBytes(idDoc(proStorage('bob'), 'bob'), new Uint8Array(5 * 1024 * 1024), jpeg));
  });

  it('lets only the owner and admins read', async () => {
    await assertSucceeds(getBytes(idDoc(proStorage('bob'), 'bob')));
    await assertSucceeds(getBytes(idDoc(proStorage('root', 'admin'), 'bob')));
    await assertFails(getBytes(idDoc(proStorage('carol'), 'bob')));
    await assertFails(getBytes(idDoc(proStorage('alice', 'customer'), 'bob')));
    await assertFails(getBytes(idDoc(env.unauthenticatedContext().storage(), 'bob')));
  });

  it('lets only the owner delete', async () => {
    await assertFails(deleteObject(idDoc(proStorage('root', 'admin'), 'bob')));
    await assertSucceeds(deleteObject(idDoc(proStorage('bob'), 'bob')));
  });
});

const custStorage = (uid, role = 'customer') =>
  env.authenticatedContext(uid, role ? { role } : {}).storage();
const bookingImage = (storage, customer, bookingId = 'b1', name = '1.jpg') =>
  ref(storage, `booking_images/${customer}/${bookingId}/${name}`);

describe('booking photos', () => {
  beforeEach(async () => {
    await env.clearFirestore();
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'bookings/b1'), {
        customerId: 'alice',
        providerId: 'bob',
        status: 'requested',
      });
      await uploadBytes(ref(ctx.storage(), 'booking_images/alice/b1/1.jpg'), smallImage, jpeg);
    });
  });

  it('lets a customer upload up to four photos into their own folder', async () => {
    for (const name of ['1.jpg', '2.jpg', '3.jpg', '4.jpg']) {
      await assertSucceeds(
        uploadBytes(bookingImage(custStorage('alice'), 'alice', 'newbooking', name), smallImage, jpeg),
      );
    }
  });

  it('blocks a fifth photo, odd names, non-images and files of 3 MB or more', async () => {
    const s = custStorage('alice');
    await assertFails(uploadBytes(bookingImage(s, 'alice', 'nb', '5.jpg'), smallImage, jpeg));
    await assertFails(uploadBytes(bookingImage(s, 'alice', 'nb', 'x.jpg'), smallImage, jpeg));
    await assertFails(uploadBytes(bookingImage(s, 'alice', 'nb'), smallImage, { contentType: 'text/html' }));
    await assertFails(uploadBytes(bookingImage(s, 'alice', 'nb'), new Uint8Array(3 * 1024 * 1024), jpeg));
  });

  it("blocks uploads into someone else's folder, and by non-customers", async () => {
    await assertFails(uploadBytes(bookingImage(custStorage('carol'), 'alice'), smallImage, jpeg));
    await assertFails(uploadBytes(bookingImage(custStorage('alice', 'provider'), 'alice', 'nb'), smallImage, jpeg));
    await assertFails(uploadBytes(bookingImage(custStorage('alice', null), 'alice', 'nb'), smallImage, jpeg));
    await assertFails(uploadBytes(bookingImage(env.unauthenticatedContext().storage(), 'alice', 'nb'), smallImage, jpeg));
  });

  it('lets the customer read their own photo', async () => {
    await assertSucceeds(getBytes(bookingImage(custStorage('alice'), 'alice')));
  });

  it("lets the booking's provider read the photo", async () => {
    await assertSucceeds(getBytes(bookingImage(custStorage('bob', 'provider'), 'alice')));
  });

  it('lets an admin read the photo', async () => {
    await assertSucceeds(getBytes(bookingImage(custStorage('root', 'admin'), 'alice')));
  });

  it('blocks other providers, other customers and visitors from reading', async () => {
    await assertFails(getBytes(bookingImage(custStorage('dave', 'provider'), 'alice')));
    await assertFails(getBytes(bookingImage(custStorage('carol'), 'alice')));
    await assertFails(getBytes(bookingImage(env.unauthenticatedContext().storage(), 'alice')));
  });

  it('does not let a provider read photos that have no booking yet', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await uploadBytes(ref(ctx.storage(), 'booking_images/alice/orphan/1.jpg'), smallImage, jpeg);
    });
    await assertFails(getBytes(bookingImage(custStorage('bob', 'provider'), 'alice', 'orphan')));
  });

  it('lets only the owner delete', async () => {
    await assertFails(deleteObject(bookingImage(custStorage('bob', 'provider'), 'alice')));
    await assertSucceeds(deleteObject(bookingImage(custStorage('alice'), 'alice')));
  });
});

describe('everything else', () => {
  it('denies any other path', async () => {
    const other = ref(storageFor('alice'), 'booking_images/alice/photo.jpg');
    await assertFails(uploadBytes(other, smallImage, jpeg));
  });
});
