import { useState, type ReactNode } from 'react';
import { addDays } from './dates';
import { Buddy } from './buddy';
import { useBudget } from './context';
import { live } from './model';
import { soFar } from './moments';

/** Each chart answers one question. The answer is the big text. The same charts as SummaryCharts.swift. */
const Card = ({ question, answer, note, children }: { question: string; answer: ReactNode; note?: ReactNode; children: ReactNode }) =>
  <section className="panel chart"><h2>{question}</h2><p className="answer"><bdi>{answer}</bdi></p>{note && <p className="muted">{note}</p>}{children}</section>;

export function MonthChart() {
  const { t, money, summary: s, data, today } = useBudget();
  const days: string[] = [];
  for (let d = s.cycle.start; d < s.cycle.end; d = addDays(d, 1)) days.push(d);
  const points = soFar(live(data.transactions), days, today), now = points.at(-1) ?? 0;
  const end = Math.max(now + s.unpaidBills, Math.round(now / Math.max(1, points.length) * days.length)), over = s.budget > 0 && end > s.budget;
  const top = Math.max(end, s.budget, 1) * 1.16, X = (i: number) => 14 + i / Math.max(1, days.length - 1) * 572, Y = (v: number) => 208 - v / top * 200;
  const path = points.map((v, i) => `${i ? 'L' : 'M'}${X(i).toFixed(1)} ${Y(v).toFixed(1)}`).join(''), last = X(Math.max(0, points.length - 1)), color = over ? '#ff9e40' : 'var(--good)';
  return <Card question={t('onTrack')} answer={t(s.budget === 0 ? 'noPlan' : over ? 'notThisMonth' : 'yesYouAre')} note={<>{t('headingFor')} <bdi>{money(end)}</bdi>{s.budget > 0 && <>. {t('yourPlanIs')} <bdi>{money(s.budget)}</bdi></>}.</>}>
    <svg viewBox="0 0 600 216" className="month" role="img" aria-label={`${t('spent')} ${money(now)}`}>
      <path d={`${path}L${last} 208L14 208Z`} fill={color} opacity=".2" /><path d={path} fill="none" stroke={color} strokeWidth="9" strokeLinecap="round" strokeLinejoin="round" />
      {points.length < days.length && <path d={`M${last} ${Y(now)}L586 ${Y(end)}`} stroke={color} strokeWidth="6" strokeLinecap="round" strokeDasharray=".1 14" opacity=".7" />}
      {s.budget > 0 && <path d={`M14 ${Y(s.budget)}H586`} stroke="var(--muted)" strokeWidth="3" strokeLinecap="round" strokeDasharray="8 10" />}
      <circle cx={last} cy={Y(now)} r="11" fill="var(--panel)" stroke={color} strokeWidth="7" />
    </svg>
    <p className="hero-foot muted"><span>1</span><span>{days.length}</span></p>
  </Card>;
}

export function WeekChart() {
  const { t, money, data, today } = useBudget();
  const [picked, setPicked] = useState(6);
  const days = Array.from({ length: 7 }, (_, i) => addDays(today, i - 6));
  const spent = days.map((d) => live(data.transactions).reduce((n, x) => n + (x.type === 'expense' && x.localDate === d ? x.amountMinor : 0), 0)), most = Math.max(...spent, 1);
  const name = (d: string, weekday: 'long' | 'narrow') => new Intl.DateTimeFormat(document.documentElement.lang || 'en', { weekday, timeZone: 'UTC' }).format(new Date(`${d}T12:00:00Z`));
  return <Card question={t('thisWeek')} answer={money(spent[picked])} note={<>{picked === 6 ? t('todayTitle') : name(days[picked], 'long')}. {t('sevenDays')}: <bdi>{money(spent.reduce((a, b) => a + b, 0))}</bdi></>}>
    <div className="week">{days.map((d, i) => <button key={d} type="button" aria-pressed={i === picked} aria-label={`${name(d, 'long')}: ${money(spent[i])}`} onClick={() => setPicked(i)}><span><i style={{ height: spent[i] ? `${Math.max(22, spent[i] / most * 100)}%` : '7%' }} /></span>{name(d, 'narrow')}</button>)}</div>
  </Card>;
}

export function WhereChart() {
  const { t, money, summary: s, data } = useBudget();
  const [picked, setPicked] = useState<string | null>(null);
  const all = live(data.categories).map((c) => ({ id: c.name, amount: s.spentByCategory[c.id] ?? 0, color: `#${c.color}` })).filter((x) => x.amount > 0).sort((a, b) => b.amount - a.amount);
  const slices = all.length > 6 ? [...all.slice(0, 5), { id: t('everythingElse'), amount: all.slice(5).reduce((n, x) => n + x.amount, 0), color: '#8a8a92' }] : all;
  const total = slices.reduce((n, x) => n + x.amount, 0), chosen = slices.find((x) => x.id === picked);
  if (!total) return null;
  const R = 82, round = 2 * Math.PI * R;
  let start = 0;
  return <Card question={t(chosen ? 'youSpent' : 'mostWentTo')} answer={chosen ? money(chosen.amount) : slices[0].id} note={chosen ? chosen.id : <bdi>{money(slices[0].amount)}</bdi>}>
    <div className="where"><svg viewBox="0 0 220 220" aria-hidden>{slices.map((x) => { const share = x.amount / total * round, from = start; start += share;
      return <circle key={x.id} cx="110" cy="110" r={R} fill="none" stroke={x.color} strokeWidth={x.id === picked ? 42 : 34} strokeDasharray={`${Math.max(1, share - (slices.length > 1 ? 4 : 0))} ${round}`} strokeDashoffset={-from} transform="rotate(-90 110 110)" opacity={chosen && x !== chosen ? .35 : 1} onClick={() => setPicked(x.id === picked ? null : x.id)} />; })}
      <Buddy x={79} y={56} height={106} /></svg>
    <ul className="rows">{slices.map((x) => <li key={x.id}><button type="button" className="row-main" aria-pressed={x.id === picked} onClick={() => setPicked(x.id === picked ? null : x.id)}><span className="dot" style={{ background: x.color }} /><span className="grow name">{x.id}</span><span className="muted">{Math.round(x.amount / total * 100)}%</span><strong><bdi>{money(x.amount)}</bdi></strong></button></li>)}</ul></div>
  </Card>;
}
