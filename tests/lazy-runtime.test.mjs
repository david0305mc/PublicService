import test from 'node:test';
import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';

test('fresh app loads no full banks, hydrates a selected year and safely grades an expired saved mock',()=>{
 const result=spawnSync(process.execPath,['--input-type=module','-e',`
 import assert from 'node:assert/strict';import{readFile}from'node:fs/promises';import{JSDOM}from'jsdom';
 import{repository,QUESTIONS,contentManifest}from'./src/data-browser.js';import{initialState,STORAGE_KEY}from'./src/learning.js';import{makeMock}from'./src/training.js';
 const dom=new JSDOM('<div id="app"></div><div id="toast"></div>',{url:'http://localhost/#practice'}),w=dom.window;
 for(const k of ['window','document','history','location','FormData','devicePixelRatio'])globalThis[k]=w[k];
 w.scrollTo=()=>{};w.HTMLElement.prototype.scrollIntoView=()=>{};w.HTMLDialogElement.prototype.showModal=function(){this.open=true};w.HTMLDialogElement.prototype.close=function(){this.open=false};
 w.HTMLCanvasElement.prototype.getContext=()=>({clearRect(){},beginPath(){},moveTo(){},lineTo(){},stroke(){}});globalThis.ResizeObserver=class{observe(){} disconnect(){}};
 const intervals=[];globalThis.setInterval=fn=>(intervals.push(fn),0);globalThis.setTimeout=()=>0;const fetched=[];
 globalThis.fetch=async path=>{if(path.startsWith('/content/')){fetched.push(path);return new Response(await readFile(new URL('./public'+path,import.meta.url),'utf8'));}return new Response(null,{status:401});};
 const state=initialState();state.settings.trackId='civil-9';state.settings.year=2026;w.localStorage.setItem(STORAGE_KEY,JSON.stringify(state));
 const $=s=>w.document.querySelector(s);await import('./src/app.js?fresh');assert.equal(repository.loadedKeys().length,0);assert.equal(fetched.length,0);
 $('[data-action="filter-subject"][data-subject="mechanics"]').click();$('#year-filter').value='2024';$('#year-filter').dispatchEvent(new w.Event('change',{bubbles:true}));
 $('#question-results [data-action="single"]').click();await repository.ensure(QUESTIONS.filter(q=>q.subjectId==='mechanics'&&q.year===2024).map(q=>q.id));await new Promise(resolve=>setImmediate(resolve));
 assert.deepEqual(repository.loadedKeys(),['mechanics/2024']);assert.equal(fetched.length,1);assert.equal(w.document.querySelectorAll('.number-options .answer-option').length,4);assert.ok($('.ink-area img'));
 const saved=JSON.parse(w.localStorage.getItem(STORAGE_KEY));assert.equal(saved.session.contentVersion,contentManifest.version);assert.ok(Object.keys(saved.session.gradingRevisions).length);
 saved.session=null;saved.mock=makeMock(QUESTIONS,'national-9-2026',110,Date.now()-111*60000,['korean','english','history','mechanics','civil']);saved.mock.answers=saved.mock.ids.map(id=>QUESTIONS.find(q=>q.id===id).answer);
 w.localStorage.setItem(STORAGE_KEY,JSON.stringify(saved));w.dispatchEvent(new w.StorageEvent('storage',{key:STORAGE_KEY}));intervals[0]();
 await repository.ensure(saved.mock.ids);await new Promise(resolve=>setImmediate(resolve));
 const graded=JSON.parse(w.localStorage.getItem(STORAGE_KEY));assert.ok(graded.mock.finished);assert.equal(graded.attempts.length,100);assert.ok(Object.values(graded.mock.scores).every(n=>n===100));assert.ok(graded.attempts.every(a=>a.gradingRevision===1));
 assert.ok(repository.loadedKeys().length<contentManifest.chunks.length);dom.window.close();console.log('fresh runtime and restored mock passed');
 `],{cwd:new URL('../',import.meta.url),encoding:'utf8',timeout:20000});
 assert.equal(result.status,0,result.stderr+'\n'+result.stdout);
});
