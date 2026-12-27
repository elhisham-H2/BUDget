import { useEffect, useState } from 'react';
import { useBudget } from '../context';
import { advice, findPlaces, forecast, invite, picture, startsAt, tooFar, type Place, type Weather } from '../hangout';
import { addDays } from '../dates';
import { live, type Hangout } from '../model';
import { Row, Section } from '../ui';

export function WeatherLine({ latE2, lonE2, at, pickTime }: { latE2: number | null; lonE2: number | null; at: number; pickTime?: (time: string) => void }) {
  const { t, profile } = useBudget();
  const [found, setFound] = useState<{ key: string; weather: Weather | null } | null>(null);
  const key = `${latE2}|${lonE2}|${at}`, ready = latE2 !== null && lonE2 !== null && Number.isFinite(at);
  useEffect(() => {
    if (!ready) return;
    let on = true;
    forecast(latE2, lonE2, at).then((weather) => { if (on) setFound({ key, weather }); });
    return () => { on = false; };
  }, [key]);
  const clock = (time: number) => new Date(time).toLocaleTimeString(profile.language === 'ar' ? 'ar-u-nu-latn' : 'en-CA', { hour: 'numeric', minute: '2-digit' });
  if (!ready) return <p className="muted weather">{t('pickPlace')}</p>;
  if (tooFar(at)) return <p className="muted weather">{t('forecastLater')}</p>;
  if (found?.key !== key) return <p className="muted weather">…</p>;
  const w = found.weather;
  if (!w) return <p className="muted weather">{t('noForecast')}</p>;
  return <div className="weather" role="status"><span className="sky" aria-hidden>{picture(w)}</span><div><strong><bdi>{Math.round(w.hour.temperature)}°C</bdi></strong> <small>{t(advice(w))}</small>
    {w.dry !== null && (pickTime
      ? <button type="button" className="pill" onClick={() => { const d = new Date(w.dry!); pickTime(`${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`); }}>{t('drierAt')} {clock(w.dry)}</button>
      : <small> {t('drierAt')} {clock(w.dry)}</small>)}
    <small><a href="https://www.met.no/en" target="_blank" rel="noreferrer">{t('fromMet')}</a></small></div></div>;
}

export function PlaceSearch({ query, onPick }: { query: string; onPick: (p: Place) => void }) {
  const { t, profile } = useBudget();
  const [list, setList] = useState<Place[] | null>(null), [note, setNote] = useState(''), [busy, setBusy] = useState(false);
  const find = async () => {
    setBusy(true); setNote('');
    try { const found = await findPlaces(query, profile.language); setList(found); if (!found.length) setNote('noMatch'); } catch { setList(null); setNote('network_'); }
    setBusy(false);
  };
  return <><button type="button" className="pill" disabled={!query.trim() || busy} onClick={find}>{t('findPlace')}</button>
    <div role="status">{note && <small>{t(note)}</small>}
      {!!list?.length && <><ul className="places">{list.map((p, i) => <li key={i}><button type="button" onClick={() => { onPick(p); setList(null); }}><strong>{p.name}</strong><small>{p.where}</small></button></li>)}</ul>
        <small><a href="https://www.openstreetmap.org/copyright" target="_blank" rel="noreferrer">© OpenStreetMap</a></small></>}</div></>;
}

export function Friends() {
  const { t, money, data, today, edit, say, profile } = useBudget();
  const plans = live(data.hangouts).filter((h) => h.localDate >= addDays(today, -1)).sort((a, b) => startsAt(a) - startsAt(b));
  const when = (h: Hangout, weekday: 'short' | 'long') => new Date(startsAt(h)).toLocaleString(profile.language === 'ar' ? 'ar-u-nu-latn' : 'en-CA', { weekday, month: weekday, day: 'numeric', hour: 'numeric', minute: '2-digit' });
  const send = async (h: Hangout) => {
    const text = invite(h, when(h, 'long'), t('youIn'));
    try { if (navigator.share) await navigator.share({ text }); else { await navigator.clipboard.writeText(text); say(t('copied')); } }
    catch (e) { if ((e as Error).name !== 'AbortError') say(t('failedSend')); }
  };
  return <Section kind="hangouts" title={t('plans')} count={plans.length} hint={t('plansHint')}>
    {plans.map((h) => <Row key={h.id} onOpen={() => edit('hangouts', h)} title={`${h.emoji} ${h.title}`} sub={[when(h, 'short'), h.place].filter(Boolean).join(' · ')} end={h.budgetMinor ? money(h.budgetMinor) : ''}
      action={<button type="button" className="pill" aria-label={`${t('send')}: ${h.title}`} onClick={() => send(h)}>{t('send')}</button>}><WeatherLine latE2={h.latE2} lonE2={h.lonE2} at={startsAt(h)} /></Row>)}
  </Section>;
}
