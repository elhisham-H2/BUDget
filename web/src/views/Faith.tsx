import { useState } from 'react';
import { useBudget } from '../context';
import { christian, FAITHS, holidaysFor, METHODS, PRAYERS, prayerTimes, qibla, shabbat, zakat, type FaithId } from '../faith';
import { gram, savedGold } from '../gold';
import { live } from '../model';
import { parseMoney } from '../money';
import { prefs, usePref } from '../prefs';
import { Bar, Line, Panel, Row } from '../ui';
import { Beads, Reader } from './Everyday';
import { NextPrayer } from './Life';

const key = (f: FaithId) => `private.faith.${f}`;
export const useFaiths = () => { const on = [usePref(key('christian')), usePref(key('islamic')), usePref(key('jewish'))]; return FAITHS.filter((_, i) => on[i][0]); };

export function FaithSettings() {
  const { t } = useBudget();
  const faiths = useFaiths(), [orthodox, setOrthodox] = usePref('private.orthodox');
  return <fieldset className="wide group"><legend>{t('faithTitle')}</legend><small>{t('faithHint')}</small>
    {FAITHS.map((f) => <label key={f} className="check"><input type="checkbox" checked={faiths.includes(f)} onChange={(e) => prefs.set(key(f), e.target.checked ? '1' : '')} /><span>{t(f)}<small>{t(`${f}Hint`)}</small></span></label>)}
    {faiths.includes('christian') && <div className="field"><label htmlFor="set-easter">{t('easterDates')}</label><select id="set-easter" value={orthodox} onChange={(e) => setOrthodox(e.target.value)}><option value="">{t('western')}</option><option value="1">{t('orthodoxDates')}</option></select></div>}
  </fieldset>;
}

/** An area about 1 km wide, kept in this browser. */
export function useArea() {
  const [saved, save] = usePref('private.area'), [note, setNote] = useState('');
  const [lat, lon] = saved.split(',').map(Number);
  const find = () => {
    setNote('finding');
    if (!navigator.geolocation) return setNote('noLocation');
    navigator.geolocation.getCurrentPosition(({ coords: c }) => { save(`${c.latitude.toFixed(2)},${c.longitude.toFixed(2)}`); setNote(''); }, () => setNote('noLocation'), { maximumAge: 36e5, timeout: 15e3 });
  };
  return { area: saved ? { lat, lon } : null, note, find };
}
export function AreaButton({ note, find, again }: { note: string; find: () => void; again?: boolean }) {
  const { t } = useBudget();
  return <><button type="button" className="pill" onClick={find}>{t(again ? 'updateArea' : 'useArea')}</button> <small role="status">{note ? t(note) : again ? '' : t('areaHint')}</small></>;
}
const useClock = () => { const { profile } = useBudget(); return (time: number, weekday = false) => new Date(time).toLocaleString(profile.language === 'ar' ? 'ar-u-nu-latn' : 'en-CA', { hour: 'numeric', minute: '2-digit', ...(weekday ? { weekday: 'long' } : {}) }); };

function Giving({ title, hint, pref }: { title: string; hint: string; pref: string }) {
  const { t, data, today, money, day, edit } = useBudget();
  const [percent, setPercent] = usePref(pref, '10'), year = today.slice(0, 4);
  const income = live(data.transactions).reduce((n, x) => n + (x.type === 'income' && x.localDate.startsWith(year) ? x.amountMinor : 0), 0);
  const gifts = live(data.taxCosts).filter((c) => c.kind === 'donation' && c.localDate.startsWith(year)).sort((a, b) => b.localDate.localeCompare(a.localDate));
  const given = gifts.reduce((n, c) => n + c.amountMinor, 0), goal = Math.round(income * Number(percent) / 100);
  return <section className="panel tool"><header><h2>{t(title)}</h2><button type="button" className="quiet" onClick={() => edit('taxCosts', undefined, { kind: 'donation' })}>+ {t('add')}</button></header>
    <Line label={t('givenYear')} value={money(given)} tone="good" /><Line label={t('myGoal')} value={money(goal)} />
    {goal > 0 && <Bar value={Math.min(given, goal)} max={goal} label={t('myGoal')} />}
    <div className="field"><label htmlFor={pref}>{t('incomeShare')}: {percent}%</label><input id={pref} type="range" min="0" max="50" value={percent} onChange={(e) => setPercent(e.target.value)} /></div>
    {gifts.length > 0 && <ul className="rows">{gifts.slice(0, 8).map((g) => <Row key={g.id} onOpen={() => edit('taxCosts', g)} title={g.notes || t('donation')} sub={day(g.localDate)} end={money(g.amountMinor)} />)}</ul>}
    <small>{t(hint)}</small></section>;
}
function Holidays({ faith }: { faith: FaithId }) {
  const { t, today, profile } = useBudget();
  const [orthodox] = usePref('private.orthodox');
  const dates = new Intl.DateTimeFormat(profile.language === 'ar' ? 'ar-u-nu-latn-ca-gregory' : 'en-CA', { year: 'numeric', month: 'short', day: 'numeric', timeZone: 'UTC' });
  return <Panel title={t('upNext')}>{(faith === 'christian' ? christian(today, !!orthodox) : holidaysFor(faith, today, false)).map((h) =>
    <p key={h.name} className="line"><span>{t(h.name)}{h.note && <small>{t(h.note)}</small>}</span><strong>{dates.format(new Date(`${h.date}T00:00:00Z`))}</strong></p>)}</Panel>;
}
function Saving({ text, goal }: { text: string; goal: string }) {
  const { t, edit } = useBudget();
  return <section className="panel tool"><p>{t(text)}</p><button type="button" onClick={() => edit('savingsGoals', undefined, { name: goal ? t(goal) : '' })}>{t('startSaving')}</button></section>;
}
function Prayers() {
  const { t, today } = useBudget(), clock = useClock();
  const { area, note, find } = useArea(), [method, setMethod] = usePref('private.prayer.method', 'northAmerica'), [hanafi, setHanafi] = usePref('private.prayer.hanafi');
  const times = area && prayerTimes(today, area.lat, area.lon, method, !!hanafi), soon = times?.findIndex((x) => x > Date.now());
  const angle = area && qibla(area.lat, area.lon);
  return <Panel title={t('prayerQibla')}>
    {times?.map((time, i) => <p key={PRAYERS[i]} className={i === soon ? 'line now' : 'line'}><span>{t(PRAYERS[i])}{i === soon && <small>{t('nextOne')}</small>}</span><strong><bdi>{clock(time)}</bdi></strong></p>)}
    {angle !== null && <p className="line"><span>{t('qibla')}<small>{t('qiblaHint')}</small></span><strong className="compass"><svg viewBox="0 0 24 24" aria-hidden style={{ transform: `rotate(${angle}deg)` }}><path d="M12 2 6 20l6-4 6 4z" /></svg><bdi>{Math.round(angle)}°</bdi></strong></p>}
    <AreaButton note={note} find={find} again={!!area} />
    {area && <div className="fields flat"><div className="field"><label htmlFor="pray-how">{t('calculation')}</label><select id="pray-how" value={method} onChange={(e) => setMethod(e.target.value)}>{Object.entries(METHODS).map(([id, [title]]) => <option key={id} value={id}>{title}</option>)}</select></div>
      <label className="check"><input type="checkbox" checked={!!hanafi} onChange={(e) => setHanafi(e.target.checked ? '1' : '')} /><span>{t('hanafi')}</span></label></div>}
    <small>{t('prayerNote')}</small>
  </Panel>;
}
function Zakat() {
  const { t, money, data, summary, profile } = useBudget();
  const [other, setOther] = useState(''), [debts, setDebts] = useState('');
  const amount = (s: string) => Math.max(0, parseMoney(s || '0', profile.currencyExponent) ?? 0);
  const cash = Math.max(0, live(data.cards).reduce((n, c) => n + (c.isCredit ? 0 : summary.cardBalances[c.id] ?? 0), 0)), savings = live(data.savingsGoals).reduce((n, g) => n + g.currentMinor, 0);
  const price = gram(savedGold()[0], profile.currency), z = zakat(cash + savings + amount(other), amount(debts), price && price * 10 ** profile.currencyExponent);
  return <Panel title={t('zakat')}>
    <Line label={t('cashDebit')} value={money(cash)} /><Line label={t('savingsGoals')} value={money(savings)} />
    <div className="fields flat"><div className="field"><label htmlFor="z-other">{t('otherZakat')}</label><input id="z-other" inputMode="decimal" dir="ltr" value={other} onChange={(e) => setOther(e.target.value)} /></div>
      <div className="field"><label htmlFor="z-debts">{t('debtsNow')}</label><input id="z-debts" inputMode="decimal" dir="ltr" value={debts} onChange={(e) => setDebts(e.target.value)} /></div></div>
    <div aria-live="polite">{z ? <><Line label={t('nisab')} value={money(z.nisab)} /><Line label={t(z.due ? 'zakatDue' : 'belowNisab')} value={money(z.due)} tone="good" /></> : <p className="warn">{t('needGold')}</p>}</div>
    <small>{t('zakatNote')}</small></Panel>;
}
function Purify() {
  const { t, money, profile } = useBudget();
  const [dividends, setDividends] = useState(''), [percent, setPercent] = useState('');
  const give = Math.round(Math.max(0, parseMoney(dividends || '0', profile.currencyExponent) ?? 0) * Math.min(100, Math.max(0, Number(percent) || 0)) / 100);
  return <Panel title={t('purify')}><div className="fields flat">
    <div className="field"><label htmlFor="p-div">{t('dividends')}</label><input id="p-div" inputMode="decimal" dir="ltr" value={dividends} onChange={(e) => setDividends(e.target.value)} /></div>
    <div className="field"><label htmlFor="p-share">{t('impure')}</label><input id="p-share" inputMode="decimal" dir="ltr" value={percent} onChange={(e) => setPercent(e.target.value)} /></div></div>
    <Line label={t('giveAway')} value={money(give)} tone="good" /><small>{t('purifyNote')}</small></Panel>;
}
function Shabbat() {
  const { t, today } = useBudget(), clock = useClock(), { area, note, find } = useArea();
  const times = area && shabbat(today, Date.now(), area.lat, area.lon);
  return <Panel title={t('shabbat')}>{times && <><Line label={t('candles')} value={clock(times.start, true)} /><Line label={t('shabbatEnds')} value={clock(times.end, true)} /></>}
    <AreaButton note={note} find={find} again={!!area} />{times && <small>{t('shabbatNote')}</small>}</Panel>;
}

const NEARBY: Record<FaithId, [string, string]> = { islamic: ['findMosque', 'mosque'], jewish: ['findSynagogue', 'synagogue'], christian: ['findChurch', 'church'] };
export function Faith() {
  const { t } = useBudget();
  const on = useFaiths(), [picked, setPicked] = useState<FaithId | null>(null);
  const faith = picked && on.includes(picked) ? picked : on[0];
  if (!faith) return <section className="panel"><p>{t('faithOff')}</p></section>;
  return <>
    {on.length > 1 && <div className="chips" role="group" aria-label={t('tool_faith')}>{on.map((f) => <button key={f} type="button" className={f === faith ? 'pill on' : 'pill'} aria-pressed={f === faith} onClick={() => setPicked(f)}>{t(f)}</button>)}</div>}
    <div className="columns" key={faith}>
      {faith === 'islamic' && <><NextPrayer /><Prayers /><Zakat /></>}
      {faith === 'jewish' && <><Shabbat /><Giving title="maaser" hint="maaserHint" pref="private.giving.jewish" /></>}
      {faith === 'christian' && <Giving title="tithes" hint="titheHint" pref="private.giving.christian" />}
      <Reader faith={faith} /><Beads faith={faith} />
      <Holidays faith={faith} />
      {faith === 'islamic' && <Purify />}
      <div className="stack"><Saving text={`${faith}Saving`} goal={faith === 'islamic' ? 'hajjGoal' : ''} />
        <section className="panel"><a href={`https://www.google.com/maps/search/?api=1&query=${NEARBY[faith][1]}`} target="_blank" rel="noreferrer">{t(NEARBY[faith][0])} ↗</a></section></div>
    </div>
  </>;
}
