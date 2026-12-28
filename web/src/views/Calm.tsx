import { useEffect, useState, type ReactNode } from 'react';
import { useBudget } from '../context';
import { live, type SavingsGoal } from '../model';
import { parseMoney } from '../money';
import { togglePaid } from '../paid';
import { prefs, usePref } from '../prefs';
import { occurredAt } from '../RecordForm';
import { Bar, Dialog } from '../ui';
import { Wallet } from './Tabs';

export type View = '' | 'simple' | 'kids';
const Big = ({ picture, color, onClick, children }: { picture: string; color: string; onClick: () => void; children: ReactNode }) =>
  <button type="button" className="big" onClick={onClick}><span style={{ background: color }} aria-hidden>{picture}</span><strong>{children}</strong></button>;

/** Big text & a few big buttons. It can also read the numbers aloud. */
export function SimpleHome({ openSettings }: { openSettings: () => void }) {
  const { t, money, summary: s, data, today, edit, store, profile, say } = useBudget();
  const [screen, setScreen] = useState<'bills' | 'cards' | null>(null);
  const bills = live(data.bills).sort((a, b) => a.dueDay - b.dueDay), waiting = bills.find((b) => b.lastPaidCycle !== s.cycle.start);
  useEffect(() => () => window.speechSynthesis?.cancel(), []);
  const speak = () => {
    const voices = window.speechSynthesis?.getVoices() ?? [];
    // Only voices on this device, so the amounts are never sent anywhere.
    const voice = voices.find((v) => v.localService && v.lang.startsWith(profile.language));
    if (!voice) return say(t('noVoice'));
    const words = new SpeechSynthesisUtterance(`${t('spendToday')} ${money(s.safeToSpendToday)}. ${t('spentMonth')} ${money(s.expense)}.${waiting ? ` ${t('nextBill')} ${waiting.name}, ${money(waiting.amountMinor - waiting.reimbursementMinor)}.` : ''}`);
    words.voice = voice; words.lang = voice.lang; words.rate = .9;
    window.speechSynthesis.cancel(); window.speechSynthesis.speak(words);
  };
  return <main className="calm">
    <header><h1>BUDget</h1><button type="button" onClick={openSettings}>{t('settings')}</button></header>
    <section className="panel today"><h2>{t('spendToday')}</h2><p className="huge"><bdi>{money(s.safeToSpendToday)}</bdi></p><p>{t('spentMonth')} <bdi>{money(s.expense)}</bdi></p><button type="button" onClick={speak}>🔊 {t('readAloud')}</button></section>
    <Big picture="−" color="#dc2626" onClick={() => edit('transactions')}>{t('iSpent')}</Big>
    <Big picture="+" color="#15803d" onClick={() => edit('transactions', undefined, { type: 'income' })}>{t('iGot')}</Big>
    <Big picture="🗓" color="#2563eb" onClick={() => setScreen('bills')}>{t('myBills')}</Big>
    <Big picture="💳" color="#c2410c" onClick={() => setScreen('cards')}>{t('myCards')}</Big>
    {screen && <Dialog title={t(screen === 'bills' ? 'myBills' : 'myCards')} t={t} onClose={() => setScreen(null)}><div className="calm inside">
      {screen === 'cards' ? <Wallet /> : <>{bills.length === 0 && <p>{t('noBills')}</p>}
        {bills.map((b) => { const paid = b.lastPaidCycle === s.cycle.start; return <section key={b.id} className="panel"><h3>{b.name}</h3><p className="huge small"><bdi>{money(b.amountMinor - b.reimbursementMinor)}</bdi></p><p className={paid ? 'good' : 'warn'}>{paid ? t('paid') : `${t('dueOnDay')} ${b.dueDay}`}</p>
          <button type="button" onClick={() => void togglePaid(store, data, 'bills', b, s.cycle.start, today, occurredAt(today, today))}>{t(paid ? 'markUnpaid' : 'markPaid')}</button></section>; })}
        <button type="button" onClick={() => edit('bills')}>+ {t('addBill')}</button></>}
    </div></Dialog>}
  </main>;
}

const hash = async (pin: string, salt: string) => [...new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(`${salt}:${pin}`)))].map((b) => b.toString(16).padStart(2, '0')).join('');
/** After a forgotten PIN, Kids View can be closed a day later, so nobody is locked out for good. */
const DAY = 864e5;

export function KidsSetup({ onClose }: { onClose: () => void }) {
  const { t, profile } = useBudget();
  const [allowance, setAllowance] = useState(prefs.get('private.kids.allowance')), [pin, setPin] = useState(''), [error, setError] = useState('');
  return <Dialog title={t('kidsView')} t={t} onClose={onClose}><form className="fields" onSubmit={async (e) => {
    e.preventDefault();
    const amount = parseMoney(allowance, profile.currencyExponent);
    if (!amount || amount <= 0) return setError('badMoney');
    if (!/^\d{4,8}$/.test(pin)) return setError('badPin');
    const salt = crypto.randomUUID();
    prefs.set('private.kids.allowance', allowance); prefs.set('private.kids.pin', `${salt}:${await hash(pin, salt)}`); prefs.set('private.kids.forgot', ''); prefs.set('private.view', 'kids');
    onClose();
  }}>
    <p className="wide">{t('kidsHint')}</p>
    <div className="field"><label htmlFor="kid-cash">{t('allowance')}</label><input id="kid-cash" inputMode="decimal" dir="ltr" value={allowance} onChange={(e) => setAllowance(e.target.value)} /></div>
    <div className="field"><label htmlFor="kid-pin">{t('grownUpPin')}</label><input id="kid-pin" type="password" inputMode="numeric" autoComplete="off" dir="ltr" maxLength={8} value={pin} onChange={(e) => setPin(e.target.value)} /></div>
    <p role="alert" className="error wide">{error && t(error)}</p><div className="wide"><button type="submit" className="primary">{t('turnOn')}</button></div>
  </form></Dialog>;
}
function LeaveKids({ onClose }: { onClose: () => void }) {
  const { t } = useBudget();
  const [pin, setPin] = useState(''), [error, setError] = useState(''), [wait, setWait] = useState(0), [forgot, setForgot] = usePref('private.kids.forgot');
  const tries = Number(prefs.get('private.kids.tries')), until = Number(prefs.get('private.kids.until')), open = !!forgot && Date.now() - Number(forgot) > DAY;
  const leave = () => { for (const k of ['pin', 'forgot', 'tries', 'until']) prefs.set(`private.kids.${k}`, ''); prefs.set('private.view', ''); };
  return <Dialog title={t('grownUps')} t={t} onClose={onClose}><form className="fields" key={wait} onSubmit={async (e) => {
    e.preventDefault();
    if (open) return leave();
    if (Date.now() < until) return setError('pinWait');
    const [salt, saved] = prefs.get('private.kids.pin').split(':');
    if (!saved || await hash(pin, salt) === saved) return leave();
    prefs.set('private.kids.tries', String(tries + 1));
    if (tries >= 4) prefs.set('private.kids.until', String(Date.now() + 3e4 * 2 ** Math.min(tries - 4, 5)));
    setPin(''); setError('wrongPin'); setWait(wait + 1);
  }}>
    {open ? <p className="wide">{t('forgotReady')}</p> : <div className="field wide"><label htmlFor="out-pin">{t('grownUpPin')}</label><input id="out-pin" type="password" inputMode="numeric" autoComplete="off" autoFocus dir="ltr" maxLength={8} value={pin} onChange={(e) => setPin(e.target.value)} /></div>}
    <p role="alert" className="error wide">{error && t(error)}</p>
    <div className="wide"><button type="submit" className="primary">{t('leaveKids')}</button> {!open && (forgot ? <small>{t('forgotWait')}</small> : <button type="button" className="quiet" onClick={() => setForgot(String(Date.now()))}>{t('forgotPin')}</button>)}</div>
  </form></Dialog>;
}

/** An allowance, what was spent & a savings jar. No links, maps or settings, & a grown-up unlocks the way out. */
export function KidsHome() {
  const { t, money, summary: s, data, today, store, profile } = useBudget();
  const [sheet, setSheet] = useState<'spend' | 'save' | 'out' | null>(null);
  const allowance = parseMoney(prefs.get('private.kids.allowance'), profile.currencyExponent) ?? 0, left = Math.max(0, allowance - s.expense), jar = live(data.savingsGoals)[0] as SavingsGoal | undefined;
  const done = (amount: number, title: string) => {
    if (sheet === 'spend') store.create('transactions', [{ id: crypto.randomUUID(), values: { type: 'expense', amountMinor: amount, title, localDate: today, occurredAt: occurredAt(today, today), categoryId: live(data.categories)[0]?.id ?? null, cardId: null, toCardId: null, paymentMethod: 'cash', source: 'manual', importRef: null, notes: null } }]);
    else if (jar) store.update('savingsGoals', jar.id, { currentMinor: jar.currentMinor + amount });
    else store.create('savingsGoals', [{ id: crypto.randomUUID(), values: { name: title, targetMinor: amount, currentMinor: 0, color: 'F59E0B', icon: 'star', deadline: null, notes: null } }]);
    setSheet(null);
  };
  return <main className="calm kids">
    <h1>{t('hi')} <bdi>{profile.displayName.split(' ')[0]}</bdi>! 👋</h1>
    <section className="pig"><span aria-hidden>🐷</span><h2>{t('youHaveLeft')}</h2><p className="huge"><bdi>{money(left)}</bdi></p><Bar value={left} max={allowance} color={left > allowance / 4 ? '4ade80' : 'fbbf24'} label={t('youHaveLeft')} />
      <p>{t(left <= 0 ? 'usedUp' : left < allowance / 4 ? 'almostUsed' : 'doingGreat')}</p></section>
    {jar && <section className="jar"><h2>🫙 {jar.name}</h2><Bar value={Math.min(jar.currentMinor, jar.targetMinor)} max={jar.targetMinor} color="fde047" label={jar.name} /><p><bdi>{money(jar.currentMinor)}</bdi> / <bdi>{money(jar.targetMinor)}</bdi></p>{jar.currentMinor >= jar.targetMinor && <h2>{t('youDidIt')}</h2>}</section>}
    <Big picture="🛍️" color="#ea580c" onClick={() => setSheet('spend')}>{t('bought')}</Big>
    <Big picture="⭐️" color="#15803d" onClick={() => setSheet('save')}>{t(jar ? 'putInJar' : 'startJar')}</Big>
    <button type="button" className="quiet" onClick={() => setSheet('out')}>🔒 {t('grownUps')}</button>
    {sheet === 'out' ? <LeaveKids onClose={() => setSheet(null)} /> : sheet && <KidsAmount saving={sheet === 'save'} jar={jar} limit={left} onDone={done} onClose={() => setSheet(null)} />}
  </main>;
}
function KidsAmount({ saving, jar, limit, onDone, onClose }: { saving: boolean; jar?: SavingsGoal; limit: number; onDone: (amount: number, title: string) => void; onClose: () => void }) {
  const { t, profile } = useBudget();
  const [text, setText] = useState(''), [title, setTitle] = useState('');
  const amount = parseMoney(text, profile.currencyExponent) ?? 0, isNew = saving && !jar, named = !saving || isNew, tooMuch = !saving && amount > limit;
  return <Dialog title={t(isNew ? 'savingFor' : saving ? 'savingHowMuch' : 'whatBought')} t={t} onClose={onClose}><form className="calm inside" onSubmit={(e) => { e.preventDefault(); onDone(amount, title.trim()); }}>
    {named && <input aria-label={t(isNew ? 'savingFor' : 'whatBought')} placeholder={t(isNew ? 'aBike' : 'iceCream')} maxLength={80} value={title} onChange={(e) => setTitle(e.target.value)} />}
    <input aria-label={t(isNew ? 'howMuchCost' : 'howMuch')} placeholder={t(isNew ? 'howMuchCost' : 'howMuch')} inputMode="decimal" dir="ltr" value={text} onChange={(e) => setText(e.target.value)} />
    <p role="status" className="warn">{tooMuch && t('tooMuch')}</p>
    <button type="submit" className="primary" disabled={amount <= 0 || tooMuch || (named && !title.trim())}>{t('done')}</button>
  </form></Dialog>;
}
