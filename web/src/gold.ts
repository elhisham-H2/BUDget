/** Today's market price from the same free list as the iPhone app. Nothing about the person is sent. */
export interface GoldPrices { date: string; ounce: Record<string, number> }
const OUNCE = 31.1034768, KEY = 'budget.gold.v1';
export const KARATS = [24, 22, 21, 18, 14, 10];
export const gram = (p: GoldPrices | null, code: string) => (p?.ounce[code] ? p.ounce[code] / OUNCE : null);

async function load(version: string): Promise<GoldPrices | null> {
  try {
    const r = await fetch(`https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@${version}/v1/currencies/xau.min.json`);
    if (!r.ok) return null;
    const { date, xau } = await r.json() as { date: string; xau: Record<string, number> };
    return xau.usd > 0 ? { date, ounce: Object.fromEntries(Object.entries(xau).filter(([k, v]) => k.length === 3 && v > 0).map(([k, v]) => [k.toUpperCase(), v])) } : null;
  } catch { return null; }
}
export type GoldHistory = [GoldPrices | null, GoldPrices | null, GoldPrices | null];
export const savedGold = (): GoldHistory => { try { return JSON.parse(localStorage.getItem(KEY)!) ?? [null, null, null]; } catch { return [null, null, null]; } };
export async function goldPrices(today: string, daysAgo: (n: number) => string): Promise<GoldHistory> {
  const old = savedGold();
  if (old[0] && old[0].date >= today) return old;
  const next = await Promise.all([load('latest'), load(daysAgo(30)), load(daysAgo(365))]);
  const all = next.map((p, i) => p ?? old[i]) as GoldHistory;
  try { localStorage.setItem(KEY, JSON.stringify(all)); } catch { /* Only a convenience. */ }
  return all;
}
