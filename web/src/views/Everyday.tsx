import { useEffect, useRef, useState } from 'react';
import { useBudget } from '../context';
import { books, chapter, MEANINGS, RECITERS, recitation, surah, surahs, translations, type Book, type Surah, type Translation, type Verse } from '../books';
import type { FaithId } from '../faith';
import { advice, hoursAt, picture, type Hour } from '../hangout';
import { usePref } from '../prefs';
import { Line, Panel } from '../ui';
import { AreaButton, useArea } from './Faith';

/** Loads something & keeps the last answer. A newer request always wins. */
function useLoad<T>(load: () => Promise<T>, key: string): { data: T | null; failed: boolean } {
  const [state, set] = useState<{ key: string; data: T | null; failed: boolean }>({ key: '', data: null, failed: false });
  const run = useRef(load);
  run.current = load;
  useEffect(() => {
    let on = true;
    if (key) run.current().then((data) => on && set({ key, data, failed: false }), () => on && set({ key, data: null, failed: true }));
    return () => { on = false; };
  }, [key]);
  return state.key === key ? state : { data: null, failed: false };
}

export function Weather() {
  const { t, profile } = useBudget(), { area, note, find } = useArea();
  const { data: hours, failed } = useLoad<Hour[]>(() => hoursAt(Math.round(area!.lat * 100), Math.round(area!.lon * 100)), area ? `${area.lat},${area.lon}` : '');
  const locale = profile.language === 'ar' ? 'ar-u-nu-latn' : 'en-CA';
  const coming = (hours ?? []).filter((h) => h.time > Date.now() - 36e5), now = coming[0];
  const days = [...Map.groupBy(coming, (h) => new Date(h.time).toDateString()).values()];
  return <div className="columns">
    <Panel title={t('tool_weather')}>
      {now && <div aria-live="polite"><p className="verdict">{picture({ hour: now, dry: null })} <bdi>{Math.round(now.temperature)}°</bdi></p><p>{t(advice({ hour: now, dry: null }))}</p>
        <div className="hours">{coming.slice(0, 12).map((h) => <span key={h.time}><small>{new Date(h.time).toLocaleTimeString(locale, { hour: 'numeric' })}</small><b>{picture({ hour: h, dry: null })}</b><bdi>{Math.round(h.temperature)}°</bdi></span>)}</div></div>}
      {failed && <p role="status">{t('noWeather')}</p>}
      <p><AreaButton note={note} find={find} again={!!area} /></p><small>MET Norway</small>
    </Panel>
    {days.length > 0 && <Panel title={t('thisWeek')}>{days.map((list) => { const temps = list.map((h) => h.temperature), noon = list.reduce((a, b) => (Math.abs(new Date(b.time).getHours() - 13) < Math.abs(new Date(a.time).getHours() - 13) ? b : a));
      return <Line key={list[0].time} label={`${picture({ hour: noon, dry: null })} ${new Date(list[0].time).toLocaleDateString(locale, { weekday: 'long' })}`} value={`${Math.round(Math.min(...temps))}° / ${Math.round(Math.max(...temps))}°`} />; })}</Panel>}
  </div>;
}

const PHRASES: Record<FaithId, [string, number][]> = {
  islamic: [['أَسْتَغْفِرُ اللَّهَ', 100], ['سُبْحَانَ اللَّهِ', 33], ['الْحَمْدُ لِلَّهِ', 33], ['اللَّهُ أَكْبَرُ', 34], ['لَا إِلَٰهَ إِلَّا اللَّهُ', 100]],
  christian: [['Hail Mary', 10], ['Our Father', 5], ['Jesus Prayer', 33]], jewish: [['תְּהִלִּים', 10], ['תּוֹדָה', 10]],
};
export function Beads({ faith }: { faith: FaithId }) {
  const { t, today } = useBudget(), [index, setIndex] = useState(0), [saved, save] = usePref(`private.beads.${faith}.${index}`);
  const [phrase, goal] = PHRASES[faith][index], [day, n] = saved.split('|'), count = day === today ? Number(n) : 0;
  const step = (by: number) => { save(`${today}|${Math.max(0, count + by)}`); navigator.vibrate?.(by > 0 && (count + 1) % goal === 0 ? [40, 60, 40] : 12); };
  return <Panel title={t(faith === 'islamic' ? 'tasbih' : 'counter')}>
    <div className="chips" role="group">{PHRASES[faith].map(([p], i) => <button key={p} type="button" className={i === index ? 'pill on' : 'pill'} aria-pressed={i === index} onClick={() => setIndex(i)}><bdi>{p}</bdi></button>)}</div>
    <button type="button" className="bead" aria-label={`${phrase}, ${count}`} onClick={() => step(1)}><strong>{count}</strong><small>{count > 0 && count % goal === 0 ? goal : count % goal} / {goal}</small></button>
    <div className="filters"><button type="button" onClick={() => step(-1)} disabled={count === 0}>{t('undo')}</button><button type="button" onClick={() => save('')}>{t('startOver')}</button></div>
  </Panel>;
}

export function Reader({ faith }: { faith: FaithId }) {
  return faith === 'islamic' ? <Quran /> : <Bible key={faith} jewish={faith === 'jewish'} />;
}

function Verses({ list, rtl, playing, onPlay }: { list: Verse[]; rtl: boolean; playing?: number; onPlay?: (n: number) => void }) {
  const { t } = useBudget();
  return <ol className="verses">{list.map((v) => <li key={v.number} className={v.number === playing ? 'on' : ''}>
    <p dir={rtl ? 'rtl' : 'auto'} className={rtl ? 'original' : ''}>{!rtl && <small>{v.number} </small>}{v.text}{rtl && <small> ({v.number})</small>}</p>{v.meaning && <p dir="auto" className="muted">{v.meaning}</p>}
    {onPlay && <button type="button" className="pill" aria-label={`${t('playVerse')} ${v.number}`} onClick={() => onPlay(v.number)}>▶</button>}</li>)}</ol>;
}

function Quran() {
  const { t } = useBudget();
  const [meaning, setMeaning] = usePref('private.quran.meaning', 'en.sahih'), [reciter, setReciter] = usePref('private.quran.reciter', 'ar.alafasy'), [picked, pick] = usePref('private.quran.surah');
  const list = useLoad<Surah[]>(surahs, 'surahs'), open = useLoad(() => surah(Number(picked), meaning), picked && `${picked}|${meaning}`);
  const [playing, setPlaying] = useState<number>();
  useEffect(() => setPlaying(undefined), [picked]);
  const name = list.data?.find((s) => s.number === Number(picked));
  return <Panel title={t('quran')}>
    <div className="filters"><select aria-label={t('chapter')} value={picked} onChange={(e) => pick(e.target.value)}><option value="">{t('chapter')}</option>{(list.data ?? []).map((s) => <option key={s.number} value={s.number}>{s.number}. {s.englishName}</option>)}</select>
      <select aria-label={t('meaning')} value={meaning} onChange={(e) => setMeaning(e.target.value)}>{MEANINGS.map(([id, x]) => <option key={id} value={id}>{x}</option>)}</select>
      <select aria-label={t('reciter')} value={reciter} onChange={(e) => setReciter(e.target.value)}>{RECITERS.map(([id, x]) => <option key={id} value={id}>{x}</option>)}</select></div>
    {(list.failed || open.failed) && <p role="status">{t('noBook')}</p>}
    {name && <h3 dir="rtl" className="original">{name.name}</h3>}
    {open.data && <>{playing !== undefined && <audio key={`${reciter}${playing}`} controls autoPlay src={recitation(reciter, open.data.first + playing - 1)} onEnded={() => setPlaying(playing < open.data!.verses.length ? playing + 1 : undefined)} />}
      <Verses list={open.data.verses} rtl playing={playing} onPlay={setPlaying} /></>}
    <small>{t('quranNote')}</small>
  </Panel>;
}

function Bible({ jewish }: { jewish: boolean }) {
  const { t } = useBudget(), key = jewish ? 'tanakh' : 'bible';
  const [saved, setId] = usePref(`private.${key}.id`), [place, setPlace] = usePref(`private.${key}.place`);
  const all = useLoad<Translation[]>(() => translations(jewish), key);
  const id = saved || (jewish ? (all.data?.find((x) => x.language === 'eng') ?? all.data?.[0])?.id ?? '' : 'BSB');
  const shelf = useLoad<Book[]>(() => books(id, jewish), id);
  const [bookId, n] = place.split(':'), book = shelf.data?.find((b) => b.id === bookId), number = Math.min(Number(n) || 1, book?.numberOfChapters ?? 1);
  const open = useLoad(() => chapter(id, book!.id, number), book ? `${id}|${book.id}|${number}` : '');
  return <Panel title={t(key)}>
    <div className="filters"><select aria-label={t('translation')} value={id} onChange={(e) => setId(e.target.value)}>{(all.data ?? []).map((x) => <option key={x.id} value={x.id}>{x.languageEnglishName ?? x.language}: {x.name}</option>)}</select></div>
    <div className="filters"><select aria-label={t('book')} value={bookId} onChange={(e) => setPlace(`${e.target.value}:1`)}><option value="">{t('book')}</option>{(shelf.data ?? []).map((b) => <option key={b.id} value={b.id}>{b.name}</option>)}</select>
      {book && <select aria-label={t('chapter')} value={number} onChange={(e) => setPlace(`${book.id}:${e.target.value}`)}>{Array.from({ length: book.numberOfChapters }, (_, i) => <option key={i}>{i + 1}</option>)}</select>}</div>
    {(all.failed || shelf.failed || open.failed) && <p role="status">{t('noBook')}</p>}
    {open.data && <>{open.data.audio && <audio key={open.data.audio} controls preload="none" src={open.data.audio} />}<Verses list={open.data.verses} rtl={all.data?.find((x) => x.id === id)?.textDirection === 'rtl'} /></>}
    <small>bible.helloao.org</small>
  </Panel>;
}
