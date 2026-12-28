import { addDays } from './dates';

// The same answers as Faith.swift & PrayerTimes.swift. Worked out on the device, with nothing sent.
export const FAITHS = ['christian', 'islamic', 'jewish'] as const;
export type FaithId = typeof FAITHS[number];
export interface Holiday { name: string; date: string; note?: 'eveningBefore' | 'moonSighting' }

/** The next time each day in another calendar comes around. */
function next(calendar: string, days: [name: string, month: string[], day: number][], today: string, note: Holiday['note']): Holiday[] {
  const format = new Intl.DateTimeFormat(`en-u-ca-${calendar}-nu-latn`, { month: 'long', day: 'numeric', timeZone: 'UTC' });
  const found: Holiday[] = [];
  for (let i = 0; i < 400 && found.length < days.length; i++) {
    const date = addDays(today, i), parts = format.formatToParts(new Date(`${date}T12:00:00Z`));
    const month = parts.find((p) => p.type === 'month')!.value, day = Number(parts.find((p) => p.type === 'day')!.value);
    for (const [name, months, d] of days) if (d === day && months.includes(month) && !found.some((h) => h.name === name)) found.push({ name, date, note });
  }
  return found;
}
/** Jewish days begin the evening before. Purim is in Adar II in a leap year. */
export const jewish = (today: string) => next('hebrew', [['Rosh Hashanah', ['Tishri'], 1], ['Yom Kippur', ['Tishri'], 10], ['Sukkot', ['Tishri'], 15], ['Hanukkah', ['Kislev'], 25],
  ['Purim', ['Adar', 'Adar II'], 14], ['Passover', ['Nisan'], 15], ['Shavuot', ['Sivan'], 6]], today, 'eveningBefore');
/** The real days depend on the moon sighting, so they can be a day off. */
export const islamic = (today: string) => next('islamic-umalqura', [['Ramadan', ['Ramadan'], 1], ['Eid al-Fitr', ['Shawwal'], 1],
  ['Hajj', ['Dhuʻl-Hijjah', 'Dhu al-Hijjah'], 8], ['Eid al-Adha', ['Dhuʻl-Hijjah', 'Dhu al-Hijjah'], 10]], today, 'moonSighting');

export function easter(year: number, orthodox: boolean): string {
  const iso = (m: number, d: number) => `${year}-${String(m).padStart(2, '0')}-${String(d).padStart(2, '0')}`, div = (a: number, b: number) => Math.floor(a / b);
  if (orthodox) { // Worked out on the Julian calendar, then moved 13 days. Right until 2100.
    const d = (19 * (year % 19) + 15) % 30, e = (2 * (year % 4) + 4 * (year % 7) - d + 34) % 7, f = d + e + 114;
    return addDays(iso(div(f, 31), f % 31 + 1), 13);
  }
  const a = year % 19, b = div(year, 100), c = year % 100, g = div(8 * b + 13, 25), h = (19 * a + b - div(b, 4) - g + 15) % 30;
  const l = (32 + 2 * (b % 4) + 2 * div(c, 4) - h - c % 4) % 7, m = div(a + 11 * h + 22 * l, 451), f = h + l - 7 * m + 114;
  return iso(div(f, 31), f % 31 + 1);
}
export function christian(today: string, orthodox: boolean): Holiday[] {
  const year = Number(today.slice(0, 4));
  const pick = (name: string, date: (y: number) => string): Holiday => ({ name, date: [year, year + 1].map(date).find((d) => d >= today)! });
  const from = (days: number) => (y: number) => addDays(easter(y, orthodox), days);
  return [orthodox ? pick('Great Lent begins', from(-48)) : pick('Ash Wednesday', from(-46)), pick('Palm Sunday', from(-7)), pick('Good Friday', from(-2)),
    pick('Easter', from(0)), pick('Pentecost', from(49)), pick('Christmas', (y) => `${y}-12-25`)].sort((x, y) => x.date.localeCompare(y.date));
}
export const holidaysFor = (f: FaithId, today: string, orthodox: boolean) => (f === 'islamic' ? islamic(today) : f === 'jewish' ? jewish(today) : christian(today, orthodox));

const rad = (x: number) => x * Math.PI / 180, deg = (x: number) => x * 180 / Math.PI, wrap = (x: number, n: number) => ((x % n) + n) % n;
/** Low-precision sun position, good to about a minute. */
function sun(date: string, lat: number, lon: number) {
  const midnight = Date.parse(`${date}T00:00:00Z`), days = midnight / 864e5 + 2_440_587.5 + .5 - lon / 360 - 2_451_545;
  const anomaly = rad(357.529 + .98560028 * days), mean = wrap(280.459 + .98564736 * days, 360);
  const along = rad(mean + 1.915 * Math.sin(anomaly) + .02 * Math.sin(2 * anomaly)), tilt = rad(23.439 - 3.6e-7 * days);
  let equation = mean / 15 - wrap(deg(Math.atan2(Math.cos(tilt) * Math.sin(along), Math.cos(along))) / 15, 24);
  if (equation > 12) equation -= 24; else if (equation < -12) equation += 24;
  const declination = Math.asin(Math.sin(tilt) * Math.sin(along)), phi = rad(lat);
  return {
    noon: 12 - lon / 15 - equation, declination, phi, at: (hour: number) => midnight + Math.round(hour * 60) * 60_000,
    hours(angle: number) { const c = (-Math.sin(rad(angle)) - Math.sin(declination) * Math.sin(phi)) / (Math.cos(declination) * Math.cos(phi)); return Math.abs(c) <= 1 ? deg(Math.acos(c)) / 15 : null; },
  };
}
/** How far the sun is below the horizon at Fajr & Isha. `null` means 90 minutes after Maghrib. */
export const METHODS: Record<string, [title: string, fajr: number, isha: number | null]> = {
  northAmerica: ['ISNA (North America)', 15, 15], muslimWorldLeague: ['Muslim World League', 18, 17], egypt: ['Egypt', 19.5, 17.5], ummAlQura: ['Umm al-Qura (Makkah)', 18.5, null], karachi: ['Karachi', 18, 18],
};
export const PRAYERS = ['Fajr', 'Dhuhr', 'Asr', 'Maghrib', 'Isha'] as const;
export function prayerTimes(date: string, lat: number, lon: number, method = 'northAmerica', hanafi = false): number[] | null {
  const s = sun(date, lat, lon), set = s.hours(.833), asr = s.hours(-deg(Math.atan(1 / ((hanafi ? 2 : 1) + Math.tan(Math.abs(s.phi - s.declination))))));
  if (set === null || asr === null) return null;
  // Far north or south the sky can stay light all night. Fajr & Isha then take a share of the night.
  const night = 24 - 2 * set, twilight = (angle: number) => Math.min(s.hours(angle) ?? Infinity, set + night * angle / 60);
  const [, fajr, isha] = METHODS[method] ?? METHODS.northAmerica;
  return [s.noon - twilight(fajr), s.noon, s.noon + asr, s.noon + set, s.noon + (isha === null ? set + 1.5 : twilight(isha))].map(s.at);
}
/** Degrees clockwise from true north. */
export function qibla(lat: number, lon: number): number {
  const from = rad(lat), to = rad(21.4225), turn = rad(39.8262 - lon);
  return wrap(deg(Math.atan2(Math.sin(turn), Math.cos(from) * Math.tan(to) - Math.sin(from) * Math.cos(turn))), 360);
}
/** Candle lighting 18 minutes before sunset on Friday, & nightfall on Saturday. */
export function shabbat(today: string, now: number, lat: number, lon: number): { start: number; end: number } | null {
  for (let i = -1; i < 8; i++) {
    const day = addDays(today, i);
    if (new Date(`${day}T12:00:00Z`).getUTCDay() !== 5) continue;
    const a = sun(day, lat, lon), b = sun(addDays(day, 1), lat, lon), set = a.hours(.833), dark = b.hours(8.5);
    if (set !== null && dark !== null && b.at(b.noon + dark) > now) return { start: a.at(a.noon + set) - 18 * 60_000, end: b.at(b.noon + dark) };
  }
  return null;
}
/** 85 g of pure gold is the common measure of nisab. `gram` is the price of one gram, in minor units. */
export function zakat(assets: number, debts: number, gram: number | null) {
  if (!gram) return null;
  const nisab = Math.round(85 * gram), wealth = Math.max(0, assets - Math.max(0, debts));
  return { nisab, due: wealth >= nisab ? Math.round(wealth / 40) : 0 };
}
