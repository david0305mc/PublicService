import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import test from 'node:test';
import {verifySevenReading, verifySevenStrip} from '../scripts/mobile-seven-reading.mjs';

test('7급 20회차의 채점 가능 문항과 출처, 이미지가 빠짐없이 연결된다', async () => {
  const {subjects, offline, local, strips} = await verifySevenReading();
  assert.deepEqual([subjects, offline, local], [592, 10983, 2439]);
  assert.ok(strips > 0);
});

test('7급 WebP의 내용, 자르기 위치와 축소 원장을 각각 검증한다', async () => {
  const root = new URL('../mobile/content/', import.meta.url);
  const ledger = JSON.parse(await readFile(new URL('reviews/seven-layout/6fc92178726d8552.json', root)));
  const strip = Object.values(ledger.files).flat()[0];
  const bytes = await readFile(new URL('images/seven/' + strip.file, root));
  verifySevenStrip(strip, bytes);
  for (const field of ['sourceWidth', 'sourceHeight', 'height', 'scale', 'offset']) {
    const altered = structuredClone(strip);
    altered.clips[0][field] += 1;
    assert.throws(() => verifySevenStrip(altered, bytes));
  }
  bytes[bytes.length - 1] ^= 1;
  assert.throws(() => verifySevenStrip(strip, bytes));
});
