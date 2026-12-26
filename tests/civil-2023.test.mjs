import test from'node:test';import assert from'node:assert/strict';import{readFileSync}from'node:fs';import{JSDOM}from'jsdom';import{civilBank}from'../src/civil-bank.js';import{transcript}from'../src/transcript.js';import{detailedSolution}from'../src/detailed-solution.js';
const rows=civilBank.filter(q=>q.year===2023&&q.examType==='local');const get=(sid,n)=>rows.find(q=>q.subjectId===sid&&q.number===n);
test('2023 local civil papers retain final keys, all original equations/figures and honest review status',()=>{
 const papers=JSON.parse(readFileSync(new URL('../data/civil-papers.json',import.meta.url))).papers.filter(p=>p.year===2023&&p.examType==='local');assert.equal(rows.length,40);assert.equal(papers.length,2);
 let math=0,images=0;for(const p of papers){const q=rows.filter(q=>q.subjectId===p.subjectId);assert.deepEqual(q.map(q=>q.answer+1),p.answers);
  for(const item of q){const body=JSDOM.fragment(transcript(item));math+=body.querySelectorAll('math').length;images+=body.querySelectorAll('img').length;assert.equal(body.querySelectorAll('.paper-choices>li').length,4);assert.equal(item.choiceNotes.length,4);assert.ok(item.solution.steps.length>=2);assert.equal(item.verification.expertReviewed,false);assert.equal(item.verification.currentStandardReviewed,false);assert.equal(item.verification.fullPageVisualSelfChecked,false);assert.ok(!/원본 객체|sourceObject|\uFFFD/.test(body.textContent));assert.ok(JSDOM.fragment(detailedSolution(item)).querySelectorAll('li').length>=2);}
 }
 assert.equal(math,85);assert.equal(images,21);assert.match(JSDOM.fragment(transcript(get('mechanics',18))).textContent,/ε/);
 assert.match(get('civil',11).solution.formula,/표 4.1-1/);assert.ok(!get('civil',11).solution.formula.includes('0.4fy'));
});
test('independent numeric checks agree with the 2023 original alternatives',()=>{
 const number=q=>Number(q.options[q.answer].replaceAll(',',''));
 for(const [n,value]of[[2,500-20*4**2/2],[6,18/4],[12,60*40/30],[16,20-(20+2)/2],[17,4*4-4**2/2],[20,80*3/8*(1+.6/2)]])assert.equal(number(get('mechanics',n)),value,'mechanics '+n);
 for(const [n,value]of[[1,35+4],[3,30+8.5],[4,2/(1+50*.005)],[13,600*(.43+350/700)],[20,.63*Math.sqrt(36)]])assert.ok(Math.abs(number(get('civil',n))-value)<1e-10,'design '+n);
});

import{makeMock,grade}from'../src/training.js';import{QUESTIONS}from'../src/data.js';import{initialState}from'../src/learning.js';
test('2023 local civil mock reuses common questions and grades all five subjects',()=>{
 const mock=makeMock(QUESTIONS,'local-9-2023',100,1000,['korean','english','history','mechanics','civil']);assert.equal(mock.ids.length,100);assert.equal(new Set(mock.ids).size,100);
 const by=new Map(QUESTIONS.map(q=>[q.id,q]));mock.answers=mock.ids.map(id=>by.get(id).answer);const result=grade({...initialState(),mock},QUESTIONS,'2026-12-26');assert.ok(Object.values(result.mock.scores).every(score=>score===100));
});

import{renderMath}from'../src/math.js';
test('bold source vectors have a fixed safe MathML style and preserve escaped text',()=>{
 const body=JSDOM.fragment(renderMath(['mrow',['mbold',['mi','i']],['mo','+'],['mbold',['mi','j']]],'i+j'));
 assert.equal(body.querySelectorAll('mstyle[mathvariant="bold"]').length,2);
 assert.equal(body.textContent,'i+j');assert.throws(()=>renderMath(['mbold',['mi','i'],['mi','j']]));
 assert.ok(!renderMath(['mbold',['mi','<script>']]).includes('<script>'));
});
