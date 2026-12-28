import { useState } from 'react';
import { useBudget } from '../context';
import { live, type Transaction } from '../model';
import { usePref } from '../prefs';
import { Line, Panel } from '../ui';

/** Stores bought from before, by name. Where they are isn't known, because places never sync. */
export function visited(list: Transaction[]) {
  const groups = new Map<string, { name: string; visits: number; total: number; last: string }>();
  for (const x of live(list)) {
    if (x.type !== 'expense') continue;
    const id = x.title.trim().toLowerCase(), g = groups.get(id) ?? { name: x.title.trim(), visits: 0, total: 0, last: '' };
    g.visits++; g.total += x.amountMinor;
    if (x.localDate > g.last) { g.last = x.localDate; g.name = x.title.trim(); }
    groups.set(id, g);
  }
  return [...groups.values()].map((g) => ({ ...g, average: Math.round(g.total / g.visits) })).sort((a, b) => b.visits - a.visits || b.last.localeCompare(a.last));
}
const KINDS: Record<string, string[]> = {
  goBackTitle: [], gasStop: ['Gas station', 'Costco gas', 'EV charging'], food: ['Cheap eats', 'Halal food', 'Shawarma', 'Pizza', 'Cafe'],
  groceries: ['Grocery store', 'No Frills', 'FreshCo', 'Food Basics', 'Walmart'], fun: ['Park', 'Movie theatre', 'Bowling', 'Museum', 'Arcade', 'Hiking trail'],
};
const COMPARE: Record<string, [string, string]> = { gasStop: ['gasBuddy', 'https://www.gasbuddy.com/home'], groceries: ['flipp', 'https://flipp.com'] };

export function Places() {
  const { t, data, money, summary } = useBudget();
  const [kind, setKind] = useState('goBackTitle'), [text, setText] = useState(''), [app, setApp] = usePref('maps', 'google');
  const link = (q: string) => (app === 'apple' ? `https://maps.apple.com/?q=${encodeURIComponent(q)}` : `https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(q)}`);
  const list = visited(data.transactions).slice(0, 30);
  return <>
    <div className="chips" role="group" aria-label={t('tool_places')}>{Object.keys(KINDS).map((k) => <button key={k} type="button" className={k === kind ? 'pill on' : 'pill'} aria-pressed={k === kind} onClick={() => setKind(k)}>{t(k)}</button>)}</div>
    <Panel title={t(kind)}>
      {summary.safeToSpendToday > 0 && <Line label={t('safeShort')} value={money(summary.safeToSpendToday)} tone="good" />}
      {kind === 'goBackTitle' ? list.length ? <ul className="links">{list.map((p) => <li key={p.name}><a href={link(p.name)} target="_blank" rel="noreferrer"><span><strong>{p.name}</strong><small>{p.visits}× · {t('about')} <bdi>{money(p.average)}</bdi> {t('aVisit')}</small></span><span aria-hidden>↗</span></a></li>)}</ul> : <p className="muted">{t('backHint')}</p>
        : <><form className="filters" onSubmit={(e) => { e.preventDefault(); if (text.trim()) window.open(link(text.trim()), '_blank', 'noreferrer'); }}><input type="search" aria-label={t('searchNearby')} placeholder={t('searchNearby')} value={text} onChange={(e) => setText(e.target.value)} /><button type="submit">{t('search')}</button></form>
          <ul className="links">{KINDS[kind].map((q) => <li key={q}><a href={link(q)} target="_blank" rel="noreferrer"><strong>{t(q)}</strong><span aria-hidden>↗</span></a></li>)}
            {COMPARE[kind] && <li><a href={COMPARE[kind][1]} target="_blank" rel="noreferrer"><strong>{t(COMPARE[kind][0])}</strong><span aria-hidden>↗</span></a></li>}</ul></>}
      <div className="field"><label htmlFor="map-app">{t('openIn')}</label><select id="map-app" value={app} onChange={(e) => setApp(e.target.value)}><option value="google">Google Maps</option><option value="apple">Apple Maps</option></select></div>
      <small>{t('placesNote')}</small>
    </Panel>
  </>;
}
