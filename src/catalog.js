import { QUESTIONS,repository } from './data-browser.js';
import { notes } from './solutions.js';

export async function api(path,body) {
  const res=await fetch('/api/'+path,{cache:'no-store',signal:AbortSignal.timeout(25000),
    ...(body?{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body)}:{})});
  if(!res.ok) throw Error(({401:'로그인 후 이용해 주세요.',403:'사이트 소유자만 이용할 수 있습니다.',409:'새 버전이나 같은 문항이 있습니다. 새로고침 후 확인하세요.',400:'입력값과 검토 상태를 확인하세요.',413:'등록 용량을 초과했습니다.',429:'잠시 후 다시 제보해 주세요.'})[res.status]||'서버에 연결할 수 없습니다.');
  return res.json();
}

export async function getLibrary() {
  let after='', admin=false;
  const items=[];
  do {
    const page=await api('library?after='+encodeURIComponent(after));
    items.push(...page.rows);
    after=page.after;
    admin=page.admin;
  } while(after);
  return {items,admin};
}

export function loadLibrary(items,bank,collection=QUESTIONS) {
  for(const item of items) {
    if(!item || typeof item.id!=='string'|| !Array.isArray(item.choiceNotes)) continue;
    const existing=bank.get(item.id);
    if(existing && (existing.revision||0)>=item.revision) continue;
    // An older server revision may contain stale scan links and incomplete
    // extracted text. Only merge editable fields into bundled exam content.
    if(existing) {
      const {revision,unit,explanation,choiceNotes,review}=item;
      // A later editorial explanation supersedes the bundled detailed draft.
      if(existing.solution && (existing.explanation!==explanation || JSON.stringify(existing.choiceNotes)!==JSON.stringify(choiceNotes))) delete existing.solution;
      Object.assign(existing,{revision,unit,explanation,choiceNotes,review});
      if(collection===QUESTIONS)repository.overlay(item);
    }
    else { collection.push(item); bank.set(item.id,item); }
    notes[item.id]=item.choiceNotes;
  }
}
