// The same free sources as the iPhone app. Only the chapter you open is asked for.
export interface Verse { number: number; text: string; meaning?: string }
export interface Surah { number: number; name: string; englishName: string; englishNameTranslation: string; numberOfAyahs: number }
export interface Translation { id: string; name: string; language: string; languageEnglishName?: string; textDirection?: string }
export interface Book { id: string; name: string; order: number; numberOfChapters: number }
export const MEANINGS: [string, string][] = [['en.sahih', 'English'], ['fr.hamidullah', 'Français'], ['es.cortes', 'Español'], ['ur.jalandhry', 'اردو'], ['tr.diyanet', 'Türkçe'], ['id.indonesian', 'Bahasa Indonesia'], ['hi.hindi', 'हिन्दी'], ['bn.bengali', 'বাংলা'], ['fa.makarem', 'فارسی'], ['ru.kuliev', 'Русский'], ['de.khoury', 'Deutsch'], ['so.abduh', 'Soomaali'], ['zh.jian', '中文']];
export const RECITERS: [string, string, number][] = [['ar.alafasy', 'Mishary Alafasy', 128], ['ar.husary', 'Mahmoud Al-Husary', 128], ['ar.minshawi', 'Al-Minshawi', 128], ['ar.abdulbasit', 'Abdul Basit', 192], ['ar.sudais', 'Abdurrahman As-Sudais', 192], ['ar.shuraim', 'Saud Ash-Shuraim', 128], ['ar.ajamy', 'Ahmed Al-Ajamy', 128], ['ar.muhammadayoub', 'Muhammad Ayyub', 128]];
const TANAKH = 'GEN EXO LEV NUM DEU JOS JDG RUT 1SA 2SA 1KI 2KI 1CH 2CH EZR NEH EST JOB PSA PRO ECC SNG ISA JER LAM EZK DAN HOS JOL AMO OBA JON MIC NAM HAB ZEP HAG ZEC MAL'.split(' ');

const kept = new Map<string, Promise<unknown>>();
function get<T>(url: string): Promise<T> {
  let found = kept.get(url);
  if (!found) {
    found = fetch(url, { referrerPolicy: 'no-referrer' }).then((r) => { if (!r.ok) throw new Error(String(r.status)); return r.json(); });
    found.catch(() => kept.delete(url));
    kept.set(url, found);
  }
  return found as Promise<T>;
}
const QURAN = 'https://api.alquran.cloud/v1/surah', BIBLE = 'https://bible.helloao.org/api';
export const surahs = () => get<{ data: Surah[] }>(QURAN).then((r) => r.data);
export async function surah(number: number, meaning: string): Promise<{ verses: Verse[]; first: number }> {
  const load = (edition: string) => get<{ data: { ayahs: { number: number; numberInSurah: number; text: string }[] } }>(`${QURAN}/${number}/${edition}`).then((r) => r.data.ayahs);
  const [arabic, words] = await Promise.all([load('quran-uthmani'), load(meaning)]);
  return { first: arabic[0].number, verses: arabic.map((a, i) => ({ number: a.numberInSurah, text: a.text, meaning: words.length === arabic.length ? words[i].text : undefined })) };
}
export const recitation = (reciter: string, position: number) => `https://cdn.islamic.network/quran/audio/${RECITERS.find(([id]) => id === reciter)?.[2] ?? 128}/${reciter}/${position}.mp3`;
export const translations = (jewish: boolean) => get<{ translations: Translation[] }>(`${BIBLE}/available_translations.json`).then((r) => forFaith(r.translations, jewish));
export function forFaith(all: Translation[], jewish: boolean): Translation[] {
  if (jewish) return all.filter((x) => ['heb', 'hbo'].includes(x.language) || /jps|jewish publication|tanakh|leeser|masoret|leningrad|aleppo/i.test(x.name));
  const rank = (x: Translation) => (x.language === 'eng' ? '0' : '1') + (x.languageEnglishName ?? x.language) + x.name;
  return [...all].sort((a, b) => rank(a).localeCompare(rank(b)));
}
export const books = (id: string, jewish: boolean) => get<{ books: Book[] }>(`${BIBLE}/${id}/books.json`).then((r) => r.books.filter((b) => !jewish || TANAKH.includes(b.id)).sort((a, b) => a.order - b.order));
export const chapter = (id: string, book: string, number: number) => get<unknown>(`${BIBLE}/${id}/${book}/${number}.json`).then(decodeChapter);
/** Keeps the verses & leaves out headings and footnote marks. */
export function decodeChapter(reply: unknown): { verses: Verse[]; audio?: string } {
  const r = reply as { chapter?: { content?: { type: string; number?: number; content?: unknown[] }[] }; thisChapterAudioLinks?: Record<string, string> };
  const verses = (r.chapter?.content ?? []).flatMap((x) => {
    if (x.type !== 'verse' || !x.number) return [];
    const text = (x.content ?? []).map((p) => (typeof p === 'string' ? p : (p as { text?: string }).text ?? '').trim()).filter(Boolean).join(' ');
    return text ? [{ number: x.number, text }] : [];
  });
  return { verses, audio: Object.values(r.thisChapterAudioLinks ?? {})[0] };
}
