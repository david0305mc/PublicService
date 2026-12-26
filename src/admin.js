import {hasTranscript,transcript,paperLink} from './transcript.js';
import {officialKey,keyLabel,reviewStatus} from './answer-key.js';
import { QUESTIONS, SUBJECTS,repository } from './data-browser.js';
import { notes } from './solutions.js';
import { getLibrary,loadLibrary,api } from './catalog.js';
import { extractRows,readKey,pdfText } from './importer.js';
import { verifiedReviews } from './law-atlas.js';
import { exams } from './tracks.js';

const $=id=>document.getElementById(id);
const esc=v=>String(v??'').replace(/[&<>"']/g,c=>'&#'+c.charCodeAt(0)+';');
const bank=new Map(QUESTIONS.map(q=>[q.id,q]));
const info=q=>[q.year,q.examName||'예제',SUBJECTS.find(s=>s.id===q.subjectId)?.name,q.number?q.number+'번':q.id].join(' ');
const notice=v=>$('notice').textContent=v;
const option=(a,b,c)=>`<option value="${esc(a)}" ${String(a)===String(c)?'selected':''}>${esc(b)}</option>`;
const field=(name,title,value='',type='text',required=true)=>`<label>${title}<input name="${name}" type="${type}" ${required?'required':''} value="${esc(value)}"></label>`;
const area=(name,title,value,required=true)=>`<label>${title}<textarea name="${name}" rows="3" ${required?'required':''}>${esc(value)}</textarea></label>`;
function fail(e){notice(e.message);alert(e.message);}
let picked;
function find(){
  const words=$('lookup').value.toLowerCase().split(/\s+/).filter(Boolean);
  const filter=$('status').value;
  const hits=QUESTIONS.filter(q=>{
    const r=q.review;
    const status=reviewStatus(q);
    if(filter && (status!==filter||filter==='none'&&!['law','admin','publiclaw','publicadmin'].includes(q.subjectId)))return false;
    const index=[q.id,info(q),q.text,q.prompt,q.unit,q.explanation,...q.options,...notes[q.id],r?.basis].join(' ').toLowerCase();
    return words.every(w=>index.includes(w));
  });
  $('count').textContent=hits.length+'개 일치 · 최대 100개 표시';
  $('hits').innerHTML=hits.slice(0,100).map(q=>`<button data-id="${q.id}">${esc(info(q))}<small>${esc(q.unit)} · ${q.review?'검토 완료':'출제 기준'}</small></button>`).join('');
}
function select(q) {
  if(!q) return;
  picked=q;
  const r=q.review;
  $('editor').innerHTML=`<h2>${esc(info(q))}</h2>
    ${hasTranscript(q)?paperLink(q)+transcript(q):`<pre>${esc(q.prompt)}\n${q.options.map((o,i)=>esc((i+1)+'. '+o)).join('\n')}</pre>`}
    <p>출제 당시 정답 ${keyLabel(officialKey(q))} · 버전 ${q.revision||0}
    ${q.sourceUrl?`<a href="${esc(q.sourceUrl)}" target="_blank" rel="noopener">문제</a> · <a href="${esc(q.answerSourceUrl)}" target="_blank" rel="noopener">최종정답</a>`:''}</p>
    <form id="revise">${field('unit','단원',q.unit)}${area('explanation','해설',q.explanation)}
    ${Array.from({length:q.options.length},(_,i)=>area('note'+i,(i+1)+'번 근거',notes[q.id][i]||'',notes[q.id].length>0)).join('')}
    <label>현행 판정<select name="answer">${[['','미검토'],['skip','채점 제외'],...q.options.map((_,i)=>[i,(i+1)+'번'])].map(([v,t])=>option(v,t,r?r.answer??'skip':'')).join('')}</select></label>
    ${field('checked','검토일',r?.checked,'date',false)}${field('url','법령·판례 근거 URL',r?.url,'url',false)}
    ${area('basis','변경 전후 비교 및 근거',r?.basis,false)}
    ${field('reason','이 버전의 수정 사유')}
    <label><input type="checkbox" required> 근거와 해설을 확인했습니다.</label>
    <button class="publish">수정본 게시</button></form>
    <details id="history"><summary>버전별 수정 이력</summary><div></div></details>`;
  $('history').ontoggle=async e=>{
    if(!e.target.open)return;
    try{
      const history=await api('admin/history?id='+q.id);
      e.target.querySelector('div').innerHTML=history.map(r=>`<article><b>v${r.revision} · ${esc(r.reason)}</b> ${esc(r.created)} UTC<pre>${esc(JSON.stringify(r.record,null,2))}</pre></article>`).join('');
    }catch(err){fail(err);}
  };
  $('revise').onsubmit=async e=>{
    e.preventDefault();
    const d=Object.fromEntries(new FormData(e.target));
    const review=d.answer===''?null:{answer:d.answer==='skip'?null:Number(d.answer),url:d.url,checked:d.checked,basis:d.basis};
    try {
      if(review&&(!d.url||!d.checked||!d.basis.trim())) throw Error('현행 판정에는 근거 주소, 검토일, 설명이 필요합니다.');
      const record={id:q.id,revision:q.revision||0,review,unit:d.unit,explanation:d.explanation,choiceNotes:q.options.map((_,i)=>d['note'+i])};
      if(record.choiceNotes.every(n=>!n.trim())) record.choiceNotes=[];
      else if(record.choiceNotes.some(n=>!n.trim())) throw Error('선지별 근거를 추가할 때는 모든 선지의 근거를 입력하세요.');
      await api('admin/save',{items:[record],verified:true,reason:d.reason});
      await refresh();select(bank.get(q.id));notice('수정본을 게시했습니다. 학습실을 새로 열면 반영됩니다.');
      $('notice').scrollIntoView();
    }catch(err){fail(err);}
  };
}
async function reports(){
  const items=await api('admin/reports');
  $('reports').innerHTML='<h2>제보 목록 · 미처리 우선</h2>'+ (items.map(r=>`<article><button data-id="${esc(r.question_id)}">${esc(r.question_id)}</button> ${esc(r.created)} UTC<p>${esc(r.message)}</p>
    ${r.resolved?'처리 완료 · '+esc(r.response):`<button data-resolve="${r.id}">처리 내용 기록</button>`}</article>`).join('')||'접수된 제보가 없습니다.');
}
function tab(name){
  document.querySelectorAll('[data-tab]').forEach(b=>{
    $(b.dataset.tab).hidden=b.dataset.tab!==name;
    b.setAttribute('aria-selected',String(b.dataset.tab===name));
  });
  if(name==='reports') reports().catch(fail);
}
document.onclick=async e=>{
  const {id,tab:name,resolve}=e.target.closest('button')?.dataset||{};
  if(name) tab(name);
  if(id) {tab('edit');select(bank.get(id));$('editor').scrollIntoView();}
  if(resolve) {
    const message=prompt('처리 결과를 입력하세요.');
    if(message)try{await api('admin/resolve',{id:Number(resolve),message});await reports();}catch(err){fail(err);}
  }
};
$('lookup').oninput=$('status').onchange=find;

function prepareImport(){
  $('meta').innerHTML=`<label>시행 시험<select name="examType">${Object.entries(exams).map(([id,t])=>option(id,t)).join('')}</select></label>
    <label>과목<select name="subjectId">${SUBJECTS.map(s=>option(s.id,s.name)).join('')}</select></label>
    ${field('examDate','시행일','','date')}${field('booklet','책형 · 미표기 시험은 비워두세요','','text',false)}${field('source','출제 기관')}${field('answerPublished','정답 공개일','','date')}
    ${field('sourceUrl','공식 문제 URL','','url')}${field('answerSourceUrl','최종 정답 URL','','url')}${field('license','이용 조건과 확인 근거')}`;
  for(const [id,out] of [['paper','raw'],['keys','answer-text']]) $(id).onchange=async e=>{
    const f=e.target.files[0];
    if(!f)return;
    try { $(out).value=await pdfText(f); if(!$(out).value.trim()) throw Error('텍스트를 찾지 못했습니다. 직접 입력해 주세요.'); }
    catch(err){fail(err);}
  };
}
function audit() {
  const rows=JSON.parse($('draft').value);
  const key=readKey($('answer-key').value,document.querySelector('[name=examType]').value==='hann'||document.querySelector('[name=examType]').value==='realtor-stage1'?5:4);
  if(!Array.isArray(rows)||!rows.length||rows.length>100||new Set(rows.map(r=>r.number)).size!==rows.length)throw Error('문항 수 또는 중복 번호를 확인하세요.');
  for(const r of rows) {
    if(!Number.isInteger(r.number)||r.number<1||key[r.number-1]===undefined||r.answer!==key[r.number-1]||![4,5].includes(r.options?.length))
      throw Error(r.number+'번 문항 번호·정답·보기 수를 확인하세요.');
    if(![r.prompt,...r.options].every(s=>typeof s==='string'&&s.trim()))throw Error(r.number+'번 본문과 보기를 확인하세요.');
  }
  $('audit-result').textContent=rows.length+'문항 정답 행과 일치 · 본문과 책형도 확인하세요.';
  return rows;
}
$('parse').onclick=()=>{
  const key=readKey($('answer-key').value,document.querySelector('[name=examType]').value==='hann'||document.querySelector('[name=examType]').value==='realtor-stage1'?5:4);
  const rows=extractRows($('raw').value);
  if($('draft').value&&!confirm('작성 중인 초안을 교체할까요?'))return;
  $('draft').value=JSON.stringify(rows.map(r=>({...r,answer:key[r.number-1]??null})),null,2);
  $('audit-result').textContent=rows.length+'문항 추출 · 누락과 보기 순서를 확인하세요.';
};
$('audit').onclick=()=>{try{audit();}catch(e){$('audit-result').textContent=e.message;}};
$('register').onsubmit=async e=>{
  e.preventDefault();
  try{
    const d=Object.fromEntries(new FormData(e.target));
    const booklet=Array.from(d.booklet.trim().normalize('NFC'),c=>c.codePointAt(0).toString(16)).join('-')||'unlabeled';
    const examId='added-'+d.examType+'-'+d.examDate+'-'+booklet;
    const items=audit().map(r=>({...r,...d,examId,id:examId+'-'+d.subjectId+'-'+r.number,revision:-1,year:Number(d.examDate.slice(0,4)),examName:exams[d.examType],review:null}));
    for(const r of items){
      if(r.choiceNotes?.length!==r.options.length || ![r.unit,r.explanation,...r.choiceNotes].every(v=>typeof v==='string'&&v.trim())){
        throw Error(r.number+'번 단원과 해설, 선지별 근거를 확인하세요.');
      }
    }
    await api('admin/save',{items,verified:true,reason:'최종정답 대조 후 신규 등록'});
    await refresh();tab('edit');select(bank.get(items[0].id));notice(items.length+'문항을 등록했습니다.');window.scrollTo(0,0);
  }catch(err){fail(err);}
};
async function refresh(){
  const {admin,items}=await getLibrary();
  if(!admin)throw Error('로그인한 사이트 소유자만 관리할 수 있습니다.');
  loadLibrary(items,bank);find();
}
async function init(){
  await repository.all();
  for(const [id,review] of Object.entries(verifiedReviews)) if(bank.has(id)) bank.get(id).review=review;
  await refresh();
  const {pages,version}=await (await fetch('/catalog/index.json')).json();
  const marker='gongbu:seed:'+version;
  let seeded=false;
  try{seeded=localStorage.getItem(marker)==='1';}catch{}
  if(!seeded){
    for(let page=0;page<pages;page++){
      notice('기본 문항 등록 중 · '+(page+1)+' / '+pages);
      await api('admin/seed',{page});
    }
    try{localStorage.setItem(marker,'1');}catch{}
  }
  $('desk').hidden=false;
  prepareImport();tab('edit');select(picked||QUESTIONS[0]);
  notice('문항 '+bank.size+'개 · 수정본은 검토 후 학습실에 바로 게시됩니다.');
}
init().catch(e=>notice(e.message));
