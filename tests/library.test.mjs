import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {DatabaseSync} from 'node:sqlite';
import worker from '../worker.js';
import {QUESTIONS,TRACKS,SUBJECTS} from '../src/data.js';
import {notes} from '../src/solutions.js';
import {extractRows,readKey} from '../src/importer.js';
import {availableFor} from '../src/tracks.js';
import {initialState} from '../src/learning.js';
import {logMockTime,gradePractice,overview,sample} from '../src/study.js';
import {articles,precedents,verifiedReviews} from '../src/law-atlas.js';
import {oxBank} from '../src/ox-bank.js';
const bank=new Map(QUESTIONS.map(q=>[q.id,q]));
const seed=QUESTIONS.slice(0,40).map(q=>({...q,choiceNotes:notes[q.id]}));
function setup(records=seed){
  const db=new DatabaseSync(':memory:');
  for(const f of ['0000_progress','0001_library'])db.exec(readFileSync(new URL('../drizzle/'+f+'.sql',import.meta.url),'utf8'));
  const env={STUDY_ADMIN_EMAIL:'test@example.org',ASSETS:{fetch:()=>Response.json(records)},DB:{
    prepare(sql){
      const stmt=db.prepare(sql);
      return {all:()=>({results:stmt.all()}),bind:(...values)=>({
        first:()=>stmt.get(...values),all:()=>({results:stmt.all(...values)}),run:()=>({meta:stmt.run(...values)})
      })};
    },
    batch(items){
      db.exec('BEGIN');
      try {const results=items.map(x=>x.run());db.exec('COMMIT');return results;}
      catch(e){db.exec('ROLLBACK');throw e;}
    }
  }};
  const call=(path,body,owner='test',origin='https://example.org')=>worker.fetch(new Request('https://example.org/api/'+path,{
    headers:{'oai-authenticated-user-id':owner,'oai-authenticated-user-email':owner+'@example.org',origin,'Content-Type':'application/json'},
    ...(body?{method:'POST',body:JSON.stringify(body)}:{})
  }),env);
  return {db,call};
}
test('owner-only seeding, moderation, versioned writes and immutable official answers',async()=>{
  const {call,db}=setup();
  const q=seed[0];
  assert.equal((await call('admin/seed',{page:0},'')).status,401);
  assert.equal((await call('admin/seed',{page:0},'other')).status,403);
  assert.equal((await call('admin/seed',{page:0},'test','https://third.example')).status,403);
  assert.equal((await (await call('admin/seed',{page:0})).json()).count,40);
  assert.equal((await (await call('admin/seed',{page:0})).json()).count,0);
  assert.equal((await call('report',{id:q.id,message:'점검 요청'},'other')).status,201);
  assert.equal((await call('admin/reports',null,'other')).status,403);
  const reports=await (await call('admin/reports')).json();
  assert.equal(reports.length,1);
  assert.equal((await call('admin/resolve',{id:reports[0].id,message:'해설 수정'})).status,200);
  const edit={...q,revision:0,explanation:'개정 검토 완료',answer:(q.answer+1)%4,review:{checked:'2026-12-25',url:'https://www.law.go.kr/',answer:null,basis:'단일 정답 불가'}};
  const change={reason:'해설 정정',verified:true,items:[edit]};
  assert.equal((await call('admin/save',change,'other')).status,403);
  assert.equal((await call('admin/save',{...change,verified:false})).status,400);
  assert.equal((await call('admin/save',change)).status,200);
  assert.equal((await call('admin/save',change)).status,409);
  const {rows,admin}=await (await call('library',null,'other')).json();
  assert.equal(admin,false); assert.equal(rows.length,1);
  assert.equal(rows[0].revision,1);assert.equal(rows[0].answer,q.answer);
  assert.equal(rows[0].review.answer,null);
  assert.equal((await (await call('admin/history?id='+q.id)).json()).length,2);
  db.close();
});
test('new publication validates references and rejects duplicate or incomplete drafts atomically',async()=>{
  const {db,call}=setup();
  const q={...seed[0],id:'added-demo-1',examId:'added-demo',source:'기관',license:'확인',examDate:'2025-03-21',year:2025,
    answerPublished:'2025-04-02',booklet:'A',number:1,examName:'지방직 9급',examType:'local',
    sourceUrl:'https://example.org/a',answerSourceUrl:'https://example.org/b',revision:-1};
  const write=items=>call('admin/save',{items,verified:true,reason:'신규 등록'});
  assert.equal((await write([q,{...q,id:'added-demo-2',choiceNotes:[]}])).status,400);
  assert.equal((await write([{...q,sourceUrl:'javascript:void(0)'}])).status,400);
  assert.equal((await write([q,q])).status,409);
  assert.equal((await write([q])).status,200);
  assert.equal((await write([q])).status,409);
  assert.equal((await (await call('library')).json()).rows[0].kind,'official');
  db.close();
});
test('PDF text splits by numbering and preserves multi-line options',()=>{
  const rows=extractRows('문 1. 시험\n①하나\n②둘 ③셋 ④넷\n2. 문제\n①가 ②나 ③다 ④라');
  assert.deepEqual(rows.map(r=>r.number),[1,2]);
  assert.deepEqual(rows[1].options,['가','나','다','라']);
  assert.deepEqual(readKey('1 4 2,3'),[0,3,1,2]);
  assert.deepEqual(readKey('1 5 2'),[]);
});
test('linked resources and OX drills cover the real source bank',()=>{
  assert.equal(oxBank.length,240);
  assert.equal(new Set(oxBank.map(o=>o.id)).size,oxBank.length);
  assert.ok(oxBank.every(o=>typeof o.answer==='boolean'&&bank.get(o.questionId)?.kind==='official'));
  assert.equal(new Set(sample(oxBank)).size,10);
  assert.ok(articles.length>=160&&precedents.length>=12);
  for(const x of [...articles,...precedents]) assert.ok(x.ids.every(id=>bank.has(id))&&x.url.startsWith('https://www.law.go.kr/'),x.id);
  assert.ok(Object.keys(verifiedReviews).every(id=>bank.has(id)));
  assert.equal(Object.keys(verifiedReviews).length,312);
  assert.equal(Object.values(verifiedReviews).filter(v=>v.answer===null).length,5);
  for (const r of Object.values(verifiedReviews)) {
    assert.match(r.url,/^https:\/\//);
    assert.ok(r.checked && r.basis.length>10);
  }
});
test('review exclusions do not count as errors and history stays distinct from a new key',()=>{
  const a=QUESTIONS[0],b=QUESTIONS[1];
  const pool=[{...a,review:{answer:null}}, {...b,review:{answer:(b.answer+1)%4}}];
  const s={...initialState(),session:{ids:[a.id,b.id],current:true,index:1}};
  const out=gradePractice(s,new Map(pool.map(q=>[q.id,q])),[{answer:null,confidence:'unknown'},{answer:pool[1].review.answer,confidence:'sure'}]);
  assert.equal(out.attempts.length,1);assert.equal(out.attempts[0].correct,true);
  assert.equal(out.session.results[0].excluded,true);
  assert.equal(overview(out,pool).first,100);
  assert.equal(s.attempts.length,0);
});
test('exam pause omits elapsed time during breaks and caps at deadline',()=>{
  const m={index:0,ids:['a','b'],since:500,deadline:6500};
  logMockTime(m,1000);m.paused=true;logMockTime(m,2500);
  m.paused=false;m.since=2500;m.index=1;logMockTime(m,7500);
  assert.deepEqual(m.times,[500,4000]);
});
test('track catalog separates native and cross-exam scope',()=>{
  assert.equal(new Set(SUBJECTS.map(s=>s.id)).size,94);
  assert.ok(TRACKS.every(t=>t.subjectIds.every(id=>SUBJECTS.some(s=>s.id===id))));
  const q={examType:'national7',kind:'official',unit:'행정절차',subjectId:'law'};
  assert.equal(availableFor(TRACKS[0],q,true),false);
  assert.equal(availableFor(TRACKS[0],q,true,new Set(['law:행정절차'])),true);
  assert.equal(availableFor(TRACKS.find(t=>t.id==='tax-9'),q,true,new Set(['law:행정절차'])),false);
});

test('admin UI registers a reviewed draft, updates the explanation and retains the first key', async t=>{
  const initialLength=QUESTIONS.length;
  t.after(()=>{for(const added of QUESTIONS.splice(initialLength))delete notes[added.id];});
  const {JSDOM}=await import('jsdom');
  const {call,db}=setup();
  const dom=new JSDOM(readFileSync(new URL('../admin.html',import.meta.url),'utf8'),{url:'https://example.org/admin.html'});
  const win=dom.window;
  for(const k of ['window','document','FormData','localStorage'])globalThis[k]=win[k];
  win.scrollTo=win.HTMLElement.prototype.scrollIntoView=()=>{};
  const alerts=[];
  globalThis.alert=msg=>alerts.push(msg);
  t.mock.method(globalThis,'fetch',async(path,opts={})=>path==='/catalog/index.json'?
    Response.json({pages:1,version:'test'}):call(path.slice(5),opts.body?JSON.parse(opts.body):null));
  const $=sel=>document.querySelector(sel);
  await import('../src/admin.js');
  await new Promise(resolve=>setImmediate(resolve));
  assert.equal($('#desk').hidden,false,$('#notice').textContent);
  assert.equal($('#register [name=subjectId]').options.length,94);
  $('[data-tab=import]').click();
  $('#raw').value='1. 모의 등록 문항\n① 가 ② 나 ③ 다 ④ 라';
  $('#answer-key').value='2';
  $('#parse').click();
  const [row]=JSON.parse($('#draft').value);
  assert.equal(row.answer,1);
  $('#draft').value=JSON.stringify([{...row,unit:'문법',explanation:'등록 테스트',choiceNotes:['첫째','둘째','셋째','넷째']}]);
  const values={examDate:'2025-08-01',booklet:'가',source:'테스트',answerPublished:'2025-08-08',
    sourceUrl:'https://example.org/exam',answerSourceUrl:'https://example.org/key',license:'테스트'};
  for(const [key,value] of Object.entries(values))$('#register [name='+key+']').value=value;
  $('#register [type=checkbox]').checked=true;
  await $('#register').onsubmit({preventDefault(){},target:$('#register')});
  assert.deepEqual(alerts,[]);
  assert.equal($('#revise [name=explanation]').value,'등록 테스트');
  $('#revise [name=explanation]').value='수정 테스트';
  $('#revise [name=reason]').value='검토 완료';
  $('#revise [type=checkbox]').checked=true;
  await $('#revise').onsubmit({preventDefault(){},target:$('#revise')});
  assert.deepEqual(alerts,[]);
  const [published]=(await (await call('library')).json()).rows;
  assert.equal(published.revision,2);
  assert.equal(published.explanation,'수정 테스트');
  assert.equal(published.answer,1);
  db.close();dom.window.close();
});

test('owner can extend a core explanation without losing the official alternatives',async()=>{
  const item=QUESTIONS.find(q=>q.edition && q.acceptedAnswers);
  const {call,db}=setup([item]);
  await call('admin/seed',{page:0});
  const change=(revision,choiceNotes)=>call('admin/save',{verified:true,reason:'근거 추가',
    items:[{...item,revision,choiceNotes,explanation:'수정한 해설',acceptedAnswers:[1]}]});
  assert.equal((await change(0,[])).status,200);
  assert.equal((await change(1,['하나'])).status,400);
  assert.equal((await change(1,['하나','둘','셋','넷'])).status,200);
  assert.equal((await change(2,[])).status,400);
  const {rows}=await (await call('library')).json();
  assert.deepEqual(rows[0].acceptedAnswers,item.acceptedAnswers);
  assert.equal(rows[0].choiceNotes.length,4);
  db.close();
});

test('realtor owner imports keep fifth answers, continuous source numbers and profile on D1',async()=>{
 const {db,call}=setup(),base=QUESTIONS.find(q=>q.programId==='realtor'&&q.number===41);
 const q={...base,id:'added-realtor-fixture-41',examId:'added-realtor-fixture',booklet:'',revision:-1};
 const write=items=>call('admin/save',{items,verified:true,reason:'공식 근거 확인 후 등록'});
 assert.equal((await write([{...q,subjectId:'civil'}])).status,400);assert.equal((await write([{...q,number:40}])).status,400);assert.equal((await write([{...q,options:q.options.slice(0,4)}])).status,400);
 assert.equal((await write([q])).status,200);const saved=(await(await call('library')).json()).rows[0];assert.equal(saved.programId,'realtor');assert.equal(saved.profileId,'realtor-stage1');assert.equal(saved.number,41);assert.equal(saved.subjectNumber,1);assert.equal(saved.answer,4);assert.equal(saved.options.length,5);db.close();
});
