import { readFileSync } from 'node:fs';
import { after, before, beforeEach, test } from 'node:test';
import { randomUUID } from 'node:crypto';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { collection, deleteDoc, doc, getDoc, getDocs, serverTimestamp, setDoc, Timestamp, updateDoc } from 'firebase/firestore';

let env;
const db = (uid) => (uid ? env.authenticatedContext(uid) : env.unauthenticatedContext()).firestore();
const meta = () => ({ schemaVersion: 1, createdAt: serverTimestamp(), updatedAt: serverTimestamp(), deletedAt: null });
const now = Timestamp.fromDate(new Date('2026-03-01T12:00:00Z'));

const profile = (x) => ({
  schemaVersion: 1, displayName: 'Sam Example', currency: 'CAD', currencyExponent: 2, cycleStartDay: 1,
  timeZone: 'America/Toronto', language: 'en', manualAssetsMinor: 0,
  createdAt: serverTimestamp(), updatedAt: serverTimestamp(), ...x,
});
const records = {
  categories: { name: 'Food', limitMinor: 50000, color: '7C3AED', icon: 'food', isEssential: true },
  transactions: {
    title: 'Groceries', amountMinor: 6435, type: 'expense', localDate: '2026-03-01', occurredAt: now, categoryId: null,
    cardId: null, toCardId: null, paymentMethod: 'debit', source: 'manual', importRef: null, notes: null,
  },
  bills: { name: 'Rent', amountMinor: 100000, reimbursementMinor: 0, dueDay: 31, group: 'shelter', lastPaidCycle: null },
  incomeSources: { name: 'Pay', amountMinor: 200000, notes: null },
  debts: { name: 'Loan', balanceMinor: 50000, paymentMinor: 5000, aprBps: 2099, lastPaidCycle: '2026-03-01' },
  savingsGoals: { name: 'Trip', targetMinor: 100000, currentMinor: 0, color: '7C3AED', icon: 'plane', deadline: null, notes: null },
  cards: {
    nickname: 'Everyday', issuer: 'Example Bank', network: 'visa', last4: '1234', isCredit: true, anchorBalanceMinor: -500,
    anchorAt: now, limitMinor: 100000, aprBps: 1999, cashbackBps: 150, dueDay: null,
  },
  jobs: { name: 'Example Deliveries', isSelfEmployed: true, hourlyRateMinor: 0 },
  payEntries: { jobId: randomUUID(), localDate: '2026-03-01', minutes: 270, earnedMinor: 9000, takenOffMinor: 0, metres: 42500, notes: null },
  taxCosts: { kind: 'gas', localDate: '2026-03-01', amountMinor: 4500, workBps: 10000, paidBackMinor: 0, isOfficial: false, notes: null },
  freeTrials: { name: 'Example Music', endsOn: '2026-03-15', priceMinor: 1199 },
  receipts: { store: 'Example Shop', item: 'Headphones', localDate: '2026-03-01', amountMinor: 7999, returnBy: '2026-03-31', warrantyUntil: null, taxKind: null },
  fillUps: { localDate: '2026-03-01', millilitres: 41250, totalMinor: 6100, odometerMetres: 152300000, isFull: true, missedOne: false },
  carServices: { name: 'Oil change', lastDate: '2026-03-01', lastOdometerMetres: 152300000, everyMonths: 6, everyMetres: 8000000, costMinor: 8000 },
  hangouts: { title: 'Bowling', emoji: '🎳', localDate: '2026-03-01', localTime: '19:00', place: 'Downtown', latE2: 4364, lonE2: -7939, budgetMinor: 4000, notes: null },
};
const ref = (uid, kind, as = uid, id = randomUUID()) => doc(db(as), 'users', uid, kind, id);

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-budget',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
  });
});
beforeEach(() => env.clearFirestore());
after(() => env?.cleanup());

for (const [kind, value] of Object.entries(records)) {
  test(`${kind}: owner can create, read, edit, soft delete, restore and delete`, async () => {
    const r = ref('alice', kind);
    await assertSucceeds(setDoc(r, { ...value, ...meta() }));
    await assertSucceeds(getDoc(r));
    await assertSucceeds(updateDoc(r, { deletedAt: serverTimestamp(), updatedAt: serverTimestamp() }));
    await assertSucceeds(updateDoc(r, { schemaVersion: 1, updatedAt: serverTimestamp() }));
    await assertSucceeds(updateDoc(r, { deletedAt: null, updatedAt: serverTimestamp() }));
    await assertSucceeds(deleteDoc(r));
  });

  test(`${kind}: nobody else can read or change it`, async () => {
    const id = randomUUID();
    await assertSucceeds(setDoc(ref('alice', kind, 'alice', id), { ...value, ...meta() }));
    for (const other of ['bob', null]) {
      const r = ref('alice', kind, other, id);
      await assertFails(getDoc(r));
      await assertFails(getDocs(collection(db(other), 'users', 'alice', kind)));
      await assertFails(setDoc(r, { ...value, ...meta() }));
      await assertFails(updateDoc(r, { updatedAt: serverTimestamp() }));
      await assertFails(deleteDoc(r));
    }
  });

  test(`${kind}: rejects extra, missing or badly timed fields`, async () => {
    const save = (x) => setDoc(ref('alice', kind), { ...value, ...meta(), ...x });
    await assertFails(save({ surprise: true }));
    await assertFails(save({ schemaVersion: 2 }));
    await assertFails(save({ updatedAt: now }));
    await assertFails(save({ createdAt: now }));
    const { [Object.keys(value)[0]]: _, ...missing } = value;
    await assertFails(setDoc(ref('alice', kind), { ...missing, ...meta() }));
    await assertFails(setDoc(ref('alice', kind, 'alice', 'not-a-uuid'), { ...value, ...meta() }));
  });
}

test('rejects invalid values', async () => {
  const bad = [
    ['transactions', { amountMinor: 0 }], ['transactions', { amountMinor: 12.5 }], ['transactions', { amountMinor: '100' }],
    ['transactions', { type: 'other' }], ['transactions', { type: 'transfer' }], ['transactions', { toCardId: randomUUID() }], ['transactions', { localDate: '2026-13-01' }], ['transactions', { cardId: 'x' }],
    ['cards', { last4: '4111111111111111' }], ['cards', { cashbackBps: 10001 }], ['bills', { dueDay: 32 }],
    ['bills', { reimbursementMinor: 100001 }], ['categories', { limitMinor: -1 }], ['categories', { name: '' }],
  ];
  for (const [kind, x] of bad) await assertFails(setDoc(ref('alice', kind), { ...records[kind], ...meta(), ...x }));
});

test('work, trials and receipts reject invalid values and private details', async () => {
  const bad = (kind, x) => assertFails(setDoc(ref('alice', kind), { ...records[kind], ...meta(), ...x }));
  await bad('jobs', { hourlyRateMinor: 17.5 });
  await bad('payEntries', { jobId: 'job' });
  await bad('payEntries', { takenOffMinor: 9001 });
  await bad('payEntries', { metres: -1 });
  await bad('taxCosts', { kind: 'zakat' });
  await bad('taxCosts', { workBps: 10001 });
  await bad('taxCosts', { isZakat: true });
  await bad('freeTrials', { endsOn: null });
  await bad('receipts', { photo: 'data:image/png;base64,AAAA' });
  await bad('receipts', { taxKind: 'other' });
  await bad('fillUps', { millilitres: 0 });
  await bad('fillUps', { odometerMetres: null });
  await bad('carServices', { everyMonths: null, everyMetres: null });
  await bad('carServices', { everyMonths: null, lastOdometerMetres: null });
  await bad('hangouts', { localTime: '24:00' });
  await bad('hangouts', { lonE2: null });
  await bad('hangouts', { latE2: 43.6426 });
});

test('transfers need a card, no category, and two different cards', async () => {
  const [a, b] = [randomUUID(), randomUUID()];
  const save = (x) => setDoc(ref('alice', 'transactions'), { ...records.transactions, ...meta(), type: 'transfer', ...x });
  await assertSucceeds(save({ cardId: a, toCardId: b }));
  await assertSucceeds(save({ cardId: a }));
  await assertSucceeds(save({ toCardId: b }));
  await assertFails(save({ cardId: a, toCardId: a }));
  await assertFails(save({ cardId: a, toCardId: b, categoryId: randomUUID() }));
});

test('createdAt cannot change', async () => {
  const r = ref('alice', 'categories');
  await assertSucceeds(setDoc(r, { ...records.categories, ...meta() }));
  await assertFails(updateDoc(r, { createdAt: now, updatedAt: serverTimestamp() }));
});

test('profile: owner only, and the currency is fixed', async () => {
  const mine = doc(db('alice'), 'users', 'alice');
  await assertSucceeds(setDoc(mine, profile()));
  await assertSucceeds(updateDoc(mine, { displayName: 'Sam', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(mine, { currency: 'USD', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(mine, { passwordHash: 'x', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(mine, { cycleStartDay: 29, updatedAt: serverTimestamp() }));
  for (const other of ['bob', null]) {
    const theirs = doc(db(other), 'users', 'alice');
    await assertFails(getDoc(theirs));
    await assertFails(updateDoc(theirs, { displayName: 'x', updatedAt: serverTimestamp() }));
    await assertFails(getDocs(collection(db(other), 'users')));
  }
});

test('everything outside the spec is denied', async () => {
  await assertFails(setDoc(doc(db('alice'), 'other', 'x'), { a: 1 }));
  await assertFails(setDoc(doc(db('alice'), 'users', 'alice', 'vault', 'x'), { a: 1 }));
});
