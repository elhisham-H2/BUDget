import { useEffect, useState } from 'react';
import { useBudget } from '../context';
import { addDays } from '../dates';
import { goldPrices, gram, KARATS, savedGold } from '../gold';
import { parseMoney } from '../money';
import { Panel } from '../ui';

const CODES = ['CAD', 'USD', 'EUR', 'GBP', 'AED', 'SAR', 'OMR', 'KWD', 'INR', 'PKR'];
export function Gold() {
  const { t, today, profile, summary } = useBudget();
  const [[now, month, year], setPrices] = useState(savedGold), [code, setCode] = useState(profile.currency), [text, setText] = useState(''), [karat, setKarat] = useState(24);
  useEffect(() => { let on = true; void goldPrices(today, (n) => addDays(today, -n)).then((p) => on && setPrices(p)); return () => { on = false; }; }, [today]);
  const price = gram(now, code), amount = parseMoney(text, 2);
  const move = (label: string, old: typeof now) => { const was = gram(old, code); if (!was || !price) return null; const p = (price / was - 1) * 100; return <span className={p < 0 ? 'bad' : 'good'}>{p < 0 ? '↘' : '↗'} {label} {p > 0 ? '+' : ''}{p.toFixed(1)}%</span>; };
  return <Panel title={t('gold')}>
    <div className="line"><div><div className="verdict"><bdi>{price ? new Intl.NumberFormat('en-CA', { style: 'currency', currency: code }).format(price) : '—'}</bdi></div><small>{t('pureGram')}</small></div>
      <select className="year" aria-label={t('currency')} value={code} onChange={(e) => setCode(e.target.value)}>{[...new Set([profile.currency, ...CODES])].map((c) => <option key={c}>{c}</option>)}</select></div>
    <p className="moves">{move(t('days30'), month)}{move(t('year1'), year)}</p>
    <small>{now ? `${t('marketFrom')} ${now.date}` : t('goldOffline')}</small>
    {price && <div className="buy"><strong>{t('wouldBuy')}</strong>
      <div className="chips">{[50, 100, 500, 1000].map((n) => <button key={n} type="button" className="pill" onClick={() => setText(String(n))}>{n}</button>)}</div>
      <div className="filters"><input aria-label={`${t('amount')} (${code})`} placeholder={code} inputMode="decimal" dir="ltr" value={text} onChange={(e) => setText(e.target.value)} /><select aria-label={t('purity')} value={karat} onChange={(e) => setKarat(Number(e.target.value))}>{KARATS.map((k) => <option key={k} value={k}>{k}K</option>)}</select></div>
      {amount && amount > 0 ? <div aria-live="polite"><p className="verdict"><bdi>≈ {(amount / 100 / (price * karat / 24)).toFixed(2)} g</bdi></p>
        {code === profile.currency && summary.budget > 0 && <p className={amount * 10 ** (profile.currencyExponent - 2) <= summary.remaining ? 'good' : 'warn'}>{t(amount * 10 ** (profile.currencyExponent - 2) <= summary.remaining ? 'fitsBudget' : 'overBudget')}</p>}
        <small>{t('shopsCharge')}</small></div> : null}
    </div>}
  </Panel>;
}
