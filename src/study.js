import {applyAnswer,dayKey} from './learning.js';

export function resolveQuestion(item, current=false) {
  if(current && item.review && !item.voided) return {...item,originalAnswer:item.answer,answer:item.review.answer};
  return item;
}

export function gradePractice(state,bank,entries,day=dayKey()) {
  let next=state;
  const results=[];
  entries.forEach(({answer,confidence},i)=>{
    const q=resolveQuestion(bank.get(state.session.ids[i]),state.session.current);
    if(q.answer===null){
      results.push({questionId:q.id,excluded:true,answer,confidence,day});
      return;
    }
    next=applyAnswer(next,q,answer,confidence,day);
    const attempt=next.attempts.at(-1);
    if(q.review && state.session.current)attempt.checked=q.review.checked;
    results.push(attempt);
  });
  return {...next,session:{...state.session,index:0,results,graded:true}};
}
export function overview(state,pool){
  const ids=new Set(pool.filter(q=>!q.voided).map(q=>q.id));
  const first=new Map(),counts=new Map();
  for (const a of state.attempts) if(ids.has(a.questionId)){
    if(!first.has(a.questionId))first.set(a.questionId,a.correct);
    counts.set(a.questionId,(counts.get(a.questionId)||0)+1);
  }
  const total=first.size;
  const rounds=total&&total===ids.size?Math.min(...counts.values()):0;
  const nextRound=[...counts.values()].filter(n=>n>rounds).length;
  return {total,rounds,nextRound,first:total?Math.round(100*[...first.values()].filter(Boolean).length/total):null,
    missed:pool.filter(q=>first.get(q.id)===false)};
}

export function sample(pool,n=10) {
  const copy=[...pool];
  for(let i=copy.length-1;i>0;i--){
    const j=Math.floor(Math.random()*(i+1));
    [copy[i],copy[j]]=[copy[j],copy[i]];
  }
  return copy.slice(0,n);
}
export function countBySubject(mock,pool) {
  const subjects=new Map(pool.map(q=>[q.id,q.subjectId]));
  const times={};
  mock.ids.forEach((id,i)=>{
    const s=subjects.get(id);
    times[s]=(times[s]||0)+(mock.times?.[i]||0);
  });
  return times;
}
export function logMockTime(m,now=Date.now()){
  if(!m||m.finished||m.paused)return;
  m.times??=Array(m.ids.length).fill(0);
  m.times[m.index]+=Math.max(0,Math.min(now,m.deadline)-(m.since||now));
  m.since=now;
}
