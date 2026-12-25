// Exercise app handlers with local storage and a minimal event target in Node.
// Real browser layout and Sites authentication are outside this test.
import {test} from 'node:test';
import assert from 'node:assert/strict';
import {STORAGE_KEY} from '../src/learning.js';

test('home to graded answer, next question, timer persistence and progress dashboard',async t=>{
  const handlers={}, data=new Map();
  let now=new Date().setHours(12,0,0,0);
  t.mock.method(Date,'now',()=>now);
  t.mock.method(globalThis,'setInterval',()=>0);
  t.mock.method(globalThis,'setTimeout',()=>0);
  const saved=()=>JSON.parse(data.get(STORAGE_KEY));
  const storage={getItem:k=>data.get(k),setItem:(k,v)=>data.set(k,v)};
  const app={addEventListener:(k,v)=>handlers[k]=v,innerHTML:''};
  const toast={classList:{add(){},remove(){}}};
  globalThis.window={localStorage:storage,addEventListener(){},scrollTo(){}};
  globalThis.location={hash:'#today'};
  globalThis.confirm=()=>true;
  const selects={'#mock-paper':{value:'local-9-2026'},'#mock-duration':{value:'90'}};
  globalThis.history={replaceState(){}};
  globalThis.document={addEventListener(){},querySelectorAll:()=>[],
    querySelector:q=>q==='#app'?app:q==='#toast'?toast:q==='.track-picker strong'?{}:selects[q]||null};
  const click=(action,args={})=>handlers.click({target:{closest:()=>({dataset:{action,...args}})}});
  await import('../src/app.js');
  assert.match(app.innerHTML,/맞춤 학습 순서/);
  assert.match(app.innerHTML,/오늘 순공 시간/);
  assert.equal((app.innerHTML.match(/data-action="focus-day"/g)||[]).length,35);
  click('focus');
  now+=33000;
  click('plan-part',{part:'regular'});
  assert.doesNotMatch(app.innerHTML,/선지별 해설/);
  click('answer-option',{index:'1'});
  click('confidence',{confidence:'unsure'});
  click('submit-answer');
  assert.match(app.innerHTML,/선지별 해설/);
  assert.match(app.innerHTML,/내 답/);
  assert.equal(saved().attempts.length,1);
  click('focus');
  assert.equal(saved().focus[0][1]-saved().focus[0][0],33000);
  click('next');
  assert.equal(saved().session.index,1);
  click('leave-session');
  assert.match(app.innerHTML,/00:00:33/);
  assert.match(app.innerHTML,/약점 보강/);
  click('navigate',{view:'insights'});
  assert.match(app.innerHTML,/과목별 성적 변화/);
  click('navigate',{view:'practice'});
  click('practice-tab',{tab:'mock'});
  assert.match(app.innerHTML,/실전 모의고사/);
  click('mock-start');
  assert.doesNotMatch(app.innerHTML,/선지별 해설/);
  click('mock-pick',{i:'2'});
  click('mock-submit');
  assert.equal((app.innerHTML.match(/<ol class="reasons">/g)||[]).length,80);
  assert.equal(saved().attempts.length,81);
  click('navigate',{view:'review'});
  assert.match(app.innerHTML,/오답노트/);
});
