import test from 'node:test';
import assert from 'node:assert/strict';
import { QUESTIONS } from '../src/data.js';
import { initialState, loadState, dueQuestions } from '../src/learning.js';
import { makeMock, grade, trends, planFor } from '../src/training.js';
import { gradePractice, resolveQuestion } from '../src/study.js';
import { verifiedReviews } from '../src/law-atlas.js';
import { accepts, officialKey, scoringKey, reviewStatus } from '../src/answer-key.js';
import { vocabulary } from '../src/reference.js';

const date='2026-12-24';
test('thirty complete exams support resume, skipped questions and idempotent grading',()=>{
  const ids=new Set(QUESTIONS.filter(q=>q.examId && q.examType!=='national7' && q.programId!=='hann').map(q=>q.examId));
  assert.equal(ids.size,30);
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
  assert.deepEqual(planFor(state,QUESTIONS,date),{days:10,remaining:3777,pace:378});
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
  const exams=new Set(QUESTIONS.filter(q=>q.kind==='official'&&q.subjectId==='history').map(q=>q.examId));
  const bank=new Map(QUESTIONS.map(q=>[q.id,q]));
  const counts={admin:0,education:0};
  for(const id of exams)for(const major of ['education','admin']){
    if(!QUESTIONS.some(q=>q.examId===id&&q.subjectId===major))continue;
    counts[major]++;
    const order=['korean','english','history','law',major];
    const mock=makeMock(QUESTIONS,id,110,0,order);
    assert.equal(mock.deadline,6600000);
    assert.equal(mock.ids.length,100);
    mock.answers=mock.ids.map(id=>officialKey(bank.get(id)).at(-1)??null);
    const result=grade({...initialState(),mock},QUESTIONS,date);
    assert.deepEqual(result.mock.scores,Object.fromEntries(order.map(k=>[k,100])));
    assert.equal(result.mock.missed.length,0);
    assert.equal(result.attempts.length,['local-9-2017','local-9-2021'].includes(id)?99:100);
    assert.equal(loadState({getItem:()=>JSON.stringify(result)}).mock.finished,date);
  }
  assert.deepEqual(counts,{admin:30,education:22});
});

test('each official alternative earns credit in both practice modes',()=>{
  const items=QUESTIONS.filter(q=>q.acceptedAnswers);
  assert.equal(items.length,3);
  const bank=new Map(items.map(q=>[q.id,q]));
  for(const q of items) {
    assert.equal(officialKey(q).length,2);
    for(let answer=0;answer<4;answer++){
      const correct=q.acceptedAnswers.includes(answer);
      assert.equal(accepts(q,answer),correct);
      const state={...initialState(),session:{ids:[q.id],current:true}};
      const out=gradePractice(state,bank,[{answer,confidence:'sure'}],date);
      assert.equal(out.attempts[0].correct,correct);
      assert.equal(out.progress[q.id].correct,correct);
    }
  }
});
test('current grading leaves the historical key intact',()=>{
  const q=QUESTIONS.find(q=>q.id==='official-2022-local-admin-13');
  const item={...q,review:verifiedReviews[q.id]};
  assert.equal(reviewStatus(item),'new');
  const current=resolveQuestion(item,true);
  assert.deepEqual(officialKey(current),[3]);
  assert.deepEqual(scoringKey(current),[0]);
  assert.equal(accepts(current,0),true);
  assert.equal(accepts(current,3),false);
  assert.equal(accepts(item,3),true);
  const skipped=QUESTIONS.find(q=>verifiedReviews[q.id]?.answer===null);
  const excluded=resolveQuestion({...skipped,review:verifiedReviews[skipped.id]},true);
  assert.deepEqual(scoringKey(excluded),[]);
  assert.deepEqual(officialKey(excluded),[skipped.answer]);
});
