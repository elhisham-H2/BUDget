// Reference calculations for shared/SPEC.md section 5. No dependencies.

const pad = (n) => String(n).padStart(2, '0');
const iso = (y, m, d) => `${y}-${pad(m)}-${pad(d)}`;
const parse = (s) => s.split('-').map(Number);
const monthLength = (y, m) => new Date(Date.UTC(y, m, 0)).getUTCDate();
const addMonth = (y, m, n) => {
  const i = y * 12 + (m - 1) + n;
  return [Math.floor(i / 12), (i % 12) + 1];
};
const dayNumber = (s) => {
  const [y, m, d] = parse(s);
  return Date.UTC(y, m - 1, d) / 86_400_000;
};
const sum = (list, f) => list.reduce((t, x) => t + f(x), 0);
const live = (list) => (list ?? []).filter((x) => x.deletedAt == null);

/** Divides integers and rounds halves up. BigInt avoids losing precision. */
export function divRound(a, b) {
  const n = 2n * BigInt(a) + BigInt(b);
  const d = 2n * BigInt(b);
  const q = n / d;
  return Number(n < 0n && n % d !== 0n ? q - 1n : q);
}

/** Today's date in a time zone, as YYYY-MM-DD. */
export function localDate(instant, timeZone) {
  const p = Object.fromEntries(
    new Intl.DateTimeFormat('en-CA', { timeZone, year: 'numeric', month: '2-digit', day: '2-digit' })
      .formatToParts(instant).map((x) => [x.type, x.value]));
  return `${p.year}-${p.month}-${p.day}`;
}

/** `end` is exclusive: it is the first day of the next cycle. */
export function cycleFor(today, startDay) {
  const [y, m, d] = parse(today);
  const [sy, sm] = d >= startDay ? [y, m] : addMonth(y, m, -1);
  const [ey, em] = addMonth(sy, sm, 1);
  const start = iso(sy, sm, startDay);
  const end = iso(ey, em, startDay);
  return { start, end, daysLeft: dayNumber(end) - dayNumber(today) };
}

export function dueDate(cycle, dueDay) {
  const [y, m] = parse(cycle.start);
  const first = iso(y, m, Math.min(dueDay, monthLength(y, m)));
  if (first >= cycle.start) return first;
  const [ny, nm] = addMonth(y, m, 1);
  return iso(ny, nm, Math.min(dueDay, monthLength(ny, nm)));
}

export function cardBalance(card, transactions) {
  const anchor = Date.parse(card.anchorAt);
  const moneyIn = (t) => {
    if (t.type === 'transfer') {
      return (t.toCardId === card.id ? t.amountMinor : 0) - (t.cardId === card.id ? t.amountMinor : 0);
    }
    if (t.cardId !== card.id) return 0;
    return t.type === 'income' ? t.amountMinor : -t.amountMinor;
  };
  const change = sum(live(transactions).filter((t) => Date.parse(t.occurredAt) > anchor), moneyIn);
  return card.anchorBalanceMinor + (card.isCredit ? -change : change);
}

export function summarize(data, today) {
  const cycle = cycleFor(today, data.profile.cycleStartDay);
  const categories = live(data.categories);
  const cards = live(data.cards);
  const transactions = live(data.transactions);
  const inCycle = transactions.filter((t) => t.localDate >= cycle.start && t.localDate < cycle.end);
  const expenses = inCycle.filter((t) => t.type === 'expense');

  const income = sum(inCycle.filter((t) => t.type === 'income'), (t) => t.amountMinor);
  const expense = sum(expenses, (t) => t.amountMinor);
  const net = income - expense;
  const budget = sum(categories, (c) => c.limitMinor);
  const remaining = budget - expense;

  const known = new Set(categories.map((c) => c.id));
  const cardById = new Map(cards.map((c) => [c.id, c]));
  const balances = Object.fromEntries(cards.map((c) => [c.id, cardBalance(c, transactions)]));

  const cash = sum(cards.filter((c) => !c.isCredit), (c) => balances[c.id]);
  const creditOwed = sum(cards.filter((c) => c.isCredit), (c) => balances[c.id]);
  const savings = sum(live(data.savingsGoals), (g) => g.currentMinor);
  const debt = sum(live(data.debts), (d) => d.balanceMinor);
  const assets = savings + cash + data.profile.manualAssetsMinor;
  const liabilities = debt + creditOwed;

  return {
    cycle, income, expense, net, budget, remaining,
    safeToSpendToday: Math.floor(Math.max(0, remaining) / cycle.daysLeft),
    savingsRateBps: income > 0 && net > 0 ? divRound(BigInt(net) * 10000n, income) : 0,
    cashback: sum(expenses, (t) =>
      divRound(BigInt(t.amountMinor) * BigInt(cardById.get(t.cardId)?.cashbackBps ?? 0), 10000)),
    spentByCategory: Object.fromEntries(categories.map((c) =>
      [c.id, sum(expenses.filter((t) => t.categoryId === c.id), (t) => t.amountMinor)])),
    uncategorized: sum(expenses.filter((t) => !known.has(t.categoryId)), (t) => t.amountMinor),
    unpaidBills: sum(live(data.bills).filter((b) => b.lastPaidCycle !== cycle.start),
      (b) => b.amountMinor - b.reimbursementMinor),
    billDueDates: Object.fromEntries(live(data.bills).map((b) => [b.id, dueDate(cycle, b.dueDay)])),
    cardBalances: balances,
    assets, liabilities, netWorth: assets - liabilities,
  };
}
