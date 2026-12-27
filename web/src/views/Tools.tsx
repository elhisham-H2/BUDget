import { useState, type ReactNode } from 'react';
import { useBudget } from '../context';
import { live } from '../model';
import { parseMoney } from '../money';
import { occurredAt } from '../RecordForm';
import { addDays, afford, billsBefore, daysBetween, perWeek, recap, splitPay, workYear } from '../tools';
import { Bar, Row, Section } from '../ui';

const Line = ({ label, value, tone }: { label: string; value: ReactNode; tone?: string }) => <p className="line"><span>{label}</span><strong className={tone}><bdi>{value}</bdi></strong></p>;
const Panel = ({ title, children }: { title: string; children: ReactNode }) => <section className="panel tool"><header><h2>{title}</h2></header>{children}</section>;
const saved = {
  get: (k: string) => { try { return localStorage.getItem(`budget.${k}`) ?? ''; } catch { return ''; } },
  set: (k: string, v: string) => { try { localStorage.setItem(`budget.${k}`, v); } catch { /* Only a convenience. */ } },
};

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
    <header className="top"><h1>{t('work')}</h1><select className="year" aria-label={t('year')} value={year} onChange={(e) => setYear(e.target.value)}>{years.map((x) => <option key={x}>{x}</option>)}</select></header>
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

export function Tools() {
  return <><div className="columns"><Afford /><Payday /><Week /><SaveForDate /><Trials /><Receipts /></div><Work /></>;
}
