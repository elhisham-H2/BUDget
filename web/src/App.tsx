import { BuddyChat } from './views/Buddy';
import type { User } from 'firebase/auth';
import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react';
import { localDate, summarize } from '../../shared/calc/calc.mjs';
import { BudgetContext, type Budget } from './context';
import { errorKey, translator, type Lang } from './i18n';
import type { Kind, Records, Values } from './model';
import { formatMoney } from './money';
import { RecordForm } from './RecordForm';
import { deviceStore } from './store/device';
import { cloudAvailable, cloudStore, watchUser } from './store/firebase';
import type { Store, StoreState } from './store/types';
import type { LookState } from './Look';
import { prefs as pref, usePref } from './prefs';
import { accentOf, applyTheme, iconOf, logo, type Theme } from './theme';
import { KidsHome, SimpleHome } from './views/Calm';
import { Settings } from './views/Settings';
import { Onboarding, Welcome } from './views/Start';
import { Activity, Home, Plan, Wallet, Wealth } from './views/Tabs';
import { ToolPage, type ToolId } from './views/Tools';

const TABS = [['home', 'M10 20v-6h4v6h5v-8h3L12 3 2 12h3v8z'], ['plan', 'M16.53 11.06 15.47 10l-4.88 4.88-2.12-2.12-1.06 1.06L10.59 17l5.94-5.94zM19 3h-1V1h-2v2H8V1H6v2H5c-1.11 0-1.99.9-1.99 2L3 19a2 2 0 0 0 2 2h14c1.1 0 2-.9 2-2V5c0-1.1-.9-2-2-2zm0 16H5V8h14v11z'], ['activity', 'M19 5v14H5V5h14m1.1-2H3.9c-.5 0-.9.4-.9.9v16.2c0 .4.4.9.9.9h16.2c.4 0 .9-.5.9-.9V3.9c0-.5-.5-.9-.9-.9zM11 7h6v2h-6V7zm0 4h6v2h-6v-2zm0 4h6v2h-6zM7 7h2v2H7zm0 4h2v2H7zm0 4h2v2H7z'], ['wallet', 'M21 18v1c0 1.1-.9 2-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h14c1.1 0 2 .9 2 2v1h-9a2 2 0 0 0-2 2v8a2 2 0 0 0 2 2h9zm-9-2h10V8H12v8zm4-2.5c-.83 0-1.5-.67-1.5-1.5s.67-1.5 1.5-1.5 1.5.67 1.5 1.5-.67 1.5-1.5 1.5z'], ['wealth', 'M6.05 8.05c-2.73 2.73-2.73 7.15-.02 9.88 1.47-3.4 4.09-6.24 7.36-7.93-2.77 2.34-4.71 5.61-5.39 9.32 2.6 1.23 5.8.78 7.95-1.37C19.43 14.47 20 4 20 4S9.53 4.57 6.05 8.05z']] as const;

export function App() {
  const [mode, setMode] = useState(pref.get('mode'));
  const [user, setUser] = useState<User | null | undefined>(cloudAvailable ? undefined : null);
  const [lang, setLangState] = useState<Lang>(() => (pref.get('lang') || navigator.language).startsWith('ar') ? 'ar' : 'en');
  const [theme, setThemeState] = useState<Theme>((pref.get('theme') as Theme) || 'auto');
  const setLang = useCallback((l: Lang) => { pref.set('lang', l); setLangState(l); }, []);
  const setTheme = (x: Theme) => { pref.set('theme', x); setThemeState(x); };
  const [accent, setAccentState] = useState(() => accentOf(pref.get('accent')).id), [icon, setIconState] = useState(() => iconOf(pref.get('icon')).id);
  const look: LookState = { accent, setAccent: (id) => { pref.set('accent', id); setAccentState(id); }, icon, setIcon: (id) => { pref.set('icon', id); setIconState(id); } };
  const choose = (m: string) => { pref.set('mode', m); setMode(m); };
  useEffect(() => (cloudAvailable && mode !== 'device' ? watchUser(setUser) : undefined), [mode]);
  useEffect(() => { document.documentElement.lang = lang; document.documentElement.dir = lang === 'ar' ? 'rtl' : 'ltr'; }, [lang]);
  useLayoutEffect(() => {
    const system = matchMedia('(prefers-color-scheme: dark)'), apply = () => applyTheme(theme, accentOf(accent), system.matches);
    apply(); system.addEventListener('change', apply);
    return () => system.removeEventListener('change', apply);
  }, [theme, accent]);
  useEffect(() => { document.querySelector('link[rel=icon]')?.setAttribute('href', logo(icon)); }, [icon]);
  const t = useMemo(() => translator(lang), [lang]);
  const store = useMemo(() => (mode === 'device' ? deviceStore() : user ? cloudStore(user) : null), [mode, user]);

  if (store) return <Main key={store.uid} store={store} lang={lang} setLang={setLang} look={look} theme={theme} setTheme={setTheme} onLeave={() => { pref.erasePrivate(); choose(''); }} />;
  if (user === undefined) return <p className="loading">{t('loading')}</p>;
  return <Welcome icon={icon} t={t} lang={lang} setLang={setLang} onDevice={() => choose('device')} />;
}

type Editing = { kind: Kind; record?: Records[Kind]; preset?: Values } | null;
function Main({ store, lang, setLang, look, theme, setTheme, onLeave }: { store: Store; look: LookState; lang: Lang; setLang: (l: Lang) => void; theme: Theme; setTheme: (t: Theme) => void; onLeave: () => void }) {
  const t = useMemo(() => translator(lang), [lang]);
  const [state, setState] = useState<StoreState | null>(null);
  const [tab, setTabState] = useState('home'), [tool, setTool] = useState<ToolId | null>(null);
  const setTab = (id: string) => { setTabState(id); setTool(null); };
  const openTool = (id: ToolId | null) => { setTool(id); window.scrollTo(0, 0); };
  const [editing, setEditing] = useState<Editing>(null);
  const [settings, setSettings] = useState(false), [chatting, setChatting] = useState(false);
  const [toast, setToast] = useState<{ text: string; undo?: () => void } | null>(null);
  const [clock, setClock] = useState(() => new Date());
  const [view] = usePref('private.view');
  const tRef = useRef(t); tRef.current = t;

  useEffect(() => store.subscribe(setState, (e) => { console.error(e); setToast({ text: tRef.current(errorKey(e)) }); }), [store]);
  useEffect(() => { const i = setInterval(() => setClock(new Date()), 30_000); return () => clearInterval(i); }, []);
  useEffect(() => { if (!toast) return; const i = setTimeout(() => setToast(null), 7000); return () => clearTimeout(i); }, [toast]);
  const language = state?.profile?.language;
  useEffect(() => { if (language) setLang(language); }, [language, setLang]);

  const profile = state?.profile ?? null;
  const today = profile ? localDate(clock, profile.timeZone) : '';
  const summary = useMemo(() => (profile && state ? summarize({ ...state.data, profile }, today) : null), [state, profile, today]);

  const banner = toast && <div className="toast" role="status">{toast.text}{toast.undo && <button type="button" onClick={() => { toast.undo!(); setToast(null); }}>{t('undo')}</button>}<button type="button" aria-label={t('close')} onClick={() => setToast(null)}>✕</button></div>;
  if (!state?.ready) return <><p className="loading">{t('loading')}</p>{banner}</>;
  if (!profile || !summary) return <><Onboarding t={t} lang={lang} setLang={setLang} store={store} onLeave={onLeave} />{banner}</>;

  const dates = new Intl.DateTimeFormat(lang === 'ar' ? 'ar-u-nu-latn' : 'en-CA', { month: 'short', day: 'numeric', timeZone: 'UTC' });
  const budget: Budget = {
    store, state, profile, data: state.data, summary, today, t,
    money: (m) => formatMoney(m, profile.currency, profile.currencyExponent),
    day: (d) => dates.format(new Date(`${d}T00:00:00Z`)),
    edit: (kind, record, preset) => setEditing({ kind, record, preset }),
    remove: (kind, id) => {
      const paired = (kind === 'receipts' || kind === 'fillUps') && state.data.taxCosts.some((c) => c.id === id && !c.deletedAt);
      const set = (deleted: boolean) => { store.setDeleted(kind, id, deleted); if (paired) store.setDeleted('taxCosts', id, deleted); };
      set(true); setToast({ text: t('deleted'), undo: () => set(false) });
    },
    say: (text) => setToast({ text }),
  };
  const hour = clock.getHours();
  const status = store.mode === 'device' ? 'deviceOnly' : state.pending ? 'waiting' : state.offline ? 'offline' : 'synced';
  if (view === 'kids') return <BudgetContext value={budget}><KidsHome />{banner}</BudgetContext>;
  return <BudgetContext value={budget}>
    {view === 'simple' ? <SimpleHome openSettings={() => setSettings(true)} /> : <div className="app">
      <nav aria-label="BUDget"><img src={logo(look.icon)} alt="" width="40" height="40" />
        {TABS.map(([id, path]) => <button key={id} type="button" aria-current={tab === id ? 'page' : undefined} onClick={() => { setTab(id); window.scrollTo(0, 0); }}><svg viewBox="0 0 24 24" aria-hidden><path d={path} /></svg>{t(id)}</button>)}</nav>
      <main>
        {tab === 'home' && !tool ? <header className="top brand"><button type="button" className="ask-buddy" onClick={() => setChatting(true)} aria-label={t('askBuddy')}><svg viewBox="0 0 24 24" aria-hidden><path d="M10 3l1.900 5.100L17 10l-5.100 1.900L10 17l-1.900-5.100L3 10l5.100-1.900zM18 14l1 3 3 1-3 1-1 3-1-3-3-1 3-1z" /></svg></button><div className="grow"><small>{t(hour < 4 || hour >= 17 ? 'goodEvening' : hour < 12 ? 'goodMorning' : 'goodAfternoon')}, {profile.displayName.split(' ')[0]}</small>
          <h1><button type="button" className="logo" onClick={() => setSettings(true)} aria-label={t('settings')}><img src={logo(look.icon)} alt="" width="36" height="36" /></button>BUDget</h1></div><span className="status" data-status={status}>{t(status)}</span></header>
        : <header className="top">{tool && <button type="button" className="quiet back" onClick={() => openTool(null)} aria-label={t('back')}>‹</button>}<button type="button" className="ask-buddy" onClick={() => setChatting(true)} aria-label={t('askBuddy')}><svg viewBox="0 0 24 24" aria-hidden><path d="M10 3l1.900 5.100L17 10l-5.100 1.900L10 17l-1.900-5.100L3 10l5.100-1.900zM18 14l1 3 3 1-3 1-1 3-1-3-3-1 3-1z" /></svg></button><h1>{t(tool ? `tool_${tool}` : tab)}</h1><span className="status" data-status={status}>{t(status)}</span><button type="button" className="quiet" onClick={() => setSettings(true)}>{t('settings')}</button></header>}
        {tool ? <ToolPage id={tool} /> : tab === 'home' ? <Home go={setTab} openTool={openTool} /> : tab === 'plan' ? <Plan /> : tab === 'activity' ? <Activity /> : tab === 'wallet' ? <Wallet /> : <Wealth />}
      </main>
      {(tab !== 'home' || tool) && <button type="button" className="fab primary" onClick={() => setEditing({ kind: 'transactions' })} aria-label={t('addTransaction')}>+</button>}
    </div>}
    {editing && <RecordForm kind={editing.kind} record={editing.record} preset={editing.preset} onClose={() => setEditing(null)} />}
    {chatting && <BuddyChat onClose={() => setChatting(false)} go={(id) => { setTab(id); window.scrollTo(0, 0); }} openTool={openTool} />}
    {settings && <Settings look={look} lang={lang} theme={theme} setTheme={setTheme} onLeave={onLeave} onClose={() => setSettings(false)} />}
    {banner}
  </BudgetContext>;
}
