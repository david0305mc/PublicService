import{examRules,TRACKS}from'./curriculum.js';
export const programs=()=>examRules.programs||[{id:'civil-service',name:'공무원 시험'}];
export const programOfTrack=track=>track?.programId||'civil-service';
export const programOfQuestion=q=>q?.programId||'civil-service';
export const profileOf=q=>examRules.profiles?.[q?.profileId||'civil-choice'];
export const optionCount=q=>profileOf(q)?.optionCount||4;
export const questionPoints=q=>profileOf(q)?.scoreMode==='points'?q.points:(profileOf(q)?.maxPoints||100)/(profileOf(q)?.questionsPerSubject||20);
export function validQuestion(q){
 const count=optionCount(q);return Array.isArray(q.options)&&q.options.length===count&&q.options.every(o=>typeof o==='string'&&o.trim())&&(q.voided||Number.isInteger(q.answer)&&q.answer>=0&&q.answer<count)&&(!q.choiceNotes||[0,count].includes(q.choiceNotes.length))&&(profileOf(q)?.scoreMode!=='points'||Number.isInteger(q.points)&&q.points>=1&&q.points<=3);
}
export function paperSpec(pool,examId,order){
 const rows=pool.filter(q=>q.examId===examId&&order.includes(q.subjectId));const first=rows[0],profile=profileOf(first);
 if(!first||!profile||!profile.subjectCounts.includes(order.length)||new Set(order).size!==order.length)throw Error('시험 구성을 확인해 주세요.');
 if(rows.some(q=>(q.profileId||'civil-choice')!==(first.profileId||'civil-choice')))throw Error('서로 다른 시험 형식이 섞여 있습니다.');
 const ids=order.flatMap(subject=>{
  const number=q=>profile.subjectNumbering==='continuous'?q.subjectNumber:q.number;
  const paper=rows.filter(q=>q.subjectId===subject).sort((a,b)=>number(a)-number(b));
  if(paper.length!==profile.questionsPerSubject||paper.some((q,i)=>number(q)!==i+1))throw Error('시험 구성을 확인해 주세요.');
  if(profile.scoreMode==='points'&&paper.reduce((n,q)=>n+q.points,0)!==profile.maxPoints)throw Error('문항 배점 합계를 확인해 주세요.');
  return paper.map(q=>q.id);
 });
 return {ids,profileId:first.profileId||'civil-choice',programId:programOfQuestion(first),profile};
}
export function credentialFor(profileId,score){return examRules.profiles?.[profileId]?.awards?.find(r=>score>=r.minimum)?.label||null;}
export function assessScores(profileId,scores){
 const rule=examRules.profiles?.[profileId]?.passRule;if(!rule)return null;
 const values=Object.values(scores);if(!examRules.profiles[profileId].subjectCounts.includes(values.length)||values.some(v=>!Number.isFinite(v)||v<0||v>100))throw Error('과목별 점수를 확인해 주세요.');
 const average=values.reduce((a,b)=>a+b,0)/values.length,failedSubjects=Object.keys(scores).filter(id=>scores[id]<rule.minimumEachSubject);
 return {average,failedSubjects,passed:failedSubjects.length===0&&average>=rule.minimumAverage};
}
export function trackForProgram(programId,preferred){return TRACKS.find(t=>t.id===preferred&&programOfTrack(t)===programId&&t.available)||TRACKS.find(t=>programOfTrack(t)===programId&&t.available);}
export function switchStudyProgram(state,programId,now=Date.now()){
 const old=state.settings.programId||programOfTrack(TRACKS.find(t=>t.id===state.settings.trackId));if(old===programId)return state;
 const spaces={...(state.studySpaces||{}),[old]:{session:state.session,mock:state.mock,updatedAt:now}};
 const next=spaces[programId];return {...state,studySpaces:spaces,session:next?.session||null,mock:next?.mock||null,handoff:null,handoffAt:now,settings:{...state.settings,programId}};
}
