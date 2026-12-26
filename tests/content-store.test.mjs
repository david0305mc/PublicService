import test from 'node:test';
import assert from 'node:assert/strict';
import{readFile}from'node:fs/promises';
import{runInNewContext}from'node:vm';
import{createContentStore,pinContent,incompatibleContent}from'../src/content-store.js';
import{digest,gradingDigest,applyContentPatches}from'../scripts/content-lib.mjs';
import{contentManifest}from'../src/content-index.js';
import{QUESTIONS}from'../src/data.js';
import{initialState,applyAnswer,loadState}from'../src/learning.js';
import{readSnapshot}from'../src/sync.js';
const original={id:'fixture-1',subjectId:'civil',unit:'단원',prompt:'원문',options:['가','나','다','라'],answer:1,explanation:'자체 해설',choiceNotes:['가 근거','나 근거','다 근거','라 근거'],contentRevision:1,gradingRevision:1};
function fixture({read,rows=[original],hash}={}){
 const text=JSON.stringify(rows);const manifest={version:'v1',chunks:[{key:'civil/2024',path:'/content/civil/2024/0123456789abcdef.json',sha256:hash||digest(text),bytes:Buffer.byteLength(text)}]};
 const questions=[{id:original.id,subjectId:'civil',chunk:'civil/2024',contentRevision:1,gradingRevision:1,options:[],explanation:''}];const notes={};
 return {store:createContentStore(manifest,questions,notes,{read:read||(async()=>text)}),questions,notes,text};
}
test('only requested chunks load, concurrent requests coalesce and references remain stable',async()=>{
 let count=0,release;const blocked=new Promise(r=>release=r);const f=fixture({read:async()=>{count++;await blocked;return JSON.stringify([original]);}});const ref=f.questions[0];
 assert.equal(f.store.loadedKeys().length,0);const a=f.store.ensure(['fixture-1']),b=f.store.ensure(['fixture-1']);assert.equal(count,1);
 release();await Promise.all([a,b]);assert.equal(f.store.loadedKeys().length,1);assert.equal(f.questions[0],ref);assert.equal(ref.explanation,original.explanation);assert.deepEqual(f.notes[ref.id],original.choiceNotes);
 await f.store.ensure([ref.id]);assert.equal(count,1);
});
test('failed integrity and membership checks never partially replace a question and retry recovers',async()=>{
 let corrupt=true;const f=fixture({read:async()=>corrupt?'broken':JSON.stringify([original])});
 await assert.rejects(f.store.ensure(['fixture-1']),/무결성/);assert.equal(f.questions[0].explanation,'');assert.deepEqual(f.store.loadedKeys(),[]);
 corrupt=false;await f.store.ensure(['fixture-1']);assert.equal(f.questions[0].answer,1);
 const wrong=fixture({rows:[{...original,id:'different-id'}]});await assert.rejects(wrong.store.ensure(['fixture-1']),/문항 구성/);assert.deepEqual(wrong.questions[0].options,[]);
});
test('editorial updates survive late hydration while stale detailed drafts are suppressed',async()=>{
 const f=fixture({rows:[{...original,solution:{steps:['old','draft']}}]});
 f.store.overlay({id:original.id,revision:5,unit:'수정 단원',explanation:'운영 검수 해설',choiceNotes:['수정1','수정2','수정3','수정4'],review:null});
 await f.store.ensure([original.id]);assert.equal(f.questions[0].revision,5);assert.equal(f.questions[0].explanation,'운영 검수 해설');assert.equal(f.questions[0].solution,undefined);
});
test('content revisions preserve historical outcomes and reject incompatible saved grading',()=>{
 const bank=new Map([[original.id,original]]);const session=pinContent({ids:[original.id],drafts:[{answer:1}],index:0,results:[]},bank,'v1');
 assert.deepEqual(incompatibleContent(session,bank),[]);bank.set(original.id,{...original,contentRevision:2,explanation:'새 해설'});assert.deepEqual(incompatibleContent(session,bank),[]);
 bank.set(original.id,{...original,contentRevision:3,gradingRevision:2,answer:2});assert.deepEqual(incompatibleContent(session,bank),[original.id]);
 assert.deepEqual(session.drafts,[{answer:1}]);
 let state=initialState();state.session=session;state.bookmarks=[original.id];state=applyAnswer(state,original,1,'sure','2026-12-25');
 const restored=readSnapshot(loadState({getItem:()=>JSON.stringify(state)}));assert.equal(restored.attempts[0].correct,true);assert.equal(restored.attempts[0].contentRevision,1);assert.equal(restored.attempts[0].gradingRevision,1);assert.deepEqual(restored.bookmarks,[original.id]);assert.equal(restored.session.contentVersion,'v1');
});
test('guarded patches distinguish explanation edits from grading changes and refuse ID reassignment',()=>{
 const base={...original};const old=gradingDigest(base);const changes={explanation:'검수한 새 해설'};
 const rows=applyContentPatches([structuredClone(base)],[{id:base.id,reason:'해설 보완',expectedSourceHash:digest(base),changes}]);assert.equal(gradingDigest(rows[0]),old);
 assert.notEqual(gradingDigest({...base,answer:2}),old);
 assert.throws(()=>applyContentPatches([structuredClone(base)],[{id:base.id,reason:'실수',expectedSourceHash:'0'.repeat(64),changes}]),/오래된 패치/);
 assert.throws(()=>applyContentPatches([structuredClone(base)],[{id:base.id,reason:'ID변경',expectedSourceHash:digest(base),changes:{id:'new-id'}}]),/필드/);
});
test('all original IDs and the civil 400 remain represented without loading any bodies',()=>{
 assert.deepEqual(contentManifest.questions.map(q=>q.id),QUESTIONS.map(q=>q.id));assert.equal(contentManifest.official,4296);assert.equal(contentManifest.samples,36);assert.equal(contentManifest.coverage.filter(r=>['mechanics','civil'].includes(r.subjectId)).reduce((n,r)=>n+r.official,0),400);
 assert.ok(contentManifest.questions.every(q=>!q.text&&!q.content&&!q.solution&&!q.explanation));assert.ok(contentManifest.coverage.every(r=>r.missingImages===0));
});
test('service worker installs shell only for new users and migrates existing complete offline libraries',async()=>{
 const source=(await readFile(new URL('../sw.js',import.meta.url),'utf8')).replace('__BUILD__','v2').replace('__FILES__',JSON.stringify(['/','/src/app.js','/content/civil/2024/0123456789abcdef.json','/images/local/2024/civil/figure.webp']));
 for(const complete of [false,true]){
  const handlers={},stored=new Map(),downloads=[];
  const current={addAll:async paths=>{downloads.push(...paths);for(const p of paths)stored.set(p,new Response('public'));},match:async p=>stored.get(p),put:async(p,r)=>stored.set(p,r)};
  const old={match:async p=>complete&&p==='/src/civil-bank.js'?new Response('old monolith'):null};
  runInNewContext(source,{Response,URL,self:{location:{origin:'https://example.org'},skipWaiting:async()=>{},clients:{claim:async()=>{}},addEventListener:(n,f)=>handlers[n]=f},caches:{open:async key=>key==='gongbu-shell-v1'?old:current,keys:async()=>complete?['gongbu-shell-v1','gongbu-shell-v2']:['gongbu-shell-v2'],delete:async()=>true}});
  let promise;handlers.install({waitUntil:p=>promise=p});await promise;
  assert.equal(downloads.some(p=>p.startsWith('/content/')),complete);assert.equal(stored.has('/offline-ready'),complete);
 }
});
