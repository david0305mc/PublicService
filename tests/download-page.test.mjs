import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {JSDOM} from 'jsdom';

const script = await readFile(new URL('../src/download.js', import.meta.url), 'utf8');
const html = await readFile(new URL('../download.html', import.meta.url), 'utf8');
const latest = 'https://github.com/david0305mc/PublicService/releases/latest/download/smart-gichul.apk';
const AsyncFunction = Object.getPrototypeOf(async function () {}).constructor;

async function page(fetch) {
  const dom = new JSDOM(html);
  await new AsyncFunction('document', 'navigator', 'fetch', 'AbortSignal', script)(
    dom.window.document, dom.window.navigator, fetch, AbortSignal,
  );
  return dom.window.document;
}

test('download page follows a new public release without a website rebuild', async () => {
  for (const version of ['0.7.1', '0.7.2']) {
    const doc = await page(async () => ({ok: true, json: async () => ({
      tag_name: `android-v${version}-39-build123`, draft: false, prerelease: false,
      published_at: '2026-12-30T15:09:26Z',
      assets: [{name: 'smart-gichul.apk', state: 'uploaded', size: 85600000,
        digest: 'sha256:' + 'a'.repeat(64),
        browser_download_url: `https://github.com/david0305mc/PublicService/releases/download/android-v${version}-39-build123/smart-gichul.apk`}],
    })}));
    assert.equal(doc.querySelector('#apk-download').href, latest);
    assert.equal(doc.querySelector('[data-version]').textContent, version);
    assert.equal(doc.querySelector('[data-size]').textContent, '85.6 MB');
    // Korean time: already the next day.
    assert.equal(doc.querySelector('[data-updated]').textContent, '업데이트 2026.12.31 00:09 · 빌드 123');
    assert.equal(doc.querySelector('[data-updated]').hidden, false);
    assert.equal(doc.querySelector('#apk-checksum').textContent, 'a'.repeat(64));
  }
});

test('download page keeps the permanent APK link when GitHub metadata is unavailable', async () => {
  for (const fetch of [async () => {throw Error('offline');}, async () => ({ok: false})]) {
    const doc = await page(fetch);
    assert.equal(doc.querySelector('#apk-download').href, latest);
    assert.equal(doc.querySelector('[data-version]').textContent, '최신 공개 버전');
    assert.equal(doc.querySelector('[data-updated]').hidden, true);
  }
});
