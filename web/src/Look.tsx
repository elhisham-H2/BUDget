import type { Lang, T } from './i18n';
import { ACCENTS, ICONS, logo } from './theme';

export interface LookState { accent: string; setAccent: (id: string) => void; icon: string; setIcon: (id: string) => void }
/** Pick a colour for the whole app & a logo. */
export function Look({ t, lang, accent, setAccent, icon, setIcon }: LookState & { t: T; lang: Lang }) {
  const name = (x: { name: string; ar: string }) => (lang === 'ar' ? x.ar : x.name);
  const chosen = ACCENTS.find((a) => a.id === accent)!;
  return <>
    <fieldset className="swatches"><legend>{t('colour')}: {name(chosen)}</legend>
      {ACCENTS.map((a) => <input key={a.id} type="radio" name="accent" aria-label={name(a)} title={name(a)} checked={a.id === accent} onChange={() => setAccent(a.id)}
        style={{ background: a.id === 'plainBlack' ? '#000' : a.id === 'plainWhite' ? '#fff' : `linear-gradient(135deg, #${a.highlight}, #${a.primary})`, border: a.only ? '1px solid #8888' : 0 }} />)}
      {chosen.only && <small className="wide">{t(chosen.only === 'dark' ? 'alwaysDark' : 'alwaysLight')}</small>}
    </fieldset>
    <fieldset className="icons"><legend>{t('appIcon')}</legend>
      {[['colour', 'colours'], ['holiday', 'holidays']].map(([group, title]) => <section key={group}><small>{t(title)}</small><div>{ICONS.filter((i) => i.group === group).map((i) => <label key={i.id}><input type="radio" name="icon" checked={i.id === icon} onChange={() => setIcon(i.id)} /><img src={logo(i.id)} alt="" width="60" height="60" loading="lazy" />{name(i)}</label>)}</div></section>)}
      <small>{t('iconHint')}</small>
    </fieldset>
  </>;
}
