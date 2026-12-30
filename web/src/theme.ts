import themes from '../../shared/themes.json';

export type Theme = 'auto' | 'light' | 'dark';
export interface Accent { id: string; name: string; ar: string; primary: string; highlight: string; deep: string; only?: string }
export const ACCENTS: Accent[] = themes.accents, ICONS = themes.icons;
export const accentOf = (id: string | null) => ACCENTS.find((a) => a.id === id) ?? ACCENTS[0];
export const iconOf = (id: string | null) => ICONS.find((i) => i.id === id) ?? ICONS[0];
export const logo = (id: string) => `/icons/${id}.webp`;
/** Buddy on his own, in the colour or holiday outfit of the picked logo. */
export const buddy = (id: string) => `/buddies/${id}.webp`;

type Rgb = [number, number, number];
const rgb = (hex: string) => [0, 2, 4].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255) as Rgb;
const mix = (a: Rgb, b: Rgb, t: number) => a.map((x, i) => x + (b[i] - x) * t) as Rgb;
const grey = (x: number): Rgb => [x, x, x];
const css = (c: Rgb, alpha = 1) => `rgb(${c.map((x) => Math.round(x * 255)).join(' ')} / ${alpha})`;

/** The same amounts as Theme.swift & Theme.kt. See section 5B of shared/SPEC.md. */
export function palette(a: Accent, dark: boolean): Record<string, string> {
  const p = rgb(a.primary), hi = rgb(a.highlight), deep = rgb(a.deep), white = grey(1), black = grey(0), plain = !!a.only;
  const tone = (light: number, darkBy: number, lift: number, plainLight: number, plainDark: number) =>
    plain ? grey(dark ? plainDark : plainLight) : dark ? mix(grey(lift), deep, darkBy) : mix(white, p, light);
  const bg = tone(.07, .06, .003, 1, 0), panel = tone(0, .2, .01, 1, .07), raised = tone(.14, .32, .015, .955, .125);
  const text = dark ? white : mix(black, deep, .4);
  return {
    bg: css(bg), panel: css(panel), raised: css(raised), text: css(text), muted: css(dark ? mix(raised, white, .62) : mix(text, bg, .36)),
    line: dark ? css(white, plain ? .14 : .08) : css(p, .14), accent: css(p), 'accent-text': css(dark ? hi : deep), highlight: css(hi),
    hero: css(plain ? grey(.13) : mix(black, deep, .82)),
    good: dark ? '#4ade80' : '#15803d', bad: dark ? '#fca5a5' : '#b91c1c', warn: dark ? '#fbbf24' : '#b45309',
  };
}
export function applyTheme(theme: Theme, accent: Accent, systemDark: boolean) {
  const mode = accent.only ?? (theme === 'auto' ? (systemDark ? 'dark' : 'light') : theme);
  const colors = palette(accent, mode === 'dark'), root = document.documentElement;
  for (const [k, v] of Object.entries(colors)) root.style.setProperty(`--${k}`, v);
  root.style.colorScheme = mode;
  root.dataset.plain = accent.only ?? '';
  root.dataset.accent = accent.id;
  document.querySelector('meta[name=theme-color]')?.setAttribute('content', colors.bg);
}
