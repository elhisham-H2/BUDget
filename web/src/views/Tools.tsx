import { Goals, Report, Subs } from './Buddy';
import { MyBusiness, School, Weather } from './Life';
import { useState } from 'react';
import { useBudget } from '../context';
import { live } from '../model';
import { parseMoney } from '../money';
import { occurredAt } from '../RecordForm';
import { addDays, daysBetween } from '../dates';
import { afford, billsBefore, perWeek, recap, splitPay, workYear } from '../tools';
import { prefs as saved } from '../prefs';
import { Bar, Line, Panel, Row, Section } from '../ui';

import { Faith, useFaiths } from './Faith';
import { Friends } from './Friends';
import { MyCar } from './MyCar';
import { Places } from './Places';


function Afford() {
  const { t, money, summary: s, data, profile } = useBudget();
  const [text, setText] = useState(''), [category, setCategory] = useState('');
  const price = parseMoney(text, profile.currencyExponent);
  const picked = live(data.categories).find((c) => c.id === category);
  const result = price && price > 0 ? afford(price, s, picked ? picked.limitMinor - (s.spentByCategory[picked.id] ?? 0) : null) : null;
  return <Panel title={t('afford')}>
    <div className="filters"><input aria-label={t('price')} placeholder={t('price')} inputMode="decimal" dir="ltr" value={text} onChange={(e) => setText(e.target.value)} />
      <select aria-label={t('category')} value={category} onChange={(e) => setCategory(e.target.value)}><option value="">{t('anyCategory')}</option>{live(data.categories).map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}</select></div>
    <div aria-live="polite">{s.budget <= 0 ? <p className="muted">{t('setLimits')}</p> : result && <>
      <p className={`verdict ${result.verdict === 'yes' ? 'good' : result.verdict === 'no' ? 'bad' : ''}`}>{t(`afford_${result.verdict}`)}</p>
      <Line label={t('safeAfter')} value={money(result.safeAfter)} /></>}</div>
  </Panel>;
}

function Week() {
  const { t, money, data, today } = useBudget();
  const r = recap(data.transactions, today);
  const change = r.spent - r.before;
  return <Panel title={t('recap')}>
    <Line label={t('spent')} value={money(r.spent)} /><Line label={t('income')} value={money(r.earned)} tone="good" />
    {r.before > 0 && <Line label={t(change > 0 ? 'moreThanBefore' : 'lessThanBefore')} value={money(Math.abs(change))} tone={change > 0 ? 'bad' : 'good'} />}
    {r.topCategory && <Line label={`${t('mostOn')} ${data.categories.find((c) => c.id === r.topCategory)?.name ?? t('uncategorized')}`} value={money(r.topAmount)} />}
    {r.biggest && <Line label={`${t('biggest')}: ${r.biggest.title}`} value={money(r.biggest.amountMinor)} />}
  </Panel>;
}

function Payday() {
  const { t, money, data, today, profile, store, say } = useBudget();
  const [text, setText] = useState(''), [next, setNext] = useState(addDays(today, 14)), [percent, setPercent] = useState(saved.get('paydaySavings') || '20');
  const pay = parseMoney(text, profile.currencyExponent);
  const bills = next > today ? billsBefore(data.bills, today, next, profile.cycleStartDay) : [];
  const split = pay && pay > 0 ? splitPay(pay, bills.reduce((n, b) => n + b.amountMinor - b.reimbursementMinor, 0), Number(percent) || 0) : null;
  const log = () => {
    store.create('transactions', [{ id: crypto.randomUUID(), values: { type: 'income', amountMinor: pay, title: t('pay'), localDate: today, occurredAt: occurredAt(today, today), categoryId: null, cardId: null, toCardId: null, paymentMethod: 'debit', source: 'manual', importRef: null, notes: null } }]);
    setText(''); say(t('payAdded'));
  };
  return <Panel title={t('payday')}>
    <div className="fields flat">
      <div className="field"><label htmlFor="pay-in">{t('whatCameIn')}</label><input id="pay-in" inputMode="decimal" dir="ltr" value={text} onChange={(e) => setText(e.target.value)} /></div>
      <div className="field"><label htmlFor="pay-next">{t('nextPayday')}</label><input id="pay-next" type="date" min={addDays(today, 1)} value={next} onChange={(e) => setNext(e.target.value)} /></div>
      <div className="field wide"><label htmlFor="pay-save">{t('savePercent')}: {percent}%</label><input id="pay-save" type="range" min="0" max="100" step="5" value={percent} onChange={(e) => { setPercent(e.target.value); saved.set('paydaySavings', e.target.value); }} /></div>
    </div>
    {split && <div aria-live="polite"><Line label={`${t('bills')} (${bills.length})`} value={money(split.bills)} /><Line label={t('savings')} value={money(split.savings)} tone="good" /><Line label={t('toSpend')} value={money(split.spending)} />
      {split.short > 0 && <Line label={t('shortBy')} value={money(split.short)} tone="bad" />}
      <button type="button" onClick={log}>{t('addPay')}</button></div>}
  </Panel>;
}

function SaveForDate() {
  const { t, money, day, data, today, edit } = useBudget();
  const goals = live(data.savingsGoals).filter((g) => g.deadline).sort((a, b) => a.deadline!.localeCompare(b.deadline!));
  return <Section kind="savingsGoals" title={t('saveForDate')} count={goals.length}>
    {goals.map((g) => <Row key={g.id} onOpen={() => edit('savingsGoals', g)} title={g.name} color={g.color} sub={day(g.deadline!)}
      end={g.currentMinor >= g.targetMinor ? t('ready') : g.deadline! < today ? t('datePassed') : money(perWeek(g.targetMinor, g.currentMinor, g.deadline!, today))} endSub={g.currentMinor < g.targetMinor && g.deadline! >= today ? t('aWeek') : undefined}>
      <Bar value={Math.min(g.currentMinor, g.targetMinor)} max={g.targetMinor} color={g.color} label={g.name} /></Row>)}
  </Section>;
}

function Trials() {
  const { t, money, day, data, today, edit } = useBudget();
  const trials = live(data.freeTrials).sort((a, b) => a.endsOn.localeCompare(b.endsOn));
  return <Section kind="freeTrials" title={t('freeTrials')} count={trials.length}>
    {trials.map((x) => { const left = daysBetween(today, x.endsOn); return <Row key={x.id} onOpen={() => edit('freeTrials', x)} title={x.name} sub={day(x.endsOn)} end={money(x.priceMinor)}
      endSub={<span className={left <= 2 ? 'bad' : ''}>{left < 0 ? t('ended') : left === 0 ? t('endsToday') : `${left} ${t('days')}`}</span>} />; })}
  </Section>;
}

function Receipts() {
  const { t, money, day, data, today, edit } = useBudget();
  const list = live(data.receipts).sort((a, b) => b.localDate.localeCompare(a.localDate));
  const note = (x: typeof list[number]) => x.returnBy && x.returnBy >= today ? `${t('returnBy')} ${day(x.returnBy)}` : x.warrantyUntil && x.warrantyUntil >= today ? `${t('warrantyUntil')} ${day(x.warrantyUntil)}` : undefined;
  return <Section kind="receipts" title={t('receipts')} count={list.length}>
    {list.map((x) => <Row key={x.id} onOpen={() => edit('receipts', x)} title={x.store} sub={[x.item, day(x.localDate)].filter(Boolean).join(' · ')} end={money(x.amountMinor)} endSub={note(x)} />)}
  </Section>;
}

function Work() {
  const { t, money, day, data, today, edit, store } = useBudget();
  const [year, setYear] = useState(today.slice(0, 4));
  const key = `km.${store.uid}.${year}`;
  const [drafts, setDrafts] = useState<Record<string, string>>({});
  const total = drafts[key] ?? saved.get(key);
  const y = workYear(data, year, parseMoney(total, 3) ?? 0);
  const jobs = live(data.jobs), job = (id: string) => data.jobs.find((j) => j.id === id)?.name ?? '…';
  const inYear = <X extends { localDate: string; deletedAt: string | null }>(list: X[]) => live(list).filter((x) => x.localDate.startsWith(year)).sort((a, b) => b.localDate.localeCompare(a.localDate));
  const pay = inYear(data.payEntries), costs = inYear(data.taxCosts);
  const years = [...new Set([today, ...live(data.payEntries).map((x) => x.localDate), ...live(data.taxCosts).map((x) => x.localDate)].map((d) => d.slice(0, 4)))].sort().reverse();
  return <>
    <header className="top"><span className="grow" /><select className="year" aria-label={t('year')} value={year} onChange={(e) => setYear(e.target.value)}>{years.map((x) => <option key={x}>{x}</option>)}</select></header>
    <div className="columns">
      <Panel title={t('yearSoFar')}>
        <Line label={t('jobPay')} value={money(y.jobPay)} /><Line label={t('takenOff')} value={money(y.takenOff)} />
        <Line label={t('gigPay')} value={money(y.gigPay)} /><Line label={t('gigProfit')} value={money(y.gigProfit)} tone={y.gigProfit < 0 ? 'bad' : 'good'} />
        {y.perHour !== null && <Line label={t('perHour')} value={money(y.perHour)} tone={y.perHour < 0 ? 'bad' : 'good'} />}
        <div className="field"><label htmlFor="km">{t('totalKm')} {year}</label><input id="km" aria-describedby="km-note" inputMode="decimal" dir="ltr" value={total} onChange={(e) => { setDrafts({ ...drafts, [key]: e.target.value }); saved.set(key, e.target.value); }} /><small id="km-note">{t('totalKmHint')}</small></div>
        <Line label={`${t('carClaim')}${y.carShare === null ? '' : ` (${Math.round(y.carShare * 100)}%)`}`} value={money(y.carClaim)} /><Line label={t('workCosts')} value={money(y.workCosts)} />
        <Line label={t('healthCosts')} value={money(y.health)} /><Line label={t('tuition')} value={money(y.tuition)} /><Line label={t('studentLoanInterest')} value={money(y.loanInterest)} /><Line label={t('donations')} value={money(y.donations)} />
        <small>{t('taxNote')}</small>
      </Panel>
      <div className="stack">
        <Section kind="jobs" title={t('jobs')} count={jobs.length}>{jobs.map((j) => <Row key={j.id} onOpen={() => edit('jobs', j)} title={j.name} sub={t(j.isSelfEmployed ? 'selfEmployed' : 'employee')} end={j.hourlyRateMinor ? money(j.hourlyRateMinor) : ''} endSub={j.hourlyRateMinor ? t('anHour') : undefined} />)}</Section>
        {jobs.length > 0 && <Section kind="payEntries" title={t('payEntries')} count={pay.length}>{pay.map((p) => <Row key={p.id} onOpen={() => edit('payEntries', p)} title={job(p.jobId)} sub={[day(p.localDate), p.minutes ? `${+(p.minutes / 60).toFixed(2)} ${t('hoursShort')}` : '', p.metres ? `${+(p.metres / 1000).toFixed(1)} km` : ''].filter(Boolean).join(' · ')} end={money(p.earnedMinor)} />)}</Section>}
        <Section kind="taxCosts" title={t('taxCosts')} count={costs.length}>{costs.map((c) => <Row key={c.id} onOpen={() => edit('taxCosts', c)} title={t(c.kind)} sub={[day(c.localDate), c.notes].filter(Boolean).join(' · ')} end={money(c.amountMinor)} />)}</Section>
      </div>
    </div>
  </>;
}

/** The same names, icons & order as every other BUDget app. See section 5A of shared/SPEC.md. */
const TOOLS = [
  ['weather', '#0284c7', 'M19.35 10.040C18.670 6.590 15.640 4 12 4 9.110 4 6.600 5.640 5.350 8.040 2.340 8.360 0 10.910 0 14c0 3.310 2.690 6 6 6h13c2.760 0 5-2.240 5-5 0-2.640-2.050-4.780-4.650-4.960z', Weather],
  ['lists', '#10b981', 'M3 5h2v2H3zm4 0h14v2H7zM3 11h2v2H3zm4 0h14v2H7zM3 17h2v2H3zm4 0h14v2H7z', School],
  ['business', '#db2777', 'M20 4H4v2h16V4zm1 10v-2l-1-5H4l-1 5v2h1v6h10v-6h4v6h2v-6h1zm-9 4H6v-4h6v4z', MyBusiness],
  ['goals', '#ec4899', 'M13.5 5.5a2 2 0 1 0 0-4 2 2 0 0 0 0 4zM9.8 8.9 7 23h2.1l1.8-8 2.1 2v6h2v-7.500l-2.100-2 .6-3A7.300 7.300 0 0 0 19 13v-2c-1.900 0-3.500-1-4.300-2.400l-1-1.600c-.4-.6-1-1-1.700-1L6 8.300V13h2V9.600z', Goals],
  ['subs', '#f43f5e', 'M12 4V1L8 5l4 4V6a6 6 0 0 1 5.250 8.900l1.460 1.460A8 8 0 0 0 12 4zm0 14a6 6 0 0 1-5.250-8.900L5.290 7.640A8 8 0 0 0 12 20v3l4-4-4-4z', Subs],
  ['report', '#6366f1', 'M19 3H5a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V5a2 2 0 0 0-2-2zM9 17H7v-7h2zm4 0h-2V7h2zm4 0h-2v-4h2z', Report],
  ['places', '#0f766e', 'M20.5 3l-.16.03L15 5.1 9 3 3.36 4.9c-.21.07-.36.25-.36.48V20.5c0 .28.22.5.5.5l.16-.03L9 18.9l6 2.1 5.64-1.9c.21-.07.36-.25.36-.48V3.500c0-.28-.22-.5-.5-.5zM15 19l-6-2.110V5l6 2.110V19z', Places],
  ['receipts', '#a16207', 'M19.5 3.5 18 2l-1.5 1.5L15 2l-1.5 1.5L12 2l-1.5 1.5L9 2 7.5 3.5 6 2v14H3v3c0 1.66 1.34 3 3 3h12c1.66 0 3-1.34 3-3V2l-1.5 1.5zM19 19c0 .55-.45 1-1 1s-1-.45-1-1v-3H8V5h11v14zM9 7h6v2H9zm7 0h2v2h-2zm-7 3h6v2H9zm7 0h2v2h-2z', Receipts],
  ['work', '#ca8a04', 'M20 6h-4V4c0-1.11-.89-2-2-2h-4c-1.11 0-2 .89-2 2v2H4c-1.11 0-1.99.89-1.99 2L2 19c0 1.11.89 2 2 2h16c1.11 0 2-.89 2-2V8c0-1.11-.89-2-2-2zm-6 0h-4V4h4v2z', Work],
  ['car', '#3b82f6', 'M18.92 6.01C18.72 5.42 18.16 5 17.5 5h-11c-.66 0-1.21.42-1.42 1.01L3 12v8c0 .55.45 1 1 1h1c.55 0 1-.45 1-1v-1h12v1c0 .55.45 1 1 1h1c.55 0 1-.45 1-1v-8l-2.08-5.99zM6.5 16c-.83 0-1.5-.67-1.5-1.5S5.67 13 6.5 13s1.5.67 1.5 1.5S7.33 16 6.5 16zm11 0c-.83 0-1.5-.67-1.5-1.5s.67-1.5 1.5-1.5 1.5.67 1.5 1.5-.67 1.5-1.5 1.5zM5 11l1.5-4.5h11L19 11H5z', MyCar],
  ['payday', '#14b8a6', 'M19 14V6c0-1.1-.9-2-2-2H3c-1.1 0-2 .9-2 2v8c0 1.1.9 2 2 2h14c1.1 0 2-.9 2-2zm-9-1c-1.66 0-3-1.34-3-3s1.34-3 3-3 3 1.34 3 3-1.34 3-3 3zm13-6v11c0 1.1-.9 2-2 2H4v-2h17V7h2z', Payday],
  ['afford', '#0d9488', 'M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2zm1 17h-2v-2h2v2zm2.07-7.75-.9.92C13.45 12.9 13 13.5 13 15h-2v-.5c0-1.1.45-2.1 1.17-2.83l1.24-1.26c.37-.36.59-.86.59-1.41 0-1.1-.9-2-2-2s-2 .9-2 2H8c0-2.21 1.79-4 4-4s4 1.79 4 4c0 .88-.36 1.68-.93 2.25z', Afford],
  ['recap', '#a855f7', 'M4 9h4v11H4zm12 4h4v7h-4zm-6-9h4v16h-4z', Week],
  ['dates', '#2563eb', 'M17 12h-5v5h5v-5zM16 1v2H8V1H6v2H5c-1.11 0-1.99.9-1.99 2L3 19a2 2 0 0 0 2 2h14c1.1 0 2-.9 2-2V5c0-1.1-.9-2-2-2h-1V1h-2zm3 18H5V8h14v11z', SaveForDate],
  ['trials', '#ea580c', 'M7.58 4.08 6.15 2.65C3.75 4.48 2.17 7.3 2.03 10.5h2a8.445 8.445 0 0 1 3.55-6.42zm12.39 6.42h2c-.15-3.2-1.73-6.02-4.12-7.85l-1.42 1.43a8.495 8.495 0 0 1 3.54 6.42zM18 11c0-3.07-1.64-5.64-4.5-6.32V4c0-.83-.67-1.5-1.5-1.5s-1.5.67-1.5 1.5v.68C7.63 5.36 6 7.92 6 11v5l-2 2v1h16v-1l-2-2v-5zm-6 11c.14 0 .27-.01.4-.04.65-.14 1.18-.58 1.44-1.18.1-.24.15-.5.15-.78h-4c.01 1.1.9 2 2.01 2z', Trials],
  ['faith', '#9333ea', 'M12 21.350l-1.450-1.320C5.400 15.360 2 12.280 2 8.500 2 5.420 4.420 3 7.500 3c1.740 0 3.410.81 4.500 2.090C13.090 3.810 14.760 3 16.500 3 19.580 3 22 5.420 22 8.500c0 3.780-3.400 6.860-8.550 11.540L12 21.350z', Faith],
  ['friends', '#0891b2', 'M16 11c1.66 0 2.99-1.34 2.99-3S17.66 5 16 5s-3 1.34-3 3 1.34 3 3 3zm-8 0c1.66 0 2.99-1.34 2.99-3S9.66 5 8 5 5 6.34 5 8s1.34 3 3 3zm0 2c-2.33 0-7 1.17-7 3.5V19h14v-2.5c0-2.33-4.67-3.5-7-3.5zm8 0c-.29 0-.62.02-.97.05 1.16.84 1.97 1.97 1.97 3.45V19h6v-2.5c0-2.33-4.67-3.5-7-3.5z', Friends],
] as const;
export type ToolId = typeof TOOLS[number][0];

export function ToolTiles({ open }: { open: (id: ToolId) => void }) {
  const { t } = useBudget(), faiths = useFaiths();
  return <section aria-labelledby="tools"><h2 id="tools" className="eyebrow">{t('tools')}</h2><div className="tiles">
    {TOOLS.filter(([id]) => id !== 'faith' || faiths.length > 0).map(([id, color, path]) => <button key={id} type="button" className="tile" onClick={() => open(id)}><span style={{ color, background: `${color}2e` }}><svg viewBox="0 0 24 24" aria-hidden><path d={path} /></svg></span><strong>{t(`tool_${id}`)}</strong><small>{t(`tool_${id}_sub`)}</small></button>)}
  </div></section>;
}
export function ToolPage({ id }: { id: ToolId }) {
  const Page = TOOLS.find(([x]) => x === id)![3];
  return <Page />;
}
