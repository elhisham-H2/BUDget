import { initializeApp } from 'firebase/app';
import {
  connectAuthEmulator, createUserWithEmailAndPassword, deleteUser, EmailAuthProvider, getAuth, onAuthStateChanged,
  reauthenticateWithCredential, sendPasswordResetEmail, signInWithEmailAndPassword, signOut, type User,
} from 'firebase/auth';
import {
  clearIndexedDbPersistence, collection, connectFirestoreEmulator, doc, getDocsFromServer, initializeFirestore, onSnapshot,
  persistentLocalCache, persistentMultipleTabManager, serverTimestamp, setDoc, terminate, Timestamp, updateDoc, writeBatch, deleteDoc,
  type DocumentData, type DocumentSnapshot,
} from 'firebase/firestore';
import { emptyData, KINDS, TIMESTAMPS, type Data, type Kind, type Profile, type Values } from '../model';
import type { Store, StoreState } from './types';

const env = import.meta.env;
const emulators = env.VITE_USE_EMULATORS === 'true';
export const cloudAvailable = emulators || Boolean(env.VITE_FIREBASE_API_KEY && env.VITE_FIREBASE_PROJECT_ID);

function connect() {
  const app = initializeApp(emulators ? { apiKey: 'demo', projectId: 'demo-budget' } : {
    apiKey: env.VITE_FIREBASE_API_KEY, authDomain: env.VITE_FIREBASE_AUTH_DOMAIN,
    projectId: env.VITE_FIREBASE_PROJECT_ID, appId: env.VITE_FIREBASE_APP_ID,
  });
  const auth = getAuth(app);
  const db = initializeFirestore(app, { localCache: persistentLocalCache({ tabManager: persistentMultipleTabManager() }) });
  if (emulators) {
    connectAuthEmulator(auth, 'http://127.0.0.1:9099', { disableWarnings: true });
    connectFirestoreEmulator(db, '127.0.0.1', 8080);
  }
  return { auth, db };
}
let services: ReturnType<typeof connect> | undefined;
const cloud = () => (services ??= connect());

export const watchUser = (f: (u: User | null) => void) => onAuthStateChanged(cloud().auth, f);
export const signIn = (email: string, password: string) => signInWithEmailAndPassword(cloud().auth, email, password);
export const signUp = (email: string, password: string) => createUserWithEmailAndPassword(cloud().auth, email, password);
export const resetPassword = (email: string) => sendPasswordResetEmail(cloud().auth, email);

function toRecord(snap: DocumentSnapshot): DocumentData {
  // Estimates matter: a record deleted offline would otherwise read as deletedAt: null and reappear.
  const d = snap.data({ serverTimestamps: 'estimate' })!;
  return Object.fromEntries(Object.entries(d).map(([k, v]) => [k, v instanceof Timestamp ? v.toDate().toISOString() : v]));
}
const toServer = (values: Values) => Object.fromEntries(Object.entries(values).map(([k, v]) =>
  [k, TIMESTAMPS.includes(k) && typeof v === 'string' ? Timestamp.fromDate(new Date(v)) : v]));

export function cloudStore(user: User): Store {
  const { auth, db } = cloud();
  const root = doc(db, 'users', user.uid);
  const at = (kind: Kind, id: string) => doc(root, kind, id);
  let onError: (e: unknown) => void = () => {};
  let pending = false;
  let stop = () => {};
  const send = (p: Promise<unknown>) => { p.catch((e) => onError(e)); };

  return {
    uid: user.uid,
    mode: 'cloud',
    subscribe(onState, error) {
      onError = error;
      const seen = new Set<string>(), waiting = new Set<string>(), cached = new Set<string>();
      let profile: Profile | null = null;
      let data: Data = emptyData();
      const note = (key: string, meta: { hasPendingWrites: boolean; fromCache: boolean }) => {
        seen.add(key);
        if (meta.hasPendingWrites) waiting.add(key); else waiting.delete(key);
        if (meta.fromCache) cached.add(key); else cached.delete(key);
        pending = waiting.size > 0;
        // A missing profile is only certain once the server has answered.
        const ready = seen.size === KINDS.length + 1 && (profile !== null || !cached.has('profile'));
        onState({ ready, profile, data, pending, offline: cached.size > 0 } satisfies StoreState);
      };
      const stops = [
        onSnapshot(root, { includeMetadataChanges: true }, (s) => {
          profile = s.exists() ? (toRecord(s) as Profile) : null;
          note('profile', s.metadata);
        }, error),
        ...KINDS.map((kind) => onSnapshot(collection(root, kind), { includeMetadataChanges: true }, (s) => {
          data = { ...data, [kind]: s.docs.map((d) => ({ ...toRecord(d), id: d.id })) };
          note(kind, s.metadata);
        }, error)),
      ];
      stop = () => stops.forEach((f) => f());
      return stop;
    },
    createProfile: (v) => send(setDoc(root, { ...v, schemaVersion: 1, createdAt: serverTimestamp(), updatedAt: serverTimestamp() })),
    updateProfile: (c) => send(updateDoc(root, { ...c, updatedAt: serverTimestamp() })),
    create(kind, records) {
      for (let i = 0; i < records.length; i += 200) {
        const batch = writeBatch(db);
        for (const r of records.slice(i, i + 200)) {
          batch.set(at(kind, r.id), { ...toServer(r.values), schemaVersion: 1, createdAt: serverTimestamp(), updatedAt: serverTimestamp(), deletedAt: null });
        }
        send(batch.commit());
      }
    },
    update: (kind, id, c) => send(updateDoc(at(kind, id), { ...toServer(c), updatedAt: serverTimestamp() })),
    setDeleted: (kind, id, deleted) => send(updateDoc(at(kind, id), { deletedAt: deleted ? serverTimestamp() : null, updatedAt: serverTimestamp() })),
    hasPendingWrites: () => pending,
    async leave() {
      stop();
      await signOut(auth);
      await terminate(db);
      services = undefined;
      // Fails if another tab is open. That tab clears the data when it signs out.
      await clearIndexedDbPersistence(db).catch(() => {});
      window.location.reload();
    },
    async deleteEverything(password) {
      await reauthenticateWithCredential(user, EmailAuthProvider.credential(user.email!, password));
      for (const kind of KINDS) {
        const docs = (await getDocsFromServer(collection(root, kind))).docs;
        for (let i = 0; i < docs.length; i += 400) {
          const batch = writeBatch(db);
          docs.slice(i, i + 400).forEach((d) => batch.delete(d.ref));
          await batch.commit();
        }
      }
      stop();
      await deleteDoc(root);
      await deleteUser(user);
      await terminate(db);
      services = undefined;
      await clearIndexedDbPersistence(db).catch(() => {});
      window.location.reload();
    },
  };
}
