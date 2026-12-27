import { addDays, daysBetween } from './dates';
import { live, type CarService, type Data, type FillUp } from './model';

// The same answers as the iPhone app. Distances are in metres & fuel is in millilitres.
export interface FuelUse { metres: number; millilitres: number; cost: number }
export const per100 = (u: FuelUse) => (u.millilitres / u.metres) * 100;
export const costPerKm = (u: FuelUse) => (u.cost / u.metres) * 1000;

/** Fuel used between full tanks. Part fills in between are added in. */
export function fuelUse(list: FillUp[]): FuelUse | null {
  const total: FuelUse = { metres: 0, millilitres: 0, cost: 0 };
  let start: number | null = null, millilitres = 0, cost = 0;
  for (const f of live(list).sort((a, b) => a.odometerMetres - b.odometerMetres)) {
    if (f.missedOne) { start = null; millilitres = 0; cost = 0; }
    if (start !== null) { millilitres += f.millilitres; cost += f.totalMinor; }
    if (!f.isFull) continue;
    if (start !== null && f.odometerMetres > start && millilitres > 0) { total.metres += f.odometerMetres - start; total.millilitres += millilitres; total.cost += cost; }
    start = f.odometerMetres; millilitres = 0; cost = 0;
  }
  return total.metres > 0 ? total : null;
}

type Car = Pick<Data, 'fillUps' | 'carServices'>;
const readings = (d: Car, ignore?: string) => [
  ...live(d.fillUps).filter((f) => f.id !== ignore).map((f) => ({ date: f.localDate, at: f.odometerMetres })),
  ...live(d.carServices).filter((s) => s.id !== ignore && s.lastOdometerMetres).map((s) => ({ date: s.lastDate, at: s.lastOdometerMetres! })),
].sort((a, b) => a.date.localeCompare(b.date) || a.at - b.at);
export const odometer = (d: Car) => readings(d).reduce<number | null>((max, r) => Math.max(max ?? 0, r.at), null);
/** Needs a week of readings, so one long drive doesn't throw it off. */
export function metresPerDay(d: Car): number | null {
  const all = readings(d), first = all[0], last = all.at(-1);
  if (!first || !last) return null;
  const days = daysBetween(first.date, last.date);
  return days >= 7 && last.at > first.at ? (last.at - first.at) / days : null;
}
export function drivenIn(d: Car, year: string): number {
  const all = readings(d).filter((r) => r.date.startsWith(year)).map((r) => r.at);
  return all.length ? Math.max(...all) - Math.min(...all) : 0;
}
/** Catches typos: a reading can't be lower than an earlier one or higher than a later one. */
export const readingFits = (at: number, date: string, d: Car, ignore?: string) =>
  readings(d, ignore).every((r) => r.date === date || (r.date < date ? r.at <= at : r.at >= at));

function addMonths(date: string, months: number): string {
  const [y, m, d] = date.split('-').map(Number);
  const last = new Date(Date.UTC(y, m - 1 + months + 1, 0)).getUTCDate();
  return new Date(Date.UTC(y, m - 1 + months, Math.min(d, last))).toISOString().slice(0, 10);
}
export type Status = 'overdue' | 'soon' | 'fine';
/** Whichever comes first: the months or the distance. */
export function serviceDue(s: CarService, d: Car, today: string): { status: Status; date: string | null; metresLeft: number | null } {
  const dates = s.everyMonths ? [addMonths(s.lastDate, s.everyMonths)] : [];
  const now = odometer(d);
  let left: number | null = null;
  if (s.everyMetres && s.lastOdometerMetres && now !== null) {
    left = s.lastOdometerMetres + s.everyMetres - now;
    const pace = metresPerDay(d);
    if (left <= 0) dates.push(today); else if (pace) dates.push(addDays(today, Math.floor(Math.min(left / pace, 3650))));
  }
  const date = dates.sort()[0] ?? null;
  const days = date ? daysBetween(today, date) : null;
  const status = (left ?? 1) <= 0 || (days ?? 1) < 0 ? 'overdue' : (left ?? Infinity) <= 500_000 || (days ?? Infinity) <= 14 ? 'soon' : 'fine';
  return { status, date, metresLeft: left };
}
/** What to put aside each month so the next services are already paid for. */
export function monthlySetAside(d: Car): number {
  const perMonth = (metresPerDay(d) ?? 0) * 365.25 / 12;
  return Math.round(live(d.carServices).reduce((sum, s) => {
    const months = Math.min(s.everyMonths ?? Infinity, s.everyMetres && perMonth ? s.everyMetres / perMonth : Infinity);
    return Number.isFinite(months) ? sum + s.costMinor / months : sum;
  }, 0));
}
export const IDEAS: [string, number | null, number | null][] = [
  ['Oil change', 6, 8_000_000], ['Tire rotation', 6, 10_000_000], ['Swap winter & summer tires', 6, null], ['Brake check', 12, 20_000_000],
  ['Cabin & air filters', 12, 20_000_000], ['Battery check', 12, null], ['Insurance renewal', 12, null],
];
