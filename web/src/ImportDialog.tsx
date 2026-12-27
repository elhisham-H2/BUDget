import { useEffect, useMemo, useState } from 'react';
import { useBudget } from './context';
import { guessMapping, identify, parseCsv, readRows, type DateOrder, type Mapping } from './csv';
import { live } from './model';
import { occurredAt } from './RecordForm';
import { Dialog } from './ui';

export function ImportDialog({ onClose }: { onClose: () => void }) {
  const { t, data, profile, store, today, money, day, say } = useBudget();
  const [table, setTable] = useState<string[][] | null>(null);
  const [map, setMap] = useState<Mapping | null>(null);
  const [cardId, setCardId] = useState('');
  const [error, setError] = useState('');
  const [found, setFound] = useState<Awaited<ReturnType<typeof identify>>>([]);
  const read = useMemo(() => (table && map ? readRows(table, map, profile.currencyExponent) : null), [table, map, profile.currencyExponent]);

  useEffect(() => {
    let current = true;
    setFound([]);
    if (read) void identify(store.uid, cardId || null, read.rows).then((r) => { if (current) setFound(r); });
    return () => { current = false; };
  }, [read, cardId, store.uid]);

  const existing = useMemo(() => new Set(data.transactions.map((x) => x.id)), [data.transactions]);
  const fresh = found.filter((r) => !existing.has(r.id));

  async function choose(file?: File) {
    setError(''); setTable(null);
    if (!file) return;
    const rows = file.size <= 5_000_000 ? parseCsv(await file.text()) : [];
    if (!rows.length) { setError(t('tooBig')); return; }
    setTable(rows); setMap(guessMapping(rows));
  }
  function save() {
    store.create('transactions', fresh.map((r) => ({
      id: r.id,
      values: {
        title: r.description.slice(0, 120), amountMinor: Math.abs(r.amount), type: r.amount < 0 ? 'expense' : 'income', localDate: r.date,
        occurredAt: occurredAt(r.date, today), categoryId: null, cardId: cardId || null, toCardId: null, paymentMethod: 'card',
        source: 'import', importRef: r.importRef, notes: null,
      },
    })));
    say(`${t('imported')}: ${fresh.length}`);
    onClose();
  }
  const width = table ? Math.max(...table.slice(0, 50).map((r) => r.length)) : 0;
  const column = (key: 'date' | 'description' | 'amount' | 'debit' | 'credit', label: string) => (
    <div className="field"><label htmlFor={`map-${key}`}>{t(label)}</label>
      <select id={`map-${key}`} value={map![key]} onChange={(e) => setMap({ ...map!, [key]: Number(e.target.value) })}>
        <option value={-1}>{t('separateColumns')}</option>
        {Array.from({ length: width }, (_, i) => <option key={i} value={i}>{(map!.header && table![0][i]) || `${t('column')} ${i + 1}`}</option>)}
      </select></div>
  );
  return (
    <Dialog title={t('import')} t={t} onClose={onClose}>
      <div className="fields">
        <p className="muted wide">{t('importHelp')}</p>
        <div className="field wide"><label htmlFor="csv">{t('file')}</label><input id="csv" type="file" accept=".csv,text/csv" onChange={(e) => void choose(e.target.files?.[0])} />{error && <small className="error">{error}</small>}</div>
        {table && map && <>
          <div className="field wide"><label htmlFor="import-card">{t('card')}</label><select id="import-card" value={cardId} onChange={(e) => setCardId(e.target.value)}><option value="">{t('none')}</option>{live(data.cards).map((c) => <option key={c.id} value={c.id}>{c.nickname}</option>)}</select></div>
          {column('date', 'date')}
          <div className="field"><label htmlFor="order">{t('dateOrder')}</label><select id="order" value={map.order} onChange={(e) => setMap({ ...map, order: e.target.value as DateOrder })}><option value="mdy">MM/DD/YYYY, YYYY-MM-DD</option><option value="dmy">DD/MM/YYYY, YYYY-MM-DD</option></select></div>
          {column('description', 'title')}{column('amount', 'amount')}
          {map.amount < 0 && <>{column('debit', 'moneyOut')}{column('credit', 'moneyIn')}</>}
          <label className="check"><input type="checkbox" checked={map.header} onChange={(e) => setMap({ ...map, header: e.target.checked })} />{t('hasHeader')}</label>
          <label className="check"><input type="checkbox" checked={map.flip} onChange={(e) => setMap({ ...map, flip: e.target.checked })} />{t('flip')}</label>
          <div className="wide" aria-live="polite">
            <strong>{fresh.length} {t('newRows')}</strong>{found.length > fresh.length && ` · ${found.length - fresh.length} ${t('already')}`}{read!.bad.length > 0 && <span className="error"> · {read!.bad.length} {t('unread')}</span>}
          </div>
          {fresh.length > 0 && <div className="wide"><small>{t('preview')}</small>
            <table><tbody>{fresh.slice(0, 6).map((r) => <tr key={r.id}><td>{day(r.date)}</td><td><bdi>{r.description}</bdi></td><td>{t(r.amount < 0 ? 'expense' : 'income')}</td><td className="end"><bdi>{money(Math.abs(r.amount))}</bdi></td></tr>)}</tbody></table></div>}
        </>}
      </div>
      <footer><span className="grow" /><button type="button" onClick={onClose}>{t('cancel')}</button><button type="button" className="primary" disabled={!fresh.length} onClick={save}>{t('importNow')} {fresh.length || ''}</button></footer>
    </Dialog>
  );
}
