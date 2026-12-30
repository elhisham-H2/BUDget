import { useState, type FormEvent } from 'react';
import { useBudget } from '../context';
import { PRAYERS, prayerTimes } from '../faith';
import { advice, feelsLike, hoursAt, moon, picture, type Hour } from '../hangout';
import { cleanHandle, courseMark, fill, load, needed, newId, nextClass, NO_LISTS, readClasses, readItem, STAGES, type Business as Shop, type ClassTime, type Client, type Lists } from '../life';
import { usePref } from '../prefs';
import { Bar, Line, Panel } from '../ui';
import { useLoad } from './Everyday';
import { AreaButton, useArea } from './Faith';

/** English & Arabic side by side, for words only these pages use. */
export function useWords() {
  const { profile } = useBudget(), ar = profile.language === 'ar';
  return { w: (en: string, arabic: string) => (ar ? arabic : en), locale: ar ? 'ar-u-nu-latn' : 'en-CA' };
}
/** Kept in this browser for this account. It isn't sent anywhere. */
export function useMine<T extends object>(name: string, empty: T): [T, (edit: (old: T) => T) => void] {
  const { profile } = useBudget(), [text, save] = usePref(`mine.${profile.createdAt}.${name}`), value = load(text, empty);
  return [value, (edit) => save(JSON.stringify(edit(value)))];
}
function Tabs<K extends string>({ list, on, pick }: { list: [K, string][]; on: K; pick: (k: K) => void }) {
  return <div className="chips" role="group">{list.map(([k, name]) => <button key={k} type="button" className={k === on ? 'chip on' : 'chip'} aria-pressed={k === on} onClick={() => pick(k)}>{name}</button>)}</div>;
}
const value = (e: FormEvent<HTMLFormElement>) => { e.preventDefault(); const form = e.currentTarget, all = Object.fromEntries(new FormData(form)) as Record<string, string>; form.reset(); return all; };

// Weather

type Kind = 'temperature' | 'rain' | 'wind' | 'uv' | 'humidity' | 'clouds' | 'pressure';
const read = (k: Kind, h: Hour) => (k === 'pressure' ? h.pressure === undefined ? undefined : h.pressure / 10 : h[k]);
const say = (k: Kind, v: number) => (k === 'temperature' ? `${Math.round(v)}°` : k === 'rain' ? `${v.toFixed(1)} mm` : k === 'wind' ? `${Math.round(v)} km/h` : k === 'uv' ? `${Math.round(v)}` : k === 'pressure' ? `${v.toFixed(1)} kPa` : `${Math.round(v)}%`);

function WeatherChart({ hours, title, reset }: { hours: Hour[]; title: string; reset?: () => void }) {
  const { w, locale } = useWords(), [kind, setKind] = useState<Kind>('temperature'), [at, setAt] = useState<number | null>(null);
  const names: [Kind, string][] = [['temperature', w('Temperature', 'الحرارة')], ['rain', w('Rain & snow', 'المطر والثلج')], ['wind', w('Wind', 'الرياح')], ['uv', w('UV index', 'مؤشر الأشعة')], ['humidity', w('Humidity', 'الرطوبة')], ['clouds', w('Clouds', 'الغيوم')], ['pressure', w('Pressure', 'الضغط')]];
  const list = hours.filter((h) => read(kind, h) !== undefined), main = list.map((h) => read(kind, h)!), other = kind === 'temperature' ? list.map(feelsLike) : kind === 'wind' && list.every((h) => h.gust !== undefined) ? list.map((h) => h.gust!) : null;
  if (list.length < 2) return null;
  const all = [...main, ...(other ?? [])], free = kind === 'temperature' || kind === 'pressure', low = free ? Math.min(...all) - (kind === 'pressure' ? 0.3 : 2) : 0, high = Math.max(Math.max(...all) + (free ? (kind === 'pressure' ? 0.3 : 2) : 0), low + (kind === 'rain' ? 2 : kind === 'uv' ? 4 : 1));
  const t0 = list[0].time, span = list.at(-1)!.time - t0, X = (h: Hour) => ((h.time - t0) / span) * 320, Y = (v: number) => 150 - ((v - low) / (high - low)) * 140;
  const line = (values: number[]) => values.map((v, i) => `${i ? 'L' : 'M'}${X(list[i]).toFixed(1)} ${Y(v).toFixed(1)}`).join(''), i = at === null ? -1 : Math.min(at, list.length - 1);
  const move = (x: number, box: DOMRect) => { const time = t0 + Math.min(1, Math.max(0, (x - box.left) / box.width)) * span; setAt(list.reduce((best, h, k) => (Math.abs(h.time - time) < Math.abs(list[best].time - time) ? k : best), 0)); };
  const when = (h: Hour) => new Date(h.time).toLocaleString(locale, { weekday: 'short', hour: 'numeric' });
  return <section className="panel tool wide-panel"><header><h2>{title}</h2>{reset && <button type="button" className="quiet" onClick={reset}>{w('Next 24 hours', '24 ساعة القادمة')}</button>}</header>
    <div aria-live="polite"><p className="verdict"><bdi>{i >= 0 ? `${say(kind, main[i])}${kind === 'temperature' ? ` · ${w('Feels', 'المحسوسة')} ${say(kind, other![i])}` : other ? ` · ${w('Gusts', 'هبات')} ${say(kind, other[i])}` : ''}` : kind === 'rain' ? say(kind, main.reduce((a, b) => a + b, 0)) : `${say(kind, Math.min(...main))} – ${say(kind, Math.max(...main))}`}</bdi></p>
      <small>{i >= 0 ? when(list[i]) : w('Slide across to see any hour.', 'مرّر لترى أي ساعة.')}</small></div>
    <svg className="wx" viewBox="0 0 320 172" role="img" aria-label={names.find(([k]) => k === kind)![1]} onPointerMove={(e) => move(e.clientX, e.currentTarget.getBoundingClientRect())} onPointerDown={(e) => move(e.clientX, e.currentTarget.getBoundingClientRect())} onPointerLeave={() => setAt(null)}>
      {kind === 'rain' ? main.map((v, k) => <rect key={k} x={X(list[k]) - 4} y={Y(Math.max(v, 0.03))} width="8" height={150 - Y(Math.max(v, 0.03))} rx="4" />) : <><path className="fill" d={`${line(main)}L320 150L0 150Z`} /><path className="line-main" d={line(main)} /></>}
      {other && <path className="line-other" d={line(other)} />}
      {i >= 0 && <><path className="line-now" d={`M${X(list[i])} 0V150`} /><circle cx={X(list[i])} cy={Y(main[i])} r="5" /></>}
      {[0, 1, 2, 3].map((k) => { const h = list[Math.round((k * (list.length - 1)) / 3)]; return <text key={k} x={X(h)} y="168" textAnchor={k === 0 ? 'start' : k === 3 ? 'end' : 'middle'}>{new Date(h.time).toLocaleTimeString(locale, { hour: 'numeric' })}</text>; })}
    </svg>
    {other && <small>{kind === 'wind' ? w('The dotted line is gusts.', 'الخط المنقط للهبات.') : w('The dotted line is what it feels like.', 'الخط المنقط للحرارة المحسوسة.')}</small>}
    <Tabs list={names.filter(([k]) => hours.some((h) => read(k, h) !== undefined))} on={kind} pick={(k) => { setKind(k); setAt(null); }} />
  </section>;
}
const Tile = ({ name, big, note }: { name: string; big: string; note: string }) => <div className="wx-tile"><small>{name}</small><strong><bdi>{big}</bdi></strong><span>{note}</span></div>;

export function Weather() {
  const { t } = useBudget(), { w, locale } = useWords(), { area, note, find } = useArea(), [day, setDay] = useState('');
  const { data: hours, failed } = useLoad<Hour[]>(() => hoursAt(Math.round(area!.lat * 100), Math.round(area!.lon * 100)), area ? `${area.lat},${area.lon}` : '');
  const coming = (hours ?? []).filter((h) => h.time > Date.now() - 36e5), now = coming[0], next = coming.slice(0, 24);
  const days = [...Map.groupBy(coming, (h) => new Date(h.time).toDateString()).entries()], shown = days.find(([d]) => d === day)?.[1];
  const m = moon(Date.now()), later = coming[3]?.pressure, trend = later === undefined || now?.pressure === undefined ? 0 : later - now.pressure;
  const temps = coming.map((h) => h.temperature), low = Math.min(...temps), high = Math.max(...temps, low + 1);
  return <div className="columns">
    <Panel title={t('tool_weather')}>
      {now && <div aria-live="polite"><p className="wx-now">{picture({ hour: now, dry: null })} <bdi>{Math.round(now.temperature)}°</bdi></p><p className="verdict">{w('Feels like', 'المحسوسة')} <bdi>{Math.round(feelsLike(now))}°</bdi></p><p>{t(advice({ hour: now, dry: null }))}</p>
        <div className="hours">{next.map((h) => <span key={h.time}><small>{new Date(h.time).toLocaleTimeString(locale, { hour: 'numeric' })}</small><b>{picture({ hour: h, dry: null })}</b><bdi>{Math.round(h.temperature)}°</bdi></span>)}</div></div>}
      {failed && <p role="status">{t('noWeather')}</p>}
      <p><AreaButton note={note} find={find} again={!!area} /></p><small>MET Norway</small>
    </Panel>
    {now && <WeatherChart key={day} hours={shown && shown.length > 1 ? shown : next} title={shown ? new Date(shown[0].time).toLocaleDateString(locale, { weekday: 'long' }) : w('Next 24 hours', '24 ساعة القادمة')} reset={shown && (() => setDay(''))} />}
    {days.length > 0 && <Panel title={t('thisWeek')}>{days.map(([d, list]) => { const x = list.map((h) => h.temperature), a = Math.min(...x), b = Math.max(...x), noon = list.reduce((p, q) => (Math.abs(new Date(q.time).getHours() - 13) < Math.abs(new Date(p.time).getHours() - 13) ? q : p));
      return <button key={d} type="button" className={d === day ? 'wx-day on' : 'wx-day'} aria-pressed={d === day} onClick={() => setDay(d === day ? '' : d)}><span>{new Date(list[0].time).toLocaleDateString(locale, { weekday: 'short' })}</span><span>{picture({ hour: noon, dry: null })}</span><bdi>{Math.round(a)}°</bdi><i dir="ltr"><b style={{ marginLeft: `${((a - low) / (high - low)) * 100}%`, width: `${Math.max(6, ((b - a) / (high - low)) * 100)}%` }} /></i><bdi>{Math.round(b)}°</bdi></button>; })}</Panel>}
    {now && <section className="wx-grid" aria-label={w('Right now', 'الآن')}>
      {now.uv !== undefined && <Tile name={w('UV index', 'مؤشر الأشعة')} big={`${Math.round(now.uv)}`} note={Math.max(...next.map((h) => h.uv ?? 0)) >= 3 ? w('Wear sunscreen today.', 'ضع واقي الشمس اليوم.') : w('Low', 'منخفض')} />}
      <Tile name={w('Wind', 'الرياح')} big={`${Math.round(now.wind)} km/h`} note={`${now.from === undefined ? '' : `${w('From', 'من')} ${['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'][Math.round(now.from / 45) % 8]}`}${now.gust === undefined ? '' : ` · ${w('Gusts', 'هبات')} ${Math.round(now.gust)}`}`} />
      <Tile name={w('Rain & snow', 'المطر والثلج')} big={`${next.reduce((n, h) => n + h.rain, 0).toFixed(1)} mm`} note={w('Over the next 24 hours', 'خلال 24 ساعة القادمة')} />
      <Tile name={w('Moon', 'القمر')} big={['🌑', '🌒', '🌓', '🌔', '🌕', '🌖', '🌗', '🌘'][Math.round(m * 8) % 8]} note={`${Math.round(((1 - Math.cos(m * 2 * Math.PI)) / 2) * 100)}%`} />
      {now.humidity !== undefined && <Tile name={w('Humidity', 'الرطوبة')} big={`${Math.round(now.humidity)}%`} note={now.dew === undefined ? '' : `${w('Dew point', 'نقطة الندى')} ${Math.round(now.dew)}°`} />}
      {now.pressure !== undefined && <Tile name={w('Pressure', 'الضغط')} big={`${(now.pressure / 10).toFixed(1)} kPa`} note={trend > 1 ? w('Rising', 'يرتفع') : trend < -1 ? w('Falling', 'ينخفض') : w('Steady', 'مستقر')} />}
      {now.clouds !== undefined && <Tile name={w('Clouds', 'الغيوم')} big={`${Math.round(now.clouds)}%`} note={(now.fog ?? 0) >= 20 ? w('Fog', 'ضباب') : w('No fog', 'لا ضباب')} />}
      <Tile name={w('Feels like', 'المحسوسة')} big={`${Math.round(feelsLike(now))}°`} note={feelsLike(now) < now.temperature - 1.5 ? w('The wind makes it colder.', 'الريح تزيدها برودة.') : w('About the same as it is.', 'قريبة من الفعلية.')} />
    </section>}
  </div>;
}

// The next prayer

export function NextPrayer() {
  const { today } = useBudget(), { w, locale } = useWords(), { area } = useArea(), [method] = usePref('private.prayer.method', 'northAmerica'), [hanafi] = usePref('private.prayer.hanafi');
  const now = Date.now(), times = area && prayerTimes(today, area.lat, area.lon, method, !!hanafi);
  if (!area || !times) return null;
  const shift = (days: number) => { const d = new Date(`${today}T12:00:00Z`); d.setUTCDate(d.getUTCDate() + days); return prayerTimes(d.toISOString().slice(0, 10), area.lat, area.lon, method, !!hanafi); };
  const index = times.findIndex((x) => x > now), at = index < 0 ? shift(1)?.[0] : times[index], last = index > 0 ? times[index - 1] : index < 0 ? times[4] : shift(-1)?.[4];
  if (!at || !last) return null;
  const names = [w('Fajr', 'الفجر'), w('Dhuhr', 'الظهر'), w('Asr', 'العصر'), w('Maghrib', 'المغرب'), w('Isha', 'العشاء')], left = Math.max(0, Math.round((at - now) / 6e4)), clock = (x: number) => new Date(x).toLocaleTimeString(locale, { hour: 'numeric', minute: '2-digit' }), i = Math.max(0, index);
  return <section className="panel tool wide-panel next-prayer"><small>{w('Next prayer', 'الصلاة القادمة')}</small><p className="wx-now">{names[i]}</p><p className="verdict"><bdi>{clock(at)}</bdi> · {left >= 60 ? `${Math.floor(left / 60)} ${w('h', 'س')} ` : ''}{left % 60} {w('min', 'د')}</p>
    <Bar value={now - last} max={at - last} label={w('Time to the next prayer', 'الوقت حتى الصلاة القادمة')} />
    <div className="five">{PRAYERS.map((p, k) => <span key={p} className={k === i ? 'on' : ''}><small>{names[k]}</small><b><bdi>{clock(times[k])}</bdi></b></span>)}</div></section>;
}

// School & lists

const DAY_NAMES = (locale: string) => Array.from({ length: 7 }, (_, i) => new Date(Date.UTC(2027, 0, 3 + i)).toLocaleDateString(locale, { weekday: 'long', timeZone: 'UTC' }));
const toTime = (m: number) => `${String(Math.floor(m / 60)).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`, fromTime = (s: string) => Number(s.slice(0, 2)) * 60 + Number(s.slice(3, 5));

export function School() {
  const { money, profile, day } = useBudget(), { w, locale } = useWords(), [lists, change] = useMine<Lists>('lists', NO_LISTS), [tab, pick] = usePref('liststab', 'todo'), [goal, setGoal] = useState(80);
  const tabs: [string, string][] = [['todo', w('To-do', 'المهام')], ['school', w('School', 'الدراسة')], ['shop', w('Shopping', 'التسوق')], ['expiry', w('Expiry', 'الانتهاء')]], cents = (n: number) => money(Math.round(n * 10 ** profile.currencyExponent));
  const drop = <K extends 'todos' | 'shopping' | 'expiring' | 'classes'>(key: K, id: string) => change((l) => ({ ...l, [key]: (l[key] as { id: string }[]).filter((x) => x.id !== id) }));
  const isSchool = tab === 'school', open = lists.todos.filter((x) => x.school === isSchool).sort((a, b) => Number(a.done) - Number(b.done) || (a.due || '9').localeCompare(b.due || '9'));
  const courses = [...new Set(lists.todos.filter((x) => x.school && x.course).map((x) => x.course))].sort(), total = lists.shopping.reduce((n, x) => n + (x.price ?? 0) * x.quantity, 0);
  const x = (go: () => void) => <button type="button" className="quiet" aria-label={w('Delete', 'حذف')} onClick={go}>✕</button>;
  return <><Tabs list={tabs} on={tab} pick={pick} /><div className="columns">
    {isSchool && <Classes lists={lists} change={change} drop={(id) => drop('classes', id)} locale={locale} w={w} />}
    {(tab === 'todo' || isSchool) && <Panel title={isSchool ? w('Tests & assignments', 'الاختبارات والواجبات') : w('To-do', 'المهام')}>
      <form className="add" onSubmit={(e) => { const v = value(e); if (v.title.trim()) change((l) => ({ ...l, todos: [...l.todos, { id: newId(), title: v.title.trim().slice(0, 200), course: (v.course ?? '').trim(), due: v.due, worth: v.worth ?? '', mark: '', done: false, school: isSchool }] })); }}>
        <input name="title" required placeholder={w('What is it?', 'ما هي؟')} aria-label={w('What is it?', 'ما هي؟')} />{isSchool && <><input name="course" placeholder={w('Course', 'المقرر')} aria-label={w('Course', 'المقرر')} /><input name="worth" type="number" min="0" max="100" step="any" placeholder={w('Worth %', 'الوزن %')} aria-label={w('Worth (% of the course)', 'الوزن من المقرر')} /></>}<input name="due" type="date" aria-label={w('Due', 'الموعد')} /><button className="primary">{w('Add', 'إضافة')}</button></form>
      {open.length === 0 && <p className="muted">{w('Nothing to do. Enjoy it.', 'لا شيء. استمتع.')}</p>}
      <ul className="rows">{open.map((item) => <li key={item.id}><div className="row"><label className="check grow"><input type="checkbox" checked={item.done} onChange={() => change((l) => ({ ...l, todos: l.todos.map((y) => (y.id === item.id ? { ...y, done: !y.done } : y)) }))} /><span className={item.done ? 'struck' : ''}>{item.title}<small>{[item.course, item.due && day(item.due), item.worth && `${item.worth}%`].filter(Boolean).join(' · ')}</small></span></label>
        {isSchool && <input className="mark" type="number" min="0" max="100" step="any" value={item.mark} placeholder="%" aria-label={`${w('My mark (%)', 'علامتي')}: ${item.title}`} onChange={(e) => change((l) => ({ ...l, todos: l.todos.map((y) => (y.id === item.id ? { ...y, mark: e.target.value } : y)) }))} />}{x(() => drop('todos', item.id))}</div></li>)}</ul></Panel>}
    {isSchool && courses.length > 0 && <Panel title={w('Marks', 'العلامات')}><div className="field"><label htmlFor="goal">{w('I want to finish with', 'أريد أن أنهي بـ')} {goal}%</label><input id="goal" type="range" min="50" max="100" step="5" value={goal} onChange={(e) => setGoal(Number(e.target.value))} /></div>
      {courses.map((c) => { const now = courseMark(lists.todos, c), need = needed(lists.todos, c, goal); return <Line key={c} label={c} value={<>{now ? `${now.mark.toFixed(1)}%` : '—'}<small>{need === null ? '' : need <= 0 ? w('You already have it!', 'حققتها!') : need > 100 ? w('Aim for your best.', 'ابذل جهدك.') : `${w('Need', 'تحتاج')} ${Math.ceil(need)}%`}</small></>} />; })}</Panel>}
    {tab === 'shop' && <Panel title={`${w('Shopping', 'التسوق')} · ${cents(total)}`}>
      <form className="add" onSubmit={(e) => { const item = readItem(value(e).item); if (item.name) change((l) => ({ ...l, shopping: [...l.shopping, { ...item, id: newId(), inCart: false }] })); }}><input name="item" required placeholder={w('2 milk 4.50', '2 حليب 4.50')} aria-label={w('Add something', 'أضف شيئاً')} /><button className="primary">{w('Add', 'إضافة')}</button></form>
      <ul className="rows">{[...lists.shopping].sort((a, b) => Number(a.inCart) - Number(b.inCart)).map((item) => <li key={item.id}><div className="row"><label className="check grow"><input type="checkbox" checked={item.inCart} onChange={() => change((l) => ({ ...l, shopping: l.shopping.map((y) => (y.id === item.id ? { ...y, inCart: !y.inCart } : y)) }))} /><span className={item.inCart ? 'struck' : ''}>{item.quantity > 1 ? `${item.quantity} × ` : ''}{item.name}</span></label>{item.price !== null && <strong>{cents(item.price * item.quantity)}</strong>}{x(() => drop('shopping', item.id))}</div></li>)}</ul>
      {lists.shopping.some((y) => y.inCart) && <button type="button" onClick={() => change((l) => ({ ...l, shopping: l.shopping.filter((y) => !y.inCart) }))}>{w("Clear what's in the cart", 'أفرغ ما في السلة')}</button>}</Panel>}
    {tab === 'expiry' && <Panel title={w('Expiry', 'الانتهاء')}>
      <form className="add" onSubmit={(e) => { const v = value(e); if (v.name.trim()) change((l) => ({ ...l, expiring: [...l.expiring, { id: newId(), name: v.name.trim(), date: v.date }] })); }}><input name="name" required placeholder={w('Milk, passport, gift card…', 'حليب، جواز، بطاقة…')} aria-label={w('Name', 'الاسم')} /><input name="date" type="date" required aria-label={w('Expires', 'ينتهي')} /><button className="primary">{w('Add', 'إضافة')}</button></form>
      <ul className="rows">{[...lists.expiring].sort((a, b) => a.date.localeCompare(b.date)).map((item) => <li key={item.id}><div className="row"><span className="grow">{item.name}<small>{day(item.date)}</small></span>{x(() => drop('expiring', item.id))}</div></li>)}</ul></Panel>}
  </div><small>{w("Kept in this browser only. It doesn't sync with the app yet.", 'محفوظة في هذا المتصفح فقط ولا تتزامن مع التطبيق بعد.')}</small></>;
}
function Classes({ lists, change, drop, locale, w }: { lists: Lists; change: (edit: (l: Lists) => Lists) => void; drop: (id: string) => void; locale: string; w: (en: string, ar: string) => string }) {
  const [text, setText] = useState(''), [adding, setAdding] = useState(false), names = DAY_NAMES(locale), found = readClasses(text), next = nextClass(lists, Date.now());
  const week = [...lists.classes].sort((a, b) => a.weekday - b.weekday || a.start - b.start), days = [...new Set(week.map((c) => c.weekday))], today = new Date().getDay();
  const add = (list: Omit<ClassTime, 'id'>[]) => change((l) => ({ ...l, classes: [...l.classes, ...list.filter((n) => !l.classes.some((c) => c.weekday === n.weekday && c.start === n.start && c.name === n.name)).map((c) => ({ ...c, id: newId() }))] }));
  return <Panel title={w('Classes', 'الحصص')}>
    {next && <div><small>{w('Next class', 'الحصة القادمة')}, {new Date(next.at).toLocaleString(locale, { weekday: 'short', month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' })}</small><p className="verdict">{next.item.name}</p></div>}
    {days.map((d) => <div key={d}><span className={d === today ? 'day-name on' : 'day-name'}>{names[d]}</span><ul className="rows">{week.filter((c) => c.weekday === d).map((c) => <li key={c.id}><div className="row"><bdi className="when">{toTime(c.start)}<small>{toTime(c.end)}</small></bdi><span className="grow">{c.name}<small>{[c.code, c.room, c.teacher].filter(Boolean).join(' · ')}</small></span><button type="button" className="quiet" aria-label={`${w('Delete', 'حذف')} ${c.name}`} onClick={() => drop(c.id)}>✕</button></div></li>)}</ul></div>)}
    <button type="button" onClick={() => setAdding(!adding)}>{adding ? w('Close', 'إغلاق') : w('Add classes', 'أضف حصصاً')}</button>
    {adding && <><div className="field"><label htmlFor="paste">{w('Paste your timetable. On iPhone, hold the text in a photo to copy it.', 'الصق جدولك. على الآيفون اضغط مطولاً على نص الصورة لنسخه.')}</label><textarea id="paste" rows={5} value={text} onChange={(e) => setText(e.target.value)} placeholder={'MONDAY\n9:00 AM – 11:00 AM • PROG 10001\nCourse name\nRoom: B301'} /></div>
      {text && <button type="button" className="primary" disabled={!found.length} onClick={() => { add(found); setText(''); setAdding(false); }}>{found.length ? `${w('Add', 'إضافة')} ${found.length}` : w('No classes found', 'لا حصص')}</button>}
      <form className="add" onSubmit={(e) => { const v = value(e); if (v.name.trim() && v.end > v.start) add([{ name: v.name.trim(), code: '', room: v.room, teacher: '', weekday: Number(v.day), start: fromTime(v.start), end: fromTime(v.end) }]); }}><input name="name" required placeholder={w('Class', 'الحصة')} aria-label={w('Class', 'الحصة')} /><select name="day" aria-label={w('Day', 'اليوم')}>{names.map((n, i) => <option key={n} value={i}>{n}</option>)}</select><input name="start" type="time" required aria-label={w('Starts', 'تبدأ')} /><input name="end" type="time" required aria-label={w('Ends', 'تنتهي')} /><input name="room" placeholder={w('Room', 'القاعة')} aria-label={w('Room', 'القاعة')} /><button>{w('Add', 'إضافة')}</button></form>
      <div className="fields flat"><div className="field"><label htmlFor="term1">{w('First day of classes', 'أول يوم دراسة')}</label><input id="term1" type="date" value={lists.termStart} onChange={(e) => change((l) => ({ ...l, termStart: e.target.value }))} /></div><div className="field"><label htmlFor="term2">{w('Last day of classes', 'آخر يوم دراسة')}</label><input id="term2" type="date" value={lists.termEnd} onChange={(e) => change((l) => ({ ...l, termEnd: e.target.value }))} /></div></div></>}
  </Panel>;
}

// My Business

const REPLIES = [['Thanks for asking', 'Hey {name}! Thanks for reaching out. Tell me a bit more: what do you need, and by when?'], ['Send a price', 'Hey {name}! I can do that for {price}. Want me to get started?'], ["It's done", "Hey {name}, it's ready! Take a look and tell me if you want anything changed."], ['Friendly payment reminder', "Hey {name}, hope it's all working well! Whenever you have a minute, the total is {price}. Thank you!"]].map(([title, text]) => ({ title, text }));

export function MyBusiness() {
  const { money, profile, today, day, edit, say: tell } = useBudget(), { w } = useWords(), [mine, change] = useMine<Shop>('business', { name: '', handle: '', clients: [], replies: REPLIES }), [all, setAll] = useState(false);
  const cents = (n: number) => money(Math.round(n * 10 ** profile.currencyExponent)), month = today.slice(0, 7), sum = (list: Client[]) => list.reduce((n, c) => n + (c.price ?? 0), 0);
  const names: Record<Client['stage'], string> = { new: w('New', 'جديد'), quoted: w('Quoted', 'أُرسل السعر'), doing: w('In progress', 'قيد العمل'), done: w('Done, not paid', 'انتهى ولم يُدفع'), paid: w('Paid', 'مدفوع') };
  const open = mine.clients.filter((c) => all || c.stage !== 'paid').sort((a, b) => (a.due || '9').localeCompare(b.due || '9'));
  const copy = (text: string) => void navigator.clipboard.writeText(text).then(() => tell(w('Copied', 'نُسخ')));
  const next = (c: Client) => {
    const stage = STAGES[STAGES.indexOf(c.stage) + 1];
    if (stage === 'paid') { if (!c.price) return tell(w('Add a price first', 'أضف السعر أولاً')); edit('transactions', undefined, { type: 'income', title: mine.name || c.name, amountMinor: Math.round(c.price * 10 ** profile.currencyExponent) }); }
    change((b) => ({ ...b, clients: b.clients.map((x) => (x.id === c.id ? { ...x, stage, paidOn: stage === 'paid' ? today : '' } : x)) }));
  };
  return <><div className="columns">
    <Panel title={mine.name || w('My Business', 'عملي')}>
      <Line label={w('Earned this month', 'كسبت هذا الشهر')} value={cents(sum(mine.clients.filter((c) => c.paidOn.startsWith(month))))} tone="good" /><Line label={w('To collect', 'للتحصيل')} value={cents(sum(mine.clients.filter((c) => c.stage === 'done')))} />
      {mine.handle && <div className="chips"><a className="chip on" href={`https://www.instagram.com/${mine.handle}/`} target="_blank" rel="noopener noreferrer">@{mine.handle}</a><a className="chip" href="https://www.instagram.com/direct/inbox/" target="_blank" rel="noopener noreferrer">{w('Messages', 'الرسائل')}</a><button type="button" className="chip" onClick={() => copy(`https://ig.me/m/${mine.handle}`)}>{w('Copy my “ask me” link', 'انسخ رابط «اسألني»')}</button></div>}
      <div className="fields flat"><div className="field"><label htmlFor="b-name">{w('Business name', 'اسم العمل')}</label><input id="b-name" value={mine.name} onChange={(e) => change((b) => ({ ...b, name: e.target.value }))} /></div><div className="field"><label htmlFor="b-ig">{w('Instagram name', 'اسم إنستغرام')}</label><input id="b-ig" dir="ltr" autoCapitalize="none" value={mine.handle} onChange={(e) => change((b) => ({ ...b, handle: cleanHandle(e.target.value) }))} /></div></div>
    </Panel>
    <Panel title={w('Requests', 'الطلبات')}>
      <form className="add" onSubmit={(e) => { const v = value(e); change((b) => ({ ...b, clients: [...b.clients, { id: newId(), name: v.name.trim(), handle: cleanHandle(v.handle), need: v.need.trim(), price: Number(v.price) > 0 ? Number(v.price) : null, due: v.due, stage: 'new', paidOn: '' }] })); }}><input name="name" required placeholder={w('Name', 'الاسم')} aria-label={w('Name', 'الاسم')} /><input name="handle" autoCapitalize="none" placeholder="@instagram" aria-label={w('Instagram name', 'اسم إنستغرام')} /><input name="need" placeholder={w('What do they need?', 'ماذا يحتاجون؟')} aria-label={w('What do they need?', 'ماذا يحتاجون؟')} /><input name="price" type="number" min="0" step="0.01" placeholder={w('Price', 'السعر')} aria-label={w('Price', 'السعر')} /><input name="due" type="date" aria-label={w('Due', 'الموعد')} /><button className="primary">{w('Add', 'إضافة')}</button></form>
      <ul className="rows">{open.map((c) => <li key={c.id}><div className="row"><span className="grow"><strong>{c.name}</strong><small>{[names[c.stage], c.need, c.price ? cents(c.price) : '', c.due && day(c.due)].filter(Boolean).join(' · ')}</small></span>
        {c.handle && <a className="quiet" href={`https://ig.me/m/${c.handle}`} target="_blank" rel="noopener noreferrer" aria-label={`${w('Message', 'راسل')} ${c.name}`}>✉︎</a>}{c.stage !== 'paid' && <button type="button" className="pill" onClick={() => next(c)}>{names[STAGES[STAGES.indexOf(c.stage) + 1]]} →</button>}<button type="button" className="quiet" aria-label={`${w('Delete', 'حذف')} ${c.name}`} onClick={() => change((b) => ({ ...b, clients: b.clients.filter((x) => x.id !== c.id) }))}>✕</button></div></li>)}</ul>
      {mine.clients.some((c) => c.stage === 'paid') && <button type="button" onClick={() => setAll(!all)}>{all ? w('Hide paid', 'إخفاء المدفوع') : w('Show everyone', 'عرض الكل')}</button>}</Panel>
    <Panel title={w('Quick replies', 'ردود سريعة')}><small>{w('Tap one to copy it, then paste it in Instagram.', 'اضغط لنسخه ثم الصقه في إنستغرام.')}</small>{mine.replies.map((r) => <button key={r.title} type="button" className="reply" onClick={() => copy(fill(r.text, '', ''))}><strong>{r.title}</strong><small>{r.text}</small></button>)}</Panel>
  </div><small>{w("Clients stay in this browser. BUDget doesn't sign in to Instagram or read your messages.", 'يبقى العملاء في هذا المتصفح. لا يسجل BUDget الدخول إلى إنستغرام.')}</small></>;
}
