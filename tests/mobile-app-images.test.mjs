import test from 'node:test';
import {readFile, readdir} from 'node:fs/promises';
import {digest} from '../scripts/content-lib.mjs';
import assert from 'node:assert/strict';
import {appImages, checkHannFrame, examFrames, replaceImages} from '../scripts/mobile-app-images.mjs';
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
  // The withheld 2026 administrative law question 3 was added the same way; only the paper
  // review status of its 24 siblings changed. The pin before that was 54e5e214da3a442898bf.
  added.add('official-2026-national7-publiclaw-03');
  // 2026-12-31 explanation audit: only self-written explanations and choice notes were
  // reworded, never a prompt, option or key. The pin before that was 2daec9662dfe99e4b379.
  // Choice notes for the older civil-service papers then came in through patches.json.
  // The pin before those notes was 30d80e48edfdd6049a66.
  const late = 'images/national7/2026/publiclaw/47215c8bc365f125f16bf0219b9881c7ba5832f4b9439f54433845e8e8ccb1e4.webp';
  // Recreate the prior review metadata without masking changes to the questions or their keys.
  const silviculture = 'official-2026-national7-silviculture-';
  added.add(silviculture + '24');
  const beforeReview = new Map();
  for (const item of source.records) {
    if (!item.id.startsWith(silviculture) || added.has(item.id)) continue;
    const {contentRevision, gradingRevision, questionPdf, answerPdf, ...q} = item;
    assert.equal(digest(q), current.questions[q.id].contentHash);
    assert.deepEqual(q.verification.pendingOriginalNumbers, []);
    beforeReview.set(q.id, digest({...q, verification: {...q.verification,
      paperReviewStatus: 'partial-review-pending', publishedQuestionCount: 24, pendingOriginalNumbers: [24]}}));
  }
  assert.equal(beforeReview.size, 24);
  for (const [prefix, restored, pending] of [
    ['official-2024-national-forest-', [9, 12], [11]],
    ['official-2023-local-libraryorganization-', [2, 12], [4, 6, 11]],
  ]) {
    const paper = source.records.filter(q => q.id.startsWith(prefix) && !pending.includes(q.number));
    const numbers = Array.from({length:20}, (_,i) => i+1).filter(n => !pending.includes(n));
    assert.deepEqual(paper.map(q => q.number), numbers);
    const priorNumbers = numbers.filter(n => !restored.includes(n));
    for (const item of paper) {
      assert.deepEqual(item.verification.publishedOriginalNumbers, numbers);
      assert.equal(item.verification.paperReviewStatus, 'partial-review-pending');
      assert.equal(item.gradingRevision, 1);
      if (!priorNumbers.includes(item.number)) {
        assert.equal(item.answer, 2);
        assert.equal(item.choiceNotes.length, 4);
        added.add(item.id);
        continue;
      }
      // Keep the earlier records pinned, including their original PDF links.
      const {contentRevision, gradingRevision, keysComplete, ...currentRecord} = item;
      assert.equal(keysComplete,true);
      assert.equal(digest(currentRecord), current.questions[item.id].contentHash);
      const {sourceSha256, answerSha256, ...q} = currentRecord;
      beforeReview.set(q.id, digest({...q, verification: {...q.verification,
        publishedOriginalNumbers:priorNumbers}}));
    }
  }
  for(const q of (await read('keyed-only.json')).questions) added.add(q.id);
  const technical = source.records.filter(q => q.kind === 'sample' && q.id.startsWith('practice-2026-'));
  assert.equal(technical.length, 280);
  const forecasts = source.records.filter(q => q.kind === 'sample' && q.id.startsWith('forecast-'));
  assert.equal(forecasts.length, 1960);
  for (const q of [...technical, ...forecasts]) added.add(q.id);
  const original = hashes.map(([id, hash]) => [id, beforeReview.get(id) ?? hash]).filter(([id]) => !id.startsWith('driving-ko-') && !added.has(id));
  const priorCatalog = {...curriculum, units: curriculum.units.slice(0, 4253)};
  assert.equal(version(priorCatalog, examRules, original,
    source.images.filter(i => i.path !== late).slice(0, 3564)),
    'mobile-d02622bc7e49d10ad64a');
  assert.equal(source.version, version(source.curriculum, source.examRules, hashes));
  const total = list => list.reduce((sum, i) => sum + i.bytes, 0);
  assert.ok(total(images) < total(source.images) * .75);
});

test('Hann frame sizes, scale and encoding match the original-based policy', async () => {
  const root = new URL('../mobile/content/', import.meta.url);
  const {images} = JSON.parse(await readFile(new URL('app-images.json', root), 'utf8'));
  const entry = images.find(e => e.method === 'hann-pdf' && e.scale < 1);
  const bytes = await readFile(new URL('app-images/' + entry.path, root));
  checkHannFrame(entry, bytes, entry.path);
  for (const change of [{width: 0}, {height: 1}, {sourceWidth: 1}, {scale: 1},
    {quality: 0}, {category: 'unknown'}, {format: 'png'}]) {
    assert.throws(() => checkHannFrame({...entry, ...change}, bytes, entry.path), /변환 정보/);
  }
  assert.throws(() => checkHannFrame(entry, bytes.subarray(0, 29), entry.path), /변환 정보/);
});

test('exam packs preserve frame boundaries and exclude PSAT 5 and history', async () => {
  const root = new URL('../mobile/content/', import.meta.url);
  const {images} = JSON.parse(await readFile(new URL('app-images.json', root), 'utf8'));
  const packed = images.filter(e => e.pack);
  assert.ok(packed.length > 0);
  assert.ok(packed.every(e => !/^images\/(psat5|hann)\//.test(e.path)));
  const [e] = packed;
  const group = packed.filter(item => item.pack === e.pack);
  const bytes = await readFile(new URL('app-images/' + e.pack, root));
  const read = async () => bytes;
  const frames = await examFrames([...group].reverse(), read);
  assert.equal(frames.size, group.length);
  assert.equal(frames.get(e.path).length, e.bytes);
  for (const change of [{path: 'images/psat5/a.webp'}, {path: 'images/hann/a.webp'},
    {scale: 0}, {pack: '../invalid'}, {sha256: 'wrong'}, {height: 1}]) {
    await assert.rejects(examFrames([{...e, ...change}, ...group.slice(1)], read), /시험 이미지/);
  }
  await assert.rejects(examFrames(group, async () => bytes.subarray(0, -1)), /시험 이미지/);
  await assert.rejects(examFrames(group, async () => Buffer.concat([bytes, bytes])), /묶음 크기/);
});
