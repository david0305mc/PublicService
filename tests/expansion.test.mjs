import test from'node:test';import assert from'node:assert/strict';import{readFile}from'node:fs/promises';
import{QUESTIONS}from'../src/data.js';import{contentManifest}from'../src/content-index.js';import{transcript}from'../src/transcript.js';import{JSDOM}from'jsdom';import{makeMock,grade}from'../src/training.js';import{initialState}from'../src/learning.js';import{officialKey,reviewStatus}from'../src/answer-key.js';
const welfare=QUESTIONS.filter(q=>q.subjectId==='welfare'),rows=welfare.filter(q=>q.year===2025&&q.examType==='local');
test('first welfare paper retains all final keys, boxed texts, inline alpha and pending law status',async()=>{
 const p=JSON.parse(await readFile(new URL('../data/expansion/papers.json',import.meta.url))).papers[0];assert.equal(rows.length,20);assert.deepEqual(rows.map(q=>q.answer+1),p.answers);assert.ok(rows.every(q=>q.choiceNotes.length===4&&!q.verification.expertReviewed&&!q.verification.currentStandardReviewed));
 for(const q of rows){const fragment=JSDOM.fragment(transcript(q));assert.equal(fragment.querySelectorAll('.paper-choices>li').length,4);assert.ok(!/원본 객체|sourceObject|conversion-review-required|\uFFFD/.test(fragment.textContent));}
 assert.match(rows[6].prompt,/정책의제 형성/);assert.match(rows[12].text,/α/);assert.match(rows[19].prompt,/청소년활동/);assert.deepEqual(officialKey(rows[19]),[0]);assert.equal(reviewStatus(rows[19]),'skip');assert.equal(rows[19].review.answer,null);assert.match(rows[19].review.basis,/현행.*확정|확정.*현행/);
 assert.ok(contentManifest.coverage.find(r=>r.subjectId==='welfare').official>=140);
});
test('welfare mocks share the existing common papers without cloning questions or changing historical keys',()=>{
 for(const order of [['korean','english','law','welfare'],['korean','english','history','law','welfare']]){
 const mock=makeMock(QUESTIONS,'local-9-2025',110,1000,order);assert.equal(mock.ids.length,order.length*20);assert.equal(new Set(mock.ids).size,mock.ids.length);assert.ok(mock.ids.filter(id=>!id.includes('welfare')).every(id=>!id.includes('expansion')));
 const bank=new Map(QUESTIONS.map(q=>[q.id,q]));mock.answers=mock.ids.map(id=>bank.get(id).answer);const result=grade({...initialState(),mock},QUESTIONS,'2026-12-25');assert.ok(Object.values(result.mock.scores).every(score=>score===100));
 }
});

test('all ten welfare papers retain separate keys, source emphasis and honest original scoring',async()=>{
 const papers=JSON.parse(await readFile(new URL('../data/expansion/papers.json',import.meta.url))).papers.filter(p=>p.subjectId==='welfare');assert.equal(papers.length,10);assert.equal(welfare.length,200);
 for(const p of papers){const q=welfare.filter(q=>q.year===p.year&&q.examType===p.examType);assert.equal(q.length,20);assert.deepEqual(q.map(q=>q.answer+1),p.answers);assert.ok(q.every(q=>q.options.length===4&&q.choiceNotes.length===4&&!q.verification.expertReviewed&&!q.verification.currentStandardReviewed));}
 const q=welfare.find(q=>q.year===2026&&q.number===11);assert.ok([...JSDOM.fragment(transcript(q)).querySelectorAll('u')].some(node=>node.textContent.includes('법률')));
});

// The 2023 nested blank cells and the 2026 PDF options must remain usable as text.
test('HWP nested boxes and PDF literal order survive rendering with historical law status',()=>{
 const nested=welfare.find(q=>q.year===2023&&q.examType==='local'&&q.number===14);
 const rendered=JSDOM.fragment(transcript(nested));assert.equal(rendered.querySelectorAll('.paper-choices>li').length,4);
 assert.match(nested.prompt,/사회보험[\s\S]*공공부조[\s\S]*부담 능력이/);
 const old=welfare.find(q=>q.year===2023&&q.examType==='local'&&q.number===13);assert.deepEqual(officialKey(old),[0]);assert.equal(reviewStatus(old),'skip');
 const pdf=welfare.filter(q=>q.year===2026&&q.examType==='local');assert.equal(pdf.length,20);assert.ok(pdf.every(q=>q.verification.transcriptionReviewScope.includes('full-page visual')));
 assert.match(pdf[18].text,/협동돌봄센터/);assert.deepEqual(pdf.map(q=>q.answer+1),[3,4,4,4,1,2,2,1,2,1,3,1,1,2,3,4,2,3,3,4]);
});

test('unresolved corrections review stays outside the published bank and paper registry',async()=>{
 const pending=JSON.parse(await readFile(new URL('../data/expansion/pending/corrections-national-2026-review.json',import.meta.url)));
 assert.equal(pending.publishReady,false);assert.equal(pending.questions.length,20);assert.equal(pending.expertReviewed,false);assert.equal(pending.currentStandardReviewed,false);
 const papers=JSON.parse(await readFile(new URL('../data/expansion/papers.json',import.meta.url))).papers;
 assert.ok(!papers.some(p=>p.paperId===pending.paperId));assert.ok(!QUESTIONS.some(q=>q.subjectId==='corrections'&&q.year===2026));
});

test('criminology draft preserves official keys and quarantines incomplete historical law review',async()=>{
 const pending=JSON.parse(await readFile(new URL('../data/expansion/pending/criminology-national-2026-review.json',import.meta.url)));
 assert.equal(pending.publishReady,false);assert.equal(pending.questionCount,20);assert.equal(pending.questions.length,20);
 assert.equal(pending.independentTranscriptionChecks,100);assert.equal(pending.officialAnswersVerified,true);
 assert.equal(pending.expertReviewed,false);assert.equal(pending.currentStandardReviewed,false);assert.equal(pending.fullPageVisualSelfChecked,false);
 assert.deepEqual(pending.answers,[1,2,3,1,2,4,3,2,2,4,3,3,2,2,2,3,1,3,1,4]);
 assert.deepEqual(pending.questions.map(q=>q.answer),pending.answers);
 assert.ok(pending.questions.every(q=>q.options.length===4&&q.choiceNotes.length===4&&q.choiceNotes.every(Boolean)&&q.sourceLiteralSelfChecked&&!q.expertReviewed&&!q.currentStandardReviewed));
 const retrieved=pending.legalEvidence.results.filter(r=>r.lookup==='success');assert.ok(retrieved.length>30);
 assert.ok(retrieved.every(r=>r.versionSelectionVerified===false&&r.answerApproved===false&&r.currentStandardReviewed===false));
 assert.ok(pending.pendingQuestions.some(q=>q.number===20));assert.match(pending.limits.join(' '),/분할시행/);
 const papers=JSON.parse(await readFile(new URL('../data/expansion/papers.json',import.meta.url))).papers;
 assert.ok(!papers.some(p=>p.paperId===pending.paperId));assert.ok(!QUESTIONS.some(q=>q.subjectId==='criminology'));
 const queue=JSON.parse(await readFile(new URL('../data/expansion/next-tasks.json',import.meta.url)));
 assert.ok(queue.blocked.some(t=>t.reviewFile==='data/expansion/pending/criminology-national-2026-review.json'));
 assert.ok(!queue.tasks.some(t=>t.subjectId==='criminology'&&t.year===2026&&t.examType==='national'));
});
