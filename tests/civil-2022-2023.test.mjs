import test from'node:test';import assert from'node:assert/strict';import{readFileSync}from'node:fs';import{createHash}from'node:crypto';import{JSDOM}from'jsdom';
import{civilBank}from'../src/civil-bank.js';import{transcript}from'../src/transcript.js';import{QUESTIONS}from'../src/data.js';import{makeMock,grade}from'../src/training.js';import{initialState}from'../src/learning.js';
const papers=JSON.parse(readFileSync(new URL('../data/civil-papers.json',import.meta.url))).papers.filter(p=>p.year===2022||(p.year===2023&&p.examType==='national'));
const get=(exam,year,subject,n)=>civilBank.find(q=>q.examType===exam&&q.year===year&&q.subjectId===subject&&q.number===n);
test('six restored papers preserve 120 final keys, all equations, original figures and review limits',()=>{
 assert.equal(papers.length,6);let equations=0,images=0;
 for(const p of papers){
  const rows=civilBank.filter(q=>q.year===p.year&&q.examType===p.examType&&q.subjectId===p.subjectId);assert.equal(rows.length,20);assert.deepEqual(rows.map(q=>q.answer+1),p.answers);
  assert.equal(createHash('sha256').update(readFileSync(new URL('../'+p.answerFile,import.meta.url))).digest('hex'),p.answerSha256);
  const review=JSON.parse(readFileSync(new URL('../'+p.reviewFile,import.meta.url)));assert.equal(review.publishReady,true);assert.equal(review.pendingQuestions.length,0);
  for(const q of rows){const dom=JSDOM.fragment(transcript(q));assert.equal(dom.querySelectorAll('.paper-choices>li').length,4);equations+=dom.querySelectorAll('math').length;images+=dom.querySelectorAll('img').length;
   assert.equal(q.choiceNotes.length,4);assert.ok(q.solution.steps.length>=2);assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);assert.equal(q.verification.fullPageVisualSelfChecked,false);
   assert.ok(!/원본 객체|sourceObject|\uFFFD|^문\s*\d+\./.test(q.prompt));
  }
 }
 assert.equal(equations,268);assert.equal(images,86);
 const graphical=get('national',2023,'mechanics',15);assert.equal(JSDOM.fragment(transcript(graphical)).querySelectorAll('.paper-choices img').length,4);
 const assets=JSON.parse(readFileSync(new URL('../data/assets.json',import.meta.url))).images;const exclusions=assets.filter(a=>a.excludedSourceRegions);assert.equal(exclusions.length,2);assert.ok(exclusions.every(a=>a.exclusionReview&&a.sourceFile.includes(graphical.original.sha256)));
 assert.equal(JSDOM.fragment(transcript(get('national',2023,'mechanics',5))).querySelectorAll('mstyle[mathvariant="bold"]').length,17);
});
test('restored numeric answers agree with independent equilibrium and compatibility calculations',()=>{
 const cases=[['local',2022,'civil',6,.9*100],['local',2022,'civil',7,2*15],['local',2022,'civil',8,Math.min(12000/4,600+16*100,2000)],['local',2022,'civil',13,80*6/4+30*6**2/8],['local',2022,'civil',14,.003*(540-180)/180],['local',2022,'civil',16,250*3*3],['local',2022,'civil',18,50*20/(1+6*.5/5)],['local',2022,'civil',20,8*2000*.2/10**2],['national',2022,'mechanics',13,6-(3*6-4*4)/2],['local',2022,'mechanics',18,4]];
 for(const [exam,year,sid,n,expected]of cases){const q=get(exam,year,sid,n);assert.ok(q,`${exam} ${year} ${sid} ${n}`);const value=Number.parseFloat(q.options[q.answer].replaceAll(',',''));assert.ok(Math.abs(value-expected)<1e-10,q.id);}
});
test('three restored civil mock papers share the existing common subjects and grade all 100 questions',()=>{
 const bank=new Map(QUESTIONS.map(q=>[q.id,q]));
 for(const exam of['national-9-2023','national-9-2022','local-9-2022']){const mock=makeMock(QUESTIONS,exam,100,1000,['korean','english','history','mechanics','civil']);assert.equal(mock.ids.length,100);assert.equal(new Set(mock.ids).size,100);mock.answers=mock.ids.map(id=>bank.get(id).answer);assert.ok(mock.ids.filter(id=>!/-mechanics-|-civil-/.test(id)).every(id=>!id.includes('expansion')));const result=grade({...initialState(),mock},QUESTIONS,'2026-12-26');assert.ok(Object.values(result.mock.scores).every(n=>n===100));}
});
