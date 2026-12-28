import type { Kind } from './model';
import type { Bill, Category, Data, Debt } from './model';
import { live } from './model';
import { importId } from './csv';
import type { Store } from './store/types';

/** One ID for a bill or debt in a cycle, the same in every version of the app, so two devices can't add its purchase twice. */
export const paidId = (id: string, cycleStart: string) => importId('paid', `${id}:${cycleStart}`);

const WORDS: Record<string, string[]> = {
  shelter: ['shelter', 'housing', 'السكن'], utility: ['utilit', 'bills', 'housing', 'الفواتير'],
  subscription: ['subscription', 'bills', 'الفواتير'], debt: ['debt', 'الديون'], other: ['bills', 'الفواتير'],
};
export function paidCategory(group: string, categories: Category[]): string | null {
  for (const word of WORDS[group] ?? WORDS.other) {
    const match = live(categories).find((c) => c.name.toLowerCase().includes(word));
    if (match) return match.id;
  }
  return null;
}

/** Paying adds a purchase & lowers a debt. Undoing it takes the purchase away & puts the debt back. */
export async function togglePaid(store: Pick<Store, 'create' | 'update' | 'setDeleted'>, data: Data, kind: Extract<Kind, 'bills' | 'debts'>, record: Bill | Debt, cycleStart: string, localDate: string, occurredAt: string) {
  const paid = record.lastPaidCycle === cycleStart, debt = kind === 'debts' ? record as Debt : null;
  const id = await paidId(record.id, cycleStart), old = data.transactions.find((x) => x.id === id), logged = old && old.deletedAt === null ? old : null;
  const mark = (balanceMinor?: number) => store.update(kind, record.id, { lastPaidCycle: paid ? null : cycleStart, ...(debt && balanceMinor !== undefined && { balanceMinor }) });
  if (paid) {
    mark(debt && logged ? debt.balanceMinor + logged.amountMinor : undefined);
    if (logged) store.setDeleted('transactions', id, true);
    return;
  }
  const amountMinor = debt ? Math.min(debt.paymentMinor, debt.balanceMinor) : (record as Bill).amountMinor;
  if (logged || amountMinor <= 0) return mark();
  mark(debt ? debt.balanceMinor - amountMinor : undefined);
  const values = { title: record.name, amountMinor, type: 'expense', localDate, occurredAt, categoryId: paidCategory(debt ? 'debt' : (record as Bill).group, data.categories), cardId: null, toCardId: null, paymentMethod: debt ? 'eTransfer' : 'card', notes: null };
  if (old) { store.update('transactions', id, values); store.setDeleted('transactions', id, false); } else store.create('transactions', [{ id, values: { ...values, source: 'manual', importRef: null } }]);
}
