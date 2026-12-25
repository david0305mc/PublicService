import {createHash} from 'node:crypto';
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, existsSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import { initialState, applyAnswer } from '../src/learning.js';
import { QUESTIONS } from '../src/data.js';
import { parseBackup } from '../src/backup.js';
import { renderQuestionText, validImagePath } from '../src/media.js';
import { imagePath, approvedImages } from '../scripts/assets.mjs';

test('backup restores existing progress and rejects invalid records without changing state', () => {
  const state = applyAnswer(initialState(), QUESTIONS[0],0,'sure','2026-12-25');
  assert.deepEqual(parseBackup(JSON.stringify(state)),state);
  for (const raw of ['{}','null','invalid',JSON.stringify({...state,attempts:[null]}),JSON.stringify({...state,progress:{bad:{}}}),JSON.stringify({...state,session:{ids:['x'],index:0,results:[null]}})]) assert.throws(() => parseBackup(raw));
  assert.equal(state.attempts.length,1);
});

test('media preserves paragraph order, escapes source text, and refuses external/traversal paths', () => {
  const q = { prompt:'질문 <script>\n\n첫 자료\n둘째 줄\n\n마지막 자료', media:[{target:'prompt',afterParagraph:1,path:'images/national/2025/history/map.webp',alt:'지도 "원본"'}] };
  const html = renderQuestionText(q);
  assert.ok(html.indexOf('첫 자료') < html.indexOf('<figure'));
  assert.ok(html.indexOf('<figure') < html.indexOf('마지막 자료'));
  assert.ok(html.includes('&lt;script&gt;'));
  assert.ok(html.includes('loading="lazy"'));
  assert.ok(!html.includes('<script>'));
  for (const path of ['https://cdn.test/a.webp','images/../secret.webp','/images/a.webp','images/%2e.webp']) {
    assert.equal(validImagePath(path),false); assert.throws(() => imagePath(path));
  }
});

test('asset registry validates all approved source files', async () => {
  assert.ok(Array.isArray(await approvedImages()));
});

test('offline shell caches only approved study files and leaves private APIs on the network', async () => {
  const handlers = {};
  const stored = new Map();
  const cache = { addAll:async files => { for(const file of files)stored.set(file,{ok:true}); }, match:async request => stored.get(new URL(request.url).pathname) };
  const context = {
    self:{ location:{origin:'http://localhost:5173'}, skipWaiting:()=>{}, clients:{claim:async()=>{}}, addEventListener:(event,handler) => { handlers[event] = handler; } },
    caches:{open:async()=>cache, keys:async()=>[], delete:async()=>{}},
    fetch:async()=>{throw Error('offline');},URL,
  };
  const source=readFileSync(new URL('../sw.js',import.meta.url),'utf8').replace('__BUILD__','test').replace('__FILES__',JSON.stringify(['/','/src/app.js']));
  runInNewContext(source,context);
  let pending;
  handlers.install({ waitUntil:promise => { pending = promise; } }); await pending;
  assert.ok(stored.has('/src/app.js'));
  handlers.fetch({request:{url:'http://localhost:5173/src/app.js',method:'GET'}, respondWith:promise => { pending = promise; }});
  assert.equal((await pending).ok,true);
  for(const file of ['/api/progress','/api/library','/admin.html','/exams/private.pdf','/src/app.js?private=1']) {
    handlers.fetch({request:{url:'http://localhost:5173'+file,method:'GET'},respondWith:()=>assert.fail('private request intercepted: '+file)});
  }
});

test('file backups retain D1-compatible history, focus and deferred grading results', () => {
  const state=initialState();
  state.focus=[[1000,3000]];state.edits={'setting:name':1234};
  state.session={ids:[QUESTIONS[0].id,QUESTIONS[1].id],index:0,label:'모아서 채점',batch:true,graded:true,selected:null,confidence:null,drafts:[{},{}],results:[
    {questionId:QUESTIONS[0].id,answer:1,correct:true,confidence:'sure'},
    {questionId:QUESTIONS[1].id,answer:null,excluded:true,confidence:'unknown'}
  ]};
  assert.deepEqual(parseBackup(JSON.stringify(state)),state);
  assert.throws(()=>parseBackup(JSON.stringify({...state,handoff:{ids:[],results:[],index:0}})));
});

test('civil learning answers match the preserved official source hash', () => {
  const key=JSON.parse(readFileSync(new URL('../data/civil-answer-keys.json',import.meta.url),'utf8'));
  const original=readFileSync(new URL('../'+key.sourceFile,import.meta.url));
  assert.equal(createHash('sha256').update(original).digest('hex'),key.sourceSha256);
  assert.deepEqual(Object.keys(key.answers).sort(),['civil-design','civil-mechanics']);
  for(const row of Object.values(key.answers)) {
    assert.equal(row.booklet,'가');assert.equal(row.answers.length,20);assert.ok(row.answers.every(answer=>Number.isInteger(answer)&&answer>=1&&answer<=4));
  }
  const rows=QUESTIONS.filter(q=>q.year===2026&&q.examType==='national'&&['mechanics','civil'].includes(q.subjectId));
  assert.equal(rows.length,40);
  for(const [subject,id] of [['mechanics','civil-mechanics'],['civil','civil-design']]) assert.deepEqual(rows.filter(q=>q.subjectId===subject).map(q=>q.answer+1),key.answers[id].answers);
});
