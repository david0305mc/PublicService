import test from 'node:test';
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
  assert.equal(source.version, 'mobile-fb16ccab9cf70ce645a5');
  const total = list => list.reduce((sum, i) => sum + i.bytes, 0);
  assert.ok(total(images) < total(source.images) * .75);
});
