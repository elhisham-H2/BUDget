const MAX = 9_000_000_000_000;
const latin = (s: string) => s.replace(/[٠-٩]/g, (d) => String(d.charCodeAt(0) - 0x660)).replace(/٫/g, '.').replace(/٬/g, ',').replace(/−/g, '-');

/** Turns typed text such as "$1,234.50" or "(12.00)" into minor units. Returns null if it isn't an exact amount. */
export function parseMoney(text: string, exponent: number): number | null {
  let s = latin(text).trim();
  let sign = 1;
  if (/^\(.*\)$/.test(s)) { sign = -1; s = s.slice(1, -1); }
  s = s.replace(/^([-+]?)\s*(?:[A-Za-z]{2,3}\s*\$?|\$|£|€)\s*/, '$1').replace(/\s*(?:[A-Za-z]{3})$/, '');
  const m = /^([-+]?)(\d{1,3}(?:,\d{3})+|\d*)(?:\.(\d*))?$/.exec(s.replace(/\s/g, ''));
  if (!m || (!m[2] && !m[3])) return null;
  const fraction = m[3] ?? '';
  if (/[1-9]/.test(fraction.slice(exponent))) return null;
  const n = Number(`${m[2].replace(/,/g, '') || '0'}${fraction.slice(0, exponent).padEnd(exponent, '0')}`);
  if (!Number.isSafeInteger(n) || n > MAX) return null;
  return n === 0 ? 0 : n * sign * (m[1] === '-' ? -1 : 1);
}
/** Plain text for an input box, for example 123450 -> "1234.50". */
export function moneyInput(minor: number, exponent: number): string {
  const s = String(Math.abs(minor)).padStart(exponent + 1, '0');
  const whole = s.slice(0, s.length - exponent);
  return (minor < 0 ? '-' : '') + (exponent ? `${whole}.${s.slice(-exponent)}` : whole);
}
export function formatMoney(minor: number, currency: string, exponent: number): string {
  return new Intl.NumberFormat('en-CA', {
    style: 'currency', currency, currencyDisplay: 'narrowSymbol', minimumFractionDigits: exponent, maximumFractionDigits: exponent,
  }).format(minor / 10 ** exponent);
}
