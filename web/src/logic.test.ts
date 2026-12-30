import { decodeChapter, forFaith, recitation } from './books';
import { moments, prayerSoon, soFar } from './moments';
import { christian, islamic, jewish, prayerTimes, qibla, shabbat, zakat } from './faith';
import { lockedBackup, open, restore } from './backup';
import { visited } from './views/Places';
import { ACCENTS, palette } from './theme';
import { describe, expect, it, test } from 'vitest';
import { summarize, type CalcData } from '../../shared/calc/calc.mjs';
import cases from '../../shared/test-cases.json';
import { guessMapping, identify, importId, parseCsv, parseDate, readRows } from './csv';
import { paidCategory, paidId, togglePaid } from './paid';
import { allWords } from './i18n';
import { emptyData, FIELDS } from './model';
import { advice, decode, invite, startsAt, weatherAt } from './hangout';
import type { Bill, Data, Profile, Transaction } from './model';
import { moneyInput, parseMoney } from './money';
import { fuelUse, monthlySetAside, per100, readingFits, serviceDue } from './car';
import { afford, billsBefore, perWeek, recap, splitPay, workYear } from './tools';
import { growth } from './buddy';
import { care, readEntries, reply, streak, subscriptions } from './chat';
import { feelsLike, moon } from './hangout';
import { cleanHandle, courseMark, fill, needed, nextClass, NO_LISTS, readClasses, readItem, type ToDo } from './life';

for (const c of cases.cases) test(`shared case: ${c.name}`, () => expect(summarize(c.data as unknown as CalcData, c.today)).toEqual(c.expected));

describe('money', () => {
  it.each([['12.50', 2, 1250], ['$1,234.50', 2, 123450], ['CA$1,234.50', 2, 123450], ['-5', 2, -500], ['-$5.10', 2, -510], ['(12.00)', 2, -1200], ['.5', 2, 50], ['18.450', 3, 18450], ['OMR 5.2', 3, 5200], ['100', 0, 100], ['12.500', 2, 1250], ['١٢٫٥', 2, 1250], ['0', 2, 0]])('%s', (s, e, n) => expect(parseMoney(s, e)).toBe(n));
  it.each(['', 'abc', '1.2.3', '12.345', '1,23', '12,50', '--5', '99999999999999'])('rejects "%s"', (s) => expect(parseMoney(s, 2)).toBeNull());
  it('round-trips', () => { for (const n of [0, 5, -5, 99, 123456, -100]) for (const e of [0, 2, 3]) expect(parseMoney(moneyInput(n, e), e)).toBe(n); });
});
describe('csv', () => {
  const load = (s: string) => { const r = parseCsv(s), m = guessMapping(r); return { m, ...readRows(r, m, 2) }; };
  it('reads quotes, commas and line breaks', () => expect(parseCsv('\uFEFFa,b\r\n"x, ""y""","1\n2"\r\n\r\n')).toEqual([['a', 'b'], ['x, "y"', '1\n2']]));
  it('reads a signed amount column', () => expect(load('Date,Description,Amount\n2026-03-01,Cafe,-4.50\n2026-03-02,Pay,1000').rows.map((r) => r.amount)).toEqual([-450, 100000]));
  it('reads separate debit and credit columns', () => expect(load('Transaction Date,Details,Debit,Credit\n03/14/2026,Cafe,4.50,\n03/15/2026,Pay,,1000').rows).toMatchObject([{ date: '2026-03-14', amount: -450 }, { amount: 100000 }]));
  it('detects a missing header row and day-first dates', () => { const r = load('25/03/2026,Cafe,4.50'); expect(r.m).toMatchObject({ header: false, date: 0, order: 'dmy' }); });
  it('reports rows it can\'t read', () => expect(load('Date,Description,Amount\nbad,x,1\n2026-02-30,x,1\n2026-02-28,x,1').bad).toEqual([2, 3]));
  it('rejects impossible dates', () => expect(parseDate('02/30/2026', 'mdy')).toBeNull());
  it('gives repeat imports the same IDs, and identical rows different ones', async () => {
    const rows = [1, 2].map((line) => ({ line, date: '2026-03-01', description: 'Cafe', amount: -450 }));
    const [a, b] = [await identify('u', null, rows), await identify('u', null, rows)];
    expect(a).toEqual(b); expect(a[0].id).not.toBe(a[1].id);
    expect(a[0].id).toMatch(/^[0-9a-f]{8}-[0-9a-f]{4}-5[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/);
    expect((await identify('someone else', null, rows))[0].id).not.toBe(a[0].id);
  });
  it('matches a standard UUIDv5', async () => expect(await importId('uid', 'ref')).toBe('92e4140e-cf86-503a-96c4-3951ceb1ad7b'));
});
describe('paying bills and debts', () => {
  const id = '11111111-1111-4111-8111-111111111111', cycle = '2027-01-01', live = { deletedAt: null, lastPaidCycle: null };
  /** Applies each change the way a store would. */
  const run = async (data: Data, kind: 'bills' | 'debts') => {
    const change = (k: keyof Data, key: string, values: object) => { const list = data[k] as { id: string }[]; Object.assign(list.find((x) => x.id === key)!, values); };
    await togglePaid({
      create: (k, records) => { for (const r of records) (data[k] as object[]).push({ ...r.values, id: r.id, deletedAt: null }); },
      update: change, setDeleted: (k, key, deleted) => change(k, key, { deletedAt: deleted ? 'now' : null }),
    }, data, kind, data[kind][0], cycle, '2027-01-05', '2027-01-05T12:00:00.000Z');
  };
  it('uses the same ID as the other apps', async () => expect(await paidId(id, cycle)).toBe('7b062a38-82db-574c-8f85-0d5385a28722'));
  it('adds one purchase, takes it away and brings it back', async () => {
    const data = { ...emptyData(), categories: [{ id: 'home', name: 'Housing', deletedAt: null }], bills: [{ ...live, id, name: 'Rent', amountMinor: 90000, reimbursementMinor: 0, group: 'shelter' }] } as unknown as Data;
    await run(data, 'bills');
    expect(data.bills[0].lastPaidCycle).toBe(cycle);
    expect(data.transactions).toMatchObject([{ title: 'Rent', amountMinor: 90000, type: 'expense', categoryId: 'home', deletedAt: null }]);
    await run(data, 'bills');
    expect(data.bills[0].lastPaidCycle).toBeNull(); expect(data.transactions[0].deletedAt).toBe('now');
    await run(data, 'bills');
    expect(data.transactions).toHaveLength(1); expect(data.transactions[0].deletedAt).toBeNull();
  });
  it('lowers a debt by no more than what is owed, and puts it back', async () => {
    const data = { ...emptyData(), debts: [{ ...live, id, name: 'Loan', balanceMinor: 3000, paymentMinor: 5000, aprBps: 0 }] } as unknown as Data;
    await run(data, 'debts');
    expect(data.debts[0].balanceMinor).toBe(0); expect(data.transactions[0].amountMinor).toBe(3000);
    await run(data, 'debts');
    expect(data.debts[0].balanceMinor).toBe(3000); expect(data.transactions[0].deletedAt).toBe('now');
  });
  it('skips deleted categories', () => expect(paidCategory('utility', [{ id: 'a', name: 'Utilities', deletedAt: 'now' }, { id: 'b', name: 'Bills', deletedAt: null }] as never)).toBe('b'));
});
describe('tools', () => {
  const summary = { remaining: 30000, safeToSpendToday: 3000, cycle: { daysLeft: 10 } };
  it.each([[7500, null, 'yes'], [7501, null, 'tight'], [30001, null, 'no'], [5000, 4999, 'no']] as const)('can I afford %i', (price, left, verdict) => expect(afford(price, summary, left).verdict).toBe(verdict));
  it('recaps seven days and ignores transfers', () => {
    const x = (localDate: string, amountMinor: number, type = 'expense', categoryId: string | null = 'food') => ({ localDate, amountMinor, type, categoryId, deletedAt: null }) as Transaction;
    const r = recap([x('2026-03-10', 500), x('2026-03-04', 700), x('2026-03-03', 900), x('2026-02-24', 99), x('2026-03-10', 5000, 'transfer'), x('2026-03-09', 2000, 'income'), x('2026-03-11', 1)], '2026-03-10');
    expect(r).toMatchObject({ spent: 1200, before: 900, earned: 2000, topCategory: 'food', topAmount: 1200, biggest: { amountMinor: 700 } });
  });
  it('finds bills before the next payday', () => {
    const bill = (id: string, dueDay: number, lastPaidCycle: string | null = null) => ({ id, dueDay, lastPaidCycle, deletedAt: null }) as Bill;
    expect(billsBefore([bill('a', 25), bill('b', 25, '2026-03-01'), bill('c', 3), bill('d', 10), bill('e', 5, '2026-03-01')], '2026-03-20', '2026-04-10', 1).map((b) => b.id)).toEqual(['a', 'c', 'e']);
  });
  it('splits pay without losing a cent', () => {
    expect(splitPay(100001, 40000, 20)).toEqual({ bills: 40000, savings: 12000, spending: 48001, short: 0 });
    expect(splitPay(30000, 40000, 20)).toEqual({ bills: 30000, savings: 0, spending: 0, short: 10000 });
  });
  it('works out weekly savings', () => expect(perWeek(10000, 3000, '2026-03-24', '2026-03-10')).toBe(3500));
  it('adds up a work year', () => {
    const m = { deletedAt: null }, cost = (kind: string, amountMinor: number, more = {}) => ({ ...m, kind, amountMinor, localDate: '2026-05-01', workBps: 10000, paidBackMinor: 0, isOfficial: false, ...more });
    const data = {
      jobs: [{ ...m, id: 'gig', isSelfEmployed: true }, { ...m, id: 'job', isSelfEmployed: false }],
      payEntries: [{ ...m, jobId: 'gig', localDate: '2026-05-01', minutes: 600, earnedMinor: 20000, takenOffMinor: 0, metres: 100000 }, { ...m, jobId: 'job', localDate: '2026-05-01', minutes: 480, earnedMinor: 15000, takenOffMinor: 2000, metres: 0 }, { ...m, jobId: 'gig', localDate: '2025-12-31', minutes: 60, earnedMinor: 999, takenOffMinor: 0, metres: 1 }],
      taxCosts: [cost('gas', 8000), cost('phone', 5000, { workBps: 4000 }), cost('medical', 9000, { paidBackMinor: 7000 }), cost('donation', 100), cost('donation', 2500, { isOfficial: true })],
    } as unknown as Data;
    expect(workYear(data, '2026', 400000)).toMatchObject({ jobPay: 15000, takenOff: 2000, gigPay: 20000, carShare: 0.25, carClaim: 2000, workCosts: 2000, gigProfit: 16000, perHour: 1600, health: 2000, donations: 2500 });
    expect(workYear(data, '2026', 0).carClaim).toBe(0);
  });
});
describe('my car', () => {
  const m = { deletedAt: null }, fill = (localDate: string, km: number, litres: number, more = {}) => ({ ...m, id: localDate, localDate, odometerMetres: km * 1000, millilitres: litres * 1000, totalMinor: litres * 150, isFull: true, missedOne: false, ...more });
  const car = (fillUps: unknown[], carServices: unknown[] = []) => ({ fillUps, carServices }) as unknown as Data;
  it('needs two full tanks for fuel use', () => {
    const list = [fill('2026-01-01', 10000, 40), fill('2026-01-08', 10200, 15, { isFull: false }), fill('2026-01-15', 10500, 30)];
    expect(per100(fuelUse(car(list).fillUps)!)).toBe(9);
    expect(fuelUse(car(list.slice(0, 2)).fillUps)).toBeNull();
    expect(fuelUse(car([list[0], list[1], { ...list[2], missedOne: true }]).fillUps)).toBeNull();
  });
  it('counts services down by date or distance', () => {
    const oil = { ...m, id: 'oil', name: 'Oil', lastDate: '2026-01-01', lastOdometerMetres: 1e7, everyMonths: 6, everyMetres: 8e6, costMinor: 8000 };
    const d = car([fill('2026-01-01', 10000, 40), fill('2026-01-31', 13000, 40)], [oil]);
    expect(serviceDue(d.carServices[0], d, '2026-01-31')).toEqual({ status: 'fine', date: '2026-03-22', metresLeft: 5e6 });
    expect(serviceDue(d.carServices[0], car([fill('2026-01-31', 17600, 40)], [oil]), '2026-01-31').status).toBe('soon');
    expect(serviceDue(d.carServices[0], car([fill('2026-01-31', 18100, 40)], [oil]), '2026-01-31').status).toBe('overdue');
    expect(serviceDue({ ...d.carServices[0], lastDate: '2026-08-31', everyMetres: null }, d, '2026-09-01').date).toBe('2027-02-28');
    expect(monthlySetAside(car([], [{ ...oil, everyMonths: 12, everyMetres: null, costMinor: 120000 }]))).toBe(10000);
  });
  it('catches odometer typos', () => {
    const d = car([fill('2026-01-01', 10000, 40), fill('2026-01-20', 11000, 40)]);
    expect([10.5e6, 1.05e6, 105e6].map((x) => readingFits(x, '2026-01-10', d))).toEqual([true, false, false]);
  });
});
describe('hangouts', () => {
  const at = startsAt({ localDate: '2026-07-04', localTime: '19:00' }), h = 3_600_000;
  const step = (hours: number, symbol: string, rain = 0, temperature = 20) => ({ time: new Date(at + hours * h).toISOString(), data: { instant: { details: { air_temperature: temperature, wind_speed: 10 } }, next_1_hours: { summary: { symbol_code: symbol }, details: { precipitation_amount: rain } } } });
  const hours = (...steps: ReturnType<typeof step>[]) => decode({ properties: { timeseries: steps } });
  it('finds a drier hour the same day', () => expect(weatherAt(at, hours(step(-1, 'rain', 2), step(0, 'rain', 1), step(2, 'cloudy'), step(12, 'clearsky_day')))).toMatchObject({ hour: { wind: 36 }, dry: at + 2 * h }));
  it('gives advice', () => expect([['rain', 1, 9], ['snow', 1, -2], ['cloudy', 0, -20], ['cloudy', 0, 5], ['clearsky_day', 0, 31], ['clearsky_day', 0, 20], ['rainandthunder', 3, 20]].map(([s, r, c]) => advice(weatherAt(at, hours(step(0, s as string, r as number, c as number)))!))).toEqual(['w_wet', 'w_snow', 'w_freezing', 'w_cold', 'w_hot', 'w_good', 'w_thunder']));
  it('says nothing when the forecast doesn\'t reach', () => expect(weatherAt(at, hours(step(-5, 'cloudy')))).toBeNull());
  it('keeps the budget out of the invitation', () => expect(invite({ emoji: '🎳', title: 'Bowling', place: 'Downtown', notes: null }, 'Saturday', 'You in?')).toBe('🎳 Bowling\n🗓️ Saturday\n📍 Downtown\nYou in?'));
});
test('every form label has English and Arabic text', () => {
  for (const f of Object.values(FIELDS).flat()) for (const k of [f.label, ...(f.options ?? []).filter(Boolean), ...(f.hint ? [f.hint] : [])]) expect(allWords[k]?.every(Boolean), k).toBe(true);
});
test('every colour is readable in light & dark', () => {
  const lum = (c: string) => { const [r, g, b] = c.match(/\d+/g)!.slice(0, 3).map((x) => { const v = Number(x) / 255; return v <= .04045 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4; }); return .2126 * r + .7152 * g + .0722 * b; };
  const ratio = (a: string, b: string) => { const [x, y] = [lum(a), lum(b)].sort((m, n) => n - m); return (x + .05) / (y + .05); };
  for (const a of ACCENTS) for (const dark of a.only ? [a.only === 'dark'] : [true, false]) {
    const p = palette(a, dark), at = `${a.name} ${dark ? 'dark' : 'light'}`;
    for (const back of [p.bg, p.panel, p.raised]) for (const front of [p.text, p.muted, p['accent-text']]) expect(ratio(front, back), at).toBeGreaterThan(4.5);
  }
});

describe('faith', () => {
  const on = (list: { name: string; date: string }[], name: string) => list.find((h) => h.name === name)?.date;
  it('finds the same days as the iPhone app', () => {
    const jewishDays = jewish('2027-01-01');
    expect([on(jewishDays, 'Purim'), on(jewishDays, 'Passover'), on(jewishDays, 'Rosh Hashanah')]).toEqual(['2027-03-23', '2027-04-22', '2027-10-02']);
    expect(jewishDays).toHaveLength(7);
    expect(on(christian('2027-01-01', false), 'Easter')).toBe('2027-03-28');
    expect(on(christian('2027-01-01', true), 'Easter')).toBe('2027-05-02');
    expect(on(christian('2027-12-26', false), 'Christmas')).toBe('2028-12-25');
    expect(islamic('2027-01-01').map((h) => h.name)).toEqual(['Ramadan', 'Eid al-Fitr', 'Hajj', 'Eid al-Adha']);
    expect(on(islamic('2027-01-01'), 'Ramadan')).toBe('2027-02-08');
  });
  it('works out prayer times, qibla & Shabbat for Toronto', () => {
    const times = prayerTimes('2026-12-26', 43.65, -79.38)!;
    ['06:23', '12:18', '14:29', '16:47', '18:13'].forEach((clock, i) => expect(Math.abs(times[i] - Date.parse(`2026-12-26T${clock}:00-05:00`))).toBeLessThanOrEqual(120_000));
    expect(prayerTimes('2026-06-21', 57, -2, 'muslimWorldLeague')).toHaveLength(5);
    expect(Math.abs(qibla(43.65, -79.38) - 54.6)).toBeLessThan(.5);
    const s = shabbat('2026-12-28', Date.parse('2026-12-28T17:00:00Z'), 43.65, -79.38)!;
    expect(new Date(s.start - 5 * 36e5).toISOString().slice(0, 10)).toBe('2027-01-01');
    expect(new Date(s.end - 5 * 36e5).toISOString().slice(0, 10)).toBe('2027-01-02');
  });
  it('only asks for zakat above nisab', () => {
    expect(zakat(2_000_000, 0, 20_000)).toEqual({ nisab: 1_700_000, due: 50_000 });
    expect(zakat(2_000_000, 500_000, 20_000)).toEqual({ nisab: 1_700_000, due: 0 });
    expect(zakat(1, 0, null)).toBeNull();
  });
});
describe('encrypted backup', () => {
  const file = '{"createdAt":"2027-01-01T00:00:00Z","format":"h2-encrypted-backup","iterations":1000,"kdf":"pbkdf2","salt":"AAECAwQFBgcICQoLDA0ODw==","sealed":"AAECAwQFBgcICQoLgweofkLPs8UwhHDHuiomX1nFjKd/4Fwk9nGSZjB3mdGeUA==","version":1}';
  it('opens the same file as the iPhone & Android apps', async () => {
    expect(await open(file, 'made-up-password')).toBe('{"hello":"BUDget"}');
    expect(await open(file, 'wrong-password')).toBeNull();
    expect(await open('not a backup', 'made-up-password')).toBeNull();
  });
  it('puts back what was deleted or changed & keeps what is new', async () => {
    const goal = (id: string, name: string, deletedAt: string | null = null) => ({ id, name, targetMinor: 5, createdAt: 'a', updatedAt: 'b', deletedAt, schemaVersion: 1 });
    const profile = { currency: 'CAD' } as unknown as Profile, state = (...list: object[]) => ({ profile, data: { ...emptyData(), savingsGoals: list } as unknown as Data });
    const saved = await lockedBackup(profile, state(goal('1', 'Bike'), goal('2', 'Trip'), goal('3', 'Car'), goal('4', 'Same'), goal('5', 'Erased', 'x')).data, 'made-up-password');
    expect(saved).not.toContain('Bike');
    const calls: unknown[] = [], store = { create: (...a: unknown[]) => void calls.push(['create', ...a]), update: (...a: unknown[]) => void calls.push(['update', ...a]), setDeleted: (...a: unknown[]) => void calls.push(['setDeleted', ...a]) };
    await restore(saved, 'made-up-password', store, state(goal('2', 'Trip', 'x'), goal('3', 'Old car'), goal('4', 'Same'), goal('9', 'New')));
    expect(calls).toEqual([['create', 'savingsGoals', [{ id: '1', values: { name: 'Bike', targetMinor: 5 } }]], ['setDeleted', 'savingsGoals', '2', false], ['update', 'savingsGoals', '3', { name: 'Car', targetMinor: 5 }]]);
    await expect(restore(saved, 'nope', store, state())).rejects.toThrow('backupWrong');
    await expect(restore(saved, 'made-up-password', store, { ...state(), profile: { currency: 'USD' } as unknown as Profile })).rejects.toThrow('backupCurrency');
    await expect(lockedBackup(profile, emptyData(), 'made-up-password')).rejects.toThrow('backupEmpty');
  });
});
describe('places', () => {
  it('groups purchases by store', () => {
    const buy = (title: string, amountMinor: number, localDate: string, type = 'expense') => ({ title, amountMinor, localDate, type, deletedAt: null }) as unknown as Transaction;
    const list = visited([buy('Tims', 300, '2026-12-01'), buy('tims ', 500, '2026-12-03'), buy('Pay', 9000, '2026-12-03', 'income'), buy('Gas', 4000, '2026-12-04')]);
    expect(list.map((p) => [p.name, p.visits, p.average])).toEqual([['tims', 2, 400], ['Gas', 1, 4000]]);
  });
});

describe('moments', () => {
  const bill = (id: string, lastPaidCycle: string | null = null) => ({ id, lastPaidCycle } as Bill), due = { a: '2027-01-06', b: '2027-01-05', c: '2027-01-20' };
  it('puts the most urgent bill first & always has money', () => {
    expect(moments(12, '2027-01-05', [bill('a'), bill('b'), bill('c')], due, '2027-01-01', false).map((x) => x.id)).toEqual(['bill-b', 'bill-a', 'money']);
    expect(moments(23, '2027-01-05', [bill('b', '2027-01-01')], due, '2027-01-01', true).map((x) => x.id)).toEqual(['night', 'money', 'slow']);
    expect(moments(12, '2027-01-05', [bill('b')], due, '2027-01-01', false, { name: 'Asr', minutes: 20 }, 'Oil change').map((x) => x.id)).toEqual(['prayer', 'bill-b', 'money', 'car']);
  });
  it('mentions a prayer only in the last 45 minutes', () => {
    const at = [10, 200].map((m) => m * 60_000);
    expect(prayerSoon(['Fajr', 'Dhuhr'], at, 0)).toEqual({ name: 'Fajr', minutes: 10 });
    expect(prayerSoon(['Fajr', 'Dhuhr'], at, 20 * 60_000)).toBeNull();
    expect(prayerSoon(['Fajr', 'Dhuhr'], at, 201 * 60_000)).toBeNull();
    expect(prayerSoon(['Fajr', 'Dhuhr'], null, 0)).toBeNull();
  });
  it('adds up only what was spent, day by day', () => expect(soFar([{ type: 'expense', localDate: '2027-01-01', amountMinor: 5 }, { type: 'income', localDate: '2027-01-02', amountMinor: 9 }, { type: 'expense', localDate: '2027-01-02', amountMinor: 7 }],
    ['2027-01-01', '2027-01-02', '2027-01-03'], '2027-01-02')).toEqual([5, 12]));
});

it('reads a Bible chapter & picks Jewish translations', () => {
  const reply = { thisChapterAudioLinks: { hays: 'https://example.com/a.mp3' }, chapter: { content: [{ type: 'heading', content: ['Title'] }, { type: 'verse', number: 1, content: ['First part,', { noteId: 0 }, { text: 'second part.' }] }, { type: 'line_break' }, { type: 'verse', number: 2, content: ['Next.'] }] } };
  expect(decodeChapter(reply)).toEqual({ audio: 'https://example.com/a.mp3', verses: [{ number: 1, text: 'First part, second part.' }, { number: 2, text: 'Next.' }] });
  expect(decodeChapter({})).toEqual({ verses: [], audio: undefined });
  const all = [{ id: 'A', name: 'Test Bible', language: 'eng' }, { id: 'J', name: 'JPS Tanakh', language: 'eng' }, { id: 'H', name: 'Hebrew', language: 'hbo' }];
  expect(forFaith(all, true).map((x) => x.id)).toEqual(['J', 'H']);
  expect(recitation('ar.sudais', 262)).toBe('https://cdn.islamic.network/quran/audio/192/ar.sudais/262.mp3');
});
it('grows Buddy’s plant with the money that is left', () => expect([-1, 100, 600, 1500, 3200].map((left) => growth(left, 1000))).toEqual([0, 1, 2, 3, 4]));

it('reads a pasted timetable & finds the next class in the term', () => {
  const found = readClasses('MONDAY\n8:00 AM – 9:00 AM • INFO 10001 (P02)\nFirst Course\nRoom: ABC-101 • Prof. A. Person\n11:00 - 1:00 PM PROG 20002\nSecond Course\nTUESDAY\n6:00 PM – 9:00 PM • LITT 30003GD\nThird: A Course');
  expect(found.map((c) => [c.name, c.code, c.weekday, c.start, c.end])).toEqual([['First Course', 'INFO 10001', 1, 480, 540], ['Second Course', 'PROG 20002', 1, 660, 780], ['Third: A Course', 'LITT 30003GD', 2, 1080, 1260]]);
  expect(found[0]).toMatchObject({ room: 'ABC-101', teacher: 'A. Person' });
  const lists = { ...NO_LISTS, classes: found.map((c, i) => ({ ...c, id: `${i}` })), termStart: '2027-01-06', termEnd: '2027-04-16' };
  expect(nextClass(lists, new Date(2026, 11, 30).getTime())?.at).toBe(new Date(2027, 0, 11, 8).getTime());
  expect(nextClass({ ...lists, termEnd: '2027-01-07' }, new Date(2027, 0, 7).getTime())).toBeNull();
});
it('works out marks, shopping & quick replies', () => {
  const todo = (mark: string, worth: string): ToDo => ({ id: mark, title: 'T', course: 'C', due: '', worth, mark, done: false, school: true });
  expect(courseMark([todo('80', '20'), todo('60', '20')], 'C')).toEqual({ mark: 70, graded: 40 });
  expect(Math.round(needed([todo('80', '20'), todo('60', '20')], 'C', 80)!)).toBe(87);
  expect(readItem('2 milk 4.50')).toEqual({ name: 'milk', quantity: 2, price: 4.5 });
  expect(['@some.one', 'https://www.instagram.com/some.one/?hl=en', 'some.one'].map(cleanHandle)).toEqual(['some.one', 'some.one', 'some.one']);
  expect(fill("Hey {name}! That's {price}.", 'Sam Lee', '$40')).toBe("Hey Sam! That's $40.");
});
it('matches the app on feels like & the moon', () => {
  const hour = { time: 0, rain: 0, symbol: 'cloudy' };
  expect(Math.round(feelsLike({ ...hour, temperature: -10, wind: 30 }))).toBe(-20);
  expect(Math.round(feelsLike({ ...hour, temperature: 30, wind: 5, dew: 20 }))).toBe(38);
  expect(Math.round(moon(Date.UTC(2026, 11, 24, 5)) * 8)).toBe(4);
});

it('lets Buddy answer from real numbers, log what was said & put safety first', () => {
  expect(readEntries('gas 40, lunch 12.50 and got paid 1,500', 2).map((x) => [x.title, x.minor, x.type])).toEqual([['Gas', 4000, 'expense'], ['Lunch', 1250, 'expense'], ['Pay', 150000, 'income']]);
  for (const x of ['I want to die, can I afford 20?', 'I took too many pills', "I've been purging"]) expect(care(x)).toBeTruthy();
  expect(care('What is left this month?')).toBeNull();
  const data = emptyData(), summary = summarize({ ...data, profile: { cycleStartDay: 1, manualAssetsMinor: 0 } }, '2026-12-30');
  const known = { data, summary, today: '2026-12-30', exponent: 2, money: (n: number) => `$${n / 100}`, day: (d: string) => d };
  expect(reply('What bills are due?', known)?.text).toContain('Every bill is paid');
  expect(reply('coffee 5', known)?.steps).toEqual([{ do: 'log', title: 'Coffee', minor: 500, type: 'expense' }]);
  expect(reply('Why is the sky blue?', known)).toBeNull();
});
it('finds subscriptions & counts streaks', () => {
  const pay = (title: string, localDate: string, amountMinor: number) => ({ id: title + localDate, title, localDate, amountMinor, type: 'expense', deletedAt: null }) as never;
  const list = [pay('Netflix', '2026-12-10', 1899), pay('Box Club', '2026-11-05', 2500), pay('Box Club', '2026-12-05', 2500), pay('Cafe', '2026-12-01', 500), pay('Cafe', '2026-12-03', 700), pay('Bell Pepper Market', '2026-12-04', 900)];
  expect(subscriptions(list, '2026-12-30').map((x) => x.name)).toContain('Box Club');
  expect(subscriptions(list, '2026-12-30').map((x) => x.name)).not.toContain('Cafe');
  expect(streak({ '2026-12-28': 9, '2026-12-29': 8, '2026-12-30': 2 }, 8, '2026-12-30')).toBe(2);
});
