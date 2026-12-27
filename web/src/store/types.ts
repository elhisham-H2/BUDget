import type { Data, Kind, Profile, Values } from '../model';

export interface StoreState { ready: boolean; profile: Profile | null; data: Data; pending: boolean; offline: boolean }
export interface NewRecord { id: string; values: Values }
export interface Store {
  readonly uid: string;
  readonly mode: 'device' | 'cloud';
  subscribe(onState: (s: StoreState) => void, onError: (e: unknown) => void): () => void;
  /** Writes return at once and sync in the background. Failures go to `onError`. */
  createProfile(values: Values): void;
  updateProfile(changes: Values): void;
  create(kind: Kind, records: NewRecord[]): void;
  update(kind: Kind, id: string, changes: Values): void;
  setDeleted(kind: Kind, id: string, deleted: boolean): void;
  hasPendingWrites(): boolean;
  /** Signs out and clears this account's copy from the device. Device mode keeps its data. */
  leave(): Promise<void>;
  deleteEverything(password: string): Promise<void>;
}
