import test from'node:test';import assert from'node:assert/strict';import{readFile}from'node:fs/promises';import{spawnSync}from'node:child_process';
import{QUESTIONS}from'../src/data.js';import{examRules}from'../src/curriculum.js';import{paperSpec,assessScores,validQuestion,switchStudyProgram}from'../src/exam-engine.js';import{makeMock,grade}from'../src/training.js';import{initialState}from'../src/learning.js';import{parseBackup}from'../src/backup.js';import{transcript}from'../src/transcript.js';import{detailedSolution}from'../src/detailed-solution.js';import{JSDOM}from'jsdom';
const order=['realtor-realty','realtor-civil'];
const fixture=Array.from({length:80},(_,i)=>({id:'realtor-fixture-'+i,profileId:'realtor-stage1',programId:'realtor',examId:'realtor-fixture',subjectId:order[i<40?0:1],number:i+1,subjectNumber:i%40+1,kind:'sample',options:['가','나','다','라','마'],answer:4}));

test('realtor continuous source numbers, five choices and two forty-question subjects are isolated',()=>{
 const profile=examRules.profiles['realtor-stage1'];assert.equal(profile.optionCount,5);assert.equal(profile.minutes,100);assert.deepEqual(profile.subjectCounts,[2]);
 const spec=paperSpec([...QUESTIONS,...fixture],'realtor-fixture',order);assert.equal(spec.ids.length,80);assert.equal(fixture[40].number,41);assert.equal(fixture[40].subjectNumber,1);assert.ok(fixture.every(validQuestion));
 for(const rows of [fixture.slice(1),fixture.map((q,i)=>i===41?{...q,subjectNumber:1}:q),fixture.map((q,i)=>i===0?{...q,profileId:'hann-advanced'}:q)])assert.throws(()=>paperSpec(rows,'realtor-fixture',order));
 assert.throws(()=>makeMock(fixture,'realtor-fixture',80,0,order));assert.throws(()=>makeMock(fixture,'realtor-fixture',100,0,[order[0]]));
 const mock=makeMock(fixture,'realtor-fixture',100,1000,order);assert.equal(mock.deadline,6001000);assert.deepEqual(mock.ids,fixture.map(q=>q.id));
});

test('realtor exact 2.5 point scores, subject floor and average thresholds survive backup',()=>{
 for(const [counts,scores,passed]of [[[16,32],[40,80],true],[[15,40],[37.5,100],false],[[24,24],[60,60],true],[[23,24],[57.5,60],false],[[17,40],[42.5,100],true]]){
  const mock=makeMock(fixture,'realtor-fixture',100,1000,order);mock.answers=fixture.map((q,i)=>i%40<counts[i<40?0:1]?4:null);
  const result=grade(parseBackup(JSON.stringify({...initialState(),mock})),fixture,'2026-12-26');assert.deepEqual(Object.values(result.mock.scores),scores);assert.equal(result.mock.assessment.passed,passed);assert.equal(result.mock.assessment.average,(scores[0]+scores[1])/2);assert.equal(grade(result,fixture),result);
 }
 assert.deepEqual(assessScores('realtor-stage1',{'realtor-realty':37.5,'realtor-civil':100}).failedSubjects,['realtor-realty']);assert.throws(()=>assessScores('realtor-stage1',{a:60}));assert.equal(assessScores('civil-choice',{a:60}),null);
 let s={...initialState(),settings:{...initialState().settings,programId:'realtor',trackId:'realtor-stage1'},session:{ids:['realtor-fixture-0'],index:0,results:[],selected:4,profileId:'realtor-stage1'}};
 s=switchStudyProgram(s,'hann',100);s=switchStudyProgram(parseBackup(JSON.stringify(s)),'realtor',200);assert.equal(s.session.selected,4);
});

test('published realtor rows match every selected original key and exclude pending drafts',async()=>{
 const registry=JSON.parse(await readFile(new URL('../data/realtor/papers.json',import.meta.url))),rows=QUESTIONS.filter(q=>q.programId==='realtor');
 for(const paper of registry.papers){
  const key=JSON.parse(await readFile(new URL('../'+paper.keyFile,import.meta.url)));assert.equal(key.answers.length,80);assert.deepEqual(key.answers,paper.answers);
  const own=new Map();for(const file of paper.reviewFiles){const review=JSON.parse(await readFile(new URL('../'+file,import.meta.url)));for(const q of review.questions)own.set(q.number,q);}
  const actual=rows.filter(q=>q.examId===paper.id);assert.deepEqual(actual.map(q=>q.number),paper.publishedOriginalNumbers);assert.ok(actual.length>0);
  for(const q of actual){assert.equal(q.answer+1,key.answers[q.number-1]);assert.equal(q.subjectNumber,q.number<=40?q.number:q.number-40);assert.equal(own.get(q.number).publishReady,true);assert.ok(validQuestion(q));assert.equal(q.choiceNotes.length,5);assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);assert.ok(!q.booklet);assert.ok(!/[\uFFFD\uE000-\uF8FF]/.test(JSON.stringify(q)));
   const dom=JSDOM.fragment(transcript(q));assert.equal(dom.querySelectorAll('.paper-choices>li').length,5);assert.ok(!dom.querySelector('script,iframe'));assert.ok(detailedSolution(q).includes('전문 감수 전'));
  }
  const all=await Promise.all(paper.reviewFiles.map(async f=>JSON.parse(await readFile(new URL('../'+f,import.meta.url)))));for(const q of all.flatMap(r=>r.questions).filter(q=>!q.publishReady))assert.ok(!actual.some(r=>r.number===q.number));
  if(actual.length<80)assert.throws(()=>paperSpec(rows,paper.id,order));
 }
});

test('fresh realtor browser grades the fifth choice, shows review limits and keeps goals when switching exams',()=>{
 const result=spawnSync(process.execPath,['--input-type=module','-e',`
 import assert from'node:assert/strict';import{readFile}from'node:fs/promises';import{JSDOM}from'jsdom';import{initialState,STORAGE_KEY}from'./src/learning.js';import{repository}from'./src/data-browser.js';import{parseBackup}from'./src/backup.js';
 const d=new JSDOM('<div id="app"></div><div id="toast"></div>',{url:'http://localhost/#practice'}),w=d.window;
 for(const k of ['window','document','location','history','FormData','devicePixelRatio'])globalThis[k]=w[k];w.scrollTo=()=>{};w.HTMLElement.prototype.scrollIntoView=()=>{};
 w.HTMLCanvasElement.prototype.getContext=()=>({clearRect(){},beginPath(){},moveTo(){},lineTo(){},stroke(){}});w.HTMLDialogElement.prototype.showModal=function(){this.open=true};w.HTMLDialogElement.prototype.close=function(){this.open=false};globalThis.ResizeObserver=class{observe(){}disconnect(){}};globalThis.confirm=()=>true;
 globalThis.setTimeout=()=>0;globalThis.setInterval=()=>0;globalThis.fetch=async path=>path.startsWith('/content/')?new Response(await readFile(new URL('./public'+path,import.meta.url),'utf8')):new Response(null,{status:401});
 const s=initialState();s.settings={...s.settings,programId:'realtor',trackId:'realtor-stage1',targetScore:60,targetDate:'2027-10-30'};w.localStorage.setItem(STORAGE_KEY,JSON.stringify(s));await import('./src/app.js?realtor');
 const $=s=>w.document.querySelector(s),click=a=>$('[data-action="'+a+'"]').click();assert.equal(repository.loadedKeys().length,0);assert.match($('.subtitle').textContent,/56문항/);assert.ok(!w.document.body.textContent.includes('undefined책형'));
 $('[data-action="practice-tab"][data-tab="mock"]').click();assert.equal($('#mock-paper'),null);assert.equal($('[data-action="mock-start"]'),null);assert.match(w.document.body.textContent,/전체 문항 검토/);assert.match(w.document.body.textContent,/100분/);
 $('[data-action="practice-tab"][data-tab="papers"]').click();$('[data-action="single"][data-id="realtor-37-stage1-03"]').click();await repository.ensure(['realtor-37-stage1-03']);await new Promise(r=>setImmediate(r));assert.equal(w.document.querySelectorAll('.answer-options .answer-option').length,5);
 $('[data-action="answer-option"][data-index="4"]').click();click('confidence');click('submit-answer');assert.match($('.answer-feedback').textContent,/정답이에요/);assert.match($('.detailed-solution').textContent,/전문 감수 전/);const before=JSON.parse(w.localStorage.getItem(STORAGE_KEY));assert.equal(before.attempts[0].answer,4);parseBackup(JSON.stringify(before));
 click('settings');let form=$('#settings-form');assert.ok([...w.document.querySelectorAll('[data-civil-settings]')].every(el=>el.hidden));form.elements.programId.value='civil-service';form.elements.programId.dispatchEvent(new w.Event('change',{bubbles:true}));form.requestSubmit();
 const away=JSON.parse(w.localStorage.getItem(STORAGE_KEY));assert.equal(away.studySpaces.realtor.session.ids[0],'realtor-37-stage1-03');assert.equal(away.session,null);
 click('settings');form=$('#settings-form');form.elements.programId.value='realtor';form.elements.programId.dispatchEvent(new w.Event('change',{bubbles:true}));assert.equal(form.elements.targetScore.value,'60');assert.equal(form.elements.targetDate.value,'2027-10-30');form.requestSubmit();
 const back=JSON.parse(w.localStorage.getItem(STORAGE_KEY));assert.equal(back.session.ids[0],'realtor-37-stage1-03');assert.equal(back.attempts.length,1);d.window.close();
 `],{cwd:new URL('../',import.meta.url),encoding:'utf8',timeout:20000});assert.equal(result.status,0,result.stderr+'\n'+result.stdout);
});
