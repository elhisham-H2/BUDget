import { emptyData, KINDS, type Data, type Profile, type Values } from '../model';
import type { Store, StoreState } from './types';

const KEY = 'budget.device.v1';
interface Saved { uid: string; profile: Profile | null; data: Data }

/** Keeps everything in this browser. Useful for trying the app without an account. */
export function deviceStore(storage: Storage = localStorage): Store {
  const read = (): Saved => {
    const raw = storage.getItem(KEY);
    if (!raw) return { uid: `device-${crypto.randomUUID()}`, profile: null, data: emptyData() };
    const s = JSON.parse(raw) as Saved;
    return { ...s, data: { ...emptyData(), ...s.data } };
  };
  let saved = read();
  let onState: (s: StoreState) => void = () => {};
  let onError: (e: unknown) => void = () => {};
  const emit = () => onState({ ready: true, profile: saved.profile, data: saved.data, pending: false, offline: false });
  const commit = (change: (s: Saved) => Saved) => {
    try {
      const next = change(read()); // Reads first, so another open tab isn't overwritten.
      storage.setItem(KEY, JSON.stringify(next));
      saved = next;
      emit();
    } catch (e) { onError(e); }
  };
  const now = () => new Date().toISOString();
  const patch = (kind: typeof KINDS[number], id: string, changes: Values) => commit((s) => ({
    ...s, data: { ...s.data, [kind]: s.data[kind].map((r) => (r.id === id ? { ...r, ...changes, updatedAt: now() } : r)) },
  }));
  try { storage.setItem(KEY, JSON.stringify(saved)); } catch { /* The first change reports the problem. */ }

  return {
    get uid() { return saved.uid; },
    mode: 'device',
    subscribe(state, error) {
      onState = state; onError = error;
      const changed = (e: StorageEvent) => { if (e.key === KEY) { saved = read(); emit(); } };
      window.addEventListener('storage', changed);
      emit();
      return () => { window.removeEventListener('storage', changed); onState = () => {}; };
    },
    createProfile: (v) => commit((s) => ({ ...s, profile: { ...v, schemaVersion: 1, createdAt: now(), updatedAt: now() } as Profile })),
    updateProfile: (c) => commit((s) => ({ ...s, profile: s.profile && { ...s.profile, ...c, updatedAt: now() } })),
    create: (kind, records) => commit((s) => ({
      ...s, data: { ...s.data, [kind]: [...s.data[kind], ...records.map((r) => ({
        ...r.values, id: r.id, schemaVersion: 1, createdAt: now(), updatedAt: now(), deletedAt: null }))] },
    })),
    update: patch,
    setDeleted: (kind, id, deleted) => patch(kind, id, { deletedAt: deleted ? now() : null }),
    hasPendingWrites: () => false,
    leave: async () => {},
    deleteEverything: async () => { storage.removeItem(KEY); },
  };
}
