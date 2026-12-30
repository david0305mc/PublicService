import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';

const read = async path => JSON.parse(await readFile(new URL('../mobile/content/' + path, import.meta.url)));
const items = await read('driving-extra.json');
const source = await read('reviews/driving-ko-20261130.json');
const checks = await read('reviews/driving-key-review.json');
const reviews = await read('reviews/driving-video.json');

test('Driving supplement preserves keys and isolates pending records', async () => {
  const numbers = new Set(items.map(q => q.number));
  assert.equal(numbers.size, items.length);
  assert.equal(items.length, 448);
  assert.deepEqual(checks.map(r => r.number), [413,415,419,421,435,482,486,488,738,1013,1099,1110,1127]);
  for (const r of checks) {
    const q = items.find(item => item.number === r.number);
    assert.equal(q.sourceNote, r.note);
    assert.equal(q.reviewUrl, r.source);
    assert.equal(q.mode, r.number === 738 ? 'both' : 'one');
    assert.ok(!q.points);
  }
  assert.equal(reviews.length, 35);
  assert.equal(items.filter(q => q.scene).length, 35);
  assert.equal(new Set(reviews.map(v => v.sha256)).size, 35);
  for (const n of [970,972,984,985,986,994,997,1000]) {
    const v = reviews[n-966];
    assert.ok(v.reviewWindow && !v.hold);
    assert.equal(items.find(q => q.number === n).sourceNote, v.sourceNote);
  }
  assert.equal(new Set(reviews.map(v => v.url)).size, 35);
  for (const [n, page, count, key, mode] of source.rows) {
    const video = n >= 966 && n <= 1000;
    const expected = video ? !reviews[n-966].hold : checks.some(r => r.number === n) || mode === 'both' || (681 <= n && n <= 965);
    assert.equal(numbers.has(n), expected, String(n));
    if (!expected) continue;
    const q = items.find(v => v.number === n);
    assert.equal(q.page, page);
    assert.equal(q.answers.join(''), key);
    assert.equal(q.options.length, count);
    assert.equal(new Set(q.options).size, count);
    assert.ok(q.prompt && (q.explanation || n === 964));
    if (video) {
      const v = reviews[n-966];
      assert.equal(v.number,n);
      assert.equal(q.scene,v.scene);
      assert.equal(q.url,v.url);
      assert.match(q.url,/^https:\/\/www\.safedriving\.or\.kr\/subExamBoard\/selectSubExamBoardMovie\.do\?bbscttSn=\d+&menuCd=MN-PO-1153$/);
      assert.doesNotMatch(q.scene,/정답|오답|[①-⑤]|해야|위반|위험/);
    }
  }
  assert.doesNotMatch(JSON.stringify(items),/\.(wmv|mp4|gif)|data:image/i);
});
