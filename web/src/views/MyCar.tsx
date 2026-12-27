import { useState, type FormEvent } from 'react';
import { costPerKm, drivenIn, fuelUse, IDEAS, monthlySetAside, odometer, per100, readingFits, serviceDue, type Status } from '../car';
import { useBudget } from '../context';
import { live, type CarService } from '../model';
import { moneyInput, parseMoney } from '../money';
import { occurredAt } from '../RecordForm';
import { taxGroup } from '../taxKinds';
import { Dialog, Line, Panel, Row, Section } from '../ui';

const RANK: Status[] = ['overdue', 'soon', 'fine'];
const TONE = { overdue: 'bad', soon: 'warn', fine: 'good' };
const km = (metres: number, digits = 0) => (metres / 1000).toLocaleString('en-CA', { minimumFractionDigits: digits, maximumFractionDigits: digits });

export function MyCar() {
  const { t, money, day, data, today, edit, profile } = useBudget();
  const [done, setDone] = useState<CarService | null>(null);
  const year = today.slice(0, 4);
  /** Gas costs cents a km, so two decimals can hide a real difference. */
  const small = (minor: number) => new Intl.NumberFormat('en-CA', { style: 'currency', currency: profile.currency, currencyDisplay: 'narrowSymbol', minimumFractionDigits: 3, maximumFractionDigits: 3 }).format(minor / 10 ** profile.currencyExponent);
  const costs = live(data.taxCosts).filter((c) => taxGroup(c.kind) === 'car' && c.localDate.startsWith(year));
  const sum = (list: typeof costs) => list.reduce((n, c) => n + c.amountMinor, 0);
  const use = fuelUse(data.fillUps), driven = drivenIn(data, year), aside = monthlySetAside(data);
  const fills = live(data.fillUps).sort((a, b) => b.localDate.localeCompare(a.localDate) || b.odometerMetres - a.odometerMetres);
  const services = live(data.carServices).map((s) => ({ s, due: serviceDue(s, data, today) })).sort((a, b) => RANK.indexOf(a.due.status) - RANK.indexOf(b.due.status) || (a.due.date ?? '9').localeCompare(b.due.date ?? '9'));
  const ideas = IDEAS.filter(([name]) => !services.some(({ s }) => s.name === name));
  return <div className="columns">
    <Panel title={year}>
      <Line label={t('gas')} value={money(sum(costs.filter((c) => c.kind === 'gas')))} /><Line label={t('everything')} value={money(sum(costs))} />
      {use ? <><Line label={t('fuelUse')} value={`${per100(use).toFixed(1)} L/100 km`} /><Line label={t('gasPerKm')} value={small(costPerKm(use))} /></> : <p className="muted">{t('twoTanks')}</p>}
      {driven > 0 && <><Line label={t('drivenYear')} value={`${km(driven)} km`} />{sum(costs) > 0 && <Line label={t('allPerKm')} value={small(sum(costs) / driven * 1000)} />}</>}
    </Panel>
    <Section kind="fillUps" title={t('gas')} count={fills.length} hint={t('gasHint')}>
      {fills.map((f) => <Row key={f.id} onOpen={() => edit('fillUps', f)} title={day(f.localDate)} sub={`${(f.millilitres / 1000).toFixed(1)} L · ${km(f.odometerMetres)} km`} end={money(f.totalMinor)} endSub={`${small(f.totalMinor / f.millilitres * 1000)}/L`} />)}
    </Section>
    <Section kind="carServices" title={t('services')} count={services.length} hint={t('servicesHint')} footer={<>
      <div className="chips">{ideas.map(([name, everyMonths, everyMetres]) => <button key={name} type="button" className="pill" onClick={() => edit('carServices', undefined, { name: t(name), everyMonths, everyMetres, lastOdometerMetres: odometer(data) })}>+ {t(name)}</button>)}</div>
      {aside > 0 && <Line label={t('asideMonth')} value={money(aside)} tone="good" />}<small>{t('manualNote')}</small></>}>
      {services.map(({ s, due }) => <Row key={s.id} onOpen={() => edit('carServices', s)} title={s.name} end={<span className={TONE[due.status]}>{t(due.status)}</span>}
        sub={[due.date && `${t('due')} ${day(due.date)}`, due.metresLeft !== null && `${km(Math.abs(due.metresLeft))} km ${t(due.metresLeft < 0 ? 'over' : 'left')}`].filter(Boolean).join(' · ')}
        action={<button type="button" className="pill" aria-label={`${t('done')}: ${s.name}`} onClick={() => setDone(s)}>{t('done')}</button>} />)}
    </Section>
    {done && <Done service={done} onClose={() => setDone(null)} />}
  </div>;
}

/** Logs what was paid & starts the count again. */
function Done({ service, onClose }: { service: CarService; onClose: () => void }) {
  const { t, data, today, profile, store } = useBudget();
  const now = odometer(data);
  const [date, setDate] = useState(today), [reading, setReading] = useState(now ? String(now / 1000) : ''), [paid, setPaid] = useState(service.costMinor ? moneyInput(service.costMinor, profile.currencyExponent) : ''), [adds, setAdds] = useState(true), [error, setError] = useState('');
  const save = (e: FormEvent) => {
    e.preventDefault();
    const metres = reading.trim() ? parseMoney(reading, 3) : null, amount = parseMoney(paid || '0', profile.currencyExponent);
    if (amount === null || amount < 0) return setError('badMoney');
    if ((reading.trim() && !metres) || (service.everyMetres && !metres)) return setError('badNumber');
    if (metres && !readingFits(metres, date, data, service.id)) return setError('badReading');
    store.update('carServices', service.id, { lastDate: date, lastOdometerMetres: metres, ...(amount ? { costMinor: amount } : {}) });
    if (amount) {
      const kind = [t('Insurance renewal'), 'Insurance renewal'].includes(service.name) ? 'carInsurance' : 'maintenance';
      store.create('taxCosts', [{ id: crypto.randomUUID(), values: { kind, localDate: date, amountMinor: amount, workBps: 10000, paidBackMinor: 0, isOfficial: false, notes: service.name } }]);
      if (adds) store.create('transactions', [{ id: crypto.randomUUID(), values: { title: service.name, amountMinor: amount, type: 'expense', localDate: date, occurredAt: occurredAt(date, today), categoryId: null, cardId: null, toCardId: null, paymentMethod: 'debit', source: 'manual', importRef: null, notes: null } }]);
    }
    onClose();
  };
  return <Dialog title={service.name} t={t} onClose={onClose}><form onSubmit={save}><div className="fields">
    <div className="field"><label htmlFor="done-date">{t('date')}</label><input id="done-date" type="date" required max={today} value={date} onChange={(e) => setDate(e.target.value)} /></div>
    <div className="field"><label htmlFor="done-km">{t('dashboardKm')}</label><input id="done-km" inputMode="decimal" dir="ltr" value={reading} onChange={(e) => setReading(e.target.value)} /></div>
    <div className="field"><label htmlFor="done-paid">{t('totalPaid')}</label><input id="done-paid" inputMode="decimal" dir="ltr" value={paid} onChange={(e) => setPaid(e.target.value)} /></div>
    <label className="check"><input type="checkbox" checked={adds} onChange={(e) => setAdds(e.target.checked)} />{t('alsoAdd')}</label>
    <p role="status" className="error wide">{error && t(error)}</p>
  </div><footer><span className="grow" /><button type="button" onClick={onClose}>{t('cancel')}</button><button type="submit" className="primary">{t('save')}</button></footer></form></Dialog>;
}
