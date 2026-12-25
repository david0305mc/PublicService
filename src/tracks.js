import {examRules} from './curriculum.js';
export {exams,otherSubjects,otherTracks} from './curriculum.js';
export function availableFor(track,q,includeOther=false,commonUnits=new Set()) {
  if(!track.subjectIds.includes(q.subjectId)) return false;
  const native=track.source?[track.source]:examRules.nativeQuestionSources;
  if(native.includes(q.examType))return true;
  if(q.kind==='sample')return !track.source;
  if(!includeOther)return false;
  if(q.examType?.endsWith('7')&&!track.source?.endsWith('7'))return commonUnits.has(q.subjectId+':'+q.unit);
  return true;
}
