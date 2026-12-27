// Types and form fields for shared/SPEC.md section 4.
import { TAX_KINDS, taxGroup } from './taxKinds';

export interface Meta { id: string; schemaVersion: number; createdAt: string; updatedAt: string; deletedAt: string | null }
export interface Profile {
  schemaVersion: number; displayName: string; currency: string; currencyExponent: number; cycleStartDay: number;
  timeZone: string; language: 'en' | 'ar'; manualAssetsMinor: number; createdAt: string; updatedAt: string;
}
export interface Category extends Meta { name: string; limitMinor: number; color: string; icon: string; isEssential: boolean }
export interface Transaction extends Meta {
  title: string; amountMinor: number; type: 'expense' | 'income' | 'transfer'; localDate: string; occurredAt: string;
  categoryId: string | null; cardId: string | null; toCardId: string | null; paymentMethod: string; source: string;
  importRef: string | null; notes: string | null;
}
export interface Bill extends Meta { name: string; amountMinor: number; reimbursementMinor: number; dueDay: number; group: string; lastPaidCycle: string | null }
export interface IncomeSource extends Meta { name: string; amountMinor: number; notes: string | null }
export interface Debt extends Meta { name: string; balanceMinor: number; paymentMinor: number; aprBps: number; lastPaidCycle: string | null }
export interface SavingsGoal extends Meta { name: string; targetMinor: number; currentMinor: number; color: string; icon: string; deadline: string | null; notes: string | null }
export interface Card extends Meta {
  nickname: string; issuer: string; network: string; last4: string | null; isCredit: boolean; anchorBalanceMinor: number;
  anchorAt: string; limitMinor: number; aprBps: number; cashbackBps: number; dueDay: number | null;
}
export interface Job extends Meta { name: string; isSelfEmployed: boolean; hourlyRateMinor: number }
export interface PayEntry extends Meta { jobId: string; localDate: string; minutes: number; earnedMinor: number; takenOffMinor: number; metres: number; notes: string | null }
export interface TaxCost extends Meta { kind: string; localDate: string; amountMinor: number; workBps: number; paidBackMinor: number; isOfficial: boolean; notes: string | null }
export interface FreeTrial extends Meta { name: string; endsOn: string; priceMinor: number }
export interface Receipt extends Meta { store: string; item: string | null; localDate: string; amountMinor: number; returnBy: string | null; warrantyUntil: string | null; taxKind: string | null }
export interface FillUp extends Meta { localDate: string; millilitres: number; totalMinor: number; odometerMetres: number; isFull: boolean; missedOne: boolean }
export interface CarService extends Meta { name: string; lastDate: string; lastOdometerMetres: number | null; everyMonths: number | null; everyMetres: number | null; costMinor: number }
/** The spot is rounded to hundredths of a degree, about 1 km. */
export interface Hangout extends Meta { title: string; emoji: string; localDate: string; localTime: string; place: string | null; latE2: number | null; lonE2: number | null; budgetMinor: number; notes: string | null }
export interface Records {
  categories: Category; transactions: Transaction; bills: Bill; incomeSources: IncomeSource; debts: Debt; savingsGoals: SavingsGoal; cards: Card;
  jobs: Job; payEntries: PayEntry; taxCosts: TaxCost; freeTrials: FreeTrial; receipts: Receipt; fillUps: FillUp; carServices: CarService; hangouts: Hangout;
}
export type Kind = keyof Records;
export type Data = { [K in Kind]: Records[K][] };
export type Values = Record<string, unknown>;
export const KINDS: Kind[] = ['categories', 'transactions', 'bills', 'incomeSources', 'debts', 'savingsGoals', 'cards', 'jobs', 'payEntries', 'taxCosts', 'freeTrials', 'receipts', 'fillUps', 'carServices', 'hangouts'];
export const TIMESTAMPS = ['createdAt', 'updatedAt', 'deletedAt', 'occurredAt', 'anchorAt'];
export const emptyData = (): Data => Object.fromEntries(KINDS.map((k) => [k, []])) as unknown as Data;
export const CURRENCIES: Record<string, number> = { CAD: 2, USD: 2, OMR: 3, EUR: 2, GBP: 2, AED: 2, SAR: 2, KWD: 3, BHD: 3, JPY: 0 };

export type FieldKind = 'text' | 'long' | 'money' | 'percent' | 'day' | 'date' | 'select' | 'bool' | 'category' | 'card' | 'color' | 'last4' | 'hours' | 'km' | 'litres' | 'job' | 'time' | 'emoji' | 'place' | 'hidden';
export interface Field {
  key: string; kind: FieldKind; label: string; initial: unknown; required?: boolean; min?: number; max?: number;
  options?: string[]; show?: (v: Values) => boolean; hint?: string;
}
const name: Field = { key: 'name', kind: 'text', label: 'name', initial: '', required: true, max: 80 };
const color: Field = { key: 'color', kind: 'color', label: 'color', initial: '7C3AED' };
const notes: Field = { key: 'notes', kind: 'long', label: 'notes', initial: null, max: 1000 };
const notTransfer = (v: Values) => v.type !== 'transfer';

const date: Field = { key: 'localDate', kind: 'date', label: 'date', initial: '', required: true };
const amount: Field = { key: 'amountMinor', kind: 'money', label: 'amount', initial: null, required: true, min: 0 };

export const FIELDS: Record<Kind, Field[]> = {
  transactions: [
    { key: 'type', kind: 'select', label: 'type', initial: 'expense', options: ['expense', 'income', 'transfer'] },
    { key: 'amountMinor', kind: 'money', label: 'amount', initial: null, required: true, min: 1 },
    { key: 'title', kind: 'text', label: 'title', initial: '', required: true, max: 120 },
    { key: 'localDate', kind: 'date', label: 'date', initial: '', required: true },
    { key: 'categoryId', kind: 'category', label: 'category', initial: null, show: notTransfer },
    { key: 'cardId', kind: 'card', label: 'card', initial: null },
    { key: 'toCardId', kind: 'card', label: 'toCard', initial: null, show: (v) => v.type === 'transfer' },
    { key: 'paymentMethod', kind: 'select', label: 'paymentMethod', initial: 'card', show: notTransfer, options: ['card', 'debit', 'cash', 'eTransfer', 'applePay', 'googlePay'] },
    notes,
  ],
  categories: [
    name, { key: 'limitMinor', kind: 'money', label: 'limit', initial: 0, required: true, min: 0 }, color,
    { key: 'isEssential', kind: 'bool', label: 'essential', initial: false },
  ],
  bills: [
    name, { key: 'amountMinor', kind: 'money', label: 'amount', initial: null, required: true, min: 0 },
    { key: 'reimbursementMinor', kind: 'money', label: 'reimbursement', initial: 0, required: true, min: 0 },
    { key: 'dueDay', kind: 'day', label: 'dueDay', initial: 1, required: true, min: 1, max: 31 },
    { key: 'group', kind: 'select', label: 'group', initial: 'other', options: ['shelter', 'utility', 'subscription', 'other'] },
  ],
  incomeSources: [name, { key: 'amountMinor', kind: 'money', label: 'amount', initial: null, required: true, min: 0 }, notes],
  debts: [
    name, { key: 'balanceMinor', kind: 'money', label: 'balanceOwed', initial: null, required: true, min: 0 },
    { key: 'paymentMinor', kind: 'money', label: 'payment', initial: 0, required: true, min: 0 },
    { key: 'aprBps', kind: 'percent', label: 'apr', initial: 0, required: true, min: 0, max: 100000 },
  ],
  savingsGoals: [
    name, { key: 'targetMinor', kind: 'money', label: 'target', initial: null, required: true, min: 0 },
    { key: 'currentMinor', kind: 'money', label: 'saved', initial: 0, required: true, min: 0 },
    { key: 'deadline', kind: 'date', label: 'deadline', initial: null }, color, notes,
  ],
  cards: [
    { key: 'nickname', kind: 'text', label: 'nickname', initial: '', required: true, max: 80 },
    { key: 'issuer', kind: 'text', label: 'issuer', initial: '', required: true, max: 80 },
    { key: 'isCredit', kind: 'bool', label: 'isCredit', initial: false },
    { key: 'network', kind: 'select', label: 'network', initial: 'visa', options: ['visa', 'mastercard', 'amex', 'interac', 'cash', 'other'] },
    { key: 'last4', kind: 'last4', label: 'last4', initial: null, hint: 'last4Hint' },
    { key: 'anchorBalanceMinor', kind: 'money', label: 'balanceNow', initial: 0, required: true, min: -9e12, hint: 'balanceHint' },
    { key: 'limitMinor', kind: 'money', label: 'creditLimit', initial: 0, required: true, min: 0, show: (v) => v.isCredit === true },
    { key: 'aprBps', kind: 'percent', label: 'apr', initial: 0, required: true, min: 0, max: 100000, show: (v) => v.isCredit === true },
    { key: 'dueDay', kind: 'day', label: 'dueDay', initial: null, min: 1, max: 31, show: (v) => v.isCredit === true },
    { key: 'cashbackBps', kind: 'percent', label: 'cashback', initial: 0, required: true, min: 0, max: 10000 },
  ],
  jobs: [
    name, { key: 'isSelfEmployed', kind: 'bool', label: 'isSelfEmployed', initial: false },
    { key: 'hourlyRateMinor', kind: 'money', label: 'hourlyRate', initial: 0, required: true, min: 0 },
  ],
  payEntries: [
    { key: 'jobId', kind: 'job', label: 'job', initial: '', required: true }, date,
    { key: 'earnedMinor', kind: 'money', label: 'earned', initial: null, required: true, min: 0, hint: 'earnedHint' },
    { key: 'takenOffMinor', kind: 'money', label: 'takenOff', initial: 0, required: true, min: 0 },
    { key: 'minutes', kind: 'hours', label: 'hours', initial: 0, required: true, min: 0, max: 60000 },
    { key: 'metres', kind: 'km', label: 'workKm', initial: 0, required: true, min: 0, max: 100000000 }, notes,
  ],
  taxCosts: [
    { key: 'kind', kind: 'select', label: 'type', initial: 'gas', options: TAX_KINDS }, amount, date,
    { key: 'workBps', kind: 'percent', label: 'workShare', initial: 10000, required: true, min: 0, max: 10000, show: (v) => taxGroup(v.kind) === 'work' },
    { key: 'paidBackMinor', kind: 'money', label: 'paidBack', initial: 0, required: true, min: 0, show: (v) => taxGroup(v.kind) === 'health' },
    { key: 'isOfficial', kind: 'bool', label: 'isOfficial', initial: false, show: (v) => v.kind === 'donation' }, notes,
  ],
  freeTrials: [
    name, { key: 'endsOn', kind: 'date', label: 'endsOn', initial: '', required: true },
    { key: 'priceMinor', kind: 'money', label: 'priceAfter', initial: 0, required: true, min: 0 },
  ],
  receipts: [
    { key: 'store', kind: 'text', label: 'store', initial: '', required: true, max: 80 },
    { key: 'item', kind: 'text', label: 'item', initial: null, max: 200 }, amount, date,
    { key: 'returnBy', kind: 'date', label: 'returnBy', initial: null }, { key: 'warrantyUntil', kind: 'date', label: 'warrantyUntil', initial: null },
    { key: 'taxKind', kind: 'select', label: 'countForTaxes', initial: null, options: ['', ...TAX_KINDS] },
  ],
  fillUps: [
    { key: 'totalMinor', kind: 'money', label: 'totalPaid', initial: null, required: true, min: 1 },
    { key: 'millilitres', kind: 'litres', label: 'litres', initial: null, required: true, min: 1, max: 1_000_000 },
    { key: 'odometerMetres', kind: 'km', label: 'dashboardKm', initial: null, required: true, min: 1, max: 5e9 }, date,
    { key: 'isFull', kind: 'bool', label: 'isFull', initial: true }, { key: 'missedOne', kind: 'bool', label: 'missedOne', initial: false },
  ],
  carServices: [
    name, { key: 'everyMonths', kind: 'day', label: 'everyMonths', initial: null, min: 1, max: 120 },
    { key: 'everyMetres', kind: 'km', label: 'everyKm', initial: null, min: 1, max: 1e9 },
    { key: 'costMinor', kind: 'money', label: 'aboutCost', initial: 0, required: true, min: 0 },
    { key: 'lastDate', kind: 'date', label: 'lastDone', initial: '', required: true },
    { key: 'lastOdometerMetres', kind: 'km', label: 'kmThen', initial: null, min: 1, max: 5e9, hint: 'kmThenHint' },
  ],
  hangouts: [
    { key: 'title', kind: 'text', label: 'whatsThePlan', initial: '', required: true, max: 120 },
    { key: 'emoji', kind: 'emoji', label: 'pictureLabel', initial: '🎉' }, date,
    { key: 'localTime', kind: 'time', label: 'time', initial: '19:00', required: true },
    { key: 'place', kind: 'place', label: 'where', initial: null, max: 120 },
    { key: 'latE2', kind: 'hidden', label: 'where', initial: null }, { key: 'lonE2', kind: 'hidden', label: 'where', initial: null },
    { key: 'budgetMinor', kind: 'money', label: 'yourBudget', initial: 0, required: true, min: 0, hint: 'budgetPrivate' }, notes,
  ],
};
/** Fields the form doesn't show but the spec requires. */
export const HIDDEN: Partial<Record<Kind, Values>> = {
  transactions: { source: 'manual', importRef: null }, categories: { icon: 'tag' }, savingsGoals: { icon: 'star' },
  bills: { lastPaidCycle: null }, debts: { lastPaidCycle: null },
};
export const live = <T extends { deletedAt: string | null }>(list: T[]) => list.filter((x) => x.deletedAt === null);
