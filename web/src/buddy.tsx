import type { ReactNode } from 'react';
import type { Place } from './moments';
import { usePref } from './prefs';
import { buddy, iconOf } from './theme';

/** Each place has its own colour. The same ones as BuddyScene.swift. */
export const TINT: Record<Place, string> = { money: '#ff9e40', slow: '#a88cf5', bill: '#b899ff', night: '#7878ff', plan: '#a8dbff', receipt: '#ff9e40', wallet: '#7878ff', grow: '#8cf0b0', prayer: '#ff8a4d', car: '#8cf0b0' };
const MOOD: Partial<Record<Place, 'worried' | 'asleep' | 'happy'>> = { slow: 'worried', night: 'asleep', grow: 'happy' };

/** Buddy's face is drawn here, so he can smile, worry, blink or sleep in every colour & outfit. */
function Face({ mood, light }: { mood?: 'worried' | 'asleep' | 'happy'; light: boolean }) {
  const ink = light ? '#f7f7f7' : '#0a0a0d', glint = light ? '#1a1a1a' : '#fff';
  const line = (d: string, width: number) => <path d={d} fill="none" stroke={ink} strokeWidth={width} strokeLinecap="round" />;
  return <g transform="translate(163.3 339.8) scale(.54)">
    {mood === 'asleep' ? <>{line('M-80-28Q-52 6-24-28M24-28Q52 6 80-28', 18)}<ellipse cx="0" cy="42" rx="13" ry="15" fill={ink} /></>
      : mood === 'happy' ? <>{line('M-79-14Q-52-52-25-14M25-14Q52-52 79-14', 18)}<path d="M-34 20H34Q30 62 0 62T-34 20Z" fill={ink} stroke={ink} strokeWidth="8" strokeLinejoin="round" /></>
      : <><g className="eyes">{[-52, 52].map((x) => <g key={x}><rect x={x - 25} y="-58" width="50" height="80" rx="25" fill={ink} /><circle cx={x + 8} cy="-37" r="11" fill={glint} /></g>)}</g>
        {mood === 'worried' ? line('M-84-76L-38-96M84-76L38-96M-26 52Q0 32 26 52', 15) : line('M-36 34Q0 68 36 34', 17)}</>}
  </g>;
}
export function Buddy({ mood, ...place }: { mood?: 'worried' | 'asleep' | 'happy'; x?: number; y?: number; height?: number; className?: string }) {
  const [icon] = usePref('icon'), id = iconOf(icon).id;
  const height = place.height ?? 576;
  return <svg x={place.x} y={place.y} width={height * 336 / 576} height={height} viewBox="0 0 336 576" className={place.className ?? 'buddy'} aria-hidden><g className="body"><image href={buddy(id)} width="336" height="576" /><Face mood={mood} light={id === 'white'} /></g></svg>;
}

const paper = 'M34 176H152V432L132 416L113 432L93 416L73 432L54 416L34 432Z';
const stroke = (d: string, color: string, width: number) => <path d={d} stroke={color} strokeWidth={width} fill="none" strokeLinecap="round" strokeLinejoin="round" />;
/** A mosque at sunset, kept inside the circle. */
const mosque = <g clipPath="url(#sunset)"><clipPath id="sunset"><circle cx="195" cy="212" r="160" /></clipPath><path fill="#3b144f" d="M150 460V280H176C176 200 226 170 262 126C298 170 348 200 348 280H374V460ZM258 128V96H266V128ZM86 460V160L108 112L130 160V460ZM76 200H140V216H76Z" /><path fill="#ffc46b" d="M236 460V370Q236 334 262 316Q288 334 288 370V460Z" /><path fill="#fff0c9" d="M262 60A20 20 0 1 0 282 80A17 17 0 1 1 262 60Z" /></g>;
const FRONT: Partial<Record<Place, ReactNode>> = {
  bill: <><path d={paper} fill="#fff" />{stroke('M56 212H128M56 244H128M56 276H104', '#ccc', 10)}{stroke('M66 338L86 360L122 316', '#2ead66', 14)}</>,
  receipt: <><path d={paper} fill="#fff" />{stroke('M56 212H128M56 244H128M56 276H128M56 308H96', '#ccc', 10)}{stroke('M56 360H128', '#ff9e40', 16)}</>,
  plan: <><rect x="30" y="212" width="136" height="206" rx="16" fill="#fff" /><path d="M46 212H150Q166 212 166 228V258H30V228Q30 212 46 212Z" fill="#ff5c8f" />{stroke('M66 200V224M130 200V224', '#4d4d4d', 9)}
    {Array.from({ length: 9 }, (_, i) => <circle key={i} cx={66 + (i % 3) * 32} cy={292 + Math.floor(i / 3) * 34} r="9" fill={i < 5 ? '#8cf0b0' : '#d6d6d6'} />)}</>,
  wallet: <><path d="M20 236L154 200Q168 197 172 210L190 278Q193 292 180 296L46 332Q32 335 28 322L10 254Q7 240 20 236Z" fill="#8cf0b0" /><rect x="10" y="300" width="172" height="114" rx="16" fill="#fff" /><path d="M10 324H182V346H10Z" fill="#292929" /><path d="M28 376H84V390H28Z" fill="#ccc" /></>,
  grow: <>{stroke('M44 430C44 380 40 350 46 300', '#2ea869', 10)}{stroke('M346 430C346 390 350 370 344 336', '#2ea869', 10)}
    <path fill="#5cd18c" d="M45 360C12 358 -6 338 -10 310C22 306 44 326 45 360ZM46 330C78 328 98 306 100 276C66 274 46 296 46 330ZM46 304C28 290 26 266 36 246C56 260 58 286 46 304ZM346 400C314 398 296 380 292 354C322 350 344 370 346 400ZM346 372C376 370 396 350 398 324C366 322 346 342 346 372ZM344 340C330 326 328 306 338 288C354 302 356 324 344 340Z" /></>,
  car: <><path d="M56 180H124Q146 180 146 202V430H34V202Q34 180 56 180Z" fill="#fff" /><path d="M64 202H116Q128 202 128 214V256Q128 268 116 268H64Q52 268 52 256V214Q52 202 64 202Z" fill="#1c1c1c" />{stroke('M146 240H164Q176 240 176 254V350Q176 366 190 366', '#ccc', 9)}
    <path d="M24 408H156V434H24Z" fill="#ccc" /><path d="M90 296C72 320 66 332 66 344Q66 368 90 368Q114 368 114 344C114 332 108 320 90 296Z" fill="#ff9e40" /></>,
  night: <><path d="M34 322Q195 274 356 322V404Q356 432 328 432H62Q34 432 34 404Z" fill="#333354" /><path d="M34 322Q195 274 356 322V368Q195 320 34 368Z" fill="#fff" opacity=".16" /></>,
};

/** Buddy in his circle, with whatever the page is about. */
export function Scene({ place }: { place: Place }) {
  const [x, y, height] = place === 'night' ? [98, 66, 330] : place === 'prayer' ? [6, 236, 190] : FRONT[place] && place !== 'grow' ? [156, 60, 370] : [84, 56, 380];
  return <svg className="scene" viewBox="0 0 390 440" aria-hidden style={{ '--tint': TINT[place] } as React.CSSProperties}>
    <circle className="globe" cx="195" cy="212" r="160" />{place === 'prayer' && mosque}<ellipse className="hill" cx="195" cy="660" rx="400" ry="250" />
    {place === 'night' && <path d="M104 180H286Q338 180 338 232V360H52V232Q52 180 104 180Z" fill="#fff" />}
    <Buddy x={x} y={y} height={height} mood={MOOD[place]} />{FRONT[place]}
  </svg>;
}
