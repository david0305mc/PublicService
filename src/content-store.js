import{optionCount}from'./exam-engine.js';
// Validate whole immutable chunks before mutating any live question object.
export function createContentStore(manifest,questions,notes,{read=defaultRead}={}){
  const bank=new Map(questions.map(q=>[q.id,q])),chunks=new Map(manifest.chunks.map(c=>[c.key,c]));
  const loaded=new Set(),pending=new Map(),overlays=new Map();
  function install(rows,key){
    const expected=questions.filter(q=>q.chunk===key);const ids=new Set(rows.map(q=>q.id));
    if(rows.length!==expected.length||ids.size!==rows.length||expected.some(q=>!ids.has(q.id)))throw Error('학습 자료의 문항 구성이 일치하지 않습니다. 새로고침해 주세요.');
    for(const row of rows){const meta=bank.get(row.id);if(row.subjectId!==meta.subjectId||row.contentRevision!==meta.contentRevision||row.gradingRevision!==meta.gradingRevision||!Array.isArray(row.options)||row.options.length!==optionCount(meta))throw Error('학습 자료의 버전 또는 과목이 일치하지 않습니다.');}
    for(const row of rows){
      const q=bank.get(row.id),overlay=overlays.get(row.id);Object.assign(q,row);
      if(overlay){if(q.solution&&(q.explanation!==overlay.explanation||JSON.stringify(q.choiceNotes)!==JSON.stringify(overlay.choiceNotes)))delete q.solution;Object.assign(q,overlay);}
      notes[q.id]=q.choiceNotes||[];
    }loaded.add(key);
  }
  async function chunk(key){
    if(loaded.has(key))return;if(pending.has(key))return pending.get(key);
    const descriptor=chunks.get(key);if(!descriptor)throw Error('등록되지 않은 학습 자료입니다.');
    const promise=(async()=>{
      const text=await read(descriptor.path);const bytes=new TextEncoder().encode(text);
      const hash=[...new Uint8Array(await crypto.subtle.digest('SHA-256',bytes))].map(x=>x.toString(16).padStart(2,'0')).join('');
      if(hash!==descriptor.sha256||bytes.length!==descriptor.bytes)throw Error('학습 자료 무결성 확인에 실패했습니다. 온라인에서 새로고침해 주세요.');
      install(JSON.parse(text),key);
    })().finally(()=>pending.delete(key));pending.set(key,promise);return promise;
  }
  return {
    version:manifest.version,bank,
    missing(ids){return [...new Set(ids.map(id=>bank.get(id)?.chunk).filter(k=>k&&!loaded.has(k)))];},
    async ensure(ids){await Promise.all(this.missing(ids).map(chunk));},
    async all(){await this.ensure(questions.map(q=>q.id));},
    overlay(record){overlays.set(record.id,{revision:record.revision,unit:record.unit,explanation:record.explanation,choiceNotes:record.choiceNotes,review:record.review});},
    // Explicit fixture/import injection uses the same atomic membership checks.
    prime(rows){for(const key of chunks.keys())install(rows.filter(q=>bank.get(q.id)?.chunk===key),key);},
    loadedKeys(){return [...loaded];}
  };
}
async function defaultRead(path){
  const response=await fetch(path,{cache:'default',signal:AbortSignal.timeout(25000)});
  if(!response.ok)throw Error('자료를 불러오지 못했습니다. 온라인 연결 또는 오프라인 저장 상태를 확인해 주세요.');
  return response.text();
}
export function pinContent(session,bank,version){
  const first=bank.get(session.ids[0]);return {...session,profileId:first?.profileId||'civil-choice',programId:first?.programId||'civil-service',contentVersion:version,gradingRevisions:Object.fromEntries(session.ids.map(id=>[id,bank.get(id)?.gradingRevision||1]))};
}
export function incompatibleContent(session,bank){
  return (session?.ids||[]).filter(id=>(bank.get(id)?.gradingRevision||1)!==(session.gradingRevisions?.[id]||1));
}
