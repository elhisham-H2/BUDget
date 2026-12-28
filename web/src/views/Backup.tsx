import { useState, type FormEvent } from 'react';
import { BackupProblem, lockedBackup, MAX_FILE, MIN_PASSWORD, restore } from '../backup';
import { useBudget } from '../context';

/** Saves a locked file to this device, or puts one back. Nothing is uploaded. */
export function Backup() {
  const { t, store, profile, data } = useBudget();
  const [mode, setMode] = useState<'save' | 'restore' | null>(null), [password, setPassword] = useState(''), [again, setAgain] = useState('');
  const [file, setFile] = useState<File | null>(null), [message, setMessage] = useState(''), [busy, setBusy] = useState(false);
  const show = (m: typeof mode) => { setMode(m); setPassword(''); setAgain(''); setFile(null); setMessage(''); };
  const ready = mode === 'save' ? password.length >= MIN_PASSWORD && password === again : !!file && !!password;
  const go = async (e: FormEvent) => {
    e.preventDefault(); setBusy(true); setMessage('');
    let result = mode === 'save' ? 'backupDone' : 'backupBack';
    try {
      if (mode === 'save') {
        const link = document.createElement('a');
        link.href = URL.createObjectURL(new Blob([await lockedBackup(profile, data, password)], { type: 'application/json' }));
        link.download = 'BUDget backup.json'; link.click();
        setTimeout(() => URL.revokeObjectURL(link.href), 60_000);
      } else {
        if (file!.size > MAX_FILE) throw new BackupProblem('backupFailed');
        await restore(await file!.text(), password, store, { profile, data });
      }
      show(null);
    } catch (x) { result = x instanceof BackupProblem ? x.message : 'backupFailed'; }
    setMessage(result); setBusy(false);
  };
  const secret = (id: string, label: string, value: string, set: (v: string) => void) => <div className="field wide"><label htmlFor={id}>{t(label)}</label><input id={id} type="password" autoComplete="new-password" value={value} onChange={(e) => set(e.target.value)} /></div>;
  return <fieldset className="wide group"><legend>{t('backup')}</legend><small>{t(mode === 'restore' ? 'backupMerge' : 'backupHint')}</small>
    {mode ? <form className="fields flat" onSubmit={(e) => void go(e)}>
      {mode === 'restore' && <div className="field wide"><label htmlFor="b-file">{t('backupFile')}</label><input id="b-file" type="file" accept=".json,application/json" onChange={(e) => setFile(e.target.files?.[0] ?? null)} /></div>}
      {secret('b-pass', mode === 'save' ? 'backupPassword' : 'backupItsPassword', password, setPassword)}{mode === 'save' && secret('b-again', 'backupAgain', again, setAgain)}
      <div className="wide"><button type="submit" className="primary" disabled={!ready || busy}>{t(mode === 'save' ? 'backupNow' : 'backupRestore')}</button> <button type="button" disabled={busy} onClick={() => show(null)}>{t('cancel')}</button></div>
    </form> : <div><button type="button" onClick={() => show('save')}>{t('backupNow')}</button> <button type="button" onClick={() => show('restore')}>{t('backupRestore')}</button></div>}
    <p role="status">{message && t(message)}</p>
  </fieldset>;
}
