// Checks firestore.rules on the Firestore emulator. Run with `npm test` in
// this folder (needs Java). The data mirrors what the app writes; see
// lib/data/firebase/schema.dart.
import { readFileSync } from 'node:fs';
import { after, afterEach, before, beforeEach, describe, test } from 'node:test';

import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  Timestamp,
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  query,
  setDoc,
  updateDoc,
  where,
  writeBatch,
} from 'firebase/firestore';

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-appro',
    firestore: { rules: readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8') },
  });
});

after(async () => {
  await env?.cleanup();
});

afterEach(async () => {
  await env.clearFirestore();
});

const now = Timestamp.fromDate(new Date('2026-11-23T08:00:00Z'));

function user(role, nameEn, mobile, authUid, extra = {}) {
  return { role, nameEn, nameGu: '', mobile, language: 'gu', active: true, createdAt: now, authUid, ...extra };
}

function job(number, workerId, pieces, extra = {}) {
  return {
    number,
    workerId,
    productId: 'M',
    productNameEn: 'Size M',
    productNameGu: 'સાઇઝ M',
    pieces,
    materialsSent: [{ materialId: 'raw', nameEn: 'Raw', nameGu: '', unit: 'kg', quantity: 10 }],
    issuedAt: now,
    status: 'open',
    goodConfirmed: 0,
    damagedConfirmed: 0,
    closedAt: null,
    closedByHand: false,
    archived: false,
    ...extra,
  };
}

function handIn(jobId, workerId, good, damaged, extra = {}) {
  return { jobId, workerId, good, damaged, status: 'waiting', enteredBy: workerId, createdAt: now, archived: false, ...extra };
}

/** The owner set up, two workers, and the owner's records. */
async function seed(extra = async () => {}) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const b = writeBatch(db);
    b.set(doc(db, 'config/owner'), { uid: 'owner-acct', userId: 'owner' });
    b.set(doc(db, 'config/counters'), { lastJobNumber: 12 });
    b.set(doc(db, 'users/owner'), user('admin', 'Abhishek', '9800000001', 'owner-acct'));
    b.set(doc(db, 'users/ramesh'), user('worker', 'Ramesh', '9800000002', 'ramesh-acct'));
    b.set(doc(db, 'users/suresh'), user('worker', 'Suresh', '9800000003', 'suresh-acct'));
    b.set(doc(db, 'logins/owner-acct'), { userId: 'owner' });
    b.set(doc(db, 'logins/ramesh-acct'), { userId: 'ramesh' });
    b.set(doc(db, 'logins/suresh-acct'), { userId: 'suresh' });
    b.set(doc(db, 'materials/raw'), { nameEn: 'Raw', nameGu: '', kind: 'raw', unit: 'kg', stockMilli: 15000, createdAt: now });
    b.set(doc(db, 'purchases/p1'), { materialId: 'raw', quantity: 25, pricePaise: 500000, vendor: 'Shah', date: '2026-11-20', opening: false, createdAt: now });
    b.set(doc(db, 'products/M'), { nameEn: 'Size M', nameGu: '', recipe: [], active: true, sortOrder: 1, createdAt: now });
    b.set(doc(db, 'rates/ramesh'), { rates: { M: 1200 } });
    b.set(doc(db, 'jobRates/j12'), { workerId: 'ramesh', jobNumber: 12, ratePaise: 1200 });
    b.set(doc(db, 'payEntries/pe9'), { workerId: 'ramesh', jobId: 'j9', handInId: 'h9', ratePaise: 1000, good: 120, damaged: 0 });
    b.set(doc(db, 'payments/pay2'), { workerId: 'ramesh', amountPaise: 100000, date: '2026-11-15', note: '', createdAt: now });
    b.set(doc(db, 'payTotals/ramesh'), { earnedPaise: 120000, paidPaise: 100000 });
    b.set(doc(db, 'jobs/j9'), job(9, 'ramesh', 120, { status: 'closed', goodConfirmed: 120, closedAt: now }));
    b.set(doc(db, 'jobs/j11'), job(11, 'suresh', 60));
    b.set(doc(db, 'jobs/j12'), job(12, 'ramesh', 100, { goodConfirmed: 30, damagedConfirmed: 2 }));
    b.set(doc(db, 'handIns/h11'), handIn('j11', 'suresh', 10, 0));
    b.set(doc(db, 'handIns/h12'), handIn('j12', 'ramesh', 20, 1));
    await b.commit();
    await extra(db);
  });
}

const as = (account) => env.authenticatedContext(account).firestore();
const ownerDb = () => as('owner-acct');
const rameshDb = () => as('ramesh-acct');

const moneyAndStock = [
  'materials/raw',
  'purchases/p1',
  'products/M',
  'rates/ramesh',
  'jobRates/j12',
  'payEntries/pe9',
  'payments/pay2',
  'payTotals/ramesh',
  'config/counters',
];

describe('first use', () => {
  function setupBatch(db, uid, { role = 'admin', userId = 'abhi', loginFor = userId, skip = [] } = {}) {
    const b = writeBatch(db);
    if (!skip.includes('owner')) b.set(doc(db, 'config/owner'), { uid, userId });
    if (!skip.includes('counters')) b.set(doc(db, 'config/counters'), { lastJobNumber: 0 });
    if (!skip.includes('user')) b.set(doc(db, `users/${userId}`), user(role, 'Abhishek', '9876543210', uid));
    if (!skip.includes('login')) b.set(doc(db, `logins/${uid}`), { userId: loginFor });
    return b;
  }

  test('anyone may check whether the owner is set up', async () => {
    await assertSucceeds(getDoc(doc(env.unauthenticatedContext().firestore(), 'config/owner')));
  });

  test('the first person to sign up can set up the owner, all in one batch', async () => {
    await assertSucceeds(setupBatch(as('new-acct'), 'new-acct').commit());
    const db = as('new-acct');
    await assertSucceeds(getDocs(collection(db, 'users')));
    await assertSucceeds(setDoc(doc(db, 'materials/m1'), { nameEn: 'Brass', stockMilli: 0 }));
  });

  test('setup must create the profile and login with it, as the owner', async () => {
    await assertFails(setupBatch(as('new-acct'), 'new-acct', { skip: ['user'] }).commit());
    await assertFails(setupBatch(as('new-acct'), 'new-acct', { skip: ['login'] }).commit());
    await assertFails(setupBatch(as('new-acct'), 'new-acct', { role: 'worker' }).commit());
    await assertFails(setupBatch(as('new-acct'), 'new-acct', { loginFor: 'someone' }).commit());
    await assertFails(setupBatch(as('new-acct'), 'other-acct').commit());
    await assertFails(setupBatch(env.unauthenticatedContext().firestore(), 'new-acct').commit());
  });

  test('without setting up, nobody can make themselves a profile or login', async () => {
    const db = as('new-acct');
    await assertFails(setDoc(doc(db, 'users/x'), user('admin', 'X', '9876543210', 'new-acct')));
    await assertFails(setDoc(doc(db, 'logins/new-acct'), { userId: 'x' }));
    await assertFails(setDoc(doc(db, 'config/counters'), { lastJobNumber: 0 }));
  });

  test('once the owner is set up, nobody can set up again or change it', async () => {
    await seed();
    await assertFails(setupBatch(as('new-acct'), 'new-acct').commit());
    await assertFails(setDoc(doc(ownerDb(), 'config/owner'), { uid: 'owner-acct', userId: 'ramesh' }));
    await assertFails(updateDoc(doc(as('new-acct'), 'config/owner'), { uid: 'new-acct' }));
    await assertFails(deleteDoc(doc(ownerDb(), 'config/owner')));
  });
});

describe('the owner', () => {
  beforeEach(() => seed());

  test('reads everything the app loads', async () => {
    const db = ownerDb();
    for (const name of ['users', 'materials', 'products', 'rates', 'payTotals']) {
      await assertSucceeds(getDocs(collection(db, name)));
    }
    await assertSucceeds(getDocs(query(collection(db, 'jobs'), where('archived', '==', false))));
    await assertSucceeds(getDocs(query(collection(db, 'handIns'), where('archived', '==', false))));
    await assertSucceeds(getDocs(query(collection(db, 'payEntries'), where('jobId', '==', 'j12'))));
    await assertSucceeds(getDocs(query(collection(db, 'payments'), where('workerId', '==', 'ramesh'))));
    for (const path of moneyAndStock) await assertSucceeds(getDoc(doc(db, path)));
  });

  test('adds a worker, issues a job and confirms a hand-in, as the app does', async () => {
    const db = ownerDb();
    const add = writeBatch(db);
    add.set(doc(db, 'users/dinesh'), user('worker', 'Dinesh', '9800000009', 'dinesh-acct'));
    add.set(doc(db, 'logins/dinesh-acct'), { userId: 'dinesh' });
    add.set(doc(db, 'rates/dinesh'), { rates: { M: 900 } });
    add.set(doc(db, 'payTotals/dinesh'), { earnedPaise: 0, paidPaise: 0 });
    await assertSucceeds(add.commit());

    const issue = writeBatch(db);
    issue.set(doc(db, 'jobs/j13'), job(13, 'dinesh', 50));
    issue.set(doc(db, 'jobRates/j13'), { workerId: 'dinesh', jobNumber: 13, ratePaise: 900 });
    for (let i = 0; i < 8; i++) issue.update(doc(db, 'materials/raw'), { stockMilli: 15000 - i });
    issue.set(doc(db, 'config/counters'), { lastJobNumber: 13 }, { merge: true });
    await assertSucceeds(issue.commit());

    const confirm = writeBatch(db);
    confirm.update(doc(db, 'handIns/h12'), { status: 'confirmed', decidedAt: now, goodConfirmed: 20, damagedConfirmed: 1 });
    confirm.update(doc(db, 'jobs/j12'), { goodConfirmed: 50, damagedConfirmed: 3 });
    confirm.set(doc(db, 'payEntries/pe12'), { workerId: 'ramesh', jobId: 'j12', ratePaise: 1200, good: 20, damaged: 1 });
    confirm.set(doc(db, 'payTotals/ramesh'), { earnedPaise: 144000 }, { merge: true });
    await assertSucceeds(confirm.commit());
  });

  test('gives a worker a new PIN: the old login is removed', async () => {
    const db = ownerDb();
    const b = writeBatch(db);
    b.set(doc(db, 'logins/ramesh-new'), { userId: 'ramesh' });
    b.delete(doc(db, 'logins/ramesh-acct'));
    b.update(doc(db, 'users/ramesh'), { authUid: 'ramesh-new' });
    await assertSucceeds(b.commit());
  });

  test('archives old jobs in batches of 10', async () => {
    const db = ownerDb();
    const b = writeBatch(db);
    for (let i = 0; i < 10; i++) b.set(doc(db, `jobs/old${i}`), job(i, 'ramesh', 1, { status: 'closed', archived: true }));
    await assertSucceeds(b.commit());
  });
});

describe('a worker', () => {
  beforeEach(() => seed());

  test('reads their own profile but nobody else’s', async () => {
    const db = rameshDb();
    await assertSucceeds(getDoc(doc(db, 'users/ramesh')));
    await assertSucceeds(getDoc(doc(db, 'logins/ramesh-acct')));
    await assertFails(getDoc(doc(db, 'users/suresh')));
    await assertFails(getDoc(doc(db, 'users/owner')));
    await assertFails(getDoc(doc(db, 'logins/suresh-acct')));
    await assertFails(getDocs(collection(db, 'users')));
    await assertFails(getDocs(collection(db, 'logins')));
  });

  test('reads their own jobs and hand-ins, the way the app asks', async () => {
    const db = rameshDb();
    const own = (name) => query(collection(db, name), where('workerId', '==', 'ramesh'), where('archived', '==', false));
    await assertSucceeds(getDocs(own('jobs')));
    await assertSucceeds(getDocs(own('handIns')));
    await assertSucceeds(getDoc(doc(db, 'jobs/j12')));
    await assertSucceeds(getDoc(doc(db, 'handIns/h12')));
  });

  test('cannot read other workers’ jobs or hand-ins', async () => {
    const db = rameshDb();
    await assertFails(getDocs(collection(db, 'jobs')));
    await assertFails(getDocs(query(collection(db, 'jobs'), where('archived', '==', false))));
    await assertFails(getDocs(query(collection(db, 'jobs'), where('workerId', '==', 'suresh'))));
    await assertFails(getDocs(query(collection(db, 'handIns'), where('jobId', '==', 'j11'))));
    await assertFails(getDoc(doc(db, 'jobs/j11')));
    await assertFails(getDoc(doc(db, 'handIns/h11')));
  });

  test('never sees money, stock or recipes', async () => {
    const db = rameshDb();
    for (const path of moneyAndStock) await assertFails(getDoc(doc(db, path)));
    for (const name of ['materials', 'purchases', 'products', 'rates', 'jobRates', 'payTotals']) {
      await assertFails(getDocs(collection(db, name)));
    }
    await assertFails(getDocs(query(collection(db, 'payEntries'), where('workerId', '==', 'ramesh'))));
    await assertFails(getDocs(query(collection(db, 'payments'), where('workerId', '==', 'ramesh'))));
  });

  test('changes only their own language', async () => {
    const db = rameshDb();
    await assertSucceeds(updateDoc(doc(db, 'users/ramesh'), { language: 'en' }));
    await assertFails(updateDoc(doc(db, 'users/ramesh'), { language: 'xx' }));
    await assertFails(updateDoc(doc(db, 'users/ramesh'), { language: 'en', nameEn: 'Boss' }));
    await assertFails(updateDoc(doc(db, 'users/ramesh'), { role: 'admin' }));
    await assertFails(updateDoc(doc(db, 'users/ramesh'), { mobile: '9999999999' }));
    await assertFails(updateDoc(doc(db, 'users/ramesh'), { authUid: 'someone' }));
    await assertFails(updateDoc(doc(db, 'users/suresh'), { language: 'en' }));
    await assertFails(setDoc(doc(db, 'logins/ramesh-acct'), { userId: 'owner' }));
  });

  test('hands in pieces for their own open job, as the app writes it', async () => {
    const db = rameshDb();
    // Job 12: 100 pieces, 32 confirmed, so up to 68 more.
    await assertSucceeds(setDoc(doc(db, 'handIns/new1'), handIn('j12', 'ramesh', 60, 8)));
  });

  test('cannot hand in what the app would not allow', async () => {
    const db = rameshDb();
    const tryHandIn = (data) => assertFails(setDoc(doc(db, 'handIns/bad'), data));
    await tryHandIn(handIn('j12', 'ramesh', 60, 9)); // more than pending
    await tryHandIn(handIn('j11', 'ramesh', 5, 0)); // someone else's job
    await tryHandIn(handIn('j11', 'suresh', 5, 0)); // in someone else's name
    await tryHandIn(handIn('j9', 'ramesh', 1, 0)); // closed job
    await tryHandIn(handIn('j12', 'ramesh', 0, 0)); // nothing
    await tryHandIn(handIn('j12', 'ramesh', -5, 6)); // negative
    await tryHandIn(handIn('j12', 'ramesh', 2.5, 0)); // not whole pieces
    await tryHandIn(handIn('j12', 'ramesh', 5, 0, { status: 'confirmed' }));
    await tryHandIn(handIn('j12', 'ramesh', 5, 0, { enteredBy: 'owner' }));
    await tryHandIn(handIn('j12', 'ramesh', 5, 0, { archived: true }));
    await tryHandIn(handIn('j12', 'ramesh', 5, 0, { goodConfirmed: 5 }));
    await tryHandIn(handIn('j12', 'ramesh', 5, 0, { createdAt: 'today' }));
    await tryHandIn(handIn('nope', 'ramesh', 5, 0)); // no such job
  });

  test('cannot confirm, change or delete hand-ins and jobs', async () => {
    const db = rameshDb();
    await assertFails(updateDoc(doc(db, 'handIns/h12'), { status: 'confirmed', goodConfirmed: 20, damagedConfirmed: 1 }));
    await assertFails(updateDoc(doc(db, 'handIns/h12'), { good: 25 }));
    await assertFails(deleteDoc(doc(db, 'handIns/h12')));
    await assertFails(updateDoc(doc(db, 'jobs/j12'), { goodConfirmed: 100 }));
    await assertFails(setDoc(doc(db, 'jobs/j99'), job(99, 'ramesh', 10)));
    await assertFails(deleteDoc(doc(db, 'jobs/j12')));
  });

  test('whose login is off reads only their own profile (to be told so)', async () => {
    await env.withSecurityRulesDisabled((ctx) => updateDoc(doc(ctx.firestore(), 'users/ramesh'), { active: false }));
    const db = rameshDb();
    await assertSucceeds(getDoc(doc(db, 'users/ramesh')));
    await assertFails(getDocs(query(collection(db, 'jobs'), where('workerId', '==', 'ramesh'), where('archived', '==', false))));
    await assertFails(getDoc(doc(db, 'jobs/j12')));
    await assertFails(setDoc(doc(db, 'handIns/new1'), handIn('j12', 'ramesh', 5, 0)));
    await assertFails(updateDoc(doc(db, 'users/ramesh'), { language: 'en' }));
    await assertFails(updateDoc(doc(db, 'users/ramesh'), { active: true }));
  });

  test('with an old PIN (after a new one was given) can no longer read anything', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      const b = writeBatch(db);
      b.set(doc(db, 'logins/ramesh-new'), { userId: 'ramesh' });
      b.delete(doc(db, 'logins/ramesh-acct'));
      b.update(doc(db, 'users/ramesh'), { authUid: 'ramesh-new' });
      await b.commit();
    });
    const old = rameshDb();
    await assertFails(getDoc(doc(old, 'users/ramesh')));
    await assertFails(getDocs(query(collection(old, 'jobs'), where('workerId', '==', 'ramesh'), where('archived', '==', false))));
    await assertFails(setDoc(doc(old, 'handIns/new1'), handIn('j12', 'ramesh', 5, 0)));
    const fresh = as('ramesh-new');
    await assertSucceeds(getDoc(doc(fresh, 'users/ramesh')));
    await assertSucceeds(getDocs(query(collection(fresh, 'jobs'), where('workerId', '==', 'ramesh'), where('archived', '==', false))));
  });
});

describe('strangers', () => {
  beforeEach(() => seed());

  for (const [who, db] of [
    ['signed up but not added by the owner', () => as('stranger')],
    ['not signed in', () => env.unauthenticatedContext().firestore()],
  ]) {
    test(`${who}: nothing but the setup check`, async () => {
      await assertSucceeds(getDoc(doc(db(), 'config/owner')));
      for (const path of [...moneyAndStock, 'users/ramesh', 'logins/ramesh-acct', 'jobs/j12', 'handIns/h12']) {
        await assertFails(getDoc(doc(db(), path)));
      }
      await assertFails(getDocs(collection(db(), 'jobs')));
      await assertFails(setDoc(doc(db(), 'handIns/x'), handIn('j12', 'ramesh', 1, 0)));
      await assertFails(setDoc(doc(db(), 'logins/stranger'), { userId: 'ramesh' }));
      await assertFails(setDoc(doc(db(), 'users/x'), user('admin', 'X', '9876543210', 'stranger')));
    });
  }
});
