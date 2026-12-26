import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { QUESTIONS, SAMPLE_QUESTIONS } from '../src/data.js';
import { OFFICIAL_QUESTIONS } from '../src/official-questions.js';
import { defaultFilters, filterQuestions } from '../src/library.js';
import { initialState, dailyPlan, applyAnswer, dueQuestions, unitStats } from '../src/learning.js';

const key = JSON.parse(readFileSync(new URL('../data/official-answer-keys.json', import.meta.url)));
const sources = JSON.parse(readFileSync(new URL('../data/official-sources.json', import.meta.url)));
const today = '2026-12-24';

test('both complete official papers match the independently extracted final answer rows', () => {
  assert.equal(OFFICIAL_QUESTIONS.length,40);
  for (const subjectId of ['law','admin']) {
    const paper = OFFICIAL_QUESTIONS.filter(q => q.subjectId === subjectId);
    assert.deepEqual(paper.map(q => q.number),Array.from({length:20},(_,i) => i+1));
    assert.deepEqual(paper.map(q => q.answer+1),key.answers[subjectId]);
    for (const q of paper) {
      assert.equal(q.kind,'official');
      assert.equal(q.year,2025);
      assert.equal(q.booklet,key.booklet);
      assert.equal(q.answerPublished,key.answerPublished);
      assert.ok(q.sourceUrl.startsWith('https://gongmuwon.gosi.kr/'));
      assert.ok(q.page >= 1 && q.page <= (subjectId === 'law' ? 4 : 2));
      assert.ok(q.prompt.length > 10 && q.options.every(o => o.length > 0));
    }
  }
});

test('bundled original PDFs retain the verified source bytes', () => {
  assert.equal(sources.files.length,3);
  for (const file of sources.files) {
    const bytes=readFileSync(new URL(`../${file.path}`,import.meta.url));
    assert.equal(bytes.subarray(0,5).toString(),'%PDF-');
    assert.equal(bytes.length,file.bytes);
    assert.equal(createHash('sha256').update(bytes).digest('hex'),file.sha256);
  }
});

test('source, year, exam, subject, unit and response filters compose', () => {
  let state=initialState();
  const q=OFFICIAL_QUESTIONS[0];
  state=applyAnswer(state,q,0,'unsure',today);
  state.bookmarks=[q.id];
  assert.equal(filterQuestions(QUESTIONS,defaultFilters(),state).length,4130);
  assert.equal(filterQuestions(QUESTIONS,defaultFilters({subject:'law',year:'2025',examType:'national'}),state).length,20);
  assert.equal(filterQuestions(QUESTIONS,defaultFilters({subject:'law',unit:q.unit,status:'wrong'}),state)[0].id,q.id);
  assert.equal(filterQuestions(QUESTIONS,defaultFilters({status:'bookmarked'}),state)[0].id,q.id);
  assert.equal(filterQuestions(QUESTIONS,defaultFilters({year:'2024'}),state).length,360);
  assert.equal(filterQuestions(QUESTIONS,defaultFilters({subject:'korean'}),state).length,600);
  assert.equal(filterQuestions(QUESTIONS,defaultFilters({source:'sample'}),state).length,SAMPLE_QUESTIONS.length);
  assert.ok(filterQuestions(QUESTIONS,defaultFilters({search:q.options[0].slice(0,15)}),state).some(row => row.id===q.id));
});

test('today plan prioritizes real questions while retaining due sample reviews', () => {
  let state=initialState();
  const plan=dailyPlan(state,QUESTIONS,today);
  assert.equal(plan.length,10);
  assert.ok(plan.every(q => q.kind==='official'));
  assert.equal(new Set(plan.map(q => q.subjectId)).size,10);
  state=applyAnswer(state,SAMPLE_QUESTIONS[0],0,'unknown','2026-12-20');
  assert.equal(dailyPlan(state,QUESTIONS,today)[0].id,SAMPLE_QUESTIONS[0].id);
});

test('official wrong answers flow into scheduled review and weakness analysis', () => {
  const q=OFFICIAL_QUESTIONS[0];
  const state=applyAnswer(initialState(),q,(q.answer+1)%4,'sure',today);
  assert.equal(dueQuestions(state,QUESTIONS,'2026-12-25')[0].id,q.id);
  const unit=unitStats(state,QUESTIONS)[0];
  assert.equal(unit.subjectId,'law');
  assert.equal(unit.wrong,1);
  assert.equal(unit.accuracy,0);
});

test('2025 national final key has 20 answers for each target subject', () => {
  assert.deepEqual(Object.keys(key.answers).sort(), ['admin','english','korean','law']);
  for (const answers of Object.values(key.answers)) {
    assert.equal(answers.length, 20);
    assert.ok(answers.every(n => [1,2,3,4].includes(n)));
  }
});

test('all 174 papers match final keys and include all source files', () => {
  const keys = JSON.parse(readFileSync(new URL('../data/paper-keys.json', import.meta.url)));
  const hashes = JSON.parse(readFileSync(new URL('../data/exam-hashes.json', import.meta.url)));
  const files = new Set();
  const pool = QUESTIONS.filter(q => q.kind === 'official' && !q.content);
  assert.equal(pool.length, 3490);
  assert.equal(Object.keys(keys).length,31);
  assert.equal(Object.values(keys).flatMap(Object.keys).length,174);
  for (const [exam, subjects] of Object.entries(keys)) {
    for (const [id, row] of Object.entries(subjects)) {
      const paper = pool.filter(q => q.subjectId === id && `${q.examType}-${q.edition || q.year}` === exam);
      assert.equal(paper.length, exam.startsWith('national7')?25:20);
      assert.deepEqual(paper.map(q => q.voided ? null : q.acceptedAnswers?.map(i=>i+1) ?? q.answer + 1), row.answers);
      paper.forEach((q, i) => {
        assert.equal(q.number, i + 1);
        assert.equal(q.booklet, row.booklet);
        const office = id==='education' && q.examType==='local' && q.year>=2019 && q.year<=2022;
        assert.equal(q.answerPdf, `/exams/${exam}${office?'-education':''}-answers.pdf#page=${row.page}`);
        assert.equal(q.questionPdf, `/exams/${exam}-${id}.pdf`);
        assert.ok(q.answerSourceUrl && q.sourceUrl && q.explanation && q.page > 0,q.id);
        assert.ok(q.prompt.trim() && q.unit.trim(),q.id);
        assert.ok(q.examDate.startsWith(String(q.year)) && q.answerPublished >= q.examDate,q.id);
        assert.equal(q.image,undefined);
        if (q.text) {
          assert.ok(q.text.length > 15);
          assert.deepEqual(q.text.match(/[①②③④]/g)?.slice(-4),[...'①②③④'],q.id);
          // The original scans are kept for archival checks only.
          files.add(`${exam}-${id}-${i+1}.webp`);
        }
        for (const url of [q.questionPdf, q.answerPdf]) {
          files.add(url.split('#')[0].split('/').pop());
        }
      });
    }
  }
  assert.equal(files.size, 3659);
  for (const file of files) {
    const bytes = readFileSync(new URL(`../public/exams/${file}`, import.meta.url));
    assert.equal(createHash('sha256').update(bytes).digest('hex'), hashes[file]);
  }
});

test('local scan text is searchable and incorrect answers return for review', () => {
  const state = initialState();
  const filters = defaultFilters({examType:'local',year:'2025',subject:'english'});
  const paper = filterQuestions(QUESTIONS, filters, state);
  assert.equal(paper.length,20);
  const q = paper[0];
  assert.ok(filterQuestions(QUESTIONS, {...filters, search:'eradicate'}, state).includes(q));
  const progress = applyAnswer(state, q, (q.answer+1)%4, 'sure', today);
  assert.equal(dueQuestions(progress,QUESTIONS,'2026-12-25')[0].id,q.id);
});
