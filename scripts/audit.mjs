import { readdir, readFile, stat, writeFile } from 'node:fs/promises';
import { TRACKS, SUBJECTS } from '../src/curriculum.js';
import { contentManifest } from '../src/content-index.js';
import { digest } from './content-lib.mjs';
import { approvedImages } from './assets.mjs';
import { validImagePath } from '../src/media.js';

const root = new URL('../', import.meta.url);
const QUESTIONS = (await Promise.all(contentManifest.chunks.map(async chunk => {
  const text = await readFile(new URL('public'+chunk.path,root),'utf8');
  if (digest(text)!==chunk.sha256 || Buffer.byteLength(text)!==chunk.bytes) throw Error('학습 자료 무결성 오류: '+chunk.path);
  return JSON.parse(text);
}))).flat();
const hannPapers=JSON.parse(await readFile(new URL('data/hann-papers.json',root))).papers;
const hannKeys=new Map(await Promise.all(hannPapers.map(async p=>[p.id,JSON.parse(await readFile(new URL(`data/hann-${p.round}-key.json`,root)))])));
const keys = JSON.parse(await readFile(new URL('data/paper-keys.json', root)));
const civilKeys = JSON.parse(await readFile(new URL('data/civil-answer-keys.json', root)));
const civilSeries = JSON.parse(await readFile(new URL('data/civil-papers.json', root))).papers;
const expansionPapers=JSON.parse(await readFile(new URL('data/expansion/papers.json',root))).papers;
const realtorPapers=JSON.parse(await readFile(new URL('data/realtor/papers.json',root))).papers;
const images = await approvedImages();
const byPath = new Map(images.map(image => [image.path, image]));
const issues = [];
const warnings = [];
const seen = new Set();
const stems = new Map();
for (const q of QUESTIONS) {
  if (seen.has(q.id)) issues.push({ id:q.id, type:'duplicate-id' });
  seen.add(q.id);
  if (!q.prompt?.trim() || ![4,5].includes(q.options?.length) || q.options.some(option => !option?.trim()) || (!q.voided && (!Number.isInteger(q.answer) || q.answer < 0 || q.answer >= q.options.length))) issues.push({ id:q.id, type:'missing-text-or-answer' });
  if (/\uFFFD|\u0000/.test([q.text || q.prompt, ...q.options].join(''))) issues.push({ id:q.id, type:'broken-character' });
  const stem = [q.text || q.prompt, ...q.options].join('').replace(/\s/g, '');
  if (stems.has(stem)) warnings.push({ id:q.id, type:'duplicate-text', other:stems.get(stem) });
  stems.set(stem,q.id);
  if(q.kind==='official') {
    if(q.programId==='realtor'){
      const key=realtorPapers.find(p=>p.id===q.examId);
      if(!key||!key.publishedOriginalNumbers.includes(q.number)||q.answer+1!==key.answers[q.number-1]||q.subjectNumber!==(q.number<=40?q.number:q.number-40)||q.options.length!==5)issues.push({id:q.id,type:'realtor-final-answer-or-number-mismatch'});
    }else if(q.programId==='hann'){
      const key=hannKeys.get(q.examId);
      if(!key||q.answer+1!==key.answers[q.number-1]||q.points!==key.points[q.number-1])issues.push({id:q.id,type:'final-answer-or-points-mismatch'});
    }else{
    const civilSubject=q.year===2026&&q.examType==='national'?{'mechanics':'civil-mechanics','civil':'civil-design'}[q.subjectId]:null;
    const seriesRow=civilSeries.find(p=>p.year===q.year&&p.examType===q.examType&&p.subjectId===q.subjectId);
    const expansionRow=expansionPapers.find(p=>p.year===q.year&&p.examType===q.examType&&p.subjectId===q.subjectId);
    const row=civilSubject?civilKeys.answers[civilSubject]:expansionRow||seriesRow||keys[`${q.examType}-${q.edition||q.year}`]?.[q.subjectId];
    const actual=q.voided?null:q.acceptedAnswers?.map(answer=>answer+1)??q.answer+1;
    if(!row || row.booklet!==q.booklet || JSON.stringify(row.answers[q.number-1])!==JSON.stringify(actual))issues.push({id:q.id,type:'final-answer-mismatch'});
    }
  }
  for (const item of q.media || []) {
    const text = item.target === 'prompt' ? q.prompt : item.target === 'option' ? q.options[item.optionIndex] : null;
    if (!validImagePath(item.path) || !byPath.has(item.path) || !item.alt || !text || !Number.isInteger(item.afterParagraph) || item.afterParagraph < 0 || item.afterParagraph >= text.split('\n\n').length) issues.push({ id:q.id, type:'missing-image-or-invalid-placement', path:item.path });
  }
}
async function sizeTree(dir, skip = new Set()) {
  let bytes = 0;
  try {
    for (const entry of await readdir(dir, { withFileTypes:true })) {
      if (skip.has(entry.name) || entry.isSymbolicLink()) continue;
      const target = new URL(entry.name + (entry.isDirectory() ? '/' : ''),dir);
      bytes += entry.isDirectory() ? await sizeTree(target,skip) : (await stat(target)).size;
    }
  } catch (error) { if (error.code !== 'ENOENT') throw error; }
  return bytes;
}
const subjects = SUBJECTS.map(subject => {
  const rows = QUESTIONS.filter(q => q.subjectId === subject.id);
  const official = rows.filter(q => q.kind === 'official');
  return { id:subject.id, name:subject.name, official:official.length, samples:rows.length-official.length, years:[...new Set(official.map(q => q.year))], explanationsPresent:official.filter(q => q.explanation?.trim()).length, detailedExplanationsSelfChecked:official.filter(q=>q.solution?.reviewStatus==='self-checked').length, detailedExplanationReviewed:0, currentLawReviewed:0 };
});
let intake = null;
try {
  const imported = JSON.parse(await readFile(new URL('data/imports/national-2026.json',root)));
  const catalog = JSON.parse(await readFile(new URL('data/pipeline/civil-official-index.json',root)));
  const drafts = JSON.parse(await readFile(new URL('data/drafts/national-2026-civil-mechanics.explanations.json',root)));
  let originalsAvailable = 0;
  for (const file of imported.files) {
    if (!file.path.startsWith('data/originals/') || file.path.split('/').includes('..')) throw new Error('원본 manifest 경로 오류');
    try { if ((await stat(new URL(file.path,root))).isFile()) originalsAvailable++; } catch (error) { if (error.code !== 'ENOENT') throw error; }
  }
  intake = { rawSubjectsRecorded:imported.rawSubjectCount, originalsAvailable, catalogRecords:catalog.entries.length,
    questionCandidates:imported.civilStaging.reduce((sum,paper) => sum+paper.questionCount,0),
    figureCandidates:imported.civilStaging.reduce((sum,paper) => sum+paper.figureCount,0),
    candidateFigureBytes:imported.civilStaging.reduce((sum,paper) => sum+paper.figureBytes,0),
    equationScripts:imported.civilStaging.reduce((sum,paper) => sum+paper.equationCount,0),
    explanationDrafts:drafts.questions.length, officialAnswersVerified:imported.civilStaging.every(paper=>paper.officialAnswersVerified), learningPublished:QUESTIONS.filter(q=>q.year===2026&&q.examType==='national'&&q.content&&['mechanics','civil'].includes(q.subjectId)).length===40,
    notes:'토목 40문항은 학습용 수에 포함. 자체검산·전문감수·현행기준 검토 상태 구분. 원본은 다른 PC에서 별도 복사 또는 다운로드 필요.' };
} catch (error) { if (error.code !== 'ENOENT') throw error; }
const report = {
  generatedAt:new Date().toISOString(), official:QUESTIONS.filter(q => q.kind === 'official').length, samples:QUESTIONS.filter(q => q.kind === 'sample').length,
  issues, warnings, subjects, intake,
  content:{version:contentManifest.version,chunks:contentManifest.chunks.length,dataBytes:contentManifest.dataBytes,coverage:contentManifest.coverage},
  civilSeries:civilSeries.map(p=>({id:p.id,year:p.year,examType:p.examType,subjectId:p.subjectId,official:QUESTIONS.filter(q=>q.year===p.year&&q.examType===p.examType&&q.subjectId===p.subjectId&&q.kind==='official').length,expertReviewed:false,currentStandardReviewed:false})),
  tracks:TRACKS.map(track => ({ id:track.id, name:track.name, available:track.available, subjectIds:track.subjectIds, official:QUESTIONS.filter(q => q.kind === 'official' && track.subjectIds.includes(q.subjectId)).length })),
  images:{ count:images.length, bytes:images.reduce((sum,image) => sum+image.bytes,0), over100KB:images.filter(image => image.bytes > 102400).map(image => image.path), unreferenced:images.filter(image => !QUESTIONS.some(q => q.media?.some(item => item.path === image.path))).map(image => image.path) },
  sizes:{ projectBytes:await sizeTree(root,new Set(['.git','.deployment','.venv','node_modules','dist','.codex-attachments'])), buildBytes:await sizeTree(new URL('dist/',root)) },
  limitations:['기존 전 문항의 서식 육안 대조는 미완료', '공식 등록부 최종정답 JSON 대조: 전체 수록 문항; 원본 재검토 범위는 진행 문서 참조', '토목 상세해설 자체검산·전문감수 전·현행기준 전체 대조 전', '프로젝트 크기는 .git·.venv·node_modules·.deployment·dist·사용자첨부 제외; 빌드 크기는 마지막 빌드 기준'],
};
await writeFile(new URL('data/quality-report.json',root),JSON.stringify(report,null,2)+'\n');
console.log(`공식 ${report.official} · 예제 ${report.samples} · 오류 ${issues.length} · 중복 경고 ${warnings.length} · 이미지 ${images.length}개/${report.images.bytes}B`);
if (intake) console.log(`2026 국가직 원본 ${intake.originalsAvailable}/${intake.rawSubjectsRecorded}과목 · 토목 ${intake.questionCandidates}문항 · 도면 ${intake.figureCandidates}개/${intake.candidateFigureBytes}B · 학습 등록 ${intake.learningPublished?'완료':'대기'} · 전문감수 전`);
console.log(`일반토목 전체 ${QUESTIONS.filter(q=>q.kind==='official'&&['mechanics','civil'].includes(q.subjectId)).length}문항 · 추가 등록부 ${civilSeries.length}개 시험지 + 기존 2026 국가직 2개`);
console.log('상세 결과: data/quality-report.json (육안 검수·법령 검토 완료를 의미하지 않음)');
if (issues.length) process.exitCode = 1;
