import { useEffect, useRef, useState } from 'react';
import { care, MEASURES, reply, streak, subscriptions, type Measure, type Said, type Step } from '../chat';
import { useBudget } from '../context';
import { addDays } from '../dates';
import { PRAYERS, prayerTimes } from '../faith';
import { advice, feelsLike, hoursAt } from '../hangout';
import { nextClass, NO_LISTS, type Lists } from '../life';
import { live } from '../model';
import { usePref } from '../prefs';
import { occurredAt } from '../RecordForm';
import { Bar, Dialog, Line, Panel } from '../ui';
import { useMine, useWords } from './Life';

type Bubble = Said & { mine: boolean; done?: number[] };
/** Kept until the page closes, so nobody else at this computer can read it later. */
let chat: { owner: string; lines: Bubble[] } = { owner: '', lines: [] };

export function BuddyChat({ onClose, go, openTool }: { onClose: () => void; go: (tab: string) => void; openTool: (id: Extract<Step, { do: 'tool' }>['id']) => void }) {
  const { t, data, summary, today, money, day, profile, store, say } = useBudget(), { w, locale } = useWords();
  const [lists] = useMine<Lists>('lists', NO_LISTS), [area] = usePref('private.area'), [islamic] = usePref('private.faith.islamic'), [method] = usePref('private.prayer.method', 'northAmerica'), [hanafi] = usePref('private.prayer.hanafi');
  const [lines, setLines] = useState<Bubble[]>(chat.owner === store.uid ? chat.lines : []), [text, setText] = useState(''), [busy, setBusy] = useState(false), end = useRef<HTMLDivElement>(null);
  useEffect(() => { chat = { owner: store.uid, lines }; end.current?.scrollIntoView({ block: 'end' }); }, [lines, store.uid]);
  const answer = async (q: string): Promise<Said> => {
    const kind = care(q, profile.language === 'ar');
    if (kind) return { text: kind };
    const s = q.toLowerCase(), clock = (x: number) => new Date(x).toLocaleTimeString(locale, { hour: 'numeric', minute: '2-digit' }), [lat, lon] = area.split(',').map(Number);
    if (/weather|\brain|snow|umbrella|jacket|forecast|cold outside|hot outside|الطقس|مطر/.test(s)) {
      if (!area) return { text: w('Open Weather & share your area once, then I can tell you.', 'افتح الطقس وشارك منطقتك مرة لأخبرك.'), steps: [{ do: 'tool', id: 'weather' }] };
      try {
        const next = (await hoursAt(Math.round(lat * 100), Math.round(lon * 100))).filter((h) => h.time > Date.now() - 36e5).slice(0, 24);
        return { text: `${w("It's", 'الآن')} ${Math.round(next[0].temperature)}°, ${w('feels like', 'المحسوسة')} ${Math.round(feelsLike(next[0]))}°. ${w('Low', 'الصغرى')} ${Math.round(Math.min(...next.map((h) => h.temperature)))}°, ${w('high', 'العظمى')} ${Math.round(Math.max(...next.map((h) => h.temperature)))}°. ${t(advice({ hour: next[0], dry: null }))}`, steps: [{ do: 'tool', id: 'weather' }] };
      } catch { return { text: t('noWeather') }; }
    }
    if (/pray|salah|salat|namaz|fajr|dhuhr|zuhr|\basr\b|maghrib|isha|صلاة|الصلاة/.test(s)) {
      if (!islamic || !area) return { text: w('Turn on Islam in Settings & share your area in Faith, then I can tell you every prayer time.', 'فعّل الإسلام في الإعدادات وشارك منطقتك في صفحة الدين.') };
      const at = (d: string) => (prayerTimes(d, lat, lon, method, !!hanafi) ?? []).map((x, i) => ({ x, name: PRAYERS[i] })), all = [...at(today), ...at(addDays(today, 1))].filter((p) => p.x > Date.now());
      const next = all.find((p) => s.includes(p.name.toLowerCase()) || (p.name === 'Dhuhr' && s.includes('zuhr'))) ?? all[0];
      if (next) return { text: `${t(next.name)} ${w('is at', 'في')} ${clock(next.x).replace(/\.$/, '')}.`, steps: [{ do: 'tool', id: 'faith' }] };
    }
    if (/\b(class|classes|school|homework|assignments?|to-?dos?|tests?|exams?)\b|حصة|واجب/.test(s)) {
      const next = nextClass(lists, Date.now()), due = lists.todos.filter((x) => !x.done).sort((a, b) => (a.due || '9').localeCompare(b.due || '9'));
      return { text: [next && `${w('Next class', 'الحصة القادمة')}: ${next.item.name}, ${new Date(next.at).toLocaleString(locale, { weekday: 'long', month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' })}${next.item.room ? `, ${next.item.room}` : ''}.`, due.length ? `${w('To do', 'المهام')}: ${due.slice(0, 4).map((x) => x.title + (x.due ? ` (${day(x.due)})` : '')).join(', ')}.` : ''].filter(Boolean).join(' ') || w('Nothing there yet. Add your classes & to-dos in School & Lists.', 'لا شيء بعد. أضف حصصك ومهامك.'), steps: [{ do: 'tool', id: 'lists' }] };
    }
    return reply(q, { data, summary, today, exponent: profile.currencyExponent, money, day }) ?? { text: w("I don't know that one yet. On the web I can help with your money, the weather, prayer times & your classes. For anything else, H² can help you in a real chat.", 'لا أعرف هذا بعد. على الويب أساعدك في مالك والطقس والصلاة والحصص.') };
  };
  const send = async (q: string) => { if (!q.trim() || busy) return; setText(''); setBusy(true); setLines((l) => [...l, { mine: true, text: q.trim() }]); const a = await answer(q); setLines((l) => [...l, { ...a, mine: false }]); setBusy(false); };
  const act = (line: number, i: number, step: Step) => {
    if (step.do === 'tab') { onClose(); return go(step.id); }
    if (step.do === 'tool') { onClose(); return openTool(step.id); }
    const now = new Date();
    store.create('transactions', [{ id: crypto.randomUUID(), values: { title: step.title, amountMinor: step.minor, type: step.type, localDate: today, occurredAt: occurredAt(today, today) || now.toISOString(), categoryId: null, cardId: null, toCardId: null, paymentMethod: 'card', source: 'manual', importRef: null, notes: null } }]);
    setLines((l) => l.map((x, k) => (k === line ? { ...x, done: [...(x.done ?? []), i] } : x))); say(w('Logged', 'سُجلت'));
  };
  const ideas = [w('Gas 40, lunch 12, got paid 500', 'بنزين 40، غداء 12'), w("What's left this month?", "What's left this month?"), w('Can I afford 120?', 'Can I afford 120?'), w("What's the weather?", 'الطقس'), w('What bills are due?', 'What bills are due?')];
  return <Dialog title="Buddy" t={t} onClose={onClose}><div className="chat">
    <div className="chat-lines" role="log" aria-live="polite">
      {!lines.length && <><p className="verdict">{w("Hi, it's Buddy. Tell me.", 'مرحباً، أنا Buddy. أخبرني.')}</p>{ideas.map((x) => <button key={x} type="button" className="reply" onClick={() => void send(x)}>{x}</button>)}</>}
      {lines.map((x, k) => <div key={k} className={x.mine ? 'said mine' : 'said'}><p dir="auto">{x.text}</p>{x.steps?.map((step, i) => <button key={i} type="button" className="pill" disabled={x.done?.includes(i)} onClick={() => act(k, i, step)}>{step.do === 'log' ? `${x.done?.includes(i) ? '✓ ' : '+ '}${step.title} ${money(step.minor)}` : step.do === 'tool' ? t(`tool_${step.id}`) : t(step.id as 'plan')}</button>)}</div>)}
      {busy && <p className="muted">…</p>}<div ref={end} />
    </div>
    <form className="chat-bar" onSubmit={(e) => { e.preventDefault(); void send(text); }}><input autoFocus dir="auto" value={text} onChange={(e) => setText(e.target.value)} maxLength={400} aria-label={w('Ask, or tell Buddy what to do', 'اسأل Buddy')} placeholder={w('Ask, or tell Buddy what to do…', 'اسأل Buddy…')} /><button className="primary" disabled={busy || !text.trim()}>{w('Send', 'إرسال')}</button></form>
    <small>{w('Worked out in your browser from your own numbers. Nothing is sent to an AI company.', 'تُحسب الإجابات في متصفحك من أرقامك فقط.')}</small>
  </div></Dialog>;
}

export function Subs() {
  const { data, today, money, day, edit } = useBudget(), { w } = useWords(), list = subscriptions(data.transactions, today), total = list.reduce((n, x) => n + x.monthly, 0);
  return <Panel title={w('Subscriptions', 'الاشتراكات')}><Line label={w('A month', 'شهرياً')} value={money(total)} /><Line label={w('A year', 'سنوياً')} value={money(total * 12)} />
    {!list.length && <p className="muted">{w('Nothing yet. They show up once the same charge comes back.', 'لا شيء بعد. تظهر عندما تتكرر نفس الدفعة.')}</p>}
    <ul className="rows">{list.map((x) => <li key={x.name}><div className="row"><span className="grow"><strong>{x.name}</strong><small>{w('Next around', 'القادم نحو')} {day(x.next)}{x.before !== null && x.before < x.amount ? ` · ${w('Went up from', 'ارتفع من')} ${money(x.before)}` : ''}</small></span><strong><bdi>{money(x.amount)}</bdi></strong>{!live(data.bills).some((b) => b.name.toLowerCase() === x.name.toLowerCase()) && <button type="button" className="pill" onClick={() => edit('bills', undefined, { name: x.name, amountMinor: x.amount, dueDay: Number(x.last.slice(8)) })}>{w('Add as a bill', 'أضفه كفاتورة')}</button>}</div></li>)}</ul></Panel>;
}

export function Report() {
  const { data, today, money } = useBudget(), { w, locale } = useWords(), [month, setMonth] = useState(today.slice(0, 7));
  const list = live(data.transactions).filter((x) => x.localDate.startsWith(month)), sum = (type: string) => list.filter((x) => x.type === type).reduce((n, x) => n + x.amountMinor, 0), income = sum('income'), spent = sum('expense');
  const rows = [...Map.groupBy(list.filter((x) => x.type === 'expense'), (x) => x.categoryId).entries()].map(([id, x]) => ({ c: data.categories.find((y) => y.id === id), total: x.reduce((n, y) => n + y.amountMinor, 0) })).sort((a, b) => b.total - a.total);
  return <div className="columns"><Panel title={new Date(`${month}-15T12:00`).toLocaleDateString(locale, { month: 'long', year: 'numeric' })}>
    <div className="field"><label htmlFor="month">{w('Month', 'الشهر')}</label><input id="month" type="month" max={today.slice(0, 7)} value={month} onChange={(e) => e.target.value && setMonth(e.target.value)} /></div>
    <Line label={w('Came in', 'الدخل')} value={money(income)} tone="good" /><Line label={w('Went out', 'المصروف')} value={money(spent)} /><Line label={w('Kept', 'المتبقي')} value={money(income - spent)} tone={income < spent ? 'bad' : 'good'} />
    <button type="button" onClick={() => print()}>{w('Print or save as PDF', 'طباعة أو حفظ PDF')}</button></Panel>
    <Panel title={w('Where it went', 'أين ذهب المال')}>{rows.length ? rows.map((x) => <div key={x.c?.id ?? ''}><Line label={x.c?.name ?? w('Uncategorized', 'غير مصنف')} value={money(x.total)} /><Bar value={x.total} max={spent} color={x.c?.color} label={x.c?.name ?? w('Uncategorized', 'غير مصنف')} /></div>) : <p className="muted">{w('Nothing this month.', 'لا شيء هذا الشهر.')}</p>}</Panel>
    <Panel title={w('Biggest', 'الأكبر')}>{list.filter((x) => x.type === 'expense').sort((a, b) => b.amountMinor - a.amountMinor).slice(0, 5).map((x) => <Line key={x.id} label={x.title} value={money(x.amountMinor)} />)}</Panel></div>;
}

export function Goals() {
  const { today } = useBudget(), { w, locale } = useWords(), [mine, change] = useMine<{ goals: Partial<Record<Measure, number>>; days: Partial<Record<Measure, Record<string, number>>> }>('goals', { goals: {}, days: {} }), [editing, setEditing] = useState(false);
  const names: Record<Measure, string> = { move: w('Move', 'الحركة'), exercise: w('Exercise', 'التمرين'), stand: w('Stand', 'الوقوف'), steps: w('Steps', 'الخطوات'), distance: w('Distance', 'المسافة'), flights: w('Stairs', 'الدرج'), sleep: w('Sleep', 'النوم'), mindful: w('Mindful', 'التأمل') };
  const week = Array.from({ length: 7 }, (_, i) => addDays(today, i - 6));
  return <><div className="columns">{(Object.keys(MEASURES) as Measure[]).map((m) => {
    const [usual, low, high, step, unit] = MEASURES[m], goal = Math.min(high, Math.max(low, mine.goals[m] ?? usual)), days = mine.days[m] ?? {}, now = days[today] ?? 0, run = streak(days, goal, today);
    const set = (v: number) => change((x) => ({ ...x, days: { ...x.days, [m]: { ...x.days[m], [today]: Math.max(0, Math.round(v * 10) / 10) } } }));
    return <Panel key={m} title={names[m]}><p className="verdict"><bdi>{now.toLocaleString(locale)} / {goal.toLocaleString(locale)} {unit}</bdi></p><Bar value={Math.min(now, goal)} max={goal} label={names[m]} />
      <div className="week" dir="ltr" aria-hidden>{week.map((d) => <i key={d}><b style={{ height: `${Math.min(100, ((days[d] ?? 0) / goal) * 100)}%` }} /></i>)}</div>
      <div className="stepper"><button type="button" onClick={() => set(now - step)} aria-label={`${names[m]} −${step}`}>−</button><input type="number" min="0" step="any" inputMode="decimal" value={now || ''} placeholder="0" aria-label={`${names[m]}, ${w('today', 'اليوم')}`} onChange={(e) => set(Number(e.target.value))} /><button type="button" onClick={() => set(now + step)} aria-label={`${names[m]} +${step}`}>+</button></div>
      {run > 1 && <small>{run} {w('days in a row', 'أيام متتالية')}</small>}
      {editing && <div className="field"><label htmlFor={m}>{w('Goal', 'الهدف')}: {goal.toLocaleString(locale)} {unit}</label><input id={m} type="range" min={low} max={high} step={step} value={goal} onChange={(e) => change((x) => ({ ...x, goals: { ...x.goals, [m]: Number(e.target.value) } }))} /></div>}
    </Panel>; })}</div><button type="button" onClick={() => setEditing(!editing)}>{editing ? w('Done', 'تم') : w('Change my goals', 'غيّر أهدافي')}</button><small>{w("A website can't read Apple Health, so type today's numbers here. The app fills them in by itself.", 'لا يستطيع الموقع قراءة صحة Apple، فاكتب أرقام اليوم هنا.')}</small></>;
}
