import { useSyncExternalStore } from 'react';

/** Choices that stay in this browser. Anything under `private.` is erased when someone signs out. */
const listeners = new Set<() => void>();
const read = (k: string) => { try { return localStorage.getItem(`budget.${k}`) ?? ''; } catch { return ''; } };
export const prefs = {
  get: read,
  set(k: string, v: string) {
    try { if (v) localStorage.setItem(`budget.${k}`, v); else localStorage.removeItem(`budget.${k}`); } catch { /* Preferences are optional. */ }
    listeners.forEach((f) => f());
  },
  /** Lists & clients, once the account itself is gone. */
  eraseMine() {
    try { Object.keys(localStorage).filter((k) => k.startsWith('budget.mine.')).forEach((k) => localStorage.removeItem(k)); } catch { /* Nothing was saved. */ }
    listeners.forEach((f) => f());
  },
  erasePrivate() {
    try { Object.keys(localStorage).filter((k) => k.startsWith('budget.private.')).forEach((k) => localStorage.removeItem(k)); } catch { /* Nothing was saved. */ }
    listeners.forEach((f) => f());
  },
};
const subscribe = (f: () => void) => { listeners.add(f); window.addEventListener('storage', f); return () => { listeners.delete(f); window.removeEventListener('storage', f); }; };
export function usePref(key: string, fallback = ''): [string, (v: string) => void] {
  return [useSyncExternalStore(subscribe, () => read(key)) || fallback, (v) => prefs.set(key, v)];
}
