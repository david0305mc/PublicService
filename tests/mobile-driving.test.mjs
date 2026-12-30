import assert from 'node:assert/strict';
import {readFile, readdir} from 'node:fs/promises';
import test from 'node:test';
import {reviewedDrivingItems} from '../scripts/mobile-driving.mjs';

const root = new URL('../mobile/content/', import.meta.url);
const read = async path => JSON.parse(await readFile(new URL(path, root), 'utf8'));
const meta = await read('reviews/driving-ko-20261130.json');
const paths = (await readdir(new URL('driving/', root))).filter(p => p.endsWith('.json')).sort();
const batches = await Promise.all(paths.map(p => read('driving/' + p)));

test('Korean driving practice keeps bank numbers, source edition and zero-based scoring', () => {
  const rows = reviewedDrivingItems(meta, batches);
  assert.equal(rows.length, batches.reduce((s, b) => s + b.items.length, 0));
  assert.equal(rows[0].answer, 1);
  for (const q of rows) {
    const [n, page, count, answer, mode] = meta.rows[q.number - 1];
    assert.equal(mode, 'one');
    assert.equal(q.id, 'driving-ko-20261130-' + String(n).padStart(4, '0'));
    assert.equal(q.page, page);
    assert.equal(q.options.length, count);
    assert.equal(q.answer + 1, Number(answer));
    assert.equal(q.sourceSha256, meta.sha256);
    assert.equal(q.answerSha256, meta.sha256);
    assert.equal(q.verification.expertReviewed, false);
  }
});

test('reject duplicated, two-required, ambiguous, video or mismatched data', () => {
  const first = batches[0];
  assert.throws(() => reviewedDrivingItems(meta, [first, first]));
  for (const n of [8, 738, 966]) {
    const [, page, , key] = meta.rows[n - 1];
    const example = {...first.items[0], number: n, page, answer: Number(key)};
    assert.throws(() => reviewedDrivingItems(meta, [{...first, items: [example]}]));
  }
  for (const props of [{answer: 3}, {page: 2}, {choiceNotes: []}]) {
    const example = {...first.items[0], ...props};
    assert.throws(() => reviewedDrivingItems(meta, [{...first, items: [example]}]));
  }
});
