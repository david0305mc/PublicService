import {readFile} from 'node:fs/promises';
import {createHash} from 'node:crypto';

const root = new URL('../', import.meta.url);
const folder = 'mobile/content/app-images/';
const methods = ['gray-16-lossless', 'photo-q85', 'photo-1600-q80'];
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

export async function appImages(images) {
  const ledger = JSON.parse(await readFile(new URL('mobile/content/app-images.json', root), 'utf8'));
  const result = replaceImages(images, ledger);
  for (const image of result.filter(image => image.inputRoot === folder)) {
    const bytes = await readFile(new URL(folder + image.path, root));
    if (bytes.length !== image.bytes || createHash('sha256').update(bytes).digest('hex') !== image.sha256) throw Error('앱용 이미지 해시 오류: ' + image.path);
  }
  return result;
}
