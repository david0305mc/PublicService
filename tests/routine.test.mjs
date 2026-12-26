import{optionCount}from'../src/exam-engine.js';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { QUESTIONS } from '../src/data.js';
import { initialState, applyAnswer, recommendations, summary, loadState } from '../src/learning.js';
import { unionRanges, duration, timeOnDay } from '../src/focus.js';
import { legalContext, notes } from '../src/solutions.js';
import { mergeProgress, reconcile, shareable, readSnapshot } from '../src/sync.js';

const day='2026-12-24';
const q=QUESTIONS[0];
const answer=(s,item=q,verified=true)=>applyAnswer(s,item,verified?item.answer:(item.answer+1)%4,'sure',day);
test('full explanations cover all options and earlier papers have core explanations',()=>{
  assert.equal(Object.keys(notes).length,QUESTIONS.length);
  for(const item of QUESTIONS.filter(q=>q.programId!=='hann')) {
    const rows=notes[item.id];
    if(item.edition){
      assert.equal(rows.length,0,item.id);
      assert.ok(item.explanation.trim().length>10,item.id);
      continue;
    }
    assert.equal(rows.length,optionCount(item),item.id);
    assert.equal(new Set(rows).size,optionCount(item),item.id);
    for(const reason of rows) assert.ok(typeof reason==='string' && reason.trim().length>2,item.id);
    if (item.subjectId==='law') assert.ok(legalContext(item)?.links.length);
  }
  assert.ok(QUESTIONS.some(item=>legalContext(item)?.updated));
});
test('overlap, duplicates and midnight never double credit focused time',()=>{
  const t=new Date('2026-12-25T00:00:00').getTime();
  const ranges=unionRanges([[t-2000,t+2000],[t+60000,t+63000]],[[t-1000,t+3000],[t-1000,t+3000],['1',3],null,[t,t-1]]);
  assert.deepEqual(ranges,[[t-2000,t+3000],[t+60000,t+63000]]);
  assert.equal(timeOnDay(ranges,day),2000);
  assert.equal(timeOnDay(ranges,'2026-12-25'),6000);
  assert.equal(duration(3600*1000*13+36000),'13:00:36');
  const s={...initialState(),focus:ranges};
  assert.deepEqual(loadState({getItem:()=>JSON.stringify(s)}),s);
});
test('adaptive plan uses exam pace, missed units, confidence, daily goal and excludes completed questions',()=>{
  const bank=QUESTIONS.filter(x=>x.kind==='official');
  const item=bank.find(a=>bank.some(b=>a.id!==b.id&&a.subjectId===b.subjectId&&a.unit===b.unit));
  const sameUnit=v=>item.subjectId===v.subjectId && v.unit===item.unit;
  for (const s of [answer(initialState(),item,false),applyAnswer(initialState(),item,item.answer,'unsure',day)]) {
    const r=recommendations(s,bank,day);
    assert.ok(sameUnit(r.weak[0]));
    assert.ok(!r.plan.includes(item));
    assert.equal(r.plan.length,9);
    assert.equal(new Set(r.plan).size,9);
    assert.equal(new Set(r.plan.map(v=>v.subjectId)).size,9);
    assert.equal(summary(s,bank,day).todayCount,1);
  }
  let s=initialState();
  for (const v of bank.slice(0,20)) s=answer(s,v,false);
  assert.equal(recommendations(s,bank,'2026-12-25').review.length,8);
  s.settings.targetDate='2027-01-01';
  const r=recommendations(s,bank,'2026-12-25');
  assert.equal(r.review.length,5);
  assert.equal(r.plan.length,10);
  assert.deepEqual(r.plan.slice(0,5),r.review);
  assert.equal(recommendations(s,bank,day).plan.length,0);
});
test('merging histories preserves intentional repeats, local session, deletions, latest settings and time',()=>{
  const base=answer(initialState());
  const legacy={...base.attempts[0]};
  delete legacy.id; delete legacy.at;
  base.attempts=[legacy,legacy];
  const a=answer(base),b=answer(base);
  a.session={ids:[q.id],index:0,results:[]};
  a.settings.name='기기 A'; a.edits={'setting:name':100,['star:'+q.id]:120};
  b.settings.targetScore=95; b.edits={'setting:targetScore':130,['star:'+q.id]:110};
  b.bookmarks=[q.id];
  a.focus=[[10,40]];b.focus=[[20,55]];
  const c=mergeProgress(a,b);
  assert.equal(c.attempts.length,4);
  assert.equal(c.progress[q.id].count,4);
  assert.equal(c.progress[q.id].stage,3);
  assert.equal(c.settings.name,'기기 A');
  assert.equal(c.settings.targetScore,95);
  assert.deepEqual(c.focus,[[10,55]]);
  assert.deepEqual(c.bookmarks,[]);
  assert.deepEqual(c.session,a.session);
  assert.equal(shareable(c).session,null);
  assert.deepEqual(mergeProgress(c,readSnapshot(shareable(c))),c);
});
test('two devices save at once, retry a conflict and converge without repeated uploads',async()=>{
  let revision=0,puts=0,saved;
  const send=async(url,opts)=>{
    if(opts.method!=='PUT') return Response.json({account:'a',revision,state:saved});
    const data=JSON.parse(opts.body);
    if(data.revision!==revision) return Response.json({}, {status:409});
    saved=data.state; puts++;
    return Response.json({revision:++revision});
  };
  let a=answer(initialState()),b=answer(initialState(),QUESTIONS[1]);
  [a,b]=await Promise.all([reconcile('a',()=>a,send),reconcile('a',()=>b,send)]);
  a=await reconcile('a',()=>a,send);
  b=await reconcile('a',()=>b,send);
  assert.deepEqual(a,b);
  assert.equal(saved.attempts.length,2);
  assert.equal(puts,2);
  await assert.rejects(()=>reconcile('b',()=>a,send),/account/);
  await assert.rejects(()=>reconcile('a',()=>a,async()=>Response.json({},{status:401})),/401/);
  await assert.rejects(()=>reconcile('a',()=>a,async()=>{throw Error('offline');}),/offline/);
  assert.equal(puts,2);
});

test('daily vocabulary rotates and includes missed expressions first without duplicates',async()=>{
  const {dailyWords,vocabulary}=await import('../src/reference.js');
  const q=QUESTIONS.find(item=>vocabulary(item).length);
  const words=dailyWords(QUESTIONS,{[q.id]:{correct:false}},day);
  assert.equal(new Set(words.map(v=>v.word.toLowerCase())).size,30);
  assert.ok(words.slice(0,4).every(v=>v.id===q.id));
  assert.notDeepEqual(dailyWords(QUESTIONS,{},day),dailyWords(QUESTIONS,{},'2026-12-25'));
});

test('a response given during upload stays on the device, active sessions and exams remain local',async()=>{
  let local=answer(initialState());
  local.session={ids:[q.id],index:0,results:[]};
  local.mock={finished:false};
  const send=async(_url,opts)=>{
    if(opts.method!=='PUT') return Response.json({account:'a',revision:0});
    const {state}=JSON.parse(opts.body);
    assert.equal(state.session,null);
    assert.equal(state.mock,null);
    local=answer(local,QUESTIONS[1]);
    return Response.json({revision:1});
  };
  const result=await reconcile('a',()=>local,send);
  assert.equal(result.attempts.length,2);
  assert.deepEqual(result.mock,local.mock);
  assert.deepEqual(result.session,local.session);
});
