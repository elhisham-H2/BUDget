import { createContext, useContext } from 'react';
import type { Summary } from '../../shared/calc/calc.mjs';
import type { T } from './i18n';
import type { Data, Kind, Profile, Records, Values } from './model';
import type { Store, StoreState } from './store/types';

export interface Budget {
  store: Store; state: StoreState; profile: Profile; data: Data; summary: Summary; today: string; t: T;
  money: (minor: number) => string; day: (date: string) => string;
  edit: <K extends Kind>(kind: K, record?: Records[K], preset?: Values) => void;
  remove: (kind: Kind, id: string) => void;
  say: (message: string) => void;
}
export const BudgetContext = createContext<Budget | null>(null);
export const useBudget = () => useContext(BudgetContext)!;
