import test from 'node:test';
import assert from 'node:assert/strict';
import { QUESTIONS } from '../src/data.js';
import { initialState, loadState, dueQuestions } from '../src/learning.js';
import { makeMock, grade, trends, planFor } from '../src/training.js';
import { vocabulary } from '../src/reference.js';

const date='2026-12-24';
test('twelve complete exams support resume, skipped questions and idempotent grading',()=>{
  const ids=new Set(QUESTIONS.filter(q=>q.examId && q.examType!=='national7').map(q=>q.examId));
  assert.equal(ids.size,12);
  for(const id of ids){
    const mock=makeMock(QUESTIONS,id,90,0);
    assert.equal(mock.deadline,5400000);
    assert.equal(new Set(mock.ids).size,80);
    mock.ids.forEach((key,i)=>{ if(i!==1)mock.answers[i]=QUESTIONS.find(q=>q.id===key).answer; });
    const loaded=loadState({getItem:()=>JSON.stringify({...initialState(),mock})});
    const result=grade(loaded,QUESTIONS,date);
    assert.equal(result.mock.scores.korean,95);
    assert.equal(result.mock.scores.admin,100);
    assert.deepEqual(result.mock.missed,[mock.ids[1]]);
    const count=id==='local-9-2021'?79:80;
    assert.equal(result.attempts.length,count);
    assert.equal(result.mock.voided.length,80-count);
    assert.equal(result.attempts[1].correct,false);
    assert.equal(grade(result,QUESTIONS,date),result);
    assert.equal(dueQuestions(result,QUESTIONS,'2026-12-25').length,count);
  }
});

test('date pace and seven-day rolling periods',()=>{
  const state=initialState();
  state.settings.targetDate='2027-01-03';
  assert.deepEqual(planFor(state,QUESTIONS,date),{days:10,remaining:1168,pace:117});
  const recorded=['2026-12-17','2026-12-18',date].map(day=>({day,correct:true,questionId:QUESTIONS[0].id}));
  assert.deepEqual(trends(recorded,QUESTIONS,true,date).slice(-2).map(r=>r.count),[1,2]);
  assert.equal(trends(recorded,QUESTIONS,false,date).at(-1).count,1);
});

test('vocabulary is tied to actual options and includes glosses',()=>{
  const entries=QUESTIONS.filter(q=>vocabulary(q).length);
  assert.equal(entries.length,36);
  for(const q of entries){
    const words=vocabulary(q);
    assert.equal(words.length,4);
    for(const v of words) assert.ok(v.meaning && q.text.includes(v.word),v.word);
  }
});

test('both 9급 tracks provide five complete subjects with per-subject grading',()=>{
  for(const exam of ['national','local'])for(const year of [2025,2026])for(const major of ['education','admin']){
    const order=['korean','english','history','law',major];
    const mock=makeMock(QUESTIONS,exam+'-9-'+year,110,0,order);
    assert.equal(mock.deadline,6600000);
    assert.equal(mock.ids.length,100);
    mock.answers=mock.ids.map(id=>QUESTIONS.find(q=>q.id===id).answer);
    const result=grade({...initialState(),mock},QUESTIONS,date);
    assert.deepEqual(result.mock.scores,Object.fromEntries(order.map(k=>[k,100])));
    assert.equal(result.attempts.length,100);
    assert.equal(loadState({getItem:()=>JSON.stringify(result)}).mock.finished,date);
  }
});
