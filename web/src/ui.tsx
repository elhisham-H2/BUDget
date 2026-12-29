import { useEffect, useId, useRef, type ReactNode } from 'react';
import { useBudget } from './context';
import type { T } from './i18n';
import type { Kind } from './model';
import { usePref } from './prefs';
import { buddy, iconOf } from './theme';

export function Dialog({ title, t, onClose, children }: { title: string; t: T; onClose: () => void; children: ReactNode }) {
  const ref = useRef<HTMLDialogElement>(null);
  const id = useId();
  useEffect(() => { if (!ref.current?.open) ref.current?.showModal(); }, []);
  return (
    <dialog ref={ref} aria-labelledby={id} onCancel={(e) => { e.preventDefault(); onClose(); }}>
      <header><h2 id={id}>{title}</h2><button type="button" className="quiet" onClick={onClose} aria-label={t('close')}>✕</button></header>
      {children}
    </dialog>
  );
}
/** The top of every page: the one number that matters, & Buddy. */
export function Hero({ label, amount, note, big, children }: { label: string; amount: string; note?: ReactNode; big?: boolean; children?: ReactNode }) {
  const [icon] = usePref('icon');
  return <section className={big ? 'hero lead' : 'hero'}>
    <div className="hero-main"><div><p>{label}</p><h2><bdi>{amount}</bdi></h2>{note && <p>{note}</p>}</div><img src={buddy(iconOf(icon).id)} alt="" /></div>
    {children}
  </section>;
}
export const Line = ({ label, value, tone }: { label: string; value: ReactNode; tone?: string }) => <p className="line"><span>{label}</span><strong className={tone}><bdi>{value}</bdi></strong></p>;
export const Panel = ({ title, children }: { title: string; children: ReactNode }) => <section className="panel tool"><header><h2>{title}</h2></header>{children}</section>;
export function Section({ kind, title, children, count, hint, footer }: { kind: Kind; title: string; children: ReactNode; count: number; hint?: string; footer?: ReactNode }) {
  const { t, edit } = useBudget();
  return (
    <section className="panel">
      <header><h2>{title}</h2><button type="button" className="quiet" onClick={() => edit(kind)} aria-label={`${t('add')} ${t(`one_${kind}`)}`}>+ {t('add')}</button></header>
      {count ? <ul className="rows">{children}</ul> : <p className="muted">{hint ?? t('empty')}</p>}
      {footer}
    </section>
  );
}
export function Row({ onOpen, title, sub, end, endSub, color, action, children }: {
  onOpen: () => void; title: string; sub?: ReactNode; end: ReactNode; endSub?: ReactNode; color?: string; action?: ReactNode; children?: ReactNode;
}) {
  return (
    <li>
      <div className="row">
        <button type="button" className="row-main" onClick={onOpen}>
          {color && <span className="dot" style={{ background: `#${color}` }} aria-hidden />}
          <span className="grow"><span className="name">{title}</span>{sub && <small>{sub}</small>}</span>
          <span className="end"><bdi>{end}</bdi>{endSub && <small>{endSub}</small>}</span>
        </button>
        {action}
      </div>
      {children}
    </li>
  );
}
export function Bar({ value, max, color, label }: { value: number; max: number; color?: string; label: string }) {
  const pct = max > 0 ? Math.min(100, (value / max) * 100) : value > 0 ? 100 : 0;
  return (
    <div className="bar" role="progressbar" aria-label={label} aria-valuemin={0} aria-valuemax={100} aria-valuenow={Math.round(pct)}>
      <span className={value > max ? 'over' : ''} style={{ width: `${pct}%`, ...(color && value <= max ? { background: `#${color}` } : {}) }} />
    </div>
  );
}
