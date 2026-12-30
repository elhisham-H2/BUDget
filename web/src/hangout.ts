import type { Hangout } from './model';

// The same advice as the iPhone app. Weather is free data from MET Norway & covers about nine days.
export interface Hour { time: number; temperature: number; /** km an hour */ wind: number; /** mm an hour */ rain: number; symbol: string;
  /** Percent, except dew (°C), pressure (hPa), gust (km an hour) & from (degrees). */ humidity?: number; dew?: number; pressure?: number; uv?: number; clouds?: number; fog?: number; gust?: number; from?: number }
export interface Weather { hour: Hour; /** The closest dry hour that day, when the plan looks wet. */ dry: number | null }
export const EMOJIS = ['🎉', '🍽️', '☕️', '🎬', '🎳', '🏀', '🏒', '🎤', '🏕️', '🏖️', '🛍️', '✈️'];
const HOUR = 3_600_000;

export const startsAt = (h: { localDate: string; localTime: string }) => new Date(`${h.localDate}T${h.localTime}:00`).getTime();
const isWet = (h: Hour) => h.rain >= 0.3 || /rain|sleet|snow|thunder/.test(h.symbol);

interface Next { summary: { symbol_code: string }; details?: { precipitation_amount?: number } }
interface Step { time: string; data: { instant: { details: Record<string, number | undefined> }; next_1_hours?: Next; next_6_hours?: Next } }
export function decode(reply: { properties?: { timeseries?: Step[] } }): Hour[] {
  return (reply.properties?.timeseries ?? []).flatMap(({ time, data }) => {
    const next = data.next_1_hours ?? data.next_6_hours, now = data.instant.details;
    if (!next || now.air_temperature === undefined) return [];
    return [{ time: Date.parse(time), temperature: now.air_temperature, wind: (now.wind_speed ?? 0) * 3.6, rain: (next.details?.precipitation_amount ?? 0) / (data.next_1_hours ? 1 : 6), symbol: next.summary.symbol_code,
      humidity: now.relative_humidity, dew: now.dew_point_temperature, pressure: now.air_pressure_at_sea_level, uv: now.ultraviolet_index_clear_sky, clouds: now.cloud_area_fraction, fog: now.fog_area_fraction, gust: now.wind_speed_of_gust === undefined ? undefined : now.wind_speed_of_gust * 3.6, from: now.wind_from_direction }];
  });
}
/** Wind chill & humidex, the way Environment Canada works them out. The same sums as the iPhone app. */
export function feelsLike({ temperature: t, wind, dew }: Hour): number {
  if (t <= 10 && wind >= 5) { const push = wind ** 0.16; return Math.min(t, 13.12 + 0.6215 * t - 11.37 * push + 0.3965 * t * push); }
  if (t >= 20 && dew !== undefined) return Math.max(t, t + 0.5555 * (6.11 * Math.exp(5417.753 * (1 / 273.16 - 1 / (273.15 + dew))) - 10));
  return t;
}
/** 0 & 1 are a new moon, 0.5 is full. */
export const moon = (at: number) => { const part = ((at / 1000 - 947_182_440) / (29.530588853 * 86_400)) % 1; return part < 0 ? part + 1 : part; };
export function weatherAt(at: number, hours: Hour[]): Weather | null {
  const gap = (h: Hour) => Math.abs(h.time - at), closest = (list: Hour[]) => list.reduce<Hour | null>((a, b) => (a && gap(a) <= gap(b) ? a : b), null);
  const hour = closest(hours);
  if (!hour || gap(hour) > 3.5 * HOUR) return null;
  const day = new Date(at).toDateString();
  const dry = isWet(hour) ? closest(hours.filter((h) => { const d = new Date(h.time); return !isWet(h) && d.toDateString() === day && d.getHours() >= 9 && d.getHours() <= 22; })) : null;
  return { hour, dry: dry?.time ?? null };
}
export function advice({ hour: h }: Weather): string {
  if (h.symbol.includes('thunder')) return 'w_thunder';
  if (isWet(h)) return h.symbol.includes('snow') || h.temperature <= 0 ? 'w_snow' : 'w_wet';
  if (h.temperature <= -12) return 'w_freezing';
  if (h.wind >= 45) return 'w_windy';
  if (h.temperature <= 8) return 'w_cold';
  return h.temperature >= 30 ? 'w_hot' : 'w_good';
}
export function picture({ hour: { symbol: s } }: Weather): string {
  if (s.includes('thunder')) return '⛈️';
  if (/snow|sleet/.test(s)) return '🌨️';
  if (s.includes('rain')) return '🌧️';
  if (s.startsWith('fog')) return '🌫️';
  if (s.startsWith('clearsky')) return s.endsWith('_night') ? '🌙' : '☀️';
  return /^(fair|partlycloudy)/.test(s) && !s.endsWith('_night') ? '🌤️' : '☁️';
}
export const tooFar = (at: number, now = Date.now()) => at > now + 9.5 * 24 * HOUR;

const saved = new Map<string, { at: number; hours: Promise<Hour[]> }>();
/** Asks about an area about 1 km wide. No name, plan or account is sent. */
export function hoursAt(latE2: number, lonE2: number): Promise<Hour[]> {
  const spot = `lat=${(latE2 / 100).toFixed(2)}&lon=${(lonE2 / 100).toFixed(2)}`;
  let found = saved.get(spot);
  if (!found || Date.now() - found.at > HOUR) {
    found = { at: Date.now(), hours: fetch(`https://api.met.no/weatherapi/locationforecast/2.0/complete?${spot}`, { referrerPolicy: 'origin' }).then((r) => { if (!r.ok) throw new Error(String(r.status)); return r.json(); }).then(decode) };
    found.hours.catch(() => saved.delete(spot));
    saved.set(spot, found);
  }
  return found.hours;
}
export async function forecast(latE2: number, lonE2: number, at: number): Promise<Weather | null> {
  if (at < Date.now() - HOUR || tooFar(at)) return null;
  try { return weatherAt(at, await hoursAt(latE2, lonE2)); } catch { return null; }
}

export interface Place { name: string; where: string; latE2: number; lonE2: number }
const searches = new Map<string, Promise<Place[]>>();
/** Runs only when someone presses Find, as OpenStreetMap asks. */
export function findPlaces(query: string, language: string): Promise<Place[]> {
  const key = `${language}|${query.trim().toLowerCase()}`;
  const old = searches.get(key);
  if (old) return old;
  const search = fetch(`https://nominatim.openstreetmap.org/search?${new URLSearchParams({ q: query.trim(), format: 'jsonv2', limit: '5', 'accept-language': language })}`, { referrerPolicy: 'origin' })
    .then((r) => { if (!r.ok) throw new Error(String(r.status)); return r.json(); })
    .then((list: { name?: string; display_name: string; lat: string; lon: string }[]) => list.map((p) => {
      const parts = p.display_name.split(', '), name = p.name || parts[0];
      return { name: name.slice(0, 120), where: parts.filter((x) => x !== name).join(', '), latE2: Math.round(Number(p.lat) * 100), lonE2: Math.round(Number(p.lon) * 100) };
    }));
  searches.set(key, search);
  search.catch(() => searches.delete(key));
  return search;
}
/** Leaves the budget out. It's the person's own business. */
export const invite = (h: Pick<Hangout, 'emoji' | 'title' | 'place' | 'notes'>, when: string, youIn: string) =>
  [`${h.emoji} ${h.title}`, `🗓️ ${when}`, h.place && `📍 ${h.place}`, h.notes, youIn].filter(Boolean).join('\n');
