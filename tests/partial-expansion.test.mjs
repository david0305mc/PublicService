import test from'node:test';import assert from'node:assert/strict';import{readFile}from'node:fs/promises';
import{QUESTIONS}from'../src/data.js';import{transcript}from'../src/transcript.js';import{JSDOM}from'jsdom';
test('partial papers publish only explicitly reviewed original numbers and retain honest coverage',async()=>{
 const papers=JSON.parse(await readFile(new URL('../data/expansion/papers.json',import.meta.url),'utf8')).papers.filter(p=>p.publishedQuestionNumbers);
 assert.ok(papers.length>=2);
 for(const p of papers){
  const review=JSON.parse(await readFile(new URL('../'+p.reviewFile,import.meta.url),'utf8'));
  const rows=QUESTIONS.filter(q=>q.subjectId===p.subjectId&&q.year===p.year&&q.examType===p.examType);
  assert.equal(review.publishReady,false);assert.deepEqual(rows.map(q=>q.number),p.publishedQuestionNumbers);
  assert.ok(rows.length<20);assert.ok(rows.every(q=>q.verification.paperReviewStatus==='partial-review-pending'&&q.verification.companionPdfVisualSelfChecked&&!q.verification.expertReviewed&&!q.verification.currentStandardReviewed));
  for(const q of rows){assert.equal(q.answer+1,p.answers[q.number-1]);assert.equal(q.choiceNotes.length,4);assert.equal(review.questions.find(r=>r.number===q.number).publishReady,true);assert.equal(JSDOM.fragment(transcript(q)).querySelectorAll('.paper-choices>li').length,4);assert.ok(!/[\uE000-\uF8FF\u{F0000}-\u{FFFFD}\uFFFD]/u.test(q.text));}
  for(const pending of review.pendingQuestions)assert.ok(!rows.some(q=>q.number===(pending.number||pending)));
 }
 const crop=QUESTIONS.find(q=>q.subjectId==='crop'&&q.year===2024&&q.number===5);const underlines=[...JSDOM.fragment(transcript(crop)).querySelectorAll('u')].map(n=>n.textContent).join('').replace(/\s/g,'');assert.match(underlines,/경종적방제법/);assert.match(underlines,/생물학적방제법/);
 const table=QUESTIONS.find(q=>q.subjectId==='crop'&&q.year===2024&&q.number===10);assert.match(table.explanation,/360/);assert.match(table.explanation,/4\.2/);const grid=JSDOM.fragment(transcript(table));assert.equal(grid.querySelectorAll('table tr').length,2);assert.deepEqual([...grid.querySelectorAll('table tr')].map(row=>[...row.children].map(cell=>cell.textContent)),[['파종 후 일수(일)','1','2','3','4','5','6','7','합계'],['조사 당일 발아종자수(개)','0','3','15','40','15','10','2','85']]);assert.ok(grid.querySelector('th[scope="row"]'));
 const library=QUESTIONS.find(q=>q.subjectId==='libraryorganization'&&q.year===2023&&q.number===8);assert.match(library.text,/\|/);
});
