import test from'node:test';import assert from'node:assert/strict';import{readFile}from'node:fs/promises';import{createHash}from'node:crypto';
import{SUBJECTS}from'../src/curriculum.js';import{QUESTIONS}from'../src/data.js';
const read=async p=>JSON.parse(await readFile(new URL('../'+p,import.meta.url),'utf8'));
test('new observed subject names retain official evidence without merging introductory and full courses',async()=>{
 const observed=await read('data/expansion/observed-subjects.json');const sources=(await read('data/expansion/sources.json')).entries;
 assert.equal(observed.subjects.length,27);
 for(const s of observed.subjects){const count=QUESTIONS.filter(q=>q.subjectId===s.subjectId&&q.kind==='official').length;assert.equal(SUBJECTS.find(r=>r.id===s.subjectId)?.name,s.name);assert.equal(s.status,count?'published-with-review-limits':'catalog-only-no-published-questions');assert.equal(s.publishedQuestions||0,count);assert.ok(s.officialNameEvidence.length&&s.answerSubjectEvidence.length);
  for(const e of s.officialNameEvidence)assert.ok(sources.some(r=>r.sha256===e.sha256&&r.path===e.path&&r.subjectId===s.subjectId));
  for(const e of s.answerSubjectEvidence){assert.equal(createHash('sha256').update(await readFile(new URL('../'+e.file,import.meta.url))).digest('hex'),e.sha256);assert.ok(e.page>0);const norm=s=>s.replaceAll('ㆍ','·').normalize('NFKC').replace(/\s/g,'');assert.ok(norm(e.originalLine).includes(norm(s.name))); }
  assert.ok(QUESTIONS.filter(q=>q.subjectId===s.subjectId).every(q=>q.verification?.officialAnswersVerified&&!q.verification?.expertReviewed));
 }
 for(const [intro,full]of[['economicsintro','economics'],['laborintro','labor'],['statisticsintro','statistics'],['criminalgeneral','criminal'],['accountingprinciples','accounting']]){assert.ok(SUBJECTS.some(s=>s.id===intro)&&SUBJECTS.some(s=>s.id===full));assert.notEqual(intro,full);}
 assert.ok(sources.filter(r=>r.displayName.includes('노동법개론')).every(r=>r.subjectId==='laborintro'));
 assert.ok(sources.filter(r=>r.displayName.includes('형법총론')).every(r=>r.subjectId==='criminalgeneral'));
 assert.ok(sources.some(r=>r.displayName.includes('건죽구조')&&r.subjectId===null));
});
