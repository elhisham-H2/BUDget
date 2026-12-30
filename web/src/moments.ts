import type { Bill } from './model';

export type Place = 'money' | 'slow' | 'bill' | 'night' | 'plan' | 'receipt' | 'wallet' | 'grow';
export interface Moment { id: string; place: Place; bill?: Bill; days?: number }

/** What Buddy says first. The most urgent thing comes first, & money is always there. The same order as Moments.swift. */
export function moments(hour: number, today: string, bills: Bill[], dueDates: Record<string, string>, cycleStart: string, isOver: boolean): Moment[] {
  const list: Moment[] = [];
  if (hour >= 22 || hour < 4) list.push({ id: 'night', place: 'night' });
  const days = (id: string) => Math.round((Date.parse(dueDates[id]) - Date.parse(today)) / 86_400_000);
  for (const bill of bills.filter((b) => b.lastPaidCycle !== cycleStart && days(b.id) >= 0 && days(b.id) <= 3).sort((a, b) => days(a.id) - days(b.id)).slice(0, 2)) {
    list.push({ id: `bill-${bill.id}`, place: 'bill', bill, days: days(bill.id) });
  }
  list.push({ id: 'money', place: 'money' });
  if (isOver) list.push({ id: 'slow', place: 'slow' });
  return list;
}

/** The running total for each day from the start of the budget to today. */
export function soFar(items: { type: string; localDate: string; amountMinor: number }[], days: string[], today: string): number[] {
  let total = 0;
  return days.filter((d) => d <= today).map((d) => total += items.reduce((n, x) => n + (x.type === 'expense' && x.localDate === d ? x.amountMinor : 0), 0));
}
