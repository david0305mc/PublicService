import {verifySevenReading} from './mobile-seven-reading.mjs';
import {buildStatusLedger} from './mobile-question-status.mjs';
import {cp, mkdir, readdir, readFile, rm, writeFile} from 'node:fs/promises';
import {createHash} from 'node:crypto';
import {fileURLToPath} from 'node:url';
import path from 'node:path';
import{mobileContentSource}from'./mobile-content-source.mjs';
import{verifyWebFreeze}from'./verify-web-freeze.mjs';
import {splitFiles} from './mobile-bank-split.mjs';
import {appImages, hannImages} from './mobile-app-images.mjs';
import {transcript, hasTranscript} from '../src/transcript.js';
import {renderQuestionText} from '../src/media.js';
import {detailedSolution} from '../src/detailed-solution.js';
import {renderMath} from '../src/math.js';

// Derived directly from reviewed app authoring sources; never copy user state,
// original exam files, administrative APIs or deployment credentials.
const root = new URL('../', import.meta.url);
const destination = new URL('mobile/assets/bank/', root);
// Full authoring records for comparison tests. Never bundled into the app.
const unsplit = new URL('mobile/.generated/questions.json', root);
const check = process.argv.includes('--check');
await verifyWebFreeze();
await verifySevenReading();
const {version,records:questions,curriculum,examRules,images:originals}=await mobileContentSource({check});
const images = [...await appImages(originals), ...await hannImages()];
// Web buttons only implement image zoom. Flutter supplies its own zoom gesture;
// the static HTML renderer intentionally drops interactive button subtrees.
const escapeAttribute = value => value.replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;');
const symbols = {'ℓ':'ell','∇':'nabla','∑':'sum','∞':'infty','Δ':'Delta','α':'alpha','β':'beta','γ':'gamma','δ':'delta','ε':'varepsilon','η':'eta','θ':'theta','λ':'lambda','μ':'mu','ν':'nu','ξ':'xi','π':'pi','ρ':'rho','σ':'sigma','τ':'tau','ω':'omega','υ':'upsilon','φ':'varphi','↑':'uparrow','↓':'downarrow','∼':'sim','≃':'simeq','≤':'leq','≈':'approx','×':'times','·':'cdot'};
function tex(tree) {
  const [tag, ...children] = tree;
  if (['mi', 'mn', 'mo'].includes(tag)) {
    const value = children[0];
    // Flutter Math needs the estimator accent attached to the entire symbol.
    if (/^[α-ωA-Za-z]\u0302$/u.test(value)) {
      return `\\hat{${tex([tag, value[0]])}}`;
    }
    if (value === 'v̄') return '\\bar{v}';
    if (['sin', 'cos', 'tan', 'min', 'max'].includes(value)) return `{\\${value}}`;
    return `{${[...value].map(c => symbols[c] ? `\\${symbols[c]} ` : c === '°' ? '^{\\circ}' : c === '′' ? "'" : c === '_' || c === '{' || c === '}' ? `\\${c}` : c).join('')}}`;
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
    if (value.type === 'table' && value.underlinedColumns) {
      // Preserve the printed primary keys in the Flutter copy of the relation.
      const header = '<caption>' + value.caption + '</caption><tbody><tr>';
      if (!html.includes(header)) return;
      const start = html.indexOf(header) + header.length;
      const end = html.indexOf('</tr>', start);
      let column = 0;
      const cells = html.slice(start, end).replace(/<th scope="col">([^<]*)<\/th>/g,
        (cell, text) => value.underlinedColumns.includes(column++)
          ? '<th scope="col"><u>' + text + '</u></th>' : cell);
      html = html.slice(0, start) + cells + html.slice(end);
    } else if (value.type === 'equation') {
      const original = renderMath(value.math, value.label);
      html = html.replaceAll(original, original.replace('<math ', `<math data-tex="${escapeAttribute(tex(value.math))}" `));
    } else Object.values(value).forEach(visit);
  }
  visit(question.content);
  // HTML collapses source indentation, which changes Python block structure.
  if (question.subjectId === 'computer' && question.original?.format === 'hwpx') {
    html = html.replace(/<br>( +)/g, (_, spaces) => '<br>' + '&nbsp;'.repeat(spaces.length));
  }
  return html.replace(/<\/?button\b[^>]*>/g, '');
}
// Paper-wide instructions are shown separately so the graded question stays unchanged.
function paperInstructions(q) {
  if (!q.paperInstructions) return '';
  const text = q.paperInstructions.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
  return `<p>${text}</p>`;
}
const statusLedger = buildStatusLedger(questions);
const bank = {
  schemaVersion: 1,
  contentVersion: version,
  subjects: curriculum.subjects.filter(s => questions.some(q => q.subjectId === s.id)),
  programs: examRules.programs,
  examRules,
  tracks: curriculum.tracks.filter(track => {
    const professional = track.id === 'regional9' ? track.subjectIds : track.subjectIds.filter(id => !['korean','english','history'].includes(id));
    return questions.some(q => (q.kind === 'official' || q.kind === 'sample' && q.examId) && professional.includes(q.subjectId) &&
      (track.source ? q.examType === track.source : ['national','local'].includes(q.examType)));
  }),
  questions: questions.map(q => ({
    ...q,
    ...(statusLedger.entries[q.id] ? {statusFlags:statusLedger.entries[q.id].flags} : {}),
    // Keep the existing full transcription, underlines and original choices.
    bodyHtml: paperInstructions(q) + nativeHtml(hasTranscript(q) && !q.original?.includesChoices ? transcript(q) : renderQuestionText(q), q),
    answerLabelsOnly: hasTranscript(q),
    optionsHtml: q.options.map((_, i) => nativeHtml(renderQuestionText(q, 'option', i), q)),
    solutionHtml: detailedSolution(q),
  })),
};
const serialized = `${JSON.stringify(bank)}\n`;
const split = splitFiles(bank);
const manifest = `${JSON.stringify({schemaVersion: 1, contentVersion: bank.contentVersion, questions: questions.length, official: questions.filter(q => q.kind === 'official').length, samples: questions.filter(q => q.kind === 'sample').length, images: images.length, files: split.map(f => f.entry), imageFiles: images.map(({path, bytes, sha256}) => ({path, bytes, sha256}))}, null, 2)}\n`;
const outputs = [[new URL('mobile/content/question-status.json',root), JSON.stringify(statusLedger,null,2)+'\n'],[unsplit, serialized], ...[['manifest.json', manifest], ...split.map(f => [f.path, f.text])]
  .map(([file, value]) => [new URL(file, destination), value])];
const pubspecPath = new URL('mobile/pubspec.yaml', root);
const pubspec = await readFile(pubspecPath, 'utf8');
const directories = ['assets/bank/', ...new Set([...images, ...split.slice(1)].map(file => `assets/bank/${path.posix.dirname(file.path)}/`))].sort();
const updatedPubspec = pubspec.replace(/    # BEGIN GENERATED BANK ASSETS[\s\S]*?    # END GENERATED BANK ASSETS/, `    # BEGIN GENERATED BANK ASSETS\n${directories.map(dir => `    - ${dir}`).join('\n')}\n    # END GENERATED BANK ASSETS`);
if (check) {
  if (updatedPubspec !== pubspec) throw Error('Flutter 이미지 등록이 오래되었습니다: npm run mobile:content');
  for (const [file, expected] of outputs) {
    if (await readFile(file, 'utf8').catch(() => null) !== expected) throw Error(`모바일 자료가 오래되었습니다: npm run mobile:content (${path.relative(fileURLToPath(root), fileURLToPath(file))})`);
  }
  // Everything in this folder is bundled, so a leftover file would reach the APK.
  const present = (await readdir(destination, {recursive: true, withFileTypes: true}))
    .filter(entry => !entry.isDirectory() && entry.name !== '.DS_Store')
    .map(entry => path.relative(fileURLToPath(destination), path.join(entry.parentPath, entry.name)).split(path.sep).join('/'));
  const wanted = new Set(['manifest.json', ...split.map(f => f.path), ...images.map(image => image.path)]);
  const extra = present.filter(file => !wanted.has(file));
  if (extra.length) throw Error('사용하지 않는 앱 자료 파일: ' + extra.join(', '));
  for (const image of images) {
    const bytes = await readFile(new URL(image.path, destination));
    if (createHash('sha256').update(bytes).digest('hex') !== image.sha256) throw Error(`모바일 이미지 불일치: ${image.path}`);
  }
} else {
  await writeFile(pubspecPath, updatedPubspec);
  await mkdir(destination, {recursive: true});
  await rm(new URL('images/', destination), {recursive: true, force: true});
  await rm(new URL('packs/', destination), {recursive: true, force: true});
  // Bundled by app versions before the split.
  await rm(new URL('questions.json', destination), {force: true});
  for (const [target, value] of outputs) {
    await mkdir(path.dirname(fileURLToPath(target)), {recursive: true});
    await writeFile(target, value);
  }
  for (const image of images) {
    const target = new URL(image.path, destination);
    await mkdir(path.dirname(fileURLToPath(target)), {recursive: true});
    if (image.data) await writeFile(target, image.data);
    else await cp(new URL(`${image.inputRoot}${image.path}`, root), target);
  }
}
console.log(`Flutter 오프라인 자료 ${check ? '검증' : '생성'}: ${questions.length}문항 · 이미지 ${images.length}개 · 본문 ${split.length - 1}개 · ${bank.contentVersion}`);
