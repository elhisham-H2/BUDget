import type { User } from 'firebase/auth';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { localDate, summarize } from '../../shared/calc/calc.mjs';
import { BudgetContext, type Budget } from './context';
import { errorKey, translator, type Lang } from './i18n';
import type { Kind, Records } from './model';
import { formatMoney } from './money';
import { RecordForm } from './RecordForm';
import { deviceStore } from './store/device';
import { cloudAvailable, cloudStore, watchUser } from './store/firebase';
import type { Store, StoreState } from './store/types';
import { Settings, type Theme } from './views/Settings';
import { Onboarding, Welcome } from './views/Start';
import { Activity, Home, Plan, Wallet, Wealth } from './views/Tabs';
import { Tools } from './views/Tools';

const pref = {
  get: (k: string) => { try { return localStorage.getItem(`budget.${k}`); } catch { return null; } },
  set: (k: string, v: string) => { try { localStorage.setItem(`budget.${k}`, v); } catch { /* Preferences are optional. */ } },
};
const TABS = [['home', 'M3 11 12 4l9 7v9h-6v-6H9v6H3z'], ['plan', 'M4 5h16v15H4zM4 10h16M9 3v4M15 3v4'], ['activity', 'M4 6h16M4 12h16M4 18h10'], ['wallet', 'M3 7h18v12H3zM3 11h18M16 15h2'], ['wealth', 'M4 18 10 12l4 4 6-9M15 7h5v5'], ['tools', 'M4 4h7v7H4zM13 4h7v7h-7zM4 13h7v7H4zM13 13h7v7h-7z']] as const;

export function App() {
  const [mode, setMode] = useState(pref.get('mode') ?? '');
  const [user, setUser] = useState<User | null | undefined>(cloudAvailable ? undefined : null);
  const [lang, setLangState] = useState<Lang>(() => (pref.get('lang') ?? navigator.language).startsWith('ar') ? 'ar' : 'en');
  const [theme, setThemeState] = useState<Theme>((pref.get('theme') as Theme | null) ?? 'auto');
  const setLang = useCallback((l: Lang) => { pref.set('lang', l); setLangState(l); }, []);
  const setTheme = (x: Theme) => { pref.set('theme', x); setThemeState(x); };
  const choose = (m: string) => { pref.set('mode', m); setMode(m); };
  useEffect(() => (cloudAvailable && mode !== 'device' ? watchUser(setUser) : undefined), [mode]);
  useEffect(() => { document.documentElement.lang = lang; document.documentElement.dir = lang === 'ar' ? 'rtl' : 'ltr'; }, [lang]);
  useEffect(() => { document.documentElement.dataset.theme = theme; }, [theme]);
  const t = useMemo(() => translator(lang), [lang]);
  const store = useMemo(() => (mode === 'device' ? deviceStore() : user ? cloudStore(user) : null), [mode, user]);

  if (store) return <Main key={store.uid} store={store} lang={lang} setLang={setLang} theme={theme} setTheme={setTheme} onLeave={() => choose('')} />;
  if (user === undefined) return <p className="loading">{t('loading')}</p>;
  return <Welcome t={t} lang={lang} setLang={setLang} onDevice={() => choose('device')} />;
}

type Editing = { kind: Kind; record?: Records[Kind] } | null;
function Main({ store, lang, setLang, theme, setTheme, onLeave }: { store: Store; lang: Lang; setLang: (l: Lang) => void; theme: Theme; setTheme: (t: Theme) => void; onLeave: () => void }) {
  const t = useMemo(() => translator(lang), [lang]);
  const [state, setState] = useState<StoreState | null>(null);
  const [tab, setTab] = useState('home');
  const [editing, setEditing] = useState<Editing>(null);
  const [settings, setSettings] = useState(false);
  const [toast, setToast] = useState<{ text: string; undo?: () => void } | null>(null);
  const [clock, setClock] = useState(() => new Date());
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
    edit: (kind, record) => setEditing({ kind, record }),
    remove: (kind, id) => {
      const paired = kind === 'receipts' && state.data.taxCosts.some((c) => c.id === id && !c.deletedAt);
      const set = (deleted: boolean) => { store.setDeleted(kind, id, deleted); if (paired) store.setDeleted('taxCosts', id, deleted); };
      set(true); setToast({ text: t('deleted'), undo: () => set(false) });
    },
    say: (text) => setToast({ text }),
  };
  const status = store.mode === 'device' ? 'deviceOnly' : state.pending ? 'waiting' : state.offline ? 'offline' : 'synced';
  return <BudgetContext value={budget}>
    <div className="app">
      <nav aria-label="BUDget"><img src="/icon.svg" alt="" width="36" height="36" />
        {TABS.map(([id, path]) => <button key={id} type="button" aria-current={tab === id ? 'page' : undefined} onClick={() => { setTab(id); window.scrollTo(0, 0); }}><svg viewBox="0 0 24 24" aria-hidden><path d={path} /></svg>{t(id)}</button>)}</nav>
      <main>
        <header className="top"><h1>{t(tab)}</h1><span className="status" data-status={status}>{t(status)}</span><button type="button" className="quiet" onClick={() => setSettings(true)}>{t('settings')}</button></header>
        {tab === 'home' && <Home go={setTab} />}{tab === 'plan' && <Plan />}{tab === 'activity' && <Activity />}{tab === 'wallet' && <Wallet />}{tab === 'wealth' && <Wealth />}{tab === 'tools' && <Tools />}
      </main>
      <button type="button" className="fab primary" onClick={() => setEditing({ kind: 'transactions' })} aria-label={t('addTransaction')}>+</button>
    </div>
    {editing && <RecordForm kind={editing.kind} record={editing.record} onClose={() => setEditing(null)} />}
    {settings && <Settings theme={theme} setTheme={setTheme} onLeave={onLeave} onClose={() => setSettings(false)} />}
    {banner}
  </BudgetContext>;
}
