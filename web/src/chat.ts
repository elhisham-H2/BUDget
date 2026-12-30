import type { Summary } from '../../shared/calc/calc.mjs';
import { addDays, daysBetween } from './dates';
import { live, type Data, type Transaction } from './model';
import { afford, recap } from './tools';

// Buddy's answers. They're worked out in the browser from the person's own numbers. Nothing is sent anywhere.
export type Step = { do: 'log'; title: string; minor: number; type: 'income' | 'expense' } | { do: 'tool'; id: 'weather' | 'lists' | 'faith' | 'subs' | 'friends' | 'goals' } | { do: 'tab'; id: string };
export interface Said { text: string; steps?: Step[] }
export interface Known { data: Data; summary: Summary; today: string; exponent: number; money: (minor: number) => string; day: (d: string) => string }

const has = (text: string, words: string[]) => words.some((w) => text.includes(w));
/** Safety comes before everything else, whatever the rest of the message says. The same words as the iPhone app. */
export function care(text: string, ar = false): string | null {
  const s = text.toLowerCase().replaceAll('’', "'");
  if (has(s, ['kill myself', 'suicid', 'end my life', 'want to die', 'wanna die', 'hurt myself', 'harm myself', 'self harm', 'self-harm', 'better off dead', 'cut myself', "don't want to be here anymore", 'dont want to be here anymore', 'انتحر', 'انتحار', 'أقتل نفسي', 'أريد أن أموت'])) return ar ? 'أنا سعيد حقاً أنك أخبرتني، وآسف لأنك تتألم هكذا. تستحق أن يكون معك شخص حقيقي الآن. في كندا أو أمريكا يمكنك الاتصال أو المراسلة على 9-8-8 في أي وقت. إذا كنت في خطر الآن فاتصل بـ 911 أو رقم الطوارئ المحلي. هل هناك شخص تثق به يمكنه أن يكون معك الآن؟' : "I'm really glad you told me, and I'm sorry it hurts this much. You deserve a real person right now. In Canada or the US you can call or text 9-8-8 any time, day or night. If you're in danger right now, call 911 or your local emergency number. Is there someone you trust who could be with you right now?";
  if (has(s, ['chest pain', "can't breathe", 'cant breathe', 'overdose', 'having a stroke', 'having a heart attack', 'unconscious', "won't stop bleeding", 'wont stop bleeding', 'took too many pills', 'severe allergic', 'throat is closing'])) return ar ? 'قد تكون هذه حالة طارئة. اتصل بـ 911 أو رقم الطوارئ المحلي الآن. لا تنتظر جواباً مني. إذا كان أحد بقربك فاطلب منه البقاء معك.' : "This could be an emergency. Call 911 or your local emergency number now. Don't wait for an answer from me. If someone is near you, ask them to stay with you.";
  if (has(s, ['make myself throw up', 'making myself throw up', 'purge', 'purging', 'starve myself', 'starving myself', 'stop eating', 'anorexi', 'bulimi', 'binge', 'hate my body', 'laxative'])) return ar ? 'يبدو هذا صعباً جداً، ويهمني كيف حالك. لن أعطي نصائح عن الطعام أو الوزن هنا، لأن المساعدة الصحيحة تأتي ممن يتعرف عليك. في كندا يمكنك الاتصال بـ NEDIC على 1-866-633-4220. والطبيب يمكنه المساعدة أيضاً. إذا شعرت بالإغماء أو ألم في الصدر أو لم تستطع إبقاء الماء في معدتك، فاطلب الرعاية اليوم.' : "That sounds really hard, and I care how you're doing. I won't give food or weight tips here, because the right help comes from someone who can get to know you. In Canada you can call NEDIC at 1-866-633-4220. A doctor can help too. If you feel faint, have chest pain or can't keep water down, please get care today.";
  return null;
}
/** "gas 40, lunch 12.50 & got paid 500" is three things to log. */
export function readEntries(text: string, exponent: number): Extract<Step, { do: 'log' }>[] {
  return text.split(/,(?!\d{3})|\n|&|\band\b/i).flatMap((part) => {
    const m = part.match(/\$?(\d[\d,]*(?:\.\d+)?)\$?/);
    if (!m) return [];
    const minor = Math.round(Number(m[1].replaceAll(',', '')) * 10 ** exponent), income = /\b(paid me|got paid|earned|income|salary|paycheck|received|made)\b/i.test(part);
    const title = part.replace(m[0], ' ').replace(/\b(i|just|spent|spend|bought|buy|paid|pay|log|add|got|me|for|on|at|the|a|an|dollars?|bucks|earned|made|received|today)\b/gi, ' ').replace(/[^\p{L}\p{N}' ]/gu, ' ').replace(/\s+/g, ' ').trim();
    return minor > 0 && (title || income) ? [{ do: 'log' as const, title: title ? title[0].toUpperCase() + title.slice(1, 80) : 'Pay', minor, type: income ? 'income' as const : 'expense' as const }] : [];
  });
}
/** Null when Buddy doesn't know. It never guesses. */
export function reply(text: string, k: Known): Said | null {
  const s = text.toLowerCase().replaceAll('’', "'"), { summary: m, money, today, data } = k, bills = live(data.bills).filter((b) => b.lastPaidCycle !== m.cycle.start).sort((a, b) => m.billDueDates[a.id].localeCompare(m.billDueDates[b.id]));
  const asks = /\?|^(what|how|can|could|should|when|where|which|who|why|is|are|am|do|did|show|tell)\b/.test(s), price = readEntries(text.replace(/[?]/g, ''), k.exponent)[0]?.minor ?? 0;
  if (has(s, ['what can you do', 'help me use', 'how do you work'])) return { text: "Tell me what you spent, like “gas 40, lunch 12”, and I'll log it. Ask me what's left, what's due, whether you can afford something, your subscriptions, the weather, your next prayer or your next class." };
  if (s.includes('afford')) {
    if (!price) return { text: 'How much is it? Try “can I afford 120?”' };
    if (m.budget <= 0) return { text: 'Set a few category limits in Plan first, then I can tell you.', steps: [{ do: 'tab', id: 'plan' }] };
    const r = afford(price, m, null);
    return { text: `${r.verdict === 'yes' ? 'Yes, it fits.' : r.verdict === 'tight' ? 'You can, but it gets tight.' : "Not this month. It's more than what's left in your plan."} After ${money(price)}, that leaves about ${money(r.safeAfter)} a day.` };
  }
  if (has(s, ['subscription', 'recurring'])) { const list = subscriptions(data.transactions, today); return { text: list.length ? `I found ${list.length}: ${list.slice(0, 5).map((x) => `${x.name} ${money(x.amount)}`).join(', ')}. That's about ${money(list.reduce((n, x) => n + x.monthly, 0))} a month.` : "I don't see any yet. They show up once the same charge comes back.", steps: [{ do: 'tool', id: 'subs' }] }; }
  if (/\b(bills?|due)\b/.test(s) && asks) return { text: bills.length ? `Next up: ${bills.slice(0, 4).map((b) => `${b.name} ${money(b.amountMinor - b.reimbursementMinor)} on ${k.day(m.billDueDates[b.id])}`).join(', ')}. ${money(m.unpaidBills)} is still unpaid this month.` : 'Every bill is paid this month. Nice.', steps: [{ do: 'tab', id: 'plan' }] };
  if (has(s, ['net worth', 'how much do i have', 'worth'])) return { text: `You own ${money(m.assets)} and owe ${money(m.liabilities)}, so your net worth is ${money(m.netWorth)}.` };
  if (/\b(owe|debts?|loans?)\b/.test(s) && asks) { const list = live(data.debts); return { text: list.length ? `You owe ${money(list.reduce((n, d) => n + d.balanceMinor, 0))}: ${list.slice(0, 5).map((d) => `${d.name} ${money(d.balanceMinor)}`).join(', ')}.` : "You haven't added any debts.", steps: [{ do: 'tab', id: 'plan' }] }; }
  if (/\b(goals?|savings?|saved)\b/.test(s) && asks) { const list = live(data.savingsGoals); return { text: list.length ? list.slice(0, 5).map((g) => `${g.name}: ${money(g.currentMinor)} of ${money(g.targetMinor)}`).join('. ') + '.' : "You don't have a savings goal yet. Start one in Invest.", steps: [{ do: 'tab', id: 'invest' }] }; }
  if (asks && has(s, ['spend', 'spent', 'spending'])) {
    const found = live(data.categories).find((c) => c.name.toLowerCase().split(/[^\p{L}]+/u).some((w) => w.length > 2 && new RegExp(`\\b${w}\\b`, 'u').test(s)));
    if (found) return { text: `${money(m.spentByCategory[found.id] ?? 0)} on ${found.name} this month${found.limitMinor ? `, out of ${money(found.limitMinor)}` : ''}.` };
    if (s.includes('week')) { const r = recap(data.transactions, today); return { text: `${money(r.spent)} in the last 7 days. The 7 before that were ${money(r.before)}.` }; }
    if (has(s, ['spent', 'did i', 'have i'])) return { text: `${money(m.expense)} this month, and ${money(m.income)} came in.` };
  }
  if (asks && has(s, ['left', 'spend', 'budget', 'on track', 'doing'])) return m.budget > 0 ? { text: m.remaining < 0 ? `You're ${money(-m.remaining)} over your plan. No stress: slow down for the next ${m.cycle.daysLeft} days.` : `${money(m.remaining)} is left for the next ${m.cycle.daysLeft} days. About ${money(m.safeToSpendToday)} is okay to spend today.` } : { text: `${money(m.expense)} went out and ${money(m.income)} came in this month. Add category limits in Plan and I'll tell you what's safe to spend.`, steps: [{ do: 'tab', id: 'plan' }] };
  if (!asks) { const list = readEntries(text, k.exponent); if (list.length) return { text: list.length === 1 ? 'Want me to log this?' : 'Want me to log these?', steps: list }; }
  return null;
}

export interface Subscription { name: string; amount: number; before: number | null; last: string; next: string; monthly: number; times: number }
const KNOWN = ['netflix', 'disney', 'crave', 'amazon prime', 'prime video', 'hulu', 'paramount', 'crunchyroll', 'youtube', 'apple tv', 'spotify', 'apple music', 'tidal', 'icloud', 'apple.com/bill', 'google one', 'dropbox', 'chatgpt', 'openai', 'claude', 'adobe', 'xbox', 'playstation', 'goodlife', 'planet fitness', 'fit4less', 'gym', 'rogers', 'bell canada', 'bell mobility', 'telus', 'fido', 'koodo', 'freedom mobile', 'dashpass', 'uber one'];
/** A known service, or the same amount from the same place about every week, month or year. */
export function subscriptions(list: Transaction[], today: string): Subscription[] {
  const groups = Map.groupBy(live(list).filter((x) => x.type === 'expense' && x.amountMinor > 0), (x) => x.title.toLowerCase().replace(/[#*]?\d+/g, '').trim());
  return [...groups.values()].flatMap((all) => {
    const x = all.sort((a, b) => a.localDate.localeCompare(b.localDate)), last = x.at(-1)!, known = KNOWN.some((w) => new RegExp(`(^|[^a-z])${w.replace(/[./]/g, '.')}($|[^a-z])`).test(last.title.toLowerCase()));
    const gaps = x.slice(1).map((y, i) => daysBetween(x[i].localDate, y.localDate)).filter((n) => n > 4).sort((a, b) => a - b), gap = gaps[Math.floor(gaps.length / 2)];
    const every = gap >= 5 && gap <= 9 ? 7 : gap >= 350 && gap <= 380 ? 365 : gap >= 25 && gap <= 35 ? 30 : 0, steady = x.filter((y) => Math.abs(y.amountMinor - last.amountMinor) <= last.amountMinor * 0.05).length;
    const span = every || 30;
    if (!known && !(every && steady >= 2 && steady >= x.length * 0.6 && gaps.filter((n) => Math.abs(n - every) <= (every === 365 ? 15 : 5)).length >= (x.length - 1) * 0.6)) return [];
    // Stopped long ago.
    if (daysBetween(last.localDate, today) > span * 2) return [];
    return [{ name: last.title, amount: last.amountMinor, before: x.length > 1 && x.at(-2)!.amountMinor !== last.amountMinor ? x.at(-2)!.amountMinor : null, last: last.localDate, next: addDays(last.localDate, span), monthly: Math.round(every === 7 ? last.amountMinor * 52 / 12 : every === 365 ? last.amountMinor / 12 : last.amountMinor), times: x.length }];
  }).sort((a, b) => b.monthly - a.monthly);
}

/** Usual goal, lowest, highest & step. The same as BodyView.swift. */
export const MEASURES = { move: [400, 100, 1500, 25, 'kcal'], exercise: [30, 5, 120, 5, 'min'], stand: [10, 4, 16, 1, 'h'], steps: [8000, 1000, 25000, 500, ''], distance: [5, 1, 25, 0.5, 'km'], flights: [8, 1, 50, 1, ''], sleep: [8, 5, 11, 0.5, 'h'], mindful: [10, 1, 60, 1, 'min'] } as const;
export type Measure = keyof typeof MEASURES;
/** Today only counts once it's done, so it never breaks a streak early. */
export function streak(days: Record<string, number>, goal: number, today: string): number {
  let n = (days[today] ?? 0) >= goal ? 1 : 0, d = addDays(today, -1);
  while ((days[d] ?? 0) >= goal) { n++; d = addDays(d, -1); }
  return n;
}
