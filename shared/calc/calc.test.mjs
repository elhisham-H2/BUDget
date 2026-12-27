import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { cycleFor, divRound, dueDate, localDate, summarize } from './calc.mjs';

const { cases } = JSON.parse(readFileSync(new URL('../test-cases.json', import.meta.url)));
for (const c of cases) test(c.name, () => assert.deepEqual(summarize(c.data, c.today), c.expected));

test('cycles tile the calendar with no gaps', () => {
  for (let startDay = 1; startDay <= 28; startDay++) {
    for (let t = Date.UTC(2027, 11, 1); t < Date.UTC(2028, 3, 1); t += 86_400_000) {
      const today = new Date(t).toISOString().slice(0, 10);
      const c = cycleFor(today, startDay);
      assert.ok(c.start <= today && today < c.end && c.daysLeft >= 1);
      assert.equal(cycleFor(c.end, startDay).start, c.end);
      for (const day of [1, 15, 28, 29, 30, 31]) {
        const due = dueDate(c, day);
        assert.ok(due >= c.start && due < c.end, `${today} start ${startDay} due ${day}: ${due}`);
      }
    }
  }
});
test('halves round up', () => assert.deepEqual([divRound(5, 10), divRound(4, 10), divRound(15, 10), divRound(-5, 10)], [1, 0, 2, 0]));
test('today depends on the time zone', () => {
  const t = new Date('2026-03-01T03:00:00Z');
  assert.equal(localDate(t, 'America/Toronto'), '2026-02-28');
  assert.equal(localDate(t, 'Asia/Muscat'), '2026-03-01');
});
