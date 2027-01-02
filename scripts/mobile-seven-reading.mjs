// The grade-seven catalog is separate from the versioned study bank. Validate
// these lazily loaded assets on clean checkouts without access to original PDFs.
import {createHash} from 'node:crypto';
import {readFile, readdir} from 'node:fs/promises';
import assert from 'node:assert/strict';

const base = new URL('../mobile/content/', import.meta.url);
const json = async name => JSON.parse(await readFile(new URL(name, base), 'utf8'));
const sha = /^[0-9a-f]{64}$/;

export function verifySevenStrip(strip, bytes) {
  assert.equal(bytes.length, strip.bytes);
  assert.ok(bytes.length <= 500000);
  assert.equal(createHash('sha256').update(bytes).digest('hex'), strip.sha256);
  assert.equal(bytes.toString('ascii', 0, 4), 'RIFF');
  assert.equal(bytes.toString('ascii', 8, 16), 'WEBPVP8L');
  assert.equal(bytes[20], 0x2f);
  const bits = bytes.readUInt32LE(21);
  assert.equal((bits & 0x3fff) + 1, strip.width);
  assert.equal(((bits >>> 14) & 0x3fff) + 1, strip.height);
  assert.equal(strip.width, 720);
  assert.ok(strip.height <= 4096 && strip.clips.length > 0);
  let bottom = 0;
  for (const clip of strip.clips) {
    assert.ok(clip.bounds144.length === 4 && clip.bounds144.every(Number.isInteger));
    const [x, y, right, end] = clip.bounds144;
    assert.equal(clip.sourceWidth, Math.ceil(right * 1.5) - Math.floor(x * 1.5));
    assert.equal(clip.sourceHeight, Math.ceil(end * 1.5) - Math.floor(y * 1.5));
    assert.equal(clip.width, strip.width);
    assert.ok(clip.scale === clip.width / clip.sourceWidth && clip.scale <= 1);
    assert.ok(clip.height > 0 && Math.abs(clip.sourceHeight * clip.scale - clip.height) <= 0.500001);
    assert.ok([6, 16].includes(clip.grayLevels));
    assert.equal(clip.offset, bottom ? bottom + 8 : 0);
    bottom = clip.offset + clip.height;
  }
  assert.equal(bottom, strip.height);
}

function region(box, pages) {
  assert.ok(box.length === 5 && box.every(Number.isInteger));
  const [p, x, y, right, end] = box;
  assert.ok(p >= 1 && p <= pages && 0 <= x && x < right && right <= 1456 &&
    0 <= y && y < end && end <= 2064);
}

function validateText(value) {
  assert.ok(typeof value === 'string' && value.length > 0 && value.trim() === value);
  assert.doesNotMatch(value, /[\x00-\x09\x0b-\x1f\ue000-\uf8ff\ufffc\ufffd]/u);
  assert.equal(value.split('⟦').length, value.split('⟧').length);
}

export async function verifySevenReading() {
  const sheets = await json('seven-sheets.json');
  const proof = await json('reviews/seven-originals.json');
  const pictures = new Set(), files = new Set(), ledgers = new Set(), sourceIds = new Set();
  let subjects = 0, offline = 0, local = 0;
  for (const sheet of sheets) {
    const name = sheet.paperSha256.slice(0, 16) + '.json';
    const book = await json('seven-reading/' + name);
    files.add(name);
    const scan = sheet.agency === '서울특별시';
    assert.equal(book.paperSha256, sheet.paperSha256);
    assert.equal(book.answerSha256, sheet.answerSha256);
    assert.deepEqual(Object.keys(book.subjects).sort(), Object.keys(sheet.subjects).sort());
    const ledger = scan ? null : await json('reviews/seven-layout/' + name);
    if (ledger) {
      assert.equal(ledger.paperSha256, sheet.paperSha256);
      assert.equal(ledger.renderDpi, 216);
      assert.equal(Object.keys(ledger.files).length, Object.keys(book.subjects).length);
      ledgers.add(name);
    }
    for (const [subject, data] of Object.entries(book.subjects)) {
      subjects++;
      const answers = sheet.subjects[subject];
      assert.equal(answers.length, data.items.length);
      assert.match(data.sha, sha);
      assert.ok(data.name.endsWith('.pdf') && data.bytes > 0 && data.pages > 0);
      if (scan) {
        for (const item of data.items) {
          assert.deepEqual(Object.keys(item).sort(), ['page', 'region']);
          region(item.region, data.pages);
          assert.equal(item.page, item.region[0]);
        }
        for (const box of data.instructions ?? []) region(box, data.pages);
        local += answers.replaceAll('-', '').length;
        continue;
      }
      offline += answers.replaceAll('-', '').length;
      const original = proof.files[data.sha];
      assert.match(original.hwpSha256, sha);
      assert.ok(original.pdf.includes(sheet.examDate.slice(0, 4) + '_'));
      sourceIds.add(data.sha);
      const positions = [];
      for (const [index, strip] of ledger.files[data.sha].entries()) {
        assert.equal(strip.file, data.sha.slice(0, 16) + '-' + index + '.webp');
        assert.equal(data.heights[index], strip.height);
        assert.ok(!pictures.has(strip.file));
        pictures.add(strip.file);
        verifySevenStrip(strip, await readFile(new URL('images/seven/' + strip.file, base)));
        for (const clip of strip.clips) {
          assert.ok(clip.page > 0 && clip.page <= data.pages);
          positions.push([index, clip.offset, clip.height]);
        }
      }
      assert.deepEqual(data.images, positions);
      const refs = new Set(data.notice ?? []);
      for (const item of data.items) {
        assert.ok(item.page >= 1 && item.page <= data.pages);
        if (item.stem) validateText(item.stem);
        if (item.options) {
          assert.equal(item.options.length, sheet.choices);
          item.options.forEach(validateText);
        }
        assert.ok(item.art?.length || (item.options && (item.stem || item.shared?.length)));
        for (const id of [...item.shared ?? [], ...item.art ?? []]) refs.add(id);
      }
      assert.deepEqual(refs, new Set(data.images.keys()));
    }
  }
  for (const [folder, expected] of [['images/seven/', pictures], ['seven-reading/', files],
    ['reviews/seven-layout/', ledgers]]) {
    const actual = (await readdir(new URL(folder, base))).filter(f => !f.startsWith('.'));
    assert.deepEqual(new Set(actual), expected, folder);
  }
  assert.deepEqual(sourceIds, new Set(Object.keys(proof.files)));
  return {subjects, offline, local, strips: pictures.size};
}
