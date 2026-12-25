import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {JSDOM} from 'jsdom';
import {civilBank as allCivilBank} from '../src/civil-bank.js';
const civilBank=allCivilBank.filter(q=>q.year===2026&&q.examType==='national');
import {QUESTIONS,TRACKS,SUBJECTS} from '../src/data.js';
import {transcript} from '../src/transcript.js';
import {renderMath} from '../src/math.js';
import {detailedSolution} from '../src/detailed-solution.js';
import {approvedImages} from '../scripts/assets.mjs';
import {initialState,activeSubjects,applyAnswer,loadState,STORAGE_KEY} from '../src/learning.js';
import {makeMock,grade} from '../src/training.js';
import {gradePractice} from '../src/study.js';
import {loadLibrary} from '../src/catalog.js';

const find=(s,n)=>civilBank.find(q=>q.subjectId===s&&q.number===n);
test('civil source renders all 89 formulas and 20 original figures including four graphical choices',async()=>{
  assert.equal(civilBank.length,40);
  const approved=new Set((await approvedImages()).map(f=>f.path));
  let formulas=0,figures=0;
  for(const q of civilBank){
    const dom=JSDOM.fragment(transcript(q,[1]));
    const maths=[...dom.querySelectorAll('math')];
    formulas+=maths.length;
    for(const math of maths){assert.equal(math.namespaceURI,'http://www.w3.org/1998/Math/MathML');assert.ok(math.getAttribute('aria-label'));}
    assert.equal(dom.querySelectorAll('.paper-choices>li').length,4);
    assert.equal(dom.querySelectorAll('.paper-choices>li.removed').length,1);
    for(const img of dom.querySelectorAll('img')){
      figures++;assert.ok(approved.has(img.getAttribute('src').slice(1)));
      assert.equal(img.loading||img.getAttribute('loading'),'lazy');assert.ok(img.alt);
    }
    assert.ok(q.solution.steps.length>=2&&q.choiceNotes.length===4);
    assert.equal(q.verification.expertReviewed,false);
    assert.match(detailedSolution(q),/전문 감수 전/);
  }
  assert.equal(formulas,89);assert.equal(figures,20);
  const graphical=JSDOM.fragment(transcript(find('mechanics',16)));
  assert.equal(graphical.querySelectorAll('.paper-choices img').length,4);
  assert.equal(graphical.querySelectorAll('button button').length,0);
  assert.match(transcript(find('mechanics',10)),/10<sup>5<\/sup>/);
  const inequality=JSDOM.fragment(transcript(find('civil',6))).querySelector('math[aria-label*="<"]');
  assert.equal(inequality.querySelector('mfrac').textContent,'43');
});

test('computed numeric solutions select the official alternative with consistent units',()=>{
  const mechanics={
    1:300/(2*100)-1,2:0.5*(4/0.002)*(0.003**2-0.002**2),
    4:(20*60*3+20*10*7)/10,5:10*(5-1),
    10:(0.8*10**4/(8*1e5))/(1+300*10**3/(3*1e5))*1000,
    13:240/12,14:(1-2*0.25)*600/200000,
    15:2000*500*30/1e6*3200/1000,
    17:(64*(2*300000*9000**2/(3**2*72000))/3)**0.25,
    20:100*(20/10)**2
  };
  const design={6:1.2*3*200*300**2/6/1e6,7:(600-120)/600*100,
    13:Math.min(.003*(150-60)/150*200000,400),
    17:Math.min(.9*250*4000,.75*400*2500)/1000,
    18:.072*400*25,20:1500/.75-1000};
  for(const [subject,values] of [['mechanics',mechanics],['civil',design]]){
    for(const [number,expected] of Object.entries(values)){
      const q=find(subject,Number(number));
      const actual=Number(q.options[q.answer].replace(/[^\d.−-]/g,''));
      assert.ok(Math.abs(actual-expected)<1e-9,q.id);
    }
  }
  // Independent coefficients for the diagram-based symbolic answers.
  const symbolic={6:(4*2+2-3)/3,7:8/.4,9:(.5**4/8+.5**3*.25/6),
    11:(3*(2-(2*3-1)/6)-2)/2,12:60*2*(3*8**2-4*2**2)/48,
    18:1/2+1/6,19:3*2*(1/3)/8};
  const expected={6:7/3,7:20,9:5/384,11:3/4,12:440,18:2/3,19:1/4};
  for(const [n,value] of Object.entries(symbolic))assert.ok(Math.abs(value-expected[n])<1e-12,'mechanics '+n);
  const eq=find('mechanics',9).content.options[0][0].find(t=>t.type==='equation');
  assert.equal(eq.label,'(5wL^(4))/(384EI)');
  assert.equal(find('civil',16).content.options[3][0].find(t=>t.type==='equation').label,'30√(3)');
});

test('civil track supports a full 100-question mock, wrong notes, bookmarks and session restore',()=>{
  let state=initialState();state.settings.trackId='civil-9';state.settings.year=2026;
  const order=activeSubjects(state,TRACKS,SUBJECTS).map(s=>s.id);
  assert.deepEqual(new Set(order),new Set(['korean','english','history','mechanics','civil']));
  state.mock=makeMock(QUESTIONS,'national-9-2026',110,1000,order);
  assert.equal(state.mock.ids.length,100);
  state.mock.answers=state.mock.ids.map(id=>QUESTIONS.find(q=>q.id===id).answer);
  const result=grade(state,QUESTIONS,'2026-12-25');
  assert.equal(result.mock.scores.mechanics,100);assert.equal(result.mock.scores.civil,100);
  const q=find('mechanics',16);
  state=applyAnswer(initialState(),q,0,'sure','2026-12-25');state.bookmarks=[q.id];
  state.session={ids:[q.id],index:0,results:[],selected:2,confidence:'sure',label:'일반토목'};
  const storage={getItem:key=>key===STORAGE_KEY?JSON.stringify(state):null};
  const restored=loadState(storage);
  assert.equal(restored.progress[q.id].correct,false);assert.deepEqual(restored.bookmarks,[q.id]);
  assert.equal(restored.session.selected,2);
  restored.session.batch=true;restored.session.drafts=[{answer:2,confidence:'sure'}];
  const graded=gradePractice(restored,new Map(QUESTIONS.map(q=>[q.id,q])),restored.session.drafts);
  assert.equal(graded.session.results[0].correct,true);
});

test('math renderer escapes literals and rejects executable or malformed tree nodes',()=>{
  assert.doesNotMatch(renderMath(['mi','<img src=x>'],'" onload="x'),/<img| onload="x/);
  for(const tree of [['script','alert(1)'],['mfrac',['mi','x']],['constructor'],null])assert.throws(()=>renderMath(tree));
});

test('editorial revisions supersede draft solutions while retaining source diagrams and formulas',()=>{
  const original=find('mechanics',1), copy={...original};
  loadLibrary([{...original,revision:1,explanation:'관리자 수정 해설',choiceNotes:original.choiceNotes}],new Map([[copy.id,copy]]));
  assert.equal(copy.solution,undefined);assert.equal(copy.content,original.content);
  assert.equal(copy.original.sha256,original.original.sha256);
});
