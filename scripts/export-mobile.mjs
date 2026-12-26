import {cp, mkdir, readFile, rm, writeFile} from 'node:fs/promises';
import {createHash} from 'node:crypto';
import {fileURLToPath} from 'node:url';
import path from 'node:path';
import {contentManifest} from '../src/content-index.js';
import {curriculum, examRules} from '../src/curriculum.js';
import {transcript, hasTranscript} from '../src/transcript.js';
import {renderQuestionText} from '../src/media.js';
import {detailedSolution} from '../src/detailed-solution.js';
import {renderMath} from '../src/math.js';
import {approvedImages} from './assets.mjs';

// Derived only from the public, reviewed web bundle; never copy user state,
// original exam files, administrative APIs or deployment credentials.
const root = new URL('../', import.meta.url);
const destination = new URL('mobile/assets/bank/', root);
const check = process.argv.includes('--check');
const images = await approvedImages();
const questions = [];
// Web buttons only implement image zoom. Flutter supplies its own zoom gesture;
// the static HTML renderer intentionally drops interactive button subtrees.
const escapeAttribute = value => value.replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;');
const symbols = {'Δ':'Delta','α':'alpha','β':'beta','γ':'gamma','δ':'delta','ε':'varepsilon','η':'eta','θ':'theta','λ':'lambda','μ':'mu','ν':'nu','ξ':'xi','π':'pi','ρ':'rho','σ':'sigma','τ':'tau','υ':'upsilon','φ':'varphi','↑':'uparrow','↓':'downarrow','∼':'sim','≃':'simeq','≤':'leq','≈':'approx','×':'times','·':'cdot'};
function tex(tree) {
  const [tag, ...children] = tree;
  if (['mi', 'mn', 'mo'].includes(tag)) {
    const value = children[0];
    if (['sin', 'cos', 'tan', 'min', 'max'].includes(value)) return `{\\${value}}`;
    return `{${[...value].map(c => symbols[c] ? `\\${symbols[c]} ` : c === '°' ? '^{\\circ}' : c === '′' ? "'" : c === '_' ? '\\_' : c).join('')}}`;
  }
  const [a, b] = children.map(tex);
  if (tag === 'mrow') return children.map(tex).join('');
  if (tag === 'mbold') return `\\mathbf{${a}}`;
  if (tag === 'mfrac') return `\\frac{${a}}{${b}}`;
  if (tag === 'msqrt') return `\\sqrt{${a}}`;
  if (tag === 'mroot') return `\\sqrt[${b}]{${a}}`;
  if (tag === 'msub') return `{${a}}_{${b}}`;
  if (tag === 'msup') return `{${a}}^{${b}}`;
  if (tag === 'munder' && children[1][1] === '_') return `\\underline{${a}}`;
  throw Error(`지원하지 않는 모바일 수식: ${tag}`);
}
function nativeHtml(html, question) {
  function visit(value) {
    if (!value || typeof value !== 'object') return;
    if (value.type === 'equation') {
      const original = renderMath(value.math, value.label);
      html = html.replaceAll(original, original.replace('<math ', `<math data-tex="${escapeAttribute(tex(value.math))}" `));
    } else Object.values(value).forEach(visit);
  }
  visit(question.content);
  return html.replace(/<\/?button\b[^>]*>/g, '');
}
for (const chunk of contentManifest.chunks) {
  const bytes = await readFile(new URL(`public${chunk.path}`, root));
  if (bytes.length !== chunk.bytes || createHash('sha256').update(bytes).digest('hex') !== chunk.sha256) throw Error(`문항 무결성 오류: ${chunk.path}`);
  questions.push(...JSON.parse(bytes));
}
const bank = {
  schemaVersion: 1,
  contentVersion: contentManifest.version,
  subjects: curriculum.subjects.filter(s => questions.some(q => q.subjectId === s.id)),
  programs: examRules.programs,
  tracks: curriculum.tracks.filter(track => {
    const professional = track.subjectIds.filter(id => !['korean','english','history'].includes(id));
    return questions.some(q => q.kind === 'official' && professional.includes(q.subjectId) &&
      (track.source ? q.examType === track.source : ['national','local'].includes(q.examType)));
  }),
  questions: questions.map(q => ({
    ...q,
    // Keep the existing full transcription, underlines and original choices.
    bodyHtml: nativeHtml(hasTranscript(q) ? transcript(q) : renderQuestionText(q), q),
    answerLabelsOnly: hasTranscript(q),
    optionsHtml: q.options.map((_, i) => nativeHtml(renderQuestionText(q, 'option', i), q)),
    solutionHtml: detailedSolution(q),
  })),
};
const serialized = `${JSON.stringify(bank)}\n`;
const manifest = `${JSON.stringify({schemaVersion: 1, contentVersion: bank.contentVersion, questions: questions.length, official: questions.filter(q => q.kind === 'official').length, samples: questions.filter(q => q.kind === 'sample').length, images: images.length, sha256: createHash('sha256').update(serialized).digest('hex')}, null, 2)}\n`;
const pubspecPath = new URL('mobile/pubspec.yaml', root);
const pubspec = await readFile(pubspecPath, 'utf8');
const directories = ['assets/bank/', ...new Set(images.map(image => `assets/bank/${path.posix.dirname(image.path)}/`))].sort();
const updatedPubspec = pubspec.replace(/    # BEGIN GENERATED BANK ASSETS[\s\S]*?    # END GENERATED BANK ASSETS/, `    # BEGIN GENERATED BANK ASSETS\n${directories.map(dir => `    - ${dir}`).join('\n')}\n    # END GENERATED BANK ASSETS`);
if (check) {
  if (updatedPubspec !== pubspec) throw Error('Flutter 이미지 등록이 오래되었습니다: npm run mobile:content');
  for (const [file, expected] of [['questions.json', serialized], ['manifest.json', manifest]]) {
    if (await readFile(new URL(file, destination), 'utf8') !== expected) throw Error(`모바일 자료가 오래되었습니다: npm run mobile:content (${file})`);
  }
  for (const image of images) {
    const bytes = await readFile(new URL(image.path, destination));
    if (createHash('sha256').update(bytes).digest('hex') !== image.sha256) throw Error(`모바일 이미지 불일치: ${image.path}`);
  }
} else {
  await writeFile(pubspecPath, updatedPubspec);
  await mkdir(destination, {recursive: true});
  await rm(new URL('images/', destination), {recursive: true, force: true});
  for (const [file, value] of [['questions.json', serialized], ['manifest.json', manifest]]) await writeFile(new URL(file, destination), value);
  for (const image of images) {
    const target = new URL(image.path, destination);
    await mkdir(path.dirname(fileURLToPath(target)), {recursive: true});
    await cp(new URL(`public/${image.path}`, root), target);
  }
}
console.log(`Flutter 오프라인 자료 ${check ? '검증' : '생성'}: ${questions.length}문항 · 이미지 ${images.length}개 · ${bank.contentVersion}`);
