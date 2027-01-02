import {readFile} from 'node:fs/promises';
import {createHash} from 'node:crypto';

const root = new URL('../', import.meta.url);
const folder = 'mobile/content/app-images/';
const policy = JSON.parse(await readFile(new URL('scripts/hann-image-policy.json', root), 'utf8'));
const methods = ['gray-16-lossless', 'photo-q85', 'photo-1600-q80', 'hann-pdf'];
export const maxImageBytes = 500_000;

// Swaps in the smaller committed copy but keeps the original path, because the
// path is part of each question's grading hash. See optimize-mobile-images.py.
export function replaceImages(images, ledger, limit = maxImageBytes) {
  if (ledger.version !== 1 || !Array.isArray(ledger.images)) throw Error('앱용 이미지 원장 형식 오류');
  const copies = new Map(ledger.images.map(copy => [copy.path, copy]));
  if (copies.size !== ledger.images.length) throw Error('앱용 이미지 경로 중복');
  return images.map(image => {
    const copy = copies.get(image.path);
    let result = image;
    if (copy) {
      if (copy.sourceSha256 !== image.sha256) throw Error('앱용 이미지의 원본이 바뀌었습니다: ' + image.path);
      if (!methods.includes(copy.method) || !(copy.bytes < image.bytes)) throw Error('앱용 이미지 원장 값 오류: ' + image.path);
      result = {...image, sha256: copy.sha256, bytes: copy.bytes, inputRoot: folder};
    }
    if (result.bytes > limit) throw Error(`앱 이미지가 ${limit}바이트보다 큽니다. 줄인 사본을 만드세요: ${image.path}`);
    return result;
  });
}

// The app gets just the WebP. Check the build-only metadata against its
// VP8 frame so stale dimensions cannot silently change the zoomed material.
export function checkHannFrame(entry, data, name) {
  const {category, width, height, sourceWidth, sourceHeight, scale, quality, format} = entry;
  const limit = policy.maxWidth[category];
  if (![sourceWidth, sourceHeight, width, height].every(n => Number.isInteger(n) && n > 0) ||
      !Object.hasOwn(policy.maxWidth, category) || width !== Math.min(sourceWidth, limit ?? sourceWidth) ||
      Math.abs(height - sourceHeight * width / sourceWidth) > 0.5 ||
      !Number.isFinite(scale) || Math.abs(scale - width / sourceWidth) > 1e-8 ||
      format !== 'webp' || quality !== policy.quality || data.length < 30 ||
      data.toString('ascii', 12, 16) !== 'VP8 ' ||
      (data.readUInt16LE(26) & 0x3fff) !== width || (data.readUInt16LE(28) & 0x3fff) !== height)
    throw Error('한능검 이미지 변환 정보 오류: ' + name);
}

export async function appImages(images) {
  const ledger = JSON.parse(await readFile(new URL('mobile/content/app-images.json', root), 'utf8'));
  const result = replaceImages(images, ledger);
  const hann = new Map(ledger.images.filter(e => e.method === 'hann-pdf').map(e => [e.path, e]));
  for (const image of result.filter(image => image.inputRoot === folder)) {
    const bytes = await readFile(new URL(folder + image.path, root));
    if (hann.has(image.path)) checkHannFrame(hann.get(image.path), bytes, image.path);
    if (bytes.length !== image.bytes || createHash('sha256').update(bytes).digest('hex') !== image.sha256) throw Error('앱용 이미지 해시 오류: ' + image.path);
  }
  return result;
}

// Each round is stored as consecutive, independently decodable WebP files.
// Derive the exact expected set from the same region coordinates used by Flutter.
export async function hannImages() {
  const read = name => readFile(new URL('mobile/content/' + name, root));
  const papers = JSON.parse(await read('hann-papers.json'));
  const ledger = JSON.parse(await read('hann-offline.json'));
  const result = [];
  for (const paper of papers) {
    const id = 'hann-' + (paper.level === '기본' ? 'basic' : 'advanced') + '-' + paper.round;
    const boxes = paper.images
      ? paper.images.map(([, , w, h], i) => [i + 1, 0, 0, w, h])
      : [...paper.boxes, ...Object.values(paper.shared)];
    const names = new Set(boxes.map(box => id + '-' + box.join('-') + '.webp'));
    const pack = await read('images/hann-offline/' + id + '.webp-pack');
    let offset = 0;
    for (const name of [...names].sort()) {
      const entry = ledger[name];
      const {bytes, sha256} = entry ?? {};
      if (!Number.isInteger(bytes) || bytes < 12 || bytes > maxImageBytes) throw Error('한능검 이미지 크기 오류: ' + name);
      const data = pack.subarray(offset, offset + bytes);
      if (data.length !== bytes || data.toString('ascii', 0, 4) !== 'RIFF' ||
          data.toString('ascii', 8, 12) !== 'WEBP' || data.readUInt32LE(4) + 8 !== bytes ||
          createHash('sha256').update(data).digest('hex') !== sha256) throw Error('한능검 이미지 오류: ' + name);
      checkHannFrame(entry, data, name);
      result.push({path: 'images/hann-offline/' + name, bytes, sha256, data});
      offset += bytes;
      delete ledger[name];
    }
    if (offset !== pack.length) throw Error('한능검 회차 크기 오류: ' + id);
  }
  if (Object.keys(ledger).length) throw Error('연결되지 않은 한능검 이미지');
  return result;
}
