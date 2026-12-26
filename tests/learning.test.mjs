import{optionCount}from'../src/exam-engine.js';
import test from 'node:test';
import assert from 'node:assert/strict';
import { QUESTIONS, SAMPLE_QUESTIONS, TRACKS, SUBJECTS } from '../src/data.js';
import { initialState, applyAnswer, dueQuestions, dailyPlan, summary, dayKey, addDays, activeSubjects, loadState, unitStats } from '../src/learning.js';

const today = '2027-01-10';
const q = QUESTIONS[0];
test('a correct but uncertain response is scheduled tomorrow and retained as uncertain', () => {
  const state = applyAnswer(initialState(), q, q.answer, 'unsure', today);
  assert.equal(state.progress[q.id].due, '2027-01-11');
  assert.equal(state.progress[q.id].correct, true);
  assert.equal(state.attempts[0].confidence, 'unsure');
  assert.equal(dueQuestions(state, QUESTIONS, today).length, 0);
  assert.equal(dueQuestions(state, QUESTIONS, '2027-01-11')[0].id, q.id);
});
test('sure correct responses advance intervals, errors reset the interval', () => {
  let state = initialState();
  state = applyAnswer(state, q, q.answer, 'sure', today);
  assert.equal(state.progress[q.id].due, '2027-01-11');
  state = applyAnswer(state, q, q.answer, 'sure', '2027-01-11');
  assert.equal(state.progress[q.id].due, '2027-01-14');
  state = applyAnswer(state, q, q.answer, 'sure', '2027-01-14');
  assert.equal(state.progress[q.id].due, '2027-01-21');
  state = applyAnswer(state, q, (q.answer + 1) % 4, 'sure', '2027-01-21');
  assert.equal(state.progress[q.id].stage, 0);
  assert.equal(state.progress[q.id].due, '2027-01-22');
});
test('daily plan prioritizes overdue reviews and balances new subjects', () => {
  const pool = SAMPLE_QUESTIONS;
  let state = initialState();
  state.settings.dailyGoal = 5;
  assert.equal(new Set(dailyPlan(state, pool, today).slice(0,4).map(q => q.subjectId)).size, 4);
  state = applyAnswer(state, pool[6], 0, 'unknown', '2027-01-01');
  assert.equal(dailyPlan(state, pool, today)[0].id, pool[6].id);
  state = applyAnswer(state, pool[6], 0, 'unknown', today);
  assert.equal(dailyPlan(state, pool, today).length, 4);
  assert.ok(!dailyPlan(state, pool, today).some(q => q.id === pool[6].id));
});
test('daily completion counts unique questions, accuracy counts attempts, streak crosses year', () => {
  let state = initialState();
  state = applyAnswer(state, q, q.answer, 'sure', '2026-12-31');
  state = applyAnswer(state, q, 0, 'unknown', '2027-01-01');
  state = applyAnswer(state, q, q.answer, 'sure', '2027-01-01');
  const stats = summary(state, QUESTIONS, '2027-01-01');
  assert.equal(stats.todayCount, 1);
  assert.equal(stats.accuracy, 67);
  assert.equal(stats.streak, 2);
  assert.equal(addDays('2026-12-31',1), '2027-01-01');
});
test('2026 includes history and later years default to the four written subjects', () => {
  const state = initialState();
  for (const year of [2026, 2027, 2028]) {
    state.settings.year = year;
    assert.deepEqual(activeSubjects(state, TRACKS, SUBJECTS).map(s => s.id), ['korean','english','law','admin',...(year===2026?['history']:[])]);
  }
  assert.equal(QUESTIONS.filter(q => q.subjectId === 'history' && q.kind === 'official').length, 600);
  assert.equal(SAMPLE_QUESTIONS.filter(q => q.subjectId === 'history').length, 4);
});
test('corrupt storage resets gracefully, persisted records round-trip', () => {
  assert.deepEqual(loadState({ getItem: () => '{bad' }), initialState());
  const state = applyAnswer(initialState(), q, 0, 'unknown', today);
  assert.deepEqual(loadState({ getItem: () => JSON.stringify(state) }), state);
  assert.equal(loadState({ getItem: () => JSON.stringify({ version:1, settings:{ year:'bad', dailyGoal:-1 }, bookmarks:1, attempts:'bad' }) }).settings.dailyGoal,10);
  assert.deepEqual(loadState({ getItem: () => { throw Error('denied'); } }), initialState());
});
test('weakness analysis preserves correct but uncertain responses', () => {
  let state = applyAnswer(initialState(), q, q.answer, 'unsure', today);
  state = applyAnswer(state, QUESTIONS[8], 0, 'sure', today);
  const units = unitStats(state, QUESTIONS);
  assert.equal(units[0].accuracy,0);
  assert.equal(units[1].uncertain,1);
});
test('question bank has unique ids, complete answers and valid subject references', () => {
  assert.equal(new Set(QUESTIONS.map(q => q.id)).size, QUESTIONS.length);
  for (const q of QUESTIONS) {
    assert.ok(SUBJECTS.some(s => s.id === q.subjectId));
    assert.equal(q.options.length,optionCount(q));
    if (q.voided) {
      assert.ok(q.id==='official-2017-local-history-13'||q.id==='official-2021-local-korean-03'||(q.subjectId==='publiclaw'&&q.year===2025&&q.number===21));
      assert.equal(q.answer,null);
    } else assert.ok(q.options[q.answer]);
    assert.ok(q.explanation.length > 10);
    assert.ok(['sample','official'].includes(q.kind));
  }
});
test('invalid answers do not mutate records', () => {
  const state = initialState();
  assert.throws(() => applyAnswer(state, q, null, 'sure', today));
  assert.equal(state.attempts.length,0);
});
test('daily goal ignores attempts outside the currently selected curriculum', () => {
  let state = initialState();
  const history = { ...q, id: 'hi-01', subjectId: 'history', answer: 1 };
  state = applyAnswer(state, history, history.answer, 'sure', today);
  const active = new Set(activeSubjects(state, TRACKS, SUBJECTS).map(subject => subject.id));
  const pool = QUESTIONS.filter(question => active.has(question.subjectId));
  assert.equal(dailyPlan(state, pool, today).length, 10);
  assert.equal(summary(state, pool, today).todayCount, 0);
});
test('local calendar keys do not shift to UTC dates', () => {
  assert.equal(dayKey(new Date(2027,0,10,0,30)),today);
  assert.equal(addDays('2028-02-28',1),'2028-02-29');
});
