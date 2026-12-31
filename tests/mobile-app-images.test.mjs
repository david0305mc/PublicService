import test from 'node:test';
import {readFile, readdir} from 'node:fs/promises';
import {digest} from '../scripts/content-lib.mjs';
import assert from 'node:assert/strict';
import {appImages, replaceImages} from '../scripts/mobile-app-images.mjs';
import {mobileContentSource} from '../scripts/mobile-content-source.mjs';

const image = {path: 'images/a.webp', sha256: 'a', bytes: 100, inputRoot: 'public/'};
const copy = {path: 'images/a.webp', sourceSha256: 'a', sha256: 'b', bytes: 60, method: 'gray-16-lossless'};
const ledger = (...images) => ({version: 1, images});

test('a smaller copy keeps the original path and other images stay as they are', () => {
  const other = {...image, path: 'images/b.webp'};
  const [first, second] = replaceImages([image, other], ledger(copy));
  assert.deepEqual([first.path, first.sha256, first.bytes, first.inputRoot], ['images/a.webp', 'b', 60, 'mobile/content/app-images/']);
  assert.equal(second, other);
});

test('stale, invalid, duplicate or oversized images stop the export', () => {
  for (const change of [{sourceSha256: 'old'}, {bytes: 100}, {method: 'unknown'}])
    assert.throws(() => replaceImages([image], ledger({...copy, ...change})));
  assert.throws(() => replaceImages([image], ledger(copy, copy)), /중복/);
  assert.throws(() => replaceImages([image], ledger(), 99), /99바이트/);
});

test('stored copies match their ledger without changing paths or content version', async () => {
  const source = await mobileContentSource({check: true});
  const images = await appImages(source.images);
  assert.deepEqual(images.map(i => i.path), source.images.map(i => i.path));
  // Keep the original bank pinned across appended units, images and papers.
  const read = async file => JSON.parse(await readFile(new URL('../mobile/content/' + file, import.meta.url), 'utf8'));
  const {curriculum, examRules} = await read('catalog.json');
  const current = await read('ledger.json');
  const hashes = Object.entries(current.questions).map(([id, q]) => [id, q.contentHash]);
  const version = (catalog, rules, rows, assets = source.images) =>
    'mobile-' + digest([catalog, rules, rows, assets.map(i => i.sha256)]).slice(0, 20);
  const added = new Set((await read('nine-2026.json')).questions.map(q => q.id));
  for (const file of await readdir(new URL('../mobile/content/nine-history/', import.meta.url))) {
    if (file.endsWith('.json')) {
      for (const q of (await read('nine-history/'+file)).questions) added.add(q.id);
    }
  }
  // 2026-12-31: two withheld realtor questions were added, and only the paper review
  // status of the 118 others in those two papers changed. The old pin was fb16ccab9cf70ce645a5.
  for (const id of ['realtor-37-stage2-session2-24', 'realtor-35-stage2-session1-A-33']) added.add(id);
  const original = hashes.filter(([id]) => !id.startsWith('driving-ko-') && !added.has(id));
  const priorCatalog = {...curriculum, units: curriculum.units.slice(0, 4253)};
  assert.equal(version(priorCatalog, examRules, original, source.images.slice(0, 3564)),
    'mobile-54e5e214da3a442898bf');
  assert.equal(source.version, version(source.curriculum, source.examRules, hashes));
  const total = list => list.reduce((sum, i) => sum + i.bytes, 0);
  assert.ok(total(images) < total(source.images) * .75);
});
