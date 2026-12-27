import { useState, type FormEvent } from 'react';
import { useBudget } from './context';
import { readingFits } from './car';
import { EMOJIS, startsAt } from './hangout';
import { PlaceSearch, WeatherLine } from './views/Friends';
import { FIELDS, HIDDEN, live, type Field, type Kind, type Records, type Values } from './model';
import { moneyInput, parseMoney } from './money';
import { Dialog } from './ui';

const COLORS = ['7C3AED', 'DB2777', 'DC2626', 'EA580C', 'CA8A04', '16A34A', '0D9488', '2563EB', '64748B'];
/** The local time a transaction happened: now for today, otherwise noon that day. */
export const occurredAt = (date: string, today: string) => (date === today ? new Date() : new Date(`${date}T12:00:00`)).toISOString();

export function RecordForm<K extends Kind>({ kind, record, preset, onClose }: { kind: K; record?: Records[K]; preset?: Values; onClose: () => void }) {
  const { t, data, profile, store, summary, today, remove } = useBudget();
  const exp = profile.currencyExponent;
  const fields = FIELDS[kind];
  const old = record as Values | undefined;
  const balance = kind === 'cards' && record ? summary.cardBalances[record.id] ?? 0 : null;

  const [draft, setDraft] = useState<Values>(() => Object.fromEntries(fields.map((f) => {
    let v = old ? old[f.key] : preset?.[f.key] ?? f.initial;
    if (f.key === 'anchorBalanceMinor' && balance !== null) v = balance;
    if ((f.key === 'localDate' || f.key === 'lastDate') && !old) v = today;
    if (f.kind === 'money') return [f.key, v === null || (!old && v === 0) ? '' : moneyInput(v as number, exp)];
    if (f.kind === 'percent') return [f.key, !v ? '' : String((v as number) / 100)];
    if (f.kind === 'hours') return [f.key, v ? String(+((v as number) / 60).toFixed(2)) : ''];
    if (f.kind === 'km' || f.kind === 'litres') return [f.key, v ? String((v as number) / 1000) : ''];
    if (f.kind === 'job') return [f.key, v || live(data.jobs)[0]?.id || ''];
    if (f.kind === 'bool' || f.kind === 'hidden') return [f.key, v];
    return [f.key, v === null ? '' : String(v)];
  })));
  const [adds, setAdds] = useState(true);
  const canAdd = !record && ['fillUps', 'payEntries', 'taxCosts'].includes(kind);
  const [errors, setErrors] = useState<Record<string, string>>({});
  const set = (key: string, v: unknown) => { setDraft((d) => ({ ...d, [key]: v })); setErrors(({ [key]: _, ...rest }) => rest); };
  const shown = fields.filter((f) => !f.show || f.show(draft));

  function read(f: Field): { value?: unknown; error?: string } {
    const raw = draft[f.key];
    if (f.kind === 'bool' || f.kind === 'hidden') return { value: raw };
    const s = String(raw ?? '').trim();
    if (f.kind === 'money' || f.kind === 'percent') {
      if (!s && f.initial === 0) return { value: 0 };
      const n = parseMoney(s, f.kind === 'money' ? exp : 2);
      if (n === null) return { error: 'badMoney' };
      return n < (f.min ?? 0) || n > (f.max ?? 9e12) ? { error: 'badRange' } : { value: n };
    }
    if (['hours', 'km', 'litres'].includes(f.kind)) {
      if (!s && f.initial === null) return f.required ? { error: 'needText' } : { value: null };
      const n = s ? parseMoney(s, f.kind === 'hours' ? 2 : 3) : 0;
      if (n === null) return { error: 'badNumber' };
      const value = f.kind === 'hours' ? Math.round(n * 0.6) : n;
      return value < (f.min ?? 0) || value > f.max! ? { error: 'badRange' } : { value };
    }
    if (!s) return f.required ? { error: 'needText' } : { value: null };
    if (f.kind === 'day') { const n = Number(s); return Number.isInteger(n) && n >= f.min! && n <= f.max! ? { value: n } : { error: 'badRange' }; }
    if (f.kind === 'last4') return /^\d{4}$/.test(s) ? { value: s } : { error: 'badDigits' };
    return { value: s };
  }

  function submit(e: FormEvent) {
    e.preventDefault();
    const values: Values = {}, bad: Record<string, string> = {};
    for (const f of fields) {
      if (!shown.includes(f)) { values[f.key] = f.initial; continue; }
      const r = read(f);
      if (r.error) bad[f.key] = r.error; else values[f.key] = r.value;
    }
    if (kind === 'bills' && (values.reimbursementMinor as number) > (values.amountMinor as number)) bad.reimbursementMinor = 'badReimburse';
    if (values.type === 'transfer' && values.cardId === values.toCardId) bad.toCardId = 'badTransfer';
    if (kind === 'payEntries' && (values.takenOffMinor as number) > (values.earnedMinor as number)) bad.takenOffMinor = 'badTakenOff';
    const reading = (values.odometerMetres ?? values.lastOdometerMetres) as number | null | undefined;
    if (reading && !readingFits(reading, (values.localDate ?? values.lastDate) as string, data, record?.id)) bad[kind === 'fillUps' ? 'odometerMetres' : 'lastOdometerMetres'] = 'badReading';
    if (kind === 'carServices' && !values.everyMonths && !(values.everyMetres && values.lastOdometerMetres)) bad[values.everyMetres ? 'lastOdometerMetres' : 'everyMonths'] = values.everyMetres ? 'needText' : 'needEvery';
    if (kind === 'taxCosts' && (values.paidBackMinor as number) > (values.amountMinor as number)) bad.paidBackMinor = 'badPaidBack';
    if (Object.keys(bad).length) {
      setErrors(bad);
      (e.currentTarget as HTMLFormElement).querySelector<HTMLElement>(`[name="${fields.find((f) => bad[f.key])!.key}"]`)?.focus();
      return;
    }
    if (kind === 'transactions' && values.localDate !== old?.localDate) values.occurredAt = occurredAt(values.localDate as string, today);
    if (kind === 'cards') {
      if (balance !== null && values.anchorBalanceMinor === balance) delete values.anchorBalanceMinor;
      else values.anchorAt = new Date().toISOString();
    }
    const id = record?.id ?? crypto.randomUUID();
    if (kind === 'receipts') saveTaxCost(id, values);
    if (kind === 'fillUps') saveTaxCost(id, { taxKind: 'gas', localDate: values.localDate, amountMinor: values.totalMinor, store: null });
    if (canAdd && adds) addToBudget(values);
    if (record) {
      const changes = Object.fromEntries(Object.entries(values).filter(([k, v]) => v !== old![k] || k === 'anchorBalanceMinor'));
      if (Object.keys(changes).length) store.update(kind, record.id, changes);
    } else store.create(kind, [{ id, values: { ...HIDDEN[kind], ...values } }]);
    onClose();
  }

  /** A receipt that counts for taxes has a matching tax cost with the same ID. */
  function saveTaxCost(id: string, r: Values) {
    const cost = data.taxCosts.find((c) => c.id === id);
    const same = { kind: r.taxKind, localDate: r.localDate, amountMinor: r.amountMinor };
    if (!r.taxKind) { if (cost && !cost.deletedAt) store.setDeleted('taxCosts', id, true); return; }
    if (!cost) return store.create('taxCosts', [{ id, values: { ...same, workBps: 10000, paidBackMinor: 0, isOfficial: false, notes: r.store } }]);
    if (cost.deletedAt) store.setDeleted('taxCosts', id, false);
    store.update('taxCosts', id, { ...same, paidBackMinor: Math.min(cost.paidBackMinor, r.amountMinor as number) });
  }

  function addToBudget(v: Values) {
    const income = kind === 'payEntries';
    const amountMinor = (income ? (v.earnedMinor as number) - (v.takenOffMinor as number) : v.totalMinor ?? v.amountMinor) as number;
    if (amountMinor <= 0) return;
    const title = income ? data.jobs.find((j) => j.id === v.jobId)?.name ?? t('pay') : t(kind === 'fillUps' ? 'gas' : v.kind as string);
    store.create('transactions', [{ id: crypto.randomUUID(), values: {
      title, amountMinor, type: income ? 'income' : 'expense', localDate: v.localDate, occurredAt: occurredAt(v.localDate as string, today),
      categoryId: null, cardId: null, toCardId: null, paymentMethod: 'debit', source: 'manual', importRef: null, notes: null } }]);
  }

  const control = (f: Field) => {
    const common = { id: f.key, name: f.key, 'aria-invalid': !!errors[f.key], 'aria-describedby': errors[f.key] || f.hint ? `${f.key}-note` : undefined };
    const value = String(draft[f.key] ?? '');
    const change = (e: { target: { value: string } }) => set(f.key, e.target.value);
    switch (f.kind) {
      case 'long': return <textarea {...common} rows={2} maxLength={f.max} value={value} onChange={change} />;
      case 'select': return <select {...common} value={value} onChange={change}>{f.options!.map((o) => <option key={o} value={o}>{t(!o ? 'none' : o === 'card' ? 'byCard' : o)}</option>)}</select>;
      case 'category': return <select {...common} value={value} onChange={change}><option value="">{t('uncategorized')}</option>{live(data.categories).map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}</select>;
      case 'card': return <select {...common} value={value} onChange={change}><option value="">{t('none')}</option>{live(data.cards).map((c) => <option key={c.id} value={c.id}>{c.nickname}{c.last4 ? ` ••${c.last4}` : ''}</option>)}</select>;
      case 'job': return <select {...common} value={value} onChange={change}>{live(data.jobs).map((j) => <option key={j.id} value={j.id}>{j.name}</option>)}</select>;
      case 'time': return <input {...common} type="time" value={value} onChange={change} />;
      case 'place': return <input {...common} maxLength={f.max} value={value} onChange={(e) => { change(e); set('latE2', null); set('lonE2', null); }} autoComplete="off" />;
      case 'date': return <input {...common} type="date" value={value} onChange={change} />;
      case 'text': return <input {...common} maxLength={f.max} value={value} onChange={change} autoComplete="off" />;
      case 'last4': return <input {...common} inputMode="numeric" maxLength={4} value={value} onChange={change} autoComplete="off" />;
      default: return <input {...common} inputMode={f.min! < 0 ? 'text' : 'decimal'} dir="ltr" value={value} onChange={change} autoComplete="off" placeholder={f.kind === 'money' ? moneyInput(0, exp) : ['percent', 'hours', 'km', 'litres'].includes(f.kind) ? '0' : ''} />;
    }
  };

  return (
    <Dialog title={`${t(record ? 'edit' : 'add')} ${t(`one_${kind}`)}`} t={t} onClose={onClose}>
      <form onSubmit={submit} noValidate>
        <div className="fields">
          {shown.map((f) => {
            const label = f.key === 'cardId' && draft.type === 'transfer' ? t('fromCard') : t(f.label);
            if (f.kind === 'bool') return <label key={f.key} className="check"><input type="checkbox" checked={draft[f.key] === true} onChange={(e) => set(f.key, e.target.checked)} />{label}</label>;
            if (f.kind === 'color') return (
              <fieldset key={f.key} className="swatches"><legend>{label}</legend>
                {COLORS.map((c, i) => <input key={c} type="radio" name="color" aria-label={`${label} ${i + 1}`} style={{ background: `#${c}` }} checked={draft.color === c} onChange={() => set('color', c)} />)}
              </fieldset>);
            if (f.kind === 'hidden') return null;
            if (f.kind === 'emoji') return (
              <fieldset key={f.key} className="emojis"><legend>{label}</legend>
                {EMOJIS.map((x) => <label key={x}><input type="radio" name={f.key} checked={draft[f.key] === x} onChange={() => set(f.key, x)} /><span>{x}</span></label>)}
              </fieldset>);
            if (f.kind === 'place') return (
              <div key={f.key} className="field wide"><label htmlFor={f.key}>{label}<small> ({t('optional')})</small></label>{control(f)}
                <PlaceSearch query={String(draft.place ?? '')} onPick={(p) => setDraft((d) => ({ ...d, place: p.name, latE2: p.latE2, lonE2: p.lonE2 }))} />
                <WeatherLine latE2={draft.latE2 as number | null} lonE2={draft.lonE2 as number | null} at={startsAt(draft as { localDate: string; localTime: string })} pickTime={(time) => set('localTime', time)} />
              </div>);
            const note = errors[f.key] ?? f.hint;
            return (
              <div key={f.key} className="field">
                <label htmlFor={f.key}>{label}{!f.required && ['text', 'long', 'last4', 'day', 'date', 'km'].includes(f.kind) && <small> ({t('optional')})</small>}</label>
                {control(f)}
                {note && <small id={`${f.key}-note`} className={errors[f.key] ? 'error' : ''}>{t(note)}</small>}
              </div>);
          })}
          {canAdd && <label className="check"><input type="checkbox" checked={adds} onChange={(e) => setAdds(e.target.checked)} />{t('alsoAdd')}</label>}
        </div>
        <footer>
          {record && <button type="button" className="danger" onClick={() => { remove(kind, record.id); onClose(); }}>{t('delete')}</button>}
          <span className="grow" />
          <button type="button" onClick={onClose}>{t('cancel')}</button>
          <button type="submit" className="primary">{t('save')}</button>
        </footer>
      </form>
    </Dialog>
  );
}
