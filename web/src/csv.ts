import { parseMoney } from './money';

export function parseCsv(text: string): string[][] {
  const src = text.replace(/^\uFEFF/, '');
  const firstLine = src.slice(0, src.search(/\r|\n|$/));
  const sep = [',', ';', '\t'].map((c) => [c, firstLine.split(c).length] as const).sort((a, b) => b[1] - a[1])[0][0];
  const rows: string[][] = [];
  let row: string[] = [], cell = '', quoted = false;
  const endRow = () => { row.push(cell.trim()); if (row.some(Boolean)) rows.push(row); row = []; cell = ''; };
  for (let i = 0; i < src.length; i++) {
    const c = src[i];
    if (quoted) {
      if (c !== '"') cell += c;
      else if (src[i + 1] === '"') { cell += '"'; i++; } else quoted = false;
    } else if (c === '"' && !cell.trim()) { quoted = true; cell = ''; }
    else if (c === sep) { row.push(cell.trim()); cell = ''; }
    else if (c === '\n' || c === '\r') { if (c === '\r' && src[i + 1] === '\n') i++; endRow(); }
    else cell += c;
  }
  endRow();
  return rows;
}

export type DateOrder = 'ymd' | 'mdy' | 'dmy';
export function parseDate(text: string, order: DateOrder): string | null {
  const m = /^(\d{1,4})[-/.](\d{1,2})[-/.](\d{1,4})(?:[T\s].*)?$/.exec(text.trim()) ?? /^(\d{4})(\d{2})(\d{2})$/.exec(text.trim());
  if (!m) return null;
  const [a, b, c] = [m[1], m[2], m[3]].map(Number);
  const [y, mo, d] = m[1].length === 4 ? [a, b, c] : order === 'dmy' ? [c, b, a] : [c, a, b];
  const year = y < 100 ? 2000 + y : y;
  const t = new Date(Date.UTC(year, mo - 1, d));
  if (year < 1970 || t.getUTCFullYear() !== year || t.getUTCMonth() !== mo - 1 || t.getUTCDate() !== d) return null;
  return t.toISOString().slice(0, 10);
}

export interface Mapping { header: boolean; date: number; description: number; amount: number; debit: number; credit: number; order: DateOrder; flip: boolean }
export interface ImportRow { line: number; date: string; description: string; amount: number }

export function guessMapping(rows: string[][]): Mapping {
  const isDate = (s: string) => parseDate(s, 'mdy') !== null || parseDate(s, 'dmy') !== null;
  const header = !(rows[0] ?? []).some(isDate);
  const names = header ? (rows[0] ?? []).map((h) => h.toLowerCase()) : [];
  const find = (...words: string[]) => {
    for (const w of words) { const i = names.findIndex((n) => n.includes(w)); if (i >= 0) return i; }
    return -1;
  };
  const body = rows.slice(header ? 1 : 0, 200);
  const date = header ? find('date', 'posted') : (rows[0] ?? []).findIndex(isDate);
  const dates = body.map((r) => /^(\d{1,2})[-/.](\d{1,2})[-/.]/.exec(r[date] ?? '')).filter((x) => x !== null);
  const order: DateOrder = dates.some((x) => Number(x[1]) > 12) ? 'dmy' : 'mdy';
  let debit = find('debit', 'withdrawal'), credit = find('credit', 'deposit');
  const amount = find('amount', 'cad', 'value');
  if (amount >= 0 || debit < 0 || credit < 0 || debit === credit) { debit = -1; credit = -1; }
  return { header, date, description: find('description', 'merchant', 'payee', 'details', 'name', 'memo'), amount, debit, credit, order, flip: false };
}

/** `amount` is signed: negative means money spent. Rows that can't be read are returned as line numbers. */
export function readRows(rows: string[][], m: Mapping, exponent: number): { rows: ImportRow[]; bad: number[] } {
  const out: ImportRow[] = [], bad: number[] = [];
  rows.slice(m.header ? 1 : 0).forEach((r, i) => {
    const line = i + (m.header ? 2 : 1);
    const date = parseDate(r[m.date] ?? '', m.order);
    const description = (r[m.description] ?? '').replace(/\s+/g, ' ').trim();
    let amount: number | null = null;
    if (m.amount >= 0) amount = parseMoney(r[m.amount] ?? '', exponent);
    else {
      const out1 = r[m.debit] ? parseMoney(r[m.debit], exponent) : 0;
      const in1 = r[m.credit] ? parseMoney(r[m.credit], exponent) : 0;
      amount = out1 === null || in1 === null ? null : Math.abs(in1) - Math.abs(out1);
    }
    if (!date || !description || !amount) bad.push(line);
    else out.push({ line, date, description, amount: m.flip ? -amount : amount });
  });
  return { rows: out, bad };
}

const hex = (b: ArrayBuffer | Uint8Array) => [...new Uint8Array(b)].map((x) => x.toString(16).padStart(2, '0')).join('');
const NAMESPACE = '6f1d3c528a574c0e9b1e2d7f4a90c3b8';
export async function importRef(cardId: string | null, r: ImportRow, n: number): Promise<string> {
  return hex(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(`${cardId ?? ''}|${r.date}|${r.amount}|${r.description}|${n}`)));
}
export async function importId(uid: string, ref: string): Promise<string> {
  const ns = Uint8Array.from(NAMESPACE.match(/../g)!, (h) => parseInt(h, 16));
  const nameBytes = new TextEncoder().encode(`${uid}:${ref}`);
  const all = new Uint8Array(ns.length + nameBytes.length);
  all.set(ns); all.set(nameBytes, ns.length);
  const h = new Uint8Array(await crypto.subtle.digest('SHA-1', all)).slice(0, 16);
  h[6] = (h[6] & 0x0f) | 0x50; h[8] = (h[8] & 0x3f) | 0x80;
  return hex(h).replace(/^(.{8})(.{4})(.{4})(.{4})(.{12})$/, '$1-$2-$3-$4-$5');
}
/** Adds a stable ID to each row, so importing the same file twice finds the same records. */
export async function identify(uid: string, cardId: string | null, rows: ImportRow[]) {
  const seen = new Map<string, number>();
  return Promise.all(rows.map(async (r) => {
    const key = `${r.date}|${r.amount}|${r.description}`;
    const n = seen.get(key) ?? 0;
    seen.set(key, n + 1);
    const ref = await importRef(cardId, r, n);
    return { ...r, importRef: ref, id: await importId(uid, ref) };
  }));
}
