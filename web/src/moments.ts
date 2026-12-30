import type { Bill } from './model';

export type Place = 'money' | 'slow' | 'bill' | 'night' | 'plan' | 'receipt' | 'wallet' | 'grow' | 'prayer' | 'car';
export interface Moment { id: string; place: Place; bill?: Bill; days?: number; name?: string }

/** What Buddy says first. The most urgent thing comes first, & money is always there. The same order as Moments.swift. */
export function moments(hour: number, today: string, bills: Bill[], dueDates: Record<string, string>, cycleStart: string, isOver: boolean, prayer?: { name: string; minutes: number } | null, service?: string): Moment[] {
  const list: Moment[] = [];
  if (prayer) list.push({ id: 'prayer', place: 'prayer', name: prayer.name, days: prayer.minutes });
  if (hour >= 22 || hour < 4) list.push({ id: 'night', place: 'night' });
  const days = (id: string) => Math.round((Date.parse(dueDates[id]) - Date.parse(today)) / 86_400_000);
  for (const bill of bills.filter((b) => b.lastPaidCycle !== cycleStart && days(b.id) >= 0 && days(b.id) <= 3).sort((a, b) => days(a.id) - days(b.id)).slice(0, 2)) {
    list.push({ id: `bill-${bill.id}`, place: 'bill', bill, days: days(bill.id) });
  }
  list.push({ id: 'money', place: 'money' });
  if (isOver) list.push({ id: 'slow', place: 'slow' });
  if (service) list.push({ id: 'car', place: 'car', name: service });
  return list;
}

/** The next prayer, once it's 45 minutes away or less. */
export function prayerSoon(names: readonly string[], times: number[] | null, now: number): { name: string; minutes: number } | null {
  const i = times?.findIndex((at) => at >= now) ?? -1, minutes = i < 0 ? 99 : Math.round((times![i] - now) / 60_000);
  return minutes <= 45 ? { name: names[i], minutes } : null;
}

/** The running total for each day from the start of the budget to today. */
export function soFar(items: { type: string; localDate: string; amountMinor: number }[], days: string[], today: string): number[] {
  let total = 0;
  return days.filter((d) => d <= today).map((d) => total += items.reduce((n, x) => n + (x.type === 'expense' && x.localDate === d ? x.amountMinor : 0), 0));
}
