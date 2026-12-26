import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {JSDOM} from 'jsdom';
import {civilBank} from '../src/civil-bank.js';
import {QUESTIONS} from '../src/data.js';
import {transcript} from '../src/transcript.js';
import {makeMock,grade} from '../src/training.js';
import {initialState} from '../src/learning.js';
import {approvedImages} from '../scripts/assets.mjs';

const registry=JSON.parse(readFileSync(new URL('../data/civil-papers.json',import.meta.url))).papers.filter(p=>p.year===2025);
const find=(exam,subject,number)=>civilBank.find(q=>q.examType===exam&&q.year===2025&&q.subjectId===subject&&q.number===number);
test('four 2025 papers retain official final keys, source provenance, all formulas and approved figures',async()=>{
  assert.equal(civilBank.length,280);
  const paths=new Set((await approvedImages()).map(f=>f.path));
  let equations=0,images=0;
  for(const paper of registry){
    const rows=civilBank.filter(q=>q.examType===paper.examType&&q.year===paper.year&&q.subjectId===paper.subjectId);
    assert.equal(rows.length,20);assert.deepEqual(rows.map(q=>q.number),Array.from({length:20},(_,i)=>i+1));
    assert.deepEqual(rows.map(q=>q.answer+1),paper.answers);
    assert.equal(createHash('sha256').update(readFileSync(new URL('../'+paper.answerFile,import.meta.url))).digest('hex'),paper.answerSha256);
    for(const q of rows){
      assert.equal(q.original.sha256,paper.sourceSha256);assert.equal(q.booklet,paper.booklet);
      const dom=JSDOM.fragment(transcript(q));
      equations+=dom.querySelectorAll('math').length;images+=dom.querySelectorAll('img').length;
      assert.equal(dom.querySelectorAll('.paper-choices>li').length,4);
      assert.equal(dom.querySelectorAll('button button,script,iframe').length,0);
      for(const image of dom.querySelectorAll('img'))assert.ok(paths.has(image.getAttribute('src').slice(1)));
      assert.equal(q.choiceNotes.length,4);assert.ok(q.solution.steps.length>=2);
      assert.equal(q.solution.expertReviewed,false);assert.equal(q.solution.currentStandardReviewed,false);
    }
  }
  assert.equal(equations,188);assert.equal(images,56);
  const charts=JSDOM.fragment(transcript(find('local','mechanics',17)));
  assert.equal(charts.querySelectorAll('.paper-choices img').length,4);
  const sameLine=JSDOM.fragment(transcript(find('national','mechanics',7)));
  assert.equal(sameLine.querySelectorAll('.paper-choices img').length,4);
  const repair=find('national','mechanics',10).content.prompt.flat().find(t=>t.syntaxRepair);
  assert.equal(repair.sourceScript,'{rm2P} over {rmL');assert.equal(repair.label,'(2P)/(L)');
});

function numeric(value){
  const text=value.replace(/[\s,]/g,'').replace(/[−－]/g,'-');
  const match=text.match(/^(-?\d+(?:\.\d+)?)(?:×10\^\((-?\d+)\))?$/);
  assert.ok(match,'numeric choice: '+value);
  return Number(match[1])*10**Number(match[2]||0);
}
function evaluate(node,context){
  const [tag,...children]=node;
  if(tag==='mn')return Number(children[0]);
  if(tag==='mi'){assert.ok(Object.hasOwn(context,children[0]),children[0]);return context[children[0]];}
  if(tag==='msub'){
    const sub=children[1][0]==='mrow'?children[1].slice(1).map(n=>n[1]).join(''):children[1][1];
    const symbol=children[0][1]+'_'+sub;
    assert.ok(Object.hasOwn(context,symbol),symbol);return context[symbol];
  }
  if(tag==='mfrac')return evaluate(children[0],context)/evaluate(children[1],context);
  if(tag==='msqrt')return Math.sqrt(evaluate(children[0],context));
  if(tag==='msup')return evaluate(children[0],context)**evaluate(children[1],context);
  if(tag==='mrow'){
    let sum=0,product=1,sign=1;
    for(const child of children){
      if(child[0]==='mo'&&['+','-'].includes(child[1])){sum+=sign*product;product=1;sign=child[1]==='-'?-1:1;}
      else product*=evaluate(child,context);
    }
    return sum+sign*product;
  }
  throw Error('unsupported test expression '+tag);
}
test('independent mechanics and design calculations agree with printed numeric and symbolic alternatives',()=>{
  const cases={
    'national-mechanics':{2:50*100*(-45)*20,4:(16*4*2)/(6+4),5:((50-49.9)/50)/((1005-1000)/1000),
      8:Math.max(2e-7,6e-7),12:3-1,13:(20-(-10))/10,16:160*3-20*3**2/2-128*3,17:3*420/(2*90),20:12+(-24)/4},
    'local-mechanics':{1:.5*30,2:1e-5*3000*20,4:8*4,9:0,10:1/2+1,11:2*2**2/2,13:3*8+5-3*7-3,15:4,16:(10*2/4)*6,18:2*5,19:20/10},
    'national-civil':{1:22*200,6:4*300*600**2/6/1e6,7:3000/10,8:50*10/4-100*.5,9:.03*40/20,
      11:.24*25*300/6,16:(50+100+100-2.5*24)*10,17:100000/(.75/2*5*500/6),18:.45,20:.97},
    'local-civil':{1:Math.max(1.4*50,1.2*50+1.6*5)*8**2/8,2:1350000/(3*150**2/4),
      3:Math.min(12000/4,400+16*150,2000),4:1000*300/1000,12:.0033*(600-200)/200,
      15:4*(400+600),17:.6*20*300/5,18:2550*400*(530-60/2)/1e6,19:8*3000*.2/10**2,20:400*400*600/200/1000}
  };
  for(const [key,values] of Object.entries(cases)){
    const [exam,subject]=key.split('-');
    for(const [number,value] of Object.entries(values)){
      const q=find(exam,subject,Number(number));
      assert.ok(Math.abs(numeric(q.options[q.answer])-value)<1e-8,q.id);
    }
  }
  const expressions=[
    ['national',6,{b:2,'σ_y':3},15*2**3*3],['national',10,{P:2,L:3,E:4,I:5},2*3**2/(16*4*5)],
    ['national',11,{},4/3],['national',19,{P:2,L:3,E:4,I:5},2*3**3/(8*4*5)],
    ['local',3,{D:12},5],['local',5,{},3*Math.sqrt(3)],['local',6,{L:12},2],
    ['local',7,{},3/4],['local',8,{h:4,L:8},.25],['local',12,{},10*Math.sqrt(3)],
    ['local',14,{},2/7],['local',20,{d:2,R:10},1/11]
  ];
  for(const [exam,n,context,expected] of expressions){
    const q=find(exam,'mechanics',n);
    const tree=q.content.options[q.answer].flat().find(t=>t.type==='equation').math;
    assert.ok(Math.abs(evaluate(tree,context)-expected)<1e-9,q.id);
  }
  assert.match(find('national','mechanics',11).options[2],/압축/);
  const q=find('local','civil',10);
  assert.match(q.options[q.answer],/^400/);
  assert.equal(evaluate(q.content.options[q.answer].flat().find(t=>t.type==='equation').math,{'π':Math.PI}),Math.PI**2);
});

test('national and local 2025 civil mocks share existing common questions and grade all five subjects',()=>{
  const subjects=['korean','english','history','mechanics','civil'];
  for(const exam of ['national','local']){
    const state=initialState();state.settings.trackId='civil-9';state.settings.year=2026;
    state.mock=makeMock(QUESTIONS,exam+'-9-2025',100,1000,subjects);
    assert.equal(state.mock.ids.length,100);
    assert.equal(new Set(state.mock.ids).size,100);
    for(let i=0;i<state.mock.ids.length;i++){
      const q=QUESTIONS.find(q=>q.id===state.mock.ids[i]);state.mock.answers[i]=q.answer;
      assert.ok(q.id.startsWith('official-2025-'+exam+'-'));
    }
    const result=grade(state,QUESTIONS,'2026-12-25');
    assert.equal(result.mock.scores.mechanics,100);assert.equal(result.mock.scores.civil,100);
  }
});
