import { cycleFor, dueDate } from '../../shared/calc/calc.mjs';
import { live, type Bill, type Data, type Transaction } from './model';
import { taxGroup } from './taxKinds';

// The same answers as the iPhone app. Money is in minor units & dates are YYYY-MM-DD.
export const addDays = (date: string, days: number) => new Date(Date.parse(`${date}T00:00:00Z`) + days * 864e5).toISOString().slice(0, 10);
export const daysBetween = (from: string, to: string) => Math.round((Date.parse(`${to}T00:00:00Z`) - Date.parse(`${from}T00:00:00Z`)) / 864e5);

export type Verdict = 'yes' | 'tight' | 'no';
/** `categoryLeft` is null when no category was picked. */
export function afford(price: number, s: { remaining: number; safeToSpendToday: number; cycle: { daysLeft: number } }, categoryLeft: number | null): { verdict: Verdict; safeAfter: number } {
  const after = s.remaining - price;
  const fits = after >= 0 && (categoryLeft === null || categoryLeft >= price);
  return { verdict: !fits ? 'no' : price <= s.safeToSpendToday * 2.5 ? 'yes' : 'tight', safeAfter: Math.floor(Math.max(0, after) / s.cycle.daysLeft) };
}

export interface Recap { spent: number; before: number; earned: number; topCategory: string | null; topAmount: number; biggest: Transaction | null }
/** The last seven days, today included, next to the seven before them. */
export function recap(list: Transaction[], today: string): Recap {
  const start = addDays(today, -6), before = addDays(today, -13);
  const r: Recap = { spent: 0, before: 0, earned: 0, topCategory: null, topAmount: 0, biggest: null };
  const byCategory: Record<string, number> = {};
  for (const x of live(list)) {
    if (x.localDate > today || x.localDate < before) continue;
    if (x.type === 'income' && x.localDate >= start) r.earned += x.amountMinor;
    if (x.type !== 'expense') continue;
    if (x.localDate < start) { r.before += x.amountMinor; continue; }
    r.spent += x.amountMinor;
    if (x.categoryId) byCategory[x.categoryId] = (byCategory[x.categoryId] ?? 0) + x.amountMinor;
    if (x.amountMinor > (r.biggest?.amountMinor ?? 0)) r.biggest = x;
  }
  for (const [id, amount] of Object.entries(byCategory)) if (amount > r.topAmount) { r.topCategory = id; r.topAmount = amount; }
  return r;
}

/** Unpaid bills due from today up to the day before the next payday. */
export function billsBefore(bills: Bill[], today: string, payday: string, startDay: number): Bill[] {
  const now = cycleFor(today, startDay), next = cycleFor(addDays(now.end, 1), startDay);
  return live(bills).filter((b) => [now, next].some((cycle) => {
    const due = dueDate(cycle, b.dueDay);
    return due >= today && due < payday && b.lastPaidCycle !== cycle.start;
  }));
}
/** Bills come first, then savings from what's left. The rest is for spending. */
export function splitPay(pay: number, bills: number, savingsPercent: number) {
  const forBills = Math.min(pay, bills), left = pay - forBills;
  const savings = Math.round(left * Math.min(Math.max(savingsPercent, 0), 100) / 100);
  return { bills: forBills, savings, spending: left - savings, short: Math.max(0, bills - pay) };
}
export const perWeek = (target: number, saved: number, by: string, today: string) => Math.ceil(Math.max(0, target - saved) / Math.max(1, daysBetween(today, by) / 7));

export interface WorkYear {
  jobPay: number; takenOff: number; gigPay: number; gigMinutes: number; workMetres: number; carShare: number | null; carCosts: number; carClaim: number;
  workCosts: number; gigProfit: number; perHour: number | null; health: number; tuition: number; loanInterest: number; donations: number;
}
/** `totalMetres` is everything the car drove that year. Without it, no car costs are counted. */
export function workYear(data: Pick<Data, 'jobs' | 'payEntries' | 'taxCosts'>, year: string, totalMetres: number): WorkYear {
  const y: WorkYear = { jobPay: 0, takenOff: 0, gigPay: 0, gigMinutes: 0, workMetres: 0, carShare: null, carCosts: 0, carClaim: 0, workCosts: 0, gigProfit: 0, perHour: null, health: 0, tuition: 0, loanInterest: 0, donations: 0 };
  const gigs = new Set(data.jobs.filter((j) => j.isSelfEmployed).map((j) => j.id));
  for (const p of live(data.payEntries)) {
    if (!p.localDate.startsWith(year)) continue;
    if (gigs.has(p.jobId)) { y.gigPay += p.earnedMinor; y.gigMinutes += p.minutes; y.workMetres += p.metres; } else { y.jobPay += p.earnedMinor; y.takenOff += p.takenOffMinor; }
  }
  for (const c of live(data.taxCosts)) {
    if (!c.localDate.startsWith(year)) continue;
    const group = taxGroup(c.kind);
    if (group === 'car') y.carCosts += c.amountMinor;
    else if (group === 'work') y.workCosts += Math.round(c.amountMinor * c.workBps / 10000);
    else if (group === 'health') y.health += c.amountMinor - c.paidBackMinor;
    else if (c.kind === 'tuition') y.tuition += c.amountMinor;
    else if (c.kind === 'studentLoanInterest') y.loanInterest += c.amountMinor;
    else if (c.isOfficial) y.donations += c.amountMinor;
  }
  if (totalMetres > 0) y.carShare = Math.min(1, y.workMetres / totalMetres);
  y.carClaim = Math.round(y.carCosts * (y.carShare ?? 0));
  y.gigProfit = y.gigPay - y.carClaim - y.workCosts;
  if (y.gigMinutes > 0) y.perHour = Math.round(y.gigProfit * 60 / y.gigMinutes);
  return y;
}
