import test from 'node:test';
import assert from 'node:assert/strict';
import worker from '../worker.js';
import {androidRelease as release, androidReleases} from '../src/android-release.js';

const origin = 'https://download.example.test';
function setup({exists = true, rejectChecksum = false, version = release} = {}) {
  const release = version;
  const calls = [];
  const metadata = {size: release.bytes, httpEtag: '"approved-apk"', customMetadata: {sha256: release.sha256}};
  const bucket = {
    async head(key) {assert.equal(key, release.objectKey); calls.push(['head']); return exists ? metadata : null;},
    async get(key, options) {
      assert.equal(key, release.objectKey); calls.push(['get', options]);
      return {...metadata, body: new ReadableStream({start(controller) {controller.enqueue(new Uint8Array([80, 75, 3, 4])); controller.close();}})};
    },
    async put(key, body, options) {
      calls.push(['put', key, options]); assert.ok(body instanceof ReadableStream);
      assert.equal(options.sha256, release.sha256);
      assert.equal(options.onlyIf.etagDoesNotMatch, '*');
      if (rejectChecksum) throw Error('checksum does not match');
      exists = true; return metadata;
    },
  };
  const env = {DOWNLOADS: bucket, STUDY_ADMIN_EMAIL: 'admin@example.test'};
  const call = (path = release.path, init) => worker.fetch(new Request(origin + path, init), env);
  const upload = (headers = {}) => call('/api/admin/android-release', {
    method: 'POST', duplex: 'half', body: new Uint8Array([80, 75, 3, 4]),
    headers: {origin, 'content-type': 'application/vnd.android.package-archive',
      'content-length': String(release.bytes), 'oai-authenticated-user-id': 'owner',
      'oai-authenticated-user-email': 'admin@example.test', ...headers},
  });
  return {call, upload, calls};
}

test('APK endpoint serves only the approved version as an attachment and streams the body', async () => {
  const {call, calls} = setup();
  const response = await call();
  assert.equal(response.status, 200);
  assert.equal(response.headers.get('content-type'), 'application/vnd.android.package-archive');
  assert.equal(response.headers.get('content-disposition'), `attachment; filename="${release.filename}"`);
  assert.equal(response.headers.get('content-length'), String(release.bytes));
  assert.equal(response.headers.get('x-apk-sha256'), release.sha256);
  assert.equal((await response.arrayBuffer()).byteLength, 4);
  assert.equal(calls.filter(x => x[0] === 'get').length, 1);
  assert.equal((await call('/downloads/another.apk')).status, 404);
  assert.equal((await call(release.path, {method: 'POST'})).status, 405);
});

test('APK supports metadata-only requests, conditional GET, and resumable single byte ranges', async () => {
  const {call, calls} = setup();
  assert.equal((await call(release.path, {method: 'HEAD'})).body, null);
  assert.equal(calls.some(x => x[0] === 'get'), false);
  assert.equal((await call(release.path, {headers: {'If-None-Match': '"approved-apk"'}})).status, 304);
  const partial = await call(release.path, {headers: {Range: 'bytes=10-19'}});
  assert.equal(partial.status, 206);
  assert.equal(partial.headers.get('content-range'), `bytes 10-19/${release.bytes}`);
  assert.equal(partial.headers.get('content-length'), '10');
  assert.deepEqual(calls.at(-1), ['get', {range: {offset: 10, length: 10}}]);
  assert.equal((await call(release.path, {headers: {Range: 'bytes=-10'}})).status, 206);
  assert.deepEqual(calls.at(-1), ['get', {range: {offset: release.bytes - 10, length: 10}}]);
  assert.equal((await call(release.path, {headers: {Range: 'bytes=0-9', 'If-Range': '"different"'}})).status, 200);
  for (const value of [`bytes=${release.bytes}-`, 'bytes=10-2', 'bytes=-0', 'bytes=0-1,10-11']) {
    const response = await call(release.path, {headers: {Range: value}});
    assert.equal(response.status, 416, value);
    assert.equal(response.headers.get('content-range'), `bytes */${release.bytes}`);
  }
});

test('an absent APK remains unavailable and no public API exposes the R2 object key', async () => {
  const {call} = setup({exists: false});
  const info = await (await call('/api/android-release')).json();
  assert.equal(info.available, false); assert.equal(info.objectKey, undefined);
  const missing = await call(); assert.equal(missing.status, 503); assert.equal(missing.headers.get('retry-after'), '60');
  assert.equal((await worker.fetch(new Request(origin + release.path), {})).status, 503);
});

test('upload requires an authenticated administrator, same origin, correct type, and exact size', async () => {
  const {upload, calls} = setup({exists: false});
  assert.equal((await upload({'oai-authenticated-user-id': ''})).status, 401);
  assert.equal((await upload({'oai-authenticated-user-email': 'visitor@example.test'})).status, 403);
  assert.equal((await upload({origin: 'https://other.example.test'})).status, 403);
  assert.equal((await upload({'sec-fetch-site': 'cross-site'})).status, 403);
  assert.equal((await upload({'content-type': 'text/plain'})).status, 415);
  assert.equal((await upload({'content-length': '4'})).status, 400);
  assert.equal(calls.some(x => x[0] === 'put'), false);
  assert.equal((await upload()).status, 201);
  assert.equal(calls.filter(x => x[0] === 'put').length, 1);
  assert.equal((await upload()).status, 200);
  assert.equal(calls.filter(x => x[0] === 'put').length, 1, 'a registered version is never overwritten');
});

test('a failed R2 checksum validation does not make the APK available', async () => {
  const {upload, call} = setup({exists: false, rejectChecksum: true});
  assert.equal((await upload()).status, 422);
  assert.equal((await (await call('/api/android-release')).json()).available, false);
});

test('previous immutable APK links keep their own verified metadata', async () => {
  for (const version of androidReleases) {
    const {call} = setup({version});
    const response = await call(version.path, {method: 'HEAD'});
    assert.equal(response.status, 200);
    assert.equal(response.headers.get('content-length'), String(version.bytes));
    assert.equal(response.headers.get('x-apk-sha256'), version.sha256);
    assert.equal(response.headers.get('content-disposition'), `attachment; filename="${version.filename}"`);
  }
});
