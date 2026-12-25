import { QUESTIONS } from './data.js';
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

export function loadLibrary(items,bank) {
  for(const item of items) {
    if(!item || typeof item.id!=='string'|| !Array.isArray(item.choiceNotes)) continue;
    const existing=bank.get(item.id);
    if(existing && (existing.revision||0)>=item.revision) continue;
    if(existing) Object.assign(existing,item);
    else { QUESTIONS.push(item); bank.set(item.id,item); }
    notes[item.id]=item.choiceNotes;
  }
}
