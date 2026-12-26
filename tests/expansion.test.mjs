import test from'node:test';import assert from'node:assert/strict';import{readFile}from'node:fs/promises';
import{QUESTIONS}from'../src/data.js';import{contentManifest}from'../src/content-index.js';import{transcript}from'../src/transcript.js';import{JSDOM}from'jsdom';import{makeMock,grade}from'../src/training.js';import{initialState}from'../src/learning.js';import{officialKey,reviewStatus}from'../src/answer-key.js';
const welfare=QUESTIONS.filter(q=>q.subjectId==='welfare'),rows=welfare.filter(q=>q.year===2025&&q.examType==='local');
test('first welfare paper retains all final keys, boxed texts, inline alpha and pending law status',async()=>{
 const p=JSON.parse(await readFile(new URL('../data/expansion/papers.json',import.meta.url))).papers[0];assert.equal(rows.length,20);assert.deepEqual(rows.map(q=>q.answer+1),p.answers);assert.ok(rows.every(q=>q.choiceNotes.length===4&&!q.verification.expertReviewed&&!q.verification.currentStandardReviewed));
 for(const q of rows){const fragment=JSDOM.fragment(transcript(q));assert.equal(fragment.querySelectorAll('.paper-choices>li').length,4);assert.ok(!/원본 객체|sourceObject|conversion-review-required|\uFFFD/.test(fragment.textContent));}
 assert.match(rows[6].prompt,/정책의제 형성/);assert.match(rows[12].text,/α/);assert.match(rows[19].prompt,/청소년활동/);assert.deepEqual(officialKey(rows[19]),[0]);assert.equal(reviewStatus(rows[19]),'skip');assert.equal(rows[19].review.answer,null);assert.match(rows[19].review.basis,/현행.*확정|확정.*현행/);
 assert.equal(contentManifest.coverage.find(r=>r.subjectId==='welfare').official,80);
});
test('welfare mocks share the existing common papers without cloning questions or changing historical keys',()=>{
 for(const order of [['korean','english','law','welfare'],['korean','english','history','law','welfare']]){
 const mock=makeMock(QUESTIONS,'local-9-2025',110,1000,order);assert.equal(mock.ids.length,order.length*20);assert.equal(new Set(mock.ids).size,mock.ids.length);assert.ok(mock.ids.filter(id=>!id.includes('welfare')).every(id=>!id.includes('expansion')));
 const bank=new Map(QUESTIONS.map(q=>[q.id,q]));mock.answers=mock.ids.map(id=>bank.get(id).answer);const result=grade({...initialState(),mock},QUESTIONS,'2026-12-25');assert.ok(Object.values(result.mock.scores).every(score=>score===100));
 }
});

test('all four welfare papers retain separate keys, source emphasis and honest original scoring',async()=>{
 const papers=JSON.parse(await readFile(new URL('../data/expansion/papers.json',import.meta.url))).papers;assert.equal(papers.length,4);assert.equal(welfare.length,80);
 for(const p of papers){const q=welfare.filter(q=>q.year===p.year&&q.examType===p.examType);assert.equal(q.length,20);assert.deepEqual(q.map(q=>q.answer+1),p.answers);assert.ok(q.every(q=>q.options.length===4&&q.choiceNotes.length===4&&!q.verification.expertReviewed&&!q.verification.currentStandardReviewed));}
 const q=welfare.find(q=>q.year===2026&&q.number===11);assert.ok([...JSDOM.fragment(transcript(q)).querySelectorAll('u')].some(node=>node.textContent.includes('법률')));
});
