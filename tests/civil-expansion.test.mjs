import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {JSDOM} from 'jsdom';
import {civilBank} from '../src/civil-bank.js';
import {QUESTIONS} from '../src/data.js';
import {transcript} from '../src/transcript.js';
import {makeMock,grade} from '../src/training.js';
import {initialState} from '../src/learning.js';
import {approvedImages} from '../scripts/assets.mjs';
const registry=JSON.parse(readFileSync(new URL('../data/civil-papers.json',import.meta.url))).papers.filter(p=>[2024,2026].includes(p.year));
const find=(exam,year,subject,n)=>civilBank.find(q=>q.examType===exam&&q.year===year&&q.subjectId===subject&&q.number===n);

test('six added papers retain 120 final keys, text, graphical choices and honest review status',async()=>{
  const approved=new Set((await approvedImages()).map(a=>a.path));
  assert.equal(registry.length,6);
  let count=0,math=0,crops=0;
  for(const paper of registry){
    const rows=civilBank.filter(q=>q.examType===paper.examType&&q.year===paper.year&&q.subjectId===paper.subjectId);
    assert.equal(rows.length,20);assert.deepEqual(rows.map(q=>q.answer+1),paper.answers);
    for(const q of rows){
      count++;assert.equal(q.original.sha256,paper.sourceSha256);assert.equal(q.original.format,paper.sourceFormat);assert.equal(q.booklet,paper.booklet);
      const dom=JSDOM.fragment(transcript(q));
      assert.equal(dom.querySelectorAll('.paper-choices>li').length,4);assert.equal(dom.querySelectorAll('script,iframe,button button').length,0);
      assert.ok(!/[\ue000-\uf8ff]/u.test(dom.textContent),q.id+' unrendered PDF glyph');
      assert.equal(q.choiceNotes.length,4);assert.ok(q.choiceNotes.every(s=>s.length>10));assert.ok(q.solution.steps.length>=2);
      assert.equal(q.solution.expertReviewed,false);assert.equal(q.solution.currentStandardReviewed,false);
      for(const img of dom.querySelectorAll('img'))assert.ok(approved.has(img.getAttribute('src').slice(1)),q.id);
      math+=dom.querySelectorAll('math').length;crops+=dom.querySelectorAll('.equation-source').length;
    }
  }
  assert.equal(count,120);assert.equal(math,198);assert.ok(crops>=70);
  for(const [exam,year,n] of [['national',2024,13],['local',2024,9],['local',2026,12]]){
    const dom=JSDOM.fragment(transcript(find(exam,year,'mechanics',n)));assert.equal(dom.querySelectorAll('.paper-choices img').length,4);
  }
  const procedure=transcript(find('local',2024,'civil',20));for(const s of ['인장대 설치','긴장 후 고정','콘크리트 타설 및 양생','긴장재 절단'])assert.ok(procedure.includes(s));
  const ratio=transcript(find('national',2024,'mechanics',16));assert.ok(ratio.includes(' / '));
  assert.ok(transcript(find('national',2024,'civil',18)).includes('<mroot>'));
  const pdfRatio=find('local',2026,'mechanics',13);assert.equal(pdfRatio.content.prompt.flat().filter(t=>t.inline).length,1);
  assert.equal(find('local',2026,'civil',17).content.options.flat(2).filter(t=>t.reviewedPdfClip).length,2);
});

function number(text){
  const t=text.replace(/\s|,|차/g,'').replace(/[−－]/g,'-');const m=t.match(/^(-?\d+(?:\.\d+)?)(?:×10\^\((-?\d+)\))?$/);assert.ok(m,text);return Number(m[1])*10**Number(m[2]||0);
}
test('independent mechanics and design calculations match printed alternatives across new papers',()=>{
  const cases={
    'local-2026-mechanics':{1:6*4/3,2:13-3-2,4:200000*3*10**2/4,7:200-50*4,10:10-(10*2+4)/6,11:(2*10**2/8*1e6)/(200*500**2/6),13:5,17:8*5**2/8,19:30/((1e-5*40*5000-1)/5000),20:7*2/.7},
    'local-2026-civil':{7:Math.min(10000/4,400+16*100,3000),8:.25,9:.001*(560-200)/200,11:530*.0033/(.0033+.002),12:.85*20*1000*100/400,13:Math.min(150*400*400/200000,400/4),14:12*30/(34-3000/100),18:(50+3*80-3.5*22)*10,19:190-2*25+100**2/(4*100),20:400*.3},
    'national-2024-mechanics':{2:100/.5**2,8:(16*6/4*5/3)*5/(.1*200000)*1000,9:100000*(.0024-20e-6*(-30)),10:.5*55/(.8+.5*.6),11:(1-.2**2)*50/200000*1000,15:5*(900/3)/(900*2/3),17:50000*4000/(10**4/12)/1000,20:40/5},
    'national-2024-civil':{2:20/2**2,3:180-3*22+2*40**2/(4*50),4:4,6:1/(1-3000/(.75*20000)),7:2700/9*3*((3-.6)/2-.5),11:(300*80-400000/20)/100,14:.85*20*(.5*160*320)/400,15:(1400+1800)/2,16:75/.75,17:.75},
    'local-2024-mechanics':{2:(1/4)/(1/6),3:300000*1000/((3*40**2/4)*5)/(2*1.25)/1000,6:2,7:(50000*1000+40000*2000+70000*1000)/(200*200000),8:(.001/50)/(.1/500),13:4+8*(1-2/10),14:1.5*5/(.5*300),16:1/(100+3*100/3**3)*1000},
    'local-2024-civil':{1:1.5,7:.0033,9:15*(1+2/(1+50*.02)),12:200*400*500/100/1000,13:275*10,14:(80*10**2/8)/((.6*1.2**2/6)/(.6*1.2)+.3),18:1000*350/1000,19:(2*500+3*600)/5}
  };
  for(const [id,values] of Object.entries(cases)){
    const [exam,year,subject]=id.split('-');for(const [n,v] of Object.entries(values)){
      const q=find(exam,Number(year),subject,Number(n));assert.ok(Math.abs(number(q.options[q.answer])-v)<1e-7,q.id);
    }
  }
});

test('new civil mock sets share the existing common subjects and grade all 100 questions',()=>{
  const subjects=['korean','english','history','mechanics','civil'];
  for(const id of ['local-9-2026','national-9-2024','local-9-2024']){
    const m=makeMock(QUESTIONS,id,id.endsWith('2024')?100:110,1000,subjects);assert.equal(m.ids.length,100);
    assert.equal(new Set(m.ids).size,100);assert.equal((m.deadline-m.since)/1000,id.endsWith('2024')?6000:6600);
    for(const s of subjects)assert.equal(m.ids.filter(x=>QUESTIONS.find(q=>q.id===x).subjectId===s).length,20);
    m.answers=m.ids.map(id=>QUESTIONS.find(q=>q.id===id).answer);const state=initialState();state.mock=m;const result=grade(state,QUESTIONS,'2026-12-25');for(const s of subjects)assert.equal(result.mock.scores[s],100);
  }
});
