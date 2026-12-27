export interface Cycle { start: string; end: string; daysLeft: number }
export interface CalcTransaction {
  id: string; type: string; amountMinor: number; localDate: string; occurredAt: string;
  categoryId: string | null; cardId: string | null; toCardId: string | null; deletedAt: string | null;
}
export interface CalcData {
  profile: { cycleStartDay: number; manualAssetsMinor: number };
  categories: { id: string; limitMinor: number; deletedAt: string | null }[];
  transactions: CalcTransaction[];
  bills: { id: string; amountMinor: number; reimbursementMinor: number; dueDay: number; lastPaidCycle: string | null; deletedAt: string | null }[];
  debts: { id: string; balanceMinor: number; deletedAt: string | null }[];
  savingsGoals: { id: string; currentMinor: number; deletedAt: string | null }[];
  cards: { id: string; isCredit: boolean; anchorBalanceMinor: number; anchorAt: string; cashbackBps: number; deletedAt: string | null }[];
}
export interface Summary {
  cycle: Cycle; income: number; expense: number; net: number; budget: number; remaining: number;
  safeToSpendToday: number; savingsRateBps: number; cashback: number;
  spentByCategory: Record<string, number>; uncategorized: number; unpaidBills: number;
  billDueDates: Record<string, string>; cardBalances: Record<string, number>;
  assets: number; liabilities: number; netWorth: number;
}
export function divRound(a: number | bigint, b: number | bigint): number;
export function localDate(instant: Date, timeZone: string): string;
export function cycleFor(today: string, startDay: number): Cycle;
export function dueDate(cycle: Cycle, dueDay: number): string;
export function cardBalance(card: CalcData['cards'][number], transactions: CalcTransaction[]): number;
export function summarize(data: CalcData, today: string): Summary;
