import { useState, type FormEvent } from 'react';
import { logo } from '../theme';
import { errorKey, type Lang, type T } from '../i18n';
import { CURRENCIES } from '../model';
import { cloudAvailable, resetPassword, signIn, signUp } from '../store/firebase';
import type { Store } from '../store/types';

export function LanguageButton({ lang, setLang }: { lang: Lang; setLang: (l: Lang) => void }) {
  return <button type="button" className="quiet" lang={lang === 'en' ? 'ar' : 'en'} onClick={() => setLang(lang === 'en' ? 'ar' : 'en')}>{lang === 'en' ? 'العربية' : 'English'}</button>;
}

export function Welcome({ icon, t, lang, setLang, onDevice }: { icon: string; t: T; lang: Lang; setLang: (l: Lang) => void; onDevice: () => void }) {
  const [creating, setCreating] = useState(false), [email, setEmail] = useState(''), [password, setPassword] = useState('');
  const [message, setMessage] = useState(''), [busy, setBusy] = useState(false);
  async function run(work: () => Promise<unknown>, done = '') {
    setBusy(true); setMessage('');
    try { await work(); setMessage(done); } catch (e) { setMessage(t(errorKey(e))); } finally { setBusy(false); }
  }
  function submit(e: FormEvent) {
    e.preventDefault();
    if (creating && password.length < 10) { setMessage(t('weak')); return; }
    void run(() => (creating ? signUp : signIn)(email.trim(), password));
  }
  return <main className="start">
    <LanguageButton lang={lang} setLang={setLang} />
    <img src={logo(icon)} alt="" width="84" height="84" /><h1>BUDget</h1><p>{t('tagline')}</p>
    {cloudAvailable ? <form className="panel" onSubmit={submit}>
      <div className="field"><label htmlFor="email">{t('email')}</label><input id="email" type="email" dir="ltr" autoComplete="email" required value={email} aria-describedby={creating ? undefined : 'which-login'} onChange={(e) => setEmail(e.target.value)} />{!creating && <small id="which-login">{t('whichLogin')}</small>}</div>
      <div className="field"><label htmlFor="password">{t('password')}</label><input id="password" type="password" dir="ltr" autoComplete={creating ? 'new-password' : 'current-password'} required value={password} onChange={(e) => setPassword(e.target.value)} />{creating && <small>{t('weak')}</small>}</div>
      <p role="status" className="error">{message}</p>
      <button type="submit" className="primary" disabled={busy}>{t(creating ? 'signUp' : 'signIn')}</button>
      <button type="button" className="quiet" onClick={() => { setCreating(!creating); setMessage(''); }}>{t(creating ? 'haveAccount' : 'needAccount')}</button>
      {!creating && <button type="button" className="quiet" disabled={!email || busy} onClick={() => void run(() => resetPassword(email.trim()).catch((e) => { if (errorKey(e) !== 'badLogin') throw e; }), t('resetSent'))}>{t('forgot')}</button>}
    </form> : <p className="panel muted">{t('cloudOff')}</p>}
    <button type="button" className={cloudAvailable ? '' : 'primary'} onClick={onDevice}>{t('tryDevice')}</button>
    <small className="muted">{t('deviceNote')}</small>
  </main>;
}

export function Onboarding({ t, lang, setLang, store, onLeave }: { t: T; lang: Lang; setLang: (l: Lang) => void; store: Store; onLeave: () => void }) {
  const [name, setName] = useState(''), [currency, setCurrency] = useState('CAD'), [day, setDay] = useState(1), [starter, setStarter] = useState(true);
  function submit(e: FormEvent) {
    e.preventDefault();
    if (!name.trim()) return;
    store.createProfile({ displayName: name.trim(), currency, currencyExponent: CURRENCIES[currency], cycleStartDay: day, language: lang, manualAssetsMinor: 0, timeZone: Intl.DateTimeFormat().resolvedOptions().timeZone });
    const colors = ['7C3AED', '16A34A', 'EA580C', '2563EB', 'CA8A04', 'DB2777'];
    if (starter) store.create('categories', t('starterNames').split(',').map((n, i) => ({ id: crypto.randomUUID(), values: { name: n, limitMinor: 0, color: colors[i], icon: 'tag', isEssential: i < 2 || i === 4 } })));
  }
  return <main className="start"><LanguageButton lang={lang} setLang={setLang} /><h1>{t('setUp')}</h1>
    <form className="panel" onSubmit={submit}>
      <div className="field"><label htmlFor="name">{t('yourName')}</label><input id="name" required maxLength={80} autoComplete="given-name" value={name} onChange={(e) => setName(e.target.value)} /></div>
      <div className="field"><label htmlFor="currency">{t('currency')}</label><select id="currency" value={currency} onChange={(e) => setCurrency(e.target.value)}>{Object.keys(CURRENCIES).map((c) => <option key={c}>{c}</option>)}</select><small>{t('currencyFixed')}</small></div>
      <div className="field"><label htmlFor="cycle">{t('cycleStartDay')}</label><select id="cycle" value={day} onChange={(e) => setDay(Number(e.target.value))}>{Array.from({ length: 28 }, (_, i) => <option key={i}>{i + 1}</option>)}</select><small>{t('cycleHint')}</small></div>
      <label className="check"><input type="checkbox" checked={starter} onChange={(e) => setStarter(e.target.checked)} />{t('starter')}</label>
      <button type="submit" className="primary">{t('start')}</button>
    </form>
    <button type="button" className="quiet" onClick={() => void store.leave().then(onLeave)}>{t(store.mode === 'device' ? 'switchMode' : 'signOut')}</button></main>;
}
