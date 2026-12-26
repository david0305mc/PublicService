import {TRACKS,examRules} from './curriculum.js';
import{paperSpec,questionPoints,credentialFor,assessScores}from'./exam-engine.js';
import {accepts} from './answer-key.js';
import { addDays, applyAnswer, dayKey } from './learning.js';

export const subjectOrder = [...TRACKS[0].subjectIds];
export function makeMock(pool, examId, minutes, now = Date.now(), order=subjectOrder) {
  const spec=paperSpec(pool,examId,order);const {ids,profile}=spec;
  if(!profile.allowedMinutes.includes(minutes))throw new Error('시험 구성을 확인해 주세요.');
  return { ids,examId,profileId:spec.profileId,programId:spec.programId,index:0,since:now,times:Array(ids.length).fill(0),deadline:now+minutes*60000,answers:Array(ids.length).fill(null) };
}

export function grade(state, pool, today = dayKey()) {
  const mock = state.mock;
  if (!mock || mock.finished) return state;
  let next = state;
  const order=[...new Set(mock.ids.map(id=>pool.find(q=>q.id===id).subjectId))];
  const scores = Object.fromEntries(order.map(id => [id,0]));
  const missed = [];
  const voided = [];
  mock.ids.forEach((id,i) => {
    const q = pool.find(item => item.id === id);
    if(q.voided) {voided.push(id);return;}
    const answer = mock.answers[i];
    if (accepts(q,answer)) scores[q.subjectId] += questionPoints(q);
    else missed.push(id);
    next = applyAnswer(next, q, answer, answer === null ? 'unknown' : 'unsure', today, true);
  });
  const profileId=mock.profileId||pool.find(q=>q.id===mock.ids[0])?.profileId||'civil-choice';
  const profile=examRules.profiles[profileId];
  if(profile.scoreMode==='normalized')for(const sub of order){
    const total=mock.ids.map(id=>pool.find(q=>q.id===id)).filter(q=>q.subjectId===sub&&!q.voided).reduce((n,q)=>n+questionPoints(q),0);
    const scale=10**(profile.scoreDecimals||0);
    if(total>0)scores[sub]=Math.round(scores[sub]*100/total*scale)/scale;
  }
  const totalScore=profile.scoreMode==='points'?Object.values(scores).reduce((a,b)=>a+b,0):null;
  const assessment=assessScores(profileId,scores);
  return {...next,mock:{...mock,voided,scores,missed,profileId,...(assessment?{assessment}:{}),...(totalScore===null?{}:{totalScore,credential:credentialFor(profileId,totalScore)}),finished:today,finishedAt:Date.now()}};
}

export function planFor(state, pool, today = dayKey()) {
  const remaining = pool.filter(q => q.kind === 'official' && !q.voided && !state.progress[q.id]).length;
  const days = state.settings.targetDate ? Math.round((Date.parse(state.settings.targetDate)-Date.parse(today))/86400000) : null;
  return {remaining,days,pace:days > 0 ? Math.ceil(remaining/days) : 0};
}

export function trends(attempts, pool, weekly, today = dayKey(), order=subjectOrder) {
  const span = weekly ? 7 : 1;
  const subjects = new Map(pool.map(q => [q.id,q.subjectId]));
  return Array.from({length:7},(_,index) => {
    const end = addDays(today,(index-6)*span);
    const start = addDays(end,1-span);
    const rows = attempts.filter(a => a.day >= start && a.day <= end && subjects.has(a.questionId));
    const scores = order.map(id => {
      const group = rows.filter(a => subjects.get(a.questionId) === id);
      return group.length ? Math.round(100*group.filter(a=>a.correct).length/group.length) : null;
    });
    return {start,end,count:rows.length,scores};
  });
}
