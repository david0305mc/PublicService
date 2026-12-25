import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';
import {JSDOM} from 'jsdom';
import {QUESTIONS} from '../src/data.js';
import {hasTranscript,transcript,paperLink} from '../src/transcript.js';
import {underlines} from '../src/text-marks.js';
import {notes} from '../src/solutions.js';
import {loadLibrary} from '../src/catalog.js';

test('all transcribed questions keep their complete text and an on-demand source PDF',()=>{
  const items=QUESTIONS.filter(q=>hasTranscript(q)&&!q.content);
  assert.equal(items.length,3450);
  const plain=t=>t.replace(/\s/g,'');
  for(const item of items){
    const html=transcript(item);
    assert.doesNotMatch(html,/<img|\.webp/i);
    const visible=html.replace(/<[^>]*>/g,'').replace(/&#(\d+);/g,(_,n)=>String.fromCharCode(Number(n)));
    assert.equal(plain(visible),plain(item.text),item.id);
    assert.ok(paperLink(item).includes(item.questionPdf+'#page='+item.page+'"'),item.id);
    assert.doesNotMatch(item.text,/[\uE000-\uF8FF\uFFFD]/,item.id);
    for(const [a,b] of underlines[item.id]||[])assert.ok(a>=0&&a<b&&b<=item.text.length,item.id);
  }
});

test('inline grammar, multi-question prompts, quoted laws, and formerly graphical choices',()=>{
  const find=id=>QUESTIONS.find(q=>q.id==='official-'+id);
  const item=find('2022-national-english-03');
  const root=JSDOM.fragment(transcript(item,[0]));
  assert.match(root.querySelector('strong').textContent,/밑줄 친 부분/);
  assert.equal(root.querySelector('u').textContent,'hit the roof');
  assert.match(root.querySelector('li.removed').textContent,/was very satisfied/);
  assert.equal(root.querySelectorAll('li').length,4);
  assert.match(transcript(find('2022-national-law-17')),/ㄱ, ㄴ, ㅁ/);
  const quoted=JSDOM.fragment(transcript(find('2024-local-education-20')));
  assert.match(quoted.querySelector('.paper-passage').textContent,/①/);
  assert.equal(quoted.querySelectorAll('li').length,4);
  assert.doesNotMatch(transcript({text:'<img src=x> ①A ②B ③C ④D'}),/<img/);
  assert.equal(paperLink({...item,questionPdf:'javascript:alert(1)'}),'');
});

test('older catalog revisions preserve corrected transcription and do not restore images',()=>{
  const original=QUESTIONS.find(q=>q.id==='official-2022-national-english-03');
  const copy={...original};
  loadLibrary([{...original,image:'/old.webp',text:'old',revision:4,explanation:'수정된 해설',choiceNotes:notes[original.id]}],new Map([[copy.id,copy]]));
  assert.equal(copy.text,original.text);
  assert.equal(copy.image,undefined);
  assert.equal(copy.explanation,'수정된 해설');
});

test('worker retires only the old study caches and ignores PDF and scan requests',async()=>{
  const events={},removed=[];
  const script=readFileSync(new URL('../sw.js',import.meta.url),'utf8')
    .replace('__BUILD__','new').replace('__FILES__','["/","/src/data.js"]');
  runInNewContext(script,{URL,self:{location:{origin:'https://example.org'},clients:{claim(){}},
    addEventListener:(key,handler)=>events[key]=handler},
    caches:{open:async()=>({match:async()=>null,put:async()=>{}}),keys:async()=>['gongbu-scans-v1','gongbu-shell-old','gongbu-shell-new','unrelated'],
      delete:async name=>removed.push(name)}});
  await events.activate({waitUntil:promise=>promise});
  assert.deepEqual(removed,['gongbu-scans-v1','gongbu-shell-old']);
  for(const path of ['/exams/q.webp','/exams/q.pdf','/api/library','/admin.html']){
    events.fetch({request:{url:'https://example.org'+path,method:'GET'},respondWith:()=>assert.fail(path)});
  }
});
