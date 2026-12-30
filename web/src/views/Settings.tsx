import { useState } from 'react';
import { useBudget } from '../context';
import { errorKey, type Lang } from '../i18n';
import { Look, type LookState } from '../Look';
import { accentOf, type Theme } from '../theme';
import { prefs, usePref } from '../prefs';
import { Dialog } from '../ui';
import { Backup } from './Backup';
import { KidsSetup, type View } from './Calm';
import { FaithSettings } from './Faith';

export function Settings({ look, lang, theme, setTheme, onLeave, onClose }: { look: LookState; lang: Lang; theme: Theme; setTheme: (t: Theme) => void; onLeave: () => void; onClose: () => void }) {
  const { t, store, profile } = useBudget();
  const [name, setName] = useState(profile.displayName), [deleting, setDeleting] = useState(false), [password, setPassword] = useState(''), [error, setError] = useState(''), [busy, setBusy] = useState(false);
  const device = store.mode === 'device', [view, setView] = usePref('private.view'), [kids, setKids] = useState(false);
  const run = async (work: () => Promise<void>) => { setBusy(true); setError(''); try { await work(); onLeave(); } catch (e) { setError(t(errorKey(e))); setBusy(false); } };
  return <Dialog title={t('settings')} t={t} onClose={onClose}>
    <div className="fields">
      <div className="field wide"><label htmlFor="set-name">{t('yourName')}</label><input id="set-name" maxLength={80} value={name} onChange={(e) => setName(e.target.value)} onBlur={() => { const n = name.trim(); if (n && n !== profile.displayName) store.updateProfile({ displayName: n }); else if (!n) setName(profile.displayName); }} /></div>
      <div className="field"><label htmlFor="set-day">{t('cycleStartDay')}</label><select id="set-day" value={profile.cycleStartDay} onChange={(e) => store.updateProfile({ cycleStartDay: Number(e.target.value) })}>{Array.from({ length: 28 }, (_, i) => <option key={i}>{i + 1}</option>)}</select></div>
      <div className="field"><label htmlFor="set-lang">{t('language')}</label><select id="set-lang" value={profile.language} onChange={(e) => store.updateProfile({ language: e.target.value })}><option value="en">English</option><option value="ar">العربية</option></select></div>
      <div className="field"><label htmlFor="set-theme">{t('appearance')}</label><select id="set-theme" disabled={!!accentOf(look.accent).only} value={accentOf(look.accent).only ?? theme} onChange={(e) => setTheme(e.target.value as Theme)}>{['auto', 'light', 'dark'].map((x) => <option key={x} value={x}>{t(x)}</option>)}</select></div>
      <div className="field"><span>{t('currency')}</span><strong>{profile.currency}</strong></div>
      <fieldset className="wide group"><legend>{t('view')}</legend>
        {(['', 'simple', 'kids'] as View[]).map((v) => <label key={v} className="check"><input type="radio" name="view" checked={view === v} onChange={() => { if (v === 'kids') setKids(true); else setView(v); }} /><span>{t(v ? `${v}View` : 'fullView')}{v && <small>{t(`${v}ViewHint`)}</small>}</span></label>)}</fieldset>
      <FaithSettings />
      <Backup />
      <Look t={t} lang={lang} {...look} />
      <div className="wide"><button type="button" disabled={busy} onClick={() => { if (!store.hasPendingWrites() || window.confirm(t('signOutPending'))) void run(store.leave); }}>{t(device ? 'switchMode' : 'signOut')}</button></div>
      <div className="wide danger-zone">
        {!deleting ? <button type="button" className="danger" onClick={() => setDeleting(true)}>{t(device ? 'deleteDevice' : 'deleteAccount')}</button>
          : <form onSubmit={(e) => { e.preventDefault(); void run(async () => { await store.deleteEverything(password); prefs.eraseMine(); }); }}>
            <p>{t('deleteWarn')}</p>
            {!device && <div className="field"><label htmlFor="del-pass">{t('password')}</label><input id="del-pass" type="password" dir="ltr" required autoComplete="current-password" value={password} onChange={(e) => setPassword(e.target.value)} /></div>}
            <button type="button" onClick={() => setDeleting(false)}>{t('cancel')}</button> <button type="submit" className="danger solid" disabled={busy}>{t('deleteForever')}</button></form>}
        <p role="status" className="error">{error}</p>
      </div>
    </div>
    {kids && <KidsSetup onClose={() => { setKids(false); if (prefs.get('private.view') === 'kids') onClose(); }} />}
  </Dialog>;
}
