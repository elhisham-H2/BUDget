import { KINDS, live, type Data, type Kind, type Profile, type Values } from './model';
import type { NewRecord, Store, StoreState } from './store/types';

// The same locked file as Android & the iPhone: AES-256-GCM with a key made from the backup password.
export const MIN_PASSWORD = 8, MAX_FILE = 20_000_000;
const FORMAT = 'h2-encrypted-backup', ITERATIONS = 210_000, NONCE = 12;
/** Android & the web keep records in the same shape, so each can open the other's backup. */
const APPS = ['budget-web', 'budget-android'];
/** The store sets these itself. */
const MANAGED = ['id', 'schemaVersion', 'createdAt', 'updatedAt', 'deletedAt'];

/** A problem to show the person. The message is a key in i18n.ts. */
export class BackupProblem extends Error {}

const toBase64 = (b: Uint8Array) => { let s = ''; for (let i = 0; i < b.length; i += 8192) s += String.fromCharCode(...b.subarray(i, i + 8192)); return btoa(s); };
const fromBase64 = (s: string) => Uint8Array.from(atob(s), (c) => c.charCodeAt(0));
async function keyFrom(password: string, salt: Uint8Array<ArrayBuffer>, iterations: number, use: 'encrypt' | 'decrypt') {
  const secret = await crypto.subtle.importKey('raw', new TextEncoder().encode(password), 'PBKDF2', false, ['deriveKey']);
  return crypto.subtle.deriveKey({ name: 'PBKDF2', hash: 'SHA-512', salt, iterations }, secret, { name: 'AES-GCM', length: 256 }, false, [use]);
}
export async function seal(plain: string, password: string): Promise<string> {
  const salt = crypto.getRandomValues(new Uint8Array(16)), iv = crypto.getRandomValues(new Uint8Array(NONCE));
  const locked = new Uint8Array(await crypto.subtle.encrypt({ name: 'AES-GCM', iv }, await keyFrom(password, salt, ITERATIONS, 'encrypt'), new TextEncoder().encode(plain)));
  const sealed = new Uint8Array(NONCE + locked.length); sealed.set(iv); sealed.set(locked, NONCE);
  return JSON.stringify({ createdAt: new Date().toISOString().replace(/\.\d+Z$/, 'Z'), format: FORMAT, iterations: ITERATIONS, kdf: 'pbkdf2-sha512', salt: toBase64(salt), sealed: toBase64(sealed), version: 1 });
}
/** Null when the password is wrong, or the file isn't a backup or was changed. */
export async function open(text: string, password: string): Promise<string | null> {
  try {
    const f = JSON.parse(text) as Record<string, unknown>;
    if (f.format !== FORMAT || typeof f.iterations !== 'number' || f.iterations < 1 || f.iterations > 5_000_000) return null;
    const sealed = fromBase64(f.sealed as string), key = await keyFrom(password, fromBase64(f.salt as string), f.iterations, 'decrypt');
    return new TextDecoder().decode(await crypto.subtle.decrypt({ name: 'AES-GCM', iv: sealed.subarray(0, NONCE) }, key, sealed.subarray(NONCE)));
  } catch { return null; }
}

export async function lockedBackup(profile: Profile, data: Data, password: string): Promise<string> {
  // A budget that was just erased shouldn't make an empty backup that looks fine.
  if (KINDS.every((k) => live(data[k] as { deletedAt: string | null }[]).length === 0)) throw new BackupProblem('backupEmpty');
  return seal(JSON.stringify({ app: APPS[0], profile, ...Object.fromEntries(KINDS.map((k) => [k, live(data[k] as { deletedAt: string | null }[])])) }), password);
}
const own = (r: Values) => Object.fromEntries(Object.entries(r).filter(([k]) => !MANAGED.includes(k)).sort(([a], [b]) => (a < b ? -1 : 1)));
/** Puts back everything in the backup. Anything added since then stays. */
export async function restore(text: string, password: string, store: Pick<Store, 'create' | 'update' | 'setDeleted'>, state: Pick<StoreState, 'profile' | 'data'>) {
  const plain = await open(text, password);
  if (plain === null) throw new BackupProblem('backupWrong');
  const saved = JSON.parse(plain) as { app?: string; profile?: { currency?: string } } & Partial<Record<Kind, Values[]>>;
  if (!APPS.includes(saved.app ?? '')) throw new BackupProblem('backupOther');
  if (saved.profile?.currency !== state.profile?.currency) throw new BackupProblem('backupCurrency');
  for (const kind of KINDS) {
    const list = (saved[kind] ?? []).filter((r) => typeof r.id === 'string');
    const current = new Map((state.data[kind] as unknown as (Values & { id: string; deletedAt: string | null })[]).map((r) => [r.id, r]));
    const missing: NewRecord[] = list.filter((r) => !current.has(r.id as string)).map((r) => ({ id: r.id as string, values: own(r) }));
    if (missing.length) store.create(kind, missing);
    for (const r of list) {
      const now = current.get(r.id as string);
      if (!now) continue;
      if (now.deletedAt) store.setDeleted(kind, now.id, false);
      if (JSON.stringify(own(now)) !== JSON.stringify(own(r))) store.update(kind, now.id, own(r));
    }
  }
}
