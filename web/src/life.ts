/** To-dos, classes, shopping & clients. The same rules as ListsView.swift, Classes.swift & BusinessView.swift. */
export interface ToDo { id: string; title: string; course: string; due: string; worth: string; mark: string; done: boolean; school: boolean }
export interface Shop { id: string; name: string; quantity: number; price: number | null; inCart: boolean }
export interface Expiry { id: string; name: string; date: string }
/** 0 is Sunday. Start & end are minutes after midnight. */
export interface ClassTime { id: string; name: string; code: string; room: string; teacher: string; weekday: number; start: number; end: number }
export interface Lists { todos: ToDo[]; shopping: Shop[]; expiring: Expiry[]; classes: ClassTime[]; termStart: string; termEnd: string }
export const NO_LISTS: Lists = { todos: [], shopping: [], expiring: [], classes: [], termStart: '', termEnd: '' };

export const STAGES = ['new', 'quoted', 'doing', 'done', 'paid'] as const;
export interface Client { id: string; name: string; handle: string; need: string; price: number | null; due: string; stage: typeof STAGES[number]; paidOn: string }
export interface Business { name: string; handle: string; clients: Client[]; replies: { title: string; text: string }[] }

export const newId = () => crypto.randomUUID();
export function load<T extends object>(text: string, empty: T): T { try { return { ...empty, ...(JSON.parse(text) as Partial<T>) }; } catch { return empty; } }

/** "2 milk 4.50" is two milks at $4.50 each. */
export function readItem(text: string): Omit<Shop, 'id' | 'inCart'> {
  const words = text.trim().split(/\s+/), first = words[0]?.toLowerCase().replace(/x$/, ''), last = words.at(-1) ?? '';
  let quantity = 1, price: number | null = null;
  if (words.length > 1 && /^\d{1,2}$/.test(first) && Number(first) > 0) { quantity = Number(first); words.shift(); }
  if (words.length > 1 && /^\$?\d+(\.\d{1,2})?$/.test(last) && /[.$]/.test(last)) { price = Number(last.replace('$', '')); words.pop(); }
  return { name: words.join(' '), quantity, price };
}
/** The course mark so far, from graded work only. */
export function courseMark(todos: ToDo[], course: string): { mark: number; graded: number } | null {
  const done = todos.filter((x) => x.course === course && x.mark !== '' && Number(x.worth) > 0), graded = done.reduce((n, x) => n + Number(x.worth), 0);
  return graded ? { mark: done.reduce((n, x) => n + Number(x.mark) * Number(x.worth), 0) / graded, graded } : null;
}
export function needed(todos: ToDo[], course: string, goal: number): number | null {
  const now = courseMark(todos, course), graded = now?.graded ?? 0;
  return graded < 100 ? (goal * 100 - (now?.mark ?? 0) * graded) / (100 - graded) : null;
}

const DAYS = ['sunday', 'monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday'];
/** Reads a pasted timetable: a day, then a time, a course & a room for each class. */
export function readClasses(text: string): Omit<ClassTime, 'id'>[] {
  const found: Omit<ClassTime, 'id'>[] = [], code = (s: string) => s.match(/[A-Z]{2,5}\s?\d{3,6}[A-Z]{0,3}/)?.[0] ?? '';
  const minutes = (h: string, m: string, half?: string) => (half ? (Number(h) % 12) + (/p/i.test(half) ? 12 : 0) : Number(h)) * 60 + Number(m);
  let day = -1;
  for (const line of text.split('\n').map((x) => x.trim()).filter(Boolean)) {
    const small = line.toLowerCase(), at = DAYS.findIndex((d) => small.startsWith(d));
    if (at >= 0) { day = at; if (line.length < 14) continue; }
    const time = line.match(/(\d{1,2})[:.](\d{2})\s*([ap]\.?m)?\.?\s*(?:-|–|—|~|to)\s*(\d{1,2})[:.](\d{2})\s*([ap]\.?m)?/i), last = found.at(-1);
    if (time && day >= 0) {
      const end = minutes(time[4], time[5], time[6]);
      let start = minutes(time[1], time[2], time[3] ?? time[6]);
      // "11:00 – 1:00 PM" starts in the morning.
      if (start >= end) start -= 720;
      if (start >= 0 && end > start) found.push({ name: '', code: code(line.slice(time.index! + time[0].length)), room: '', teacher: '', weekday: day, start, end });
    } else if (last && (small.startsWith('room') || small.includes('prof'))) {
      last.room = line.match(/room:?\s*([a-z0-9][a-z0-9-]*)/i)?.[1] ?? last.room;
      last.teacher = line.match(/(?:prof(?:essor)?|dr)\.?\s+(.+)/i)?.[1] ?? last.teacher;
    } else if (last && !last.name) last.name = line;
  }
  return found.map((c) => ({ ...c, name: c.name || c.code })).filter((c) => c.name);
}
/** The next class with its real date. Nothing before the term starts or after it ends. */
export function nextClass(lists: Lists, now: number): { item: ClassTime; at: number } | null {
  const from = lists.termStart ? new Date(`${lists.termStart}T00:00`).getTime() : 0, until = lists.termEnd ? new Date(`${lists.termEnd}T23:59`).getTime() : Infinity;
  const begin = Math.max(now, from);
  return lists.classes.map((item) => {
    const d = new Date(begin);
    d.setDate(d.getDate() + ((item.weekday - d.getDay() + 7) % 7));
    d.setHours(Math.floor(item.start / 60), item.start % 60, 0, 0);
    if (d.getTime() < begin) d.setDate(d.getDate() + 7);
    return { item, at: d.getTime() };
  }).filter((x) => x.at <= until).sort((a, b) => a.at - b.at)[0] ?? null;
}
/** "@name", a pasted profile link & plain names all work. */
export const cleanHandle = (text: string) => text.trim().replace(/^.*(?:instagram\.com|ig\.me\/m)\//, '').replace(/^@/, '').split(/[/?]/)[0].replace(/[^A-Za-z0-9._]/g, '').slice(0, 30);
export const fill = (text: string, name: string, price: string) => { const first = name.trim().split(' ')[0]; return text.replaceAll(' {name}', first && ` ${first}`).replaceAll('{name}', first).replaceAll('{price}', price || '…'); };
