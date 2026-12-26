import test from'node:test';import assert from'node:assert/strict';
import{spawnSync}from'node:child_process';import{readFile}from'node:fs/promises';
import{contentManifest}from'../src/content-index.js';
import{QUESTIONS,TRACKS}from'../src/data.js';import{examRules}from'../src/curriculum.js';
import{validQuestion,paperSpec,programOfQuestion,switchStudyProgram,credentialFor}from'../src/exam-engine.js';
import{makeMock,grade}from'../src/training.js';import{initialState,loadState,applyAnswer}from'../src/learning.js';
import{parseBackup}from'../src/backup.js';import{readKey,extractRows}from'../src/importer.js';
import{mergeProgress,shareable}from'../src/sync.js';import{transcript}from'../src/transcript.js';import{JSDOM}from'jsdom';
const allHann=QUESTIONS.filter(q=>q.programId==='hann'),hann=allHann.filter(q=>q.round===81),civil=QUESTIONS.filter(q=>!q.programId);

test('new exam registry preserves civil IDs, excludes basic and retains five-choice passages and source media',async()=>{
 assert.equal(civil.filter(q=>q.kind==='official').length,3810);assert.equal(allHann.length,100);assert.ok(allHann.every(validQuestion));
 assert.equal(TRACKS.filter(t=>t.programId==='hann').length,1);assert.equal(TRACKS.find(t=>t.programId==='hann').id,'hann-advanced');
 assert.equal(examRules.programs.filter(p=>p.status==='available').length,2);assert.ok(!JSON.stringify(examRules.profiles).includes('hann-basic'));
 const key=JSON.parse(await readFile(new URL('../data/hann-81-key.json',import.meta.url)));
 assert.deepEqual(hann.map(q=>q.answer+1),key.answers);assert.deepEqual(hann.map(q=>q.points),key.points);assert.equal(key.points.reduce((a,b)=>a+b),100);
 assert.equal(allHann.filter(q=>q.choiceNotes.length===5).length,100);assert.equal(contentManifest.coverage.find(r=>r.subjectId==='hann-history').choiceNotes,100);assert.ok(hann.every(q=>q.verification.expertReviewed===false));
 for(const q of allHann){const dom=JSDOM.fragment(transcript(q));assert.equal(dom.querySelectorAll('.paper-choices>li').length,5);assert.equal(dom.querySelectorAll('.paper-choices>li>span')[4].textContent,'⑤');assert.equal(dom.querySelectorAll('script,iframe,button button').length,0);}
 for(const n of [6,18,25])assert.equal(JSDOM.fragment(transcript(hann[n-1])).querySelectorAll('.paper-choices img').length,5);
 assert.equal(programOfQuestion(civil[0]),'civil-service');assert.throws(()=>paperSpec(hann.slice(1),'hann-advanced-81',['hann-history']));
 assert.throws(()=>makeMock(hann,'hann-advanced-81',90,0,['hann-history']));assert.throws(()=>paperSpec(hann.map((q,i)=>i? q:{...q,points:0}),'hann-advanced-81',['hann-history']));
});
test('weighted mock scoring and all grade boundaries survive reload, backup and repeated grading',()=>{
 const keySums=new Map([[0,[]]]);for(let i=0;i<hann.length;i++)for(const [sum,ids]of [...keySums])if(!keySums.has(sum+hann[i].points))keySums.set(sum+hann[i].points,[...ids,i]);
 for(const [target,label]of [[59,null],[60,'3급'],[69,'3급'],[70,'2급'],[79,'2급'],[80,'1급'],[100,'1급']]){
  const mock=makeMock(hann,'hann-advanced-81',80,1000,['hann-history']);mock.answers=mock.ids.map((id,i)=>keySums.get(target).includes(i)?hann[i].answer:null);
  const state={...initialState(),settings:{...initialState().settings,programId:'hann',trackId:'hann-advanced'},mock};const restored=parseBackup(JSON.stringify(state));assert.equal(restored.mock.ids.length,50);
  const result=grade(restored,hann,'2026-12-25');assert.equal(result.mock.totalScore,target);assert.equal(result.mock.credential,label);assert.equal(result.attempts.length,50);assert.equal(grade(result,hann),result);assert.equal(credentialFor('hann-advanced',target),label);
 }
});
test('switching programs preserves old progress, bookmarks and each program checkpoint through backup and sync',()=>{
 let s=applyAnswer(initialState(),civil[0],civil[0].answer,'sure','2026-12-25');s.bookmarks=[civil[0].id];s.session={ids:[civil[0].id],results:[],index:0};
 let h=switchStudyProgram(s,'hann',100);h.settings.trackId='hann-advanced';assert.equal(h.session,null);h.session={ids:[hann[1].id],results:[],index:0,selected:4,profileId:'hann-advanced'};
 let back=switchStudyProgram(h,'civil-service',200);back.settings.trackId=s.settings.trackId;assert.deepEqual(back.session,s.session);assert.deepEqual(back.progress,s.progress);assert.deepEqual(back.bookmarks,s.bookmarks);
 assert.throws(()=>parseBackup(JSON.stringify({...back,studySpaces:{...back.studySpaces,hann:{...back.studySpaces.hann,session:{...back.studySpaces.hann.session,selected:5}}}})));
 back=parseBackup(JSON.stringify(back));const restored=switchStudyProgram(back,'hann',300);assert.equal(restored.session.selected,4);
 const merged=mergeProgress(back,loadState({getItem:()=>JSON.stringify(h)}));assert.deepEqual(merged.studySpaces.hann.session,h.session);assert.deepEqual(shareable(merged).studySpaces.hann.session,h.session);
 assert.deepEqual(readKey('1 5 2'),[]);assert.deepEqual(readKey('1 5 2',5),[0,4,1]);assert.equal(extractRows('1. 질문\n① 가 ② 나 ③ 다 ④ 라 ⑤ 마')[0].options.length,5);
});

test('fresh browser app isolates Hann, grades choice five, and restores program goals and saved sessions',()=>{
 const result=spawnSync(process.execPath,['--input-type=module','-e',`
 import assert from'node:assert/strict';import{readFile}from'node:fs/promises';import{JSDOM}from'jsdom';import{initialState,STORAGE_KEY}from'./src/learning.js';import{repository}from'./src/data-browser.js';import{parseBackup}from'./src/backup.js';
 const d=new JSDOM('<div id="app"></div><div id="toast"></div>',{url:'http://localhost/#practice'}),w=d.window;
 for(const k of ['window','document','location','history','FormData','devicePixelRatio'])globalThis[k]=w[k];w.scrollTo=()=>{};w.HTMLElement.prototype.scrollIntoView=()=>{};
 w.HTMLCanvasElement.prototype.getContext=()=>({clearRect(){},beginPath(){},moveTo(){},lineTo(){},stroke(){}});w.HTMLDialogElement.prototype.showModal=function(){this.open=true};w.HTMLDialogElement.prototype.close=function(){this.open=false};globalThis.ResizeObserver=class{observe(){}disconnect(){}};globalThis.confirm=()=>true;
 globalThis.setTimeout=()=>0;globalThis.setInterval=()=>0;globalThis.fetch=async path=>path.startsWith('/content/')?new Response(await readFile(new URL('./public'+path,import.meta.url),'utf8')):new Response(null,{status:401});
 const s=initialState();s.settings={...s.settings,programId:'hann',trackId:'hann-advanced',targetScore:80,targetDate:'2027-02-13'};w.localStorage.setItem(STORAGE_KEY,JSON.stringify(s));await import('./src/app.js?multi');
 const $=s=>w.document.querySelector(s),click=(a)=>$('[data-action="'+a+'"]').click();assert.equal(repository.loadedKeys().length,0);assert.match($('.subtitle').textContent,/100문항/);assert.equal(w.document.querySelectorAll('[data-action="filter-subject"]').length,2);
 $('[data-action="single"][data-id="hann-81-advanced-2"]').click();await repository.ensure(['hann-81-advanced-2']);await new Promise(r=>setImmediate(r));assert.equal(w.document.querySelectorAll('.answer-options .answer-option').length,5);
 $('[data-action="answer-option"][data-index="4"]').click();click('confidence');click('submit-answer');assert.match($('.answer-feedback').textContent,/정답이에요/);const before=JSON.parse(w.localStorage.getItem(STORAGE_KEY));assert.equal(before.attempts[0].answer,4);parseBackup(JSON.stringify(before));
 click('settings');let form=$('#settings-form');form.elements.programId.value='civil-service';form.elements.programId.dispatchEvent(new w.Event('change',{bubbles:true}));assert.equal(form.elements.trackId.value,'general-admin-9');form.requestSubmit();
 const away=JSON.parse(w.localStorage.getItem(STORAGE_KEY));assert.equal(away.settings.programId,'civil-service');assert.equal(away.studySpaces.hann.session.ids[0],'hann-81-advanced-2');assert.equal(away.session,null);
 click('settings');form=$('#settings-form');form.elements.programId.value='hann';form.elements.programId.dispatchEvent(new w.Event('change',{bubbles:true}));assert.equal(form.elements.targetScore.value,'80');assert.equal(form.elements.targetDate.value,'2027-02-13');form.requestSubmit();
 const back=JSON.parse(w.localStorage.getItem(STORAGE_KEY));assert.equal(back.settings.trackId,'hann-advanced');assert.equal(back.session.ids[0],'hann-81-advanced-2');assert.equal(back.attempts.length,1);assert.equal(back.progress['hann-81-advanced-2'].correct,true);d.window.close();
 `],{cwd:new URL('../',import.meta.url),encoding:'utf8',timeout:20000});assert.equal(result.status,0,result.stderr+'\n'+result.stdout);
});

test('round 80 has independent official keys and cannot draw questions from round 81',async()=>{
 const paper=allHann.filter(q=>q.round===80),key=JSON.parse(await readFile(new URL('../data/hann-80-key.json',import.meta.url)));
 assert.equal(paper.length,50);assert.deepEqual(paper.map(q=>q.answer+1),key.answers);assert.deepEqual(paper.map(q=>q.points),key.points);
 assert.deepEqual(paper.map(q=>q.number),Array.from({length:50},(_,i)=>i+1));assert.equal(paper.reduce((sum,q)=>sum+q.points,0),100);
 const mock=makeMock([...civil,...allHann],key.paperId,80,1000,['hann-history']);assert.deepEqual(mock.ids,paper.map(q=>q.id));mock.answers=paper.map(q=>q.answer);
 const s={...initialState(),settings:{...initialState().settings,programId:'hann',trackId:'hann-advanced'},mock};
 const result=grade(parseBackup(JSON.stringify(s)),[...civil,...allHann],'2026-12-25');assert.equal(result.mock.totalScore,100);assert.equal(result.mock.credential,'1급');assert.ok(result.attempts.every(a=>a.questionId.startsWith('hann-80-')));
 assert.ok(paper.every(q=>q.choiceNotes.length===5&&q.verification.officialAnswersVerified&&!q.verification.choiceAnalysisPending&&!q.verification.expertReviewed));
 for(const n of [3,13])assert.equal(JSDOM.fragment(transcript(paper[n-1])).querySelectorAll('.paper-choices img').length,5);
 assert.ok(!/[\uE000-\uF8FF\uFFFD]/u.test(paper.map(q=>q.text).join('')));assert.match(paper[44].prompt,/노래 가사 생략/);
 assert.equal(contentManifest.programCoverage.find(p=>p.id==='hann').papers,2);
 const review=JSON.parse(await readFile(new URL('../data/hann-81-visual-review.json',import.meta.url)));assert.ok(JSON.stringify(review).includes('철제'));
});
