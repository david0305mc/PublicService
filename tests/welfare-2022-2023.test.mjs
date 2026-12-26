import test from'node:test';import assert from'node:assert/strict';import{readFile}from'node:fs/promises';
import{QUESTIONS}from'../src/data.js';import{transcript}from'../src/transcript.js';import{JSDOM}from'jsdom';
const read=async p=>JSON.parse(await readFile(new URL('../'+p,import.meta.url),'utf8'));
test('recovered welfare papers preserve final keys, common choices and explicit review limits',async()=>{
 const papers=(await read('data/expansion/papers.json')).papers;
 for(const id of ['national-2023-welfare','national-2022-welfare','local-2022-welfare']){
  const paper=papers.find(p=>p.paperId===id);assert.ok(paper,id);const review=await read(paper.reviewFile);
  const rows=QUESTIONS.filter(q=>q.subjectId==='welfare'&&q.year===paper.year&&q.examType===paper.examType);
  assert.equal(rows.length,20);assert.deepEqual(rows.map(q=>q.answer+1),paper.answers);assert.equal(review.publishReady,true);assert.deepEqual(review.pendingQuestions,[]);
  for(const q of rows){
   assert.equal(q.choiceNotes.length,4);assert.ok(q.choiceNotes.every(s=>s.length>10));
   assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);assert.equal(q.verification.companionPdfVisualSelfChecked,true);
   const view=JSDOM.fragment(transcript(q));assert.equal(view.querySelectorAll('.paper-choices>li').length,4);
   assert.ok(!/\uFFFD|sourceObject|hwp-native-object|conversion-review-required/.test(view.textContent));assert.ok(!/^문\s*\d+\./.test(q.prompt));
  }
 }
 const oldTypo=QUESTIONS.find(q=>q.subjectId==='welfare'&&q.year===2022&&q.examType==='local'&&q.number===19);
 assert.match(oldTypo.prompt,/수급권자 발급/);assert.match(oldTypo.explanation,/원문 오타/);
 const mental=QUESTIONS.find(q=>q.subjectId==='welfare'&&q.year===2023&&q.examType==='national'&&q.number===17);
 assert.match(mental.explanation,/작업치료사/);assert.ok(mental.references.some(r=>r.url?.includes('law.go.kr')));
});
test('Q-Net archive coverage stays separate from published and reviewed questions',async()=>{
 const originals=await read('data/imports/realtor-qnet.json'),intake=await read('data/expansion/realtor-intake.json');
 assert.equal(originals.entries.length,30);assert.deepEqual(originals.blocked,[]);assert.equal(intake.documents,55);assert.equal(intake.publishedQuestions,56);
 assert.deepEqual(intake.years.map(y=>y.year),Array.from({length:10},(_,i)=>2017+i));
 assert.ok(originals.entries.every(r=>r.reusePermissionConfirmed&&/^[a-f0-9]{64}$/.test(r.sha256)&&/^[a-f0-9]{64}$/.test(r.noticeSha256)&&r.collectionMethod==='official-public-attachment'));
 for(const year of intake.years){assert.equal(year.finalAnswerDocuments,1);assert.ok(year.questionDocuments>=3);assert.equal(year.publishedQuestions,year.year===2026?56:0);}
 assert.ok(intake.entries.every(r=>r.finalKeysVerified===false&&r.explanationReviewed===false));
 assert.ok(intake.entries.some(r=>r.year===2026&&r.role==='question'&&r.sparseTextPages.length));
 assert.equal(QUESTIONS.filter(q=>q.programId==='realtor').length,56);
});
