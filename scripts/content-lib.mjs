import{createHash}from'node:crypto';
export const digest=value=>createHash('sha256').update(typeof value==='string'?value:JSON.stringify(value)).digest('hex');
export const patchFields=new Set(['unitId','prompt','options','answer','explanation','choiceNotes','review','content','text','media','acceptedAnswers','voided','solution']);
export function applyContentPatches(records,patches){
  const byId=new Map(records.map(q=>[q.id,q]));const seen=new Set();
  for(const p of patches){
    if(!p.id||seen.has(p.id)||!byId.has(p.id)||typeof p.reason!=='string'||!p.reason.trim()||!/^[a-f0-9]{64}$/.test(p.expectedSourceHash||''))throw Error('패치 ID·사유·원본 해시를 확인하세요.');
    const row=byId.get(p.id);if(digest(row)!==p.expectedSourceHash)throw Error('오래된 패치 원본: '+p.id);
    if(!p.changes||!Object.keys(p.changes).length||Object.keys(p.changes).some(k=>!patchFields.has(k)))throw Error('패치 필드를 확인하세요: '+p.id);
    Object.assign(row,p.changes);seen.add(p.id);
    if(!Array.isArray(row.options)||![4,5].includes(row.options.length)||!row.options.every(v=>typeof v==='string')||!(row.answer===null||Number.isInteger(row.answer)&&row.answer>=0&&row.answer<row.options.length)||!Array.isArray(row.choiceNotes)||![0,row.options.length].includes(row.choiceNotes.length))throw Error('불완전한 문항 패치: '+p.id);
  }return records;
}
export function gradingDigest(q){return digest([q.prompt,q.text,q.options,q.answer,q.acceptedAnswers,q.voided,q.content,q.media,q.review?.answer,...(q.points===undefined?[]:[q.points])]);}
