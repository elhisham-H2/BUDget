import { useState } from 'react';
import { useBudget } from '../context';
import { ImportDialog } from '../ImportDialog';
import { live, type Bill, type Debt, type Transaction } from '../model';
import { moneyInput, parseMoney } from '../money';
import { togglePaid } from '../paid';
import { occurredAt } from '../RecordForm';
import { Growth, growth, Scene, TINT } from '../buddy';
import { MonthChart, WeekChart, WhereChart } from '../charts';
import { serviceDue } from '../car';
import { PRAYERS, prayerTimes } from '../faith';
import { moments, prayerSoon } from '../moments';
import { usePref } from '../prefs';
import { Bar, Hero, Row, Section } from '../ui';
import { Gold } from './Gold';
import { ToolTiles, type ToolId } from './Tools';

function TransactionRow({ x }: { x: Transaction }) {
  const { t, data, money, day, edit } = useBudget();
  const card = (id: string | null) => live(data.cards).find((c) => c.id === id)?.nickname;
  const category = live(data.categories).find((c) => c.id === x.categoryId);
  const detail = x.type === 'transfer' ? [card(x.cardId) ?? '…', card(x.toCardId) ?? '…'].join(' → ') : [x.type === 'expense' ? category?.name ?? t('uncategorized') : t('income'), card(x.cardId)].filter(Boolean).join(' · ');
  return <Row onOpen={() => edit('transactions', x)} title={x.title} sub={detail} color={category?.color ?? (x.type === 'income' ? '16A34A' : '64748B')}
    end={<span className={x.type === 'income' ? 'good' : ''}>{x.type === 'income' ? '+' : x.type === 'expense' ? '−' : ''}{money(x.amountMinor)}</span>} endSub={day(x.localDate)} />;
}
const newest = (a: Transaction, b: Transaction) => b.localDate.localeCompare(a.localDate) || b.occurredAt.localeCompare(a.occurredAt);

function PaidButton({ kind, record }: { kind: 'bills' | 'debts'; record: Bill | Debt }) {
  const { t, store, data, today, summary } = useBudget();
  const paid = record.lastPaidCycle === summary.cycle.start;
  return <button type="button" className={paid ? 'pill on' : 'pill'} aria-label={`${t(paid ? 'markUnpaid' : 'markPaid')}: ${record.name}`} onClick={() => void togglePaid(store, data, kind, record, summary.cycle.start, today, occurredAt(today, today))}>{paid ? `✓ ${t('paid')}` : t('markPaid')}</button>;
}
function BillRow({ b }: { b: Bill }) {
  const { t, money, day, summary, edit } = useBudget();
  return <Row onOpen={() => edit('bills', b)} title={b.name} sub={`${t('due')} ${day(summary.billDueDates[b.id])}`} end={money(b.amountMinor - b.reimbursementMinor)} action={<PaidButton kind="bills" record={b} />} />;
}

export function Home({ go, openTool }: { go: (tab: string) => void; openTool: (id: ToolId) => void }) {
  const { t, money, summary: s, data } = useBudget();
  const total = (type: string) => live(data.transactions).reduce((n, x) => n + (x.type === type ? x.amountMinor : 0), 0);
  const income = total('income'), spent = total('expense');
  const unpaid = live(data.bills).filter((b) => b.lastPaidCycle !== s.cycle.start).sort((a, b) => s.billDueDates[a.id].localeCompare(s.billDueDates[b.id]));
  const recent = live(data.transactions).sort(newest).slice(0, 5);
  return <>
    <Stage go={go} openTool={openTool} />
    <div className="columns">
      <section className="panel"><header><h2>{t('comingUp')}</h2><strong><bdi>{money(s.unpaidBills)}</bdi></strong></header>
        {unpaid.length ? <ul className="rows">{unpaid.slice(0, 3).map((b) => <BillRow key={b.id} b={b} />)}</ul> : <p className="muted">{t('allPaid')}</p>}</section>
      <section className="panel"><header><h2>{t('yourMoney')}</h2></header><ul className="rows">
        <MoneyRow label={t('totalNet')} value={money(income - spent)} tone={income < spent ? 'warn' : undefined} open={() => go('wallet')} />
        <MoneyRow label={t('income')} value={money(income)} tone="good" open={() => go('activity')} />
        <MoneyRow label={t('expenses')} value={money(spent)} open={() => go('activity')} /></ul></section>
      <section className="panel"><header><h2>{t('recent')}</h2><button type="button" className="quiet" onClick={() => go('activity')}>{t('seeAll')}</button></header>
        {recent.length ? <ul className="rows">{recent.map((x) => <TransactionRow key={x.id} x={x} />)}</ul> : <p className="muted">{t('empty')}</p>}</section>
    </div>
    <h2 className="heading">{t('whatNeed')}</h2>
    <ToolTiles open={openTool} />
    <section className="panel ask"><h2>{t('askTitle')}</h2><p className="muted">{t('askNote')}</p><a className="ask-go" href="https://ig.me/m/elshiraida" target="_blank" rel="noopener noreferrer">{t('askGo')}</a></section>
  </>;
}
/** Buddy talks first, one thing at a time. */
function Stage({ go, openTool }: { go: (tab: string) => void; openTool: (id: ToolId) => void }) {
  const { t, money, summary: s, data, store, today, edit } = useBudget();
  const [index, setIndex] = useState(0);
  const [isIslamic] = usePref('private.faith.islamic'), [area] = usePref('private.area'), [method] = usePref('private.prayer.method', 'northAmerica'), [hanafi] = usePref('private.prayer.hanafi');
  const [lat, lon] = area.split(',').map(Number);
  const prayer = isIslamic && area ? prayerSoon(PRAYERS, prayerTimes(today, lat, lon, method, !!hanafi), Date.now()) : null;
  const service = live(data.carServices).find((x) => serviceDue(x, data, today).status !== 'fine')?.name;
  const list = moments(new Date().getHours(), today, live(data.bills), s.billDueDates, s.cycle.start, s.remaining < 0, prayer, service);
  const m = list[index % list.length], bill = m.bill, next = () => setIndex((index + 1) % list.length);
  const net = live(data.transactions).reduce((n, x) => n + (x.type === 'income' ? x.amountMinor : x.type === 'expense' ? -x.amountMinor : 0), 0);
  const [title, note, button, act]: [string, string, string, () => void] =
    bill ? [`${bill.name}, ${money(bill.amountMinor - bill.reimbursementMinor)}`, m.days === 0 ? t('dueToday') : `${t('dueIn')} ${m.days} ${t(m.days === 1 ? 'dayWord' : 'daysWord')}`, t('iPaidIt'), () => { if (confirm(`${t('markPaid')}: ${bill.name}?`)) void togglePaid(store, data, 'bills', bill, s.cycle.start, today, occurredAt(today, today)); }]
    : m.place === 'prayer' ? [`${t(m.name!)}.`, m.days! < 1 ? t('nowWord') : `${t('inWord')} ${m.days} ${t(m.days === 1 ? 'minuteWord' : 'minutesWord')}`, t('showQibla'), () => openTool('faith')]
    : m.place === 'car' ? [`${m.name}.`, t('carSoon'), t('tool_car'), () => openTool('car')]
    : m.place === 'night' ? [t('goodNight'), t('nothingLeft'), t('sleepWell'), next]
    : m.place === 'slow' ? [t('slowDown'), `${t('overBudgetBy')} ${money(-s.remaining)}`, t('seePlan'), () => go('plan')]
    : [s.safeToSpendToday > 0 ? `${money(s.safeToSpendToday)} ${t('spendNow')}` : money(net), t(s.safeToSpendToday > 0 ? 'todayTitle' : 'totalNet'), t('iSpentIt'), () => edit('transactions')];
  return <section className="stage" style={{ '--tint': TINT[m.place] } as React.CSSProperties}>
    <div aria-live="polite"><h2><bdi>{title}</bdi></h2><p>{note}</p></div>
    <button type="button" className="buddy-button" onClick={next} aria-label={t('nextThing')} disabled={list.length < 2}><Growth.Provider value={growth(net, live(data.categories).reduce((n, c) => n + c.limitMinor, 0), live(data.savingsGoals).reduce((n, g) => n + g.currentMinor, 0))}><Scene key={m.id} place={m.place} /></Growth.Provider></button>
    <footer><button type="button" className="act" onClick={act}>{button}</button>
      {list.length > 1 && <div className="dots">{list.map((x, i) => <button key={x.id} type="button" aria-label={`${i + 1}`} aria-current={x === m || undefined} onClick={() => setIndex(i)} />)}</div>}</footer>
  </section>;
}
const MoneyRow = ({ label, value, tone, open }: { label: string; value: string; tone?: string; open: () => void }) => <Row onOpen={open} title={label} end={<strong className={tone}>{value}</strong>} />;

export function Plan() {
  const { t, money, summary: s, data, edit } = useBudget();
  const categories = live(data.categories), bills = live(data.bills), sources = live(data.incomeSources), debts = live(data.debts);
  return <><Hero place={s.remaining < 0 ? 'slow' : 'plan'} label={t(s.remaining < 0 ? 'overBudgetBy' : 'leftInPlan')} amount={money(Math.abs(s.remaining))} note={<><bdi>{money(s.expense)}</bdi> {t('of')} <bdi>{money(s.budget)}</bdi></>}>
      <div><Bar value={s.expense} max={s.budget} label={t('spent')} /><p className="hero-foot"><span /><span>{s.cycle.daysLeft} {t('daysToGo')}</span></p></div></Hero>
  <div className="columns"><MonthChart /><WeekChart /><WhereChart /></div>
  <div className="columns">
    <Section kind="categories" title={t('categories')} count={categories.length}>
      {categories.map((c) => { const spent = s.spentByCategory[c.id] ?? 0, left = c.limitMinor - spent; return (
        <Row key={c.id} onOpen={() => edit('categories', c)} title={c.name} color={c.color} sub={<><bdi>{money(spent)}</bdi> {t('of')} <bdi>{money(c.limitMinor)}</bdi></>} end={<span className={left < 0 ? 'bad' : ''}>{money(Math.abs(left))}</span>} endSub={t(left < 0 ? 'over' : 'left')}>
          <Bar value={spent} max={c.limitMinor} color={c.color} label={c.name} /></Row>); })}
      {s.uncategorized > 0 && <li className="note">{t('uncategorized')}: <bdi>{money(s.uncategorized)}</bdi></li>}
    </Section>
    <Section kind="bills" title={t('bills')} count={bills.length}>{bills.sort((a, b) => a.dueDay - b.dueDay).map((b) => <BillRow key={b.id} b={b} />)}</Section>
    <Section kind="incomeSources" title={t('incomeSources')} count={sources.length}>{sources.map((x) => <Row key={x.id} onOpen={() => edit('incomeSources', x)} title={x.name} sub={x.notes} end={money(x.amountMinor)} />)}</Section>
    <Section kind="debts" title={t('debts')} count={debts.length}>{debts.map((d) => <Row key={d.id} onOpen={() => edit('debts', d)} title={d.name} sub={<>{t('payment')} <bdi>{money(d.paymentMinor)}</bdi> · {d.aprBps / 100}%</>} end={money(d.balanceMinor)} action={<PaidButton kind="debts" record={d} />} />)}</Section>
  </div></>;
}

export function Activity() {
  const { t, data, edit, money, summary: s } = useBudget();
  const [query, setQuery] = useState(''), [type, setType] = useState('all'), [count, setCount] = useState(50), [importing, setImporting] = useState(false);
  const every = live(data.transactions);
  const found = every.filter((x) => (type === 'all' || x.type === type) && `${x.title} ${x.notes ?? ''} ${data.categories.find((c) => c.id === x.categoryId)?.name ?? ''}`.toLowerCase().includes(query.trim().toLowerCase())).sort(newest);
  return <><Hero place="receipt" label={t('spentThisBudget')} amount={money(s.expense)} note={<><bdi>{money(s.income)}</bdi> {t('cameIn')}</>} />
  <section className="panel">
    <header><h2>{t('transactions')}</h2><span><button type="button" className="quiet" onClick={() => setImporting(true)}>{t('import')}</button><button type="button" className="quiet" onClick={() => edit('transactions')}>+ {t('add')}</button></span></header>
    <div className="filters"><input type="search" aria-label={t('search')} placeholder={t('search')} value={query} onChange={(e) => setQuery(e.target.value)} />
      <select aria-label={t('type')} value={type} onChange={(e) => setType(e.target.value)}>{['all', 'expense', 'income', 'transfer'].map((x) => <option key={x} value={x}>{t(x)}</option>)}</select></div>
    {found.length ? <ul className="rows">{found.slice(0, count).map((x) => <TransactionRow key={x.id} x={x} />)}</ul> : <p className="muted">{t(every.length ? 'noMatch' : 'empty')}</p>}
    {found.length > count && <button type="button" onClick={() => setCount(count + 100)}>{t('showMore')}</button>}
    {importing && <ImportDialog onClose={() => setImporting(false)} />}
  </section></>;
}

const CARD_COLORS = ['#4338ca', '#0f766e', '#be185d', '#b45309', '#1d4ed8', '#6d28d9'];
export function Wallet() {
  const { t, money, summary: s, data, edit } = useBudget();
  const cards = live(data.cards), [layout, setLayout] = usePref('cardLayout', 'stack');
  const sum = (credit: boolean) => cards.reduce((n, c) => n + (c.isCredit === credit ? s.cardBalances[c.id] : 0), 0);
  return <>
    <Hero place="wallet" label={t('ownMoney')} amount={money(sum(false))}><div className="hero-pair"><p><small>{t('cardDebt')}</small><strong><bdi>{money(sum(true))}</bdi></strong></p><p><small>{t('cashbackEarned')}</small><strong><bdi>{money(s.cashback)}</bdi></strong></p></div></Hero>
    <section><header className="stack-head"><h2 className="heading">{t('cards')}</h2><button type="button" className="quiet" onClick={() => edit('cards')} aria-label={`${t('add')} ${t('one_cards')}`}>+ {t('add')}</button></header>
      {cards.length > 1 && <div className="looks" role="group" aria-label={t('cardLook')}>{['stack', 'swipe', 'grid', 'list'].map((x) => <button key={x} type="button" aria-pressed={layout === x} onClick={() => setLayout(x)}>{t(`look_${x}`)}</button>)}</div>}
      {cards.length ? <ul className={`card-stack ${layout}`}>{cards.map((c, i) => <li key={c.id}><button type="button" onClick={() => edit('cards', c)} style={{ background: CARD_COLORS[i % CARD_COLORS.length] }}>
        <span><strong>{c.nickname}</strong><small>{[c.isCredit && t('youOwe'), c.last4 && `••${c.last4}`].filter(Boolean).join(' ')}</small></span><bdi>{money(s.cardBalances[c.id])}</bdi></button></li>)}</ul> : <p className="muted">{t('empty')}</p>}</section>
  </>;
}

export function Wealth() {
  const { t, money, day, summary: s, data, edit, profile, store } = useBudget();
  const goals = live(data.savingsGoals);
  const [assets, setAssets] = useState(moneyInput(profile.manualAssetsMinor, profile.currencyExponent));
  const parsed = parseMoney(assets || '0', profile.currencyExponent);
  return <>
    <Hero place="grow" label={t('netWorth')} amount={money(s.netWorth)}><div className="hero-pair"><p><small>{t('assets')}</small><strong><bdi>{money(s.assets)}</bdi></strong></p><p><small>{t('liabilities')}</small><strong><bdi>{money(s.liabilities)}</bdi></strong></p></div></Hero>
    <div className="columns">
      <Section kind="savingsGoals" title={t('savingsGoals')} count={goals.length}>
        {goals.map((g) => <Row key={g.id} onOpen={() => edit('savingsGoals', g)} title={g.name} color={g.color} sub={g.deadline && day(g.deadline)} end={money(g.currentMinor)} endSub={<>{t('of')} <bdi>{money(g.targetMinor)}</bdi></>}>
          <div className="bar" role="progressbar" aria-label={g.name} aria-valuemin={0} aria-valuemax={100} aria-valuenow={g.targetMinor ? Math.min(100, Math.round(g.currentMinor / g.targetMinor * 100)) : 0}><span style={{ width: `${g.targetMinor ? Math.min(100, g.currentMinor / g.targetMinor * 100) : 0}%`, background: `#${g.color}` }} /></div></Row>)}
      </Section>
      <Gold />
      <section className="panel"><form className="field" onSubmit={(e) => { e.preventDefault(); if (parsed !== null && parsed >= 0) store.updateProfile({ manualAssetsMinor: parsed }); }}>
        <label htmlFor="assets"><h2>{t('manualAssets')}</h2></label><small id="assets-note">{t('manualAssetsHint')}</small>
        <div className="filters"><input id="assets" aria-describedby="assets-note" inputMode="decimal" dir="ltr" value={assets} onChange={(e) => setAssets(e.target.value)} aria-invalid={parsed === null || parsed < 0} /><button type="submit" disabled={parsed === null || parsed < 0 || parsed === profile.manualAssetsMinor}>{t('save')}</button></div>
      </form></section>
    </div>
  </>;
}
