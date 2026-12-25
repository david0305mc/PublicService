import { addDays, initialState, INTERVALS, loadState } from './learning.js';
import { unionRanges } from './focus.js';

export function readSnapshot(raw) {
  const s = loadState({getItem:()=>JSON.stringify(raw)});
  if (!raw || raw.version !== 1 || !raw.settings || !raw.progress ||
      !Array.isArray(raw.attempts) || s.attempts.length !== raw.attempts.length ||
      Object.keys(raw.progress).length !== Object.keys(s.progress).length) throw Error('format');
  return s;
}

// Older backups had no event IDs. Match repeated legacy events by their
// occurrence within each copy, not by array position across devices.
function indexAttempts(rows, index) {
  const seen = new Map();
  for (const a of rows) {
    const sig = JSON.stringify([a.day,a.questionId,a.answer,a.confidence,a.correct,!!a.mock]);
    const count = (seen.get(sig)||0)+1;
    seen.set(sig,count);
    const id = a.id || 'old:'+sig+':'+count;
    if (!index.has(id)) index.set(id,a);
  }
}
function mergeHistory(local,remote) {
  const events = new Map();
  indexAttempts(remote.attempts,events);
  indexAttempts(local.attempts,events);
  const attempts = [...events.values()].sort((a,b)=>a.day.localeCompare(b.day) || (a.at||0)-(b.at||0));
  const progress = {...remote.progress,...local.progress};
  const rebuilt = new Map();
  for (const a of attempts) {
    const prev = rebuilt.get(a.questionId);
    const stage = prev && a.correct && a.confidence==='sure' ? Math.min(prev.stage+1,INTERVALS.length-1) : 0;
    const due = addDays(a.day,INTERVALS[stage]);
    rebuilt.set(a.questionId,{stage,due,correct:a.correct,confidence:a.confidence,count:(prev?.count||0)+1,lastStudied:a.day});
  }
  return {attempts,progress:{...progress,...Object.fromEntries(rebuilt)}};
}

export function mergeProgress(local,remote) {
  const settings = initialState().settings;
  const edits = {};
  function winner(key,fallback) {
    const a=local.edits[key]||0, b=remote.edits[key]||0;
    if (!a && !b) return fallback;
    edits[key]=Math.max(a,b);
    return a>b ? local : remote;
  }
  for (const field of Object.keys(settings)) {
    const fallback=remote.settings[field]===settings[field] ? local : remote;
    settings[field]=winner('setting:'+field,fallback).settings[field];
  }
  if(local.session||local.mock&&!local.mock.finished)for(const key of ['programId','trackId','targetScore','targetDate','year'])settings[key]=local.settings[key];
  const keys=new Set([...local.bookmarks,...remote.bookmarks,...[...Object.keys(local.edits),...Object.keys(remote.edits)]
    .filter(k=>k.startsWith('star:')).map(k=>k.slice(5))]);
  const bookmarks=[...keys].sort().filter(id=>winner('star:'+id,local.bookmarks.includes(id)?local:remote).bookmarks.includes(id));
  const latest = m=>m?.finished ? m.finishedAt || Date.parse(m.finished) : 0;
  const recent=remote.handoffAt>local.handoffAt?remote:local;
  const mock=latest(remote.mock)>latest(local.mock) ? remote.mock : local.mock;
  const studySpaces={...remote.studySpaces,...local.studySpaces};
  for(const [id,space]of Object.entries(remote.studySpaces||{}))if(space.updatedAt>(studySpaces[id]?.updatedAt||0))studySpaces[id]=space;
  return {...initialState(), settings, studySpaces, edits, ...mergeHistory(local,remote), bookmarks,
    focus:unionRanges(local.focus,remote.focus), session:local.session,
    handoff:recent.handoff, handoffAt:recent.handoffAt,
    mock:local.mock && !local.mock.finished ? local.mock : mock};
}

export function shareable(s) {
  return {...s, session:null, mock:s.mock?.finished ? s.mock : null};
}

export async function push(snapshot,state,send=fetch) {
  const res=await send('/api/progress',{signal:AbortSignal.timeout(20000),method:'PUT',headers:{'Content-Type':'application/json'},
    body:JSON.stringify({revision:snapshot.revision,account:snapshot.account,state})});
  if(!res.ok) throw Error(String(res.status));
  return res.json();
}

export async function pull(send=fetch) {
  const res=await send('/api/progress',{cache:'no-store',signal:AbortSignal.timeout(20000)});
  if (!res.ok) throw Error(String(res.status));
  const data=await res.json();
  if (!data.account || !Number.isSafeInteger(data.revision)) throw Error('format');
  if (data.revision) data.state=readSnapshot(data.state);
  return data;
}

// Read the live local state after each network await. A stale revision retries
// against the new snapshot instead of overwriting it with the old payload.
export async function reconcile(account, getLocal, send=fetch) {
  for (let i=0;i<3;i++) {
    const remote=await pull(send);
    if (account!==remote.account) throw Error('account');
    const combined=remote.revision ? mergeProgress(getLocal(),remote.state) : getLocal();
    const outgoing=shareable(combined);
    if (JSON.stringify(outgoing)===JSON.stringify(remote.state)) return combined;
    try {
      await push(remote,outgoing,send);
      return mergeProgress(getLocal(),outgoing);
    } catch (err) {
      if(err.message!=='409') throw err;
    }
  }
  throw Error('409');
}
