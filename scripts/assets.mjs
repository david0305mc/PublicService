import path from 'node:path';
import { readFile, realpath } from 'node:fs/promises';
import { createHash } from 'node:crypto';
export const root = new URL('../', import.meta.url);
export function imagePath(value) {
  if (typeof value !== 'string' || !/^images\/(?:[a-z0-9_-]+\/)*[a-z0-9_-]+\.webp$/.test(value)) throw new Error(`잘못된 이미지 경로: ${value}`);
  return value;
}
export async function approvedImages() {
  const manifest = JSON.parse(await readFile(new URL('data/assets.json', root), 'utf8'));
  if (manifest.version !== 1 || !Array.isArray(manifest.images)) throw new Error('이미지 manifest 형식 오류');
  const seen = new Set();
  for (const entry of manifest.images) {
    imagePath(entry.path);
    if (seen.has(entry.path)) throw new Error(`중복 이미지 경로: ${entry.path}`);
    seen.add(entry.path);
    const embedded = ['hwpx-embedded-image','hwp-embedded-image'].includes(entry.sourceType) && /^BinData\/[a-zA-Z0-9_.-]+$/.test(entry.sourceMember || '') && /^[a-f0-9]{64}$/.test(entry.sourceMemberSha256 || '') && Array.isArray(entry.placements) && entry.placements.length > 0;
    const pdf = Number.isInteger(entry.page) && entry.page >= 1;
    const sourcePdf = entry.sourceType==='pdf-source-crop' && Number.isInteger(entry.pdfPage) && entry.pdfPage>=1 && entry.pdfScale===3 && Array.isArray(entry.pdfClip) && entry.pdfClip.length===4 && entry.pdfClip.every(Number.isFinite) && entry.pdfClip[2]>entry.pdfClip[0] && entry.pdfClip[3]>entry.pdfClip[1] && Array.isArray(entry.placements) && entry.placements.length>0;
    if (!entry.sourceFile || !/^[a-f0-9]{64}$/.test(entry.sourceSha256 || '') || !entry.reviewedBy || !entry.reviewedAt || !Array.isArray(entry.crop) || entry.crop.length !== 4 || !entry.crop.every(Number.isFinite) || !(embedded || pdf || sourcePdf)) throw new Error(`이미지 출처·검수 누락: ${entry.path}`);
    const filename = new URL(`public/${entry.path}`, root);
    const actual = await realpath(filename);
    const base = await realpath(new URL('public', root));
    if (!actual.startsWith(`${base}${path.sep}`)) throw new Error('이미지 경로 이탈');
    const bytes = await readFile(filename);
    if (bytes.toString('ascii', 0, 4) !== 'RIFF' || bytes.toString('ascii', 8, 12) !== 'WEBP') throw new Error(`WebP 형식 오류: ${entry.path}`);
    if (bytes.length !== entry.bytes || createHash('sha256').update(bytes).digest('hex') !== entry.sha256) throw new Error(`이미지 무결성 오류: ${entry.path}`);
  }
  return manifest.images;
}
