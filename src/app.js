import{programs,programOfTrack,programOfQuestion,paperSpec,profileOf,switchStudyProgram}from'./exam-engine.js';
import {renderQuestionText} from './media.js';
import {detailedSolution} from './detailed-solution.js';
import {parseBackup} from './backup.js';
import {officialKey,scoringKey,accepts,keyLabel,reviewStatus} from './answer-key.js';
import {articles,precedents,verifiedReviews} from './law-atlas.js';
import {oxBank} from './ox-bank.js';
import {api,getLibrary,loadLibrary} from './catalog.js';
import {exams,availableFor} from './tracks.js';
import {inkBar,setupInk} from './ink.js';
import {resolveQuestion,gradePractice,overview,sample,countBySubject,logMockTime} from './study.js';
import {checkOffline} from './offline.js';
import {watchServiceUpdate} from './service-update.js';
import {hasTranscript,transcript,paperLink} from './transcript.js';
import { notes, legalContext } from './solutions.js';
import { duration, timeOnDay, unionRanges } from './focus.js';
import { pull, push, readSnapshot, reconcile } from './sync.js';
import { grammar, cases, vocabulary, dailyWords } from './reference.js';
import { grade, makeMock, planFor, trends } from './training.js';
import { TRACKS, SUBJECTS, QUESTIONS, EXAM_NOTICE,repository } from './data-browser.js';
import {examRules} from './curriculum.js';
import {pinContent,incompatibleContent} from './content-store.js';
import { defaultFilters, filterQuestions } from './library.js';
import { STORAGE_KEY, dayKey, addDays, loadState, dueQuestions, recommendations, dailyPlan, applyAnswer, summary, subjectStats, unitStats } from './learning.js';

const icons = {
  book: '<path d="M12 6c-3-3-7-3-9-2v15c3-1 6 0 9 2 3-2 6-3 9-2V4c-2-1-6-1-9 2Zm0 0v15"/>',
  grid: '<rect x="3" y="3" width="7" height="7" rx="2"/><rect x="14" y="3" width="7" height="7" rx="2"/><rect x="3" y="14" width="7" height="7" rx="2"/><rect x="14" y="14" width="7" height="7" rx="2"/>',
  pen: '<path d="m16 3 5 5-12 12-6 1 1-6L16 3Zm-2 2 5 5M4 15l5 5"/>',
  repeat: '<path d="M20 8a8 8 0 0 0-14-2L3 9m0-6v6h6m-5 7a8 8 0 0 0 14 2l3-3m0 6v-6h-6"/>',
  chart: '<path d="M4 3v17h17M8 15v-4m5 4V6m5 9V9"/>',
  settings: '<path d="m9 3-1 3-3 1-2 4 2 2v4l4 2 3-1 3 1 4-2v-4l2-2-2-4-3-1-1-3H9Z"/><circle cx="12" cy="11" r="3"/>',
  arrow: '<path d="M4 12h16m-6-6 6 6-6 6"/>',
  chevron: '<path d="m9 5 7 7-7 7"/>',
  check: '<path d="m5 12 4 4L19 6"/>',
  close: '<path d="m6 6 12 12M6 18 18 6"/>',
  calendar: '<rect x="3" y="5" width="18" height="16" rx="3"/><path d="M7 3v4m10-4v4M3 11h18m-14 4h2m4 0h2"/>',
  clock: '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
  flame: '<path d="M12 3c1 5 6 6 6 11a6 6 0 0 1-12 0c0-3 2-5 3-6 0 3 1 4 2 4 2-2 2-5 1-9Z"/>',
  target: '<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="5"/><circle cx="12" cy="12" r="1"/>',
  spark: '<path d="m12 3 2.5 6.5L21 12l-6.5 2.5L12 21l-2.5-6.5L3 12l6.5-2.5L12 3Z"/>',
  language: '<path d="M3 5h11M8 3v2m-3 0c0 5 3 8 7 10M12 5c0 5-3 8-8 10m10 6 4-11 4 11m-6.5-4h5"/>',
  scale: '<path d="M12 3v18m-5 0h10M4 6h16M6 6l-4 8h8L6 6Zm12 0-4 8h8l-4-8Z"/>',
  building: '<path d="m3 8 9-5 9 5H3Zm2 0v10m7-10v10m7-10v10M3 21h18M3 18h18"/>',
  bookmark: '<path d="M6 3h12v18l-6-4-6 4V3Z"/>',
  search: '<circle cx="10" cy="10" r="7"/><path d="m15 15 6 6"/>',
  info: '<circle cx="12" cy="12" r="9"/><path d="M12 11v6m0-11v1"/>',
  leaf: '<path d="M20 3C9 2 3 8 5 15s16 4 15-12ZM5 21 16 9"/>',
  download: '<path d="M12 3v12m-5-5 5 5 5-5M4 16v5h16v-5"/>',
};
const icon = (name, cls = '') => `<svg class="icon ${cls}" width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${icons[name] || icons.book}</svg>`;
const esc = value => String(value ?? '').replace(/[&<>"']/g, c => ({ '&':'&amp;', '<':'&lt;', '>':'&gt;', '"':'&quot;', "'":'&#39;' }[c]));
// Access itself can throw when browser storage is blocked.
let storage;
try { storage = window.localStorage; } catch { storage = null; }
let state = loadState(storage);

let storageWarning = false;
let view = ['today','practice','review','insights'].includes(location.hash.slice(1)) ? location.hash.slice(1) : 'today';
let filters = defaultFilters();
let reviewTab = 'due';
let practiceTab = 'papers';
let toastTimer;
let settingsReturnFocus;
const app = document.querySelector('#app');

let taking = false;
let weekly = false;
let mistakesSubject = 'all';
let mistakesUnit = '';
const bank = new Map(QUESTIONS.map(q => [q.id,q]));
for(const [id,review] of Object.entries(verifiedReviews)) if(bank.has(id))bank.get(id).review=review;
const examNames = new Map(QUESTIONS.filter(q => q.examId).sort((a,b) => b.examDate.localeCompare(a.examDate)).map(q=>[q.examId,`${q.year} ${q.examName}`]));
const missedPool = () => questions().filter(q => state.progress[q.id]?.correct === false);
const prefs={current:localValue('gb:current')!=='0',batch:localValue('gb:batch')==='1',dark:localValue('gb:dark')==='1'};
let admin=false;
let drill=null;
let drillSubject='all',drillUnit='';
const linked=[...articles,...precedents];
function theme() {
  document.documentElement?.classList.toggle('night',prefs.dark);
}
theme();
function utilityPanel() {
  if(programOfTrack(currentTrack())==='realtor')return `<div class="reader-options"><button type="button" data-action="switch-batch" aria-pressed="${prefs.batch}">채점 · ${prefs.batch?'모아서':'즉시'}</button><button type="button" data-action="offline">오프라인 준비 확인</button><span id="offline-result" role="status"></span></div><p class="grade-note">공인중개사 1차 공식 기출 · 5지선다 · 출제 당시 법령·판례 기준. 자체 해설 초안이며 전문 감수·현행 법령 전체 검토 전입니다. 보류 문항은 수록하지 않습니다.</p>`;
  if(programOfTrack(currentTrack())==='hann')return `<div class="reader-options"><button type="button" data-action="switch-batch" aria-pressed="${prefs.batch}">채점 · ${prefs.batch?'모아서':'즉시'}</button><button type="button" data-action="offline">오프라인 준비 확인</button><span id="offline-result" role="status"></span></div><p class="grade-note">심화 공식 기출 · 문항별 배점 적용 · 자체 해설 초안 · 전문 감수 전. 기본 시험은 수록하지 않습니다.</p>`;
  const reviewed=questions().filter(q=>q.kind==='official' && q.review);
  const count=status=>reviewed.filter(q=>reviewStatus(q)===status).length;
  return `<div class="reader-options">
    <button type="button" data-action="switch-batch" aria-pressed="${prefs.batch}">채점 · ${prefs.batch?'모아서':'즉시'}</button>
    <button type="button" data-action="switch-current" aria-pressed="${prefs.current}">${prefs.current?'검토된 현행 기준 우선':'출제 당시 기준'}</button>
    <button type="button" data-action="offline">오프라인 준비 확인</button>
    <span id="offline-result" role="status"></span>
    </div>
    <p class="grade-note">${reviewed.length?`<b>내 직렬 현행 검토 ${reviewed.length}문항</b> · 유지 ${count('same')} · 변경 ${count('new')} · 채점 제외 ${count('skip')}<br>`:''}${prefs.current?'현행 검토일과 변경 근거가 있는 문제에만 반영합니다. 미검토 문제와 모의고사는 출제 당시 기준입니다.':'일반 학습을 시작하기 전에 채점 방식을 선택하세요. 모의고사는 공식 정답으로 일괄 채점합니다.'}</p>`;
}
function legalPanel() {
  const all=new Set(questions().filter(q=>q.kind==='official').map(q=>q.id));
  const data=linked.filter(a=>a.ids.some(id=>all.has(id)));
  const count=data.filter(a=>a.law).length;
  const laws=[...new Set(data.map(a=>a.law).filter(Boolean))];
  return `<details open class="panel study-tool atlas"><summary>법령·판례 · 관련 조문 ${count}개 · 판례 ${data.length-count}건</summary>
    <p>수록 조문·판례와 직접 연결한 기출만 집계합니다. 전문과 개정 이력은 국가법령정보센터에서 확인하세요.</p>
    <div class="tool-row"><select id="atlas-filter" aria-label="법령별 보기"><option value="">전체</option><option value="fav">북마크</option><option value="case">판례</option>${laws.map(l=>`<option>${esc(l)}</option>`).join('')}</select></div>
    ${data.map(a=>`<article data-ref="${a.id}" data-law="${esc(a.law||'case')}">
      <button class="ref-link" data-action="law-item" data-id="${a.id}">${esc([a.law,a.article,a.title].filter(Boolean).join(' '))}</button>
      <small>연결 기출 ${a.ids.filter(id=>all.has(id)).length}문항${marked(a.id)?' · ★':''}</small></article>`).join('')}
    <p><a href="https://kornorms.korean.go.kr/" target="_blank" rel="noopener">국립국어원 한국어 어문 규범</a></p>
  </details>`;
}
const marked=id=>state.bookmarks.includes('ref-'+id);
function openRef(id) {
  const a=linked.find(item=>item.id===id);
  if(!a)return;
  const dlg=document.querySelector('#reader-dialog');
  const lines=(a.text||a.holding).split(/\n|(?<=다\.)\s+/).filter(Boolean);
  dlg.innerHTML=`<div class="dialog-header"><b>${esc(a.law||'판례 읽기')} ${esc(a.article)}</b>
    <button class="icon-button" data-action="dismiss" aria-label="닫기">${icon('close')}</button></div>
    <h2>${esc(a.title)}</h2><p>${a.issue?esc(a.issue):a.checked?'원문 발췌 · '+esc(a.checked)+' 확인':'학습 요약'}</p>
    <div class="reader-options"><button data-action="ref-star" data-id="${id}" aria-pressed="${marked(id)}">${marked(id)?'★ 저장됨':'☆ 북마크'}</button>
    ${a.url?`<a href="${esc(a.url)}" target="_blank" rel="noopener">원문 열기</a>`:''}</div>
    <p>아래 문장을 눌러 밑줄을 표시하거나 지울 수 있어요.</p>
    ${lines.map((s,i)=>`<button data-action="underline" class="ref-line" aria-pressed="${marked(id+'-'+i)}" data-id="${id}-${i}">${esc(s)}</button>`).join('')}
    <h3>함께 볼 기출</h3>${questions().filter(q=>q.kind==='official'&&a.ids.includes(q.id)).map(q=>`<button class="key-row" data-action="ref-practice" data-id="${q.id}">${sourceLabel(q)} · ${esc(q.unit)}</button>`).join('')}`;
  if(!dlg.open)dlg.showModal();
}
function citation(q) {
  const related=linked.filter(a=>a.ids.includes(q.id));
  return `<div class="cite">${related.map(a=>`<button data-action="law-item" data-id="${a.id}">${esc(a.law?a.law+' '+a.article:a.title)}</button>`).join('')}
    ${q.subjectId==='korean'&&/어문|맞춤법|표준|띄어쓰기|사이시옷|발음/.test(q.unit+q.explanation)?'<a href="https://kornorms.korean.go.kr/" target="_blank" rel="noopener">국립국어원 어문 규범 원문</a>':''}</div>`;
}
function reviewNotice(q){
  const r=q.review;
  if(q.voided)return '<div class="change-law"><strong>공식 최종정답 없음</strong><p>성적과 오답 통계에 포함하지 않습니다.</p></div>';
  if(!r)return q.acceptedAnswers?`<div class="change-law"><strong>공식 복수정답 · ${keyLabel(officialKey(q))}</strong><p>이 중 하나를 선택하면 정답입니다.</p></div>`:'';
  return `<div class="change-law"><strong>출제 당시 ${keyLabel(officialKey(q))} · 현행 검토 ${r.answer===null?'채점 제외':(r.answer+1)+'번'}</strong><p>${esc(r.basis)}</p><a href="${esc(r.url)}" target="_blank" rel="noopener">${esc(r.checked)} 검토 · 근거 원문</a></div>`;
}
function reportForm(id) {
  const dlg=document.querySelector('#reader-dialog');
  dlg.innerHTML=`<div class="dialog-header"><h2>오류 제보</h2><button class="icon-button" data-action="dismiss" aria-label="닫기">${icon('close')}</button></div>
    <p>${sourceLabel(bank.get(id))} · ${esc(bank.get(id).unit)}</p>
    <label>오류가 있는 부분과 수정 의견<textarea id="report-body" rows="5" maxlength="1500" placeholder="개인정보는 입력하지 마세요."></textarea></label>
    <p>문항 번호와 의견이 관리자에게 전달됩니다.</p><button data-action="send-report" class="btn primary" data-id="${id}">제보 보내기</button>`;
  dlg.showModal();
}
function oxChoices(){
  const ids=new Set(questions().map(q=>q.id));
  return oxBank.filter(o=>ids.has(o.questionId)).map(o=>({...o,q:bank.get(o.questionId)}));
}
function oxPanel(){
  const choices=oxChoices();
  const pool=choices.filter(o=>drillSubject==='all'||o.q.subjectId===drillSubject);
  const units=[...new Set(pool.map(o=>o.q.unit))].sort();
  const size=pool.filter(o=>!drillUnit||o.q.unit===drillUnit).length;
  if(!choices.length)return '';
  return `<section class="panel study-tool ox-panel"><h2>기출 선지 O/X</h2>
    <p>출제 당시 기준으로 재구성한 ${choices.length}개 지문 · 선택 범위에서 최대 10개씩 무작위로 출제해요.</p>
    <div class="tool-row"><select id="ox-subject" aria-label="O/X 과목"><option value="all">전체 과목</option>${subjects().filter(s=>choices.some(o=>o.q.subjectId===s.id)).map(s=>`<option value="${s.id}" ${s.id===drillSubject?'selected':''}>${s.name}</option>`).join('')}</select>
    <select id="ox-unit" aria-label="O/X 단원"><option value="">전체 단원</option>${units.map(u=>`<option ${u===drillUnit?'selected':''}>${esc(u)}</option>`).join('')}</select>
    <button class="btn primary" data-action="ox-start" ${!size?'disabled':''}>${Math.min(10,size)}문제 시작</button>
    <button class="text-link" data-action="ox-errors">틀린 지문 복습</button></div></section>`;
}
function oxDialog() {
  const dlg=document.querySelector('#reader-dialog');
  const item=drill.pool[drill.index];
  const answered=drill.answer!==null;
  dlg.innerHTML=`<div class="dialog-header"><h2>선지 O/X · ${Math.min(drill.index+1,drill.pool.length)} / ${drill.pool.length}</h2><button class="icon-button" data-action="dismiss" aria-label="닫기">${icon('close')}</button></div>
    ${item?`<p>${sourceLabel(item.q)} · ${esc(item.q.unit)} · 출제 당시 기준</p><h3>${esc(item.statement)}</h3>
      <div class="ox-buttons">${['O','X'].map((v,i)=>`<button data-action="ox-pick" ${answered?'disabled':''} data-value="${v}" class="${answered&&item.answer===!i?'key':''}">${v}</button>`).join('')}</div>
      ${answered?`<b>${drill.answer===item.answer?'정답입니다.':'오답입니다.'} 정답 ${item.answer?'O':'X'}</b><p>${esc(item.reason)}</p>${actionButton('계속','ox-next')}`:''}`:
    `<h3>${drill.pool.length}문항 중 ${drill.correct}문항 정답</h3><p>틀린 지문은 복습 목록에서 다시 풀 수 있어요.</p>${actionButton('새 세트','ox-start')}`}`;
  if(!dlg.open)dlg.showModal();
}
function subjectRecord(pool) {
  return `<section class="panel study-tool"><h2>첫 풀이와 회독</h2>
  <p>회독은 해당 과목의 채점 가능한 기출을 한 번씩 풀 때마다 늘어요. 첫 풀이 기준 오답을 따로 복습할 수 있어요.</p>
  ${subjects().map(s=>{
    const group=pool.filter(q=>!q.voided&&(!prefs.current||q.review?.answer!==null)&&q.subjectId===s.id&&q.kind==='official');
    const r=overview(state,group);
    return `<article class="record-row">${badge(s)}<span>첫 정답률 ${percent(r.first)} · ${r.total}/${group.length}문항 · ${r.rounds}회독</span>
    <button class="text-link" data-action="first-missed" data-subject="${s.id}" ${!r.missed.length?'disabled':''}>첫 오답 ${r.missed.length}개</button></article>`;
  }).join('')}</section>`;
}
function toggleMark(id){
  state.edits['star:'+id]=Date.now();
  state.bookmarks=state.bookmarks.includes(id)?state.bookmarks.filter(k=>k!==id):[...state.bookmarks,id];
  save();
}
function ownAction(action,button) {
  const {id}=button.dataset;
  const dialog=document.querySelector('#reader-dialog');
  if(action.startsWith('switch-')){
    const flag=action.slice(7);
    prefs[flag]=!prefs[flag];
    try{storage.setItem('gb:'+flag,prefs[flag]?'1':'0');}catch{}
    theme();render();return true;
  }
  if(action==='offline'){
    const el=document.querySelector('#offline-result');
    button.disabled=true;el.textContent='확인 중…';
    checkOffline()
      .then(()=>el.textContent='전체 학습 자료의 오프라인 저장을 확인했습니다. 원본 PDF는 인터넷 연결이 필요합니다.')
      .catch(e=>el.textContent=e.message).finally(()=>button.disabled=false);
    return true;
  }
  if(action==='dismiss'){dialog.close();return true;}
  if(action==='report'){reportForm(id);return true;}
  if(action==='send-report'){
    const message=document.querySelector('#report-body').value.trim();
    if(!message)return alert('수정 의견을 입력하세요.')||true;
    button.disabled=true;
    api('report',{id,message}).then(()=>{dialog.close();toast('제보를 접수했습니다.');}).catch(e=>alert(e.message)).finally(()=>button.disabled=false);
    return true;
  }
  if(action==='law-item'){openRef(id);return true;}
  if(action==='ref-practice'){dialog.close();startSession([bank.get(id)],'판례와 기출');return true;}
  if(action==='ref-star'||action==='underline'){
    toggleMark('ref-'+id);
    button.setAttribute('aria-pressed',String(marked(id)));
    if(action==='ref-star'){
      button.textContent=marked(id)?'★ 저장됨':'☆ 북마크';
      const ref=document.querySelector('[data-ref="'+id+'"]');
      if(ref){
        const count=ref.querySelector('small');
        count.textContent=count.textContent.replace(' · ★','')+(marked(id)?' · ★':'');
        ref.hidden=document.querySelector('#atlas-filter')?.value==='fav'&&!marked(id);
      }
    }
    return true;
  }
  if(action==='ox-start'||action==='ox-errors'){
    const src=oxChoices().filter(o=>(drillSubject==='all'||o.q.subjectId===drillSubject)&&(!drillUnit||o.q.unit===drillUnit));
    const pool=sample(src.filter(o=>action==='ox-start'||state.bookmarks.includes('wrong-'+o.id)));
    if(!pool.length){toast('선택한 범위에 복습할 지문이 없습니다.');return true;}
    drill={pool,index:0,answer:null,correct:0};oxDialog();return true;
  }
  if(action==='ox-pick'){
    if(drill.answer!==null)return true;
    const o=drill.pool[drill.index];
    drill.answer=button.dataset.value==='O';
    const correct=drill.answer===o.answer;
    if(correct)drill.correct++;
    const key='wrong-'+o.id;
    if(state.bookmarks.includes(key)===correct)toggleMark(key);
    oxDialog();return true;
  }
  if(action==='ox-next'){drill.index++;drill.answer=null;oxDialog();return true;}
  if(action==='first-missed'){
    startSession(overview(state,questions().filter(q=>q.subjectId===button.dataset.subject&&q.kind==='official'&&(!prefs.current||q.review?.answer!==null))).missed,'첫 오답 복습');return true;
  }
  if(action==='set-start'){
    const n=Number(document.querySelector('#set-size').value);
    const pool=filteredQuestions();
    const wanted=n||pool.length;
    startSession(button.dataset.shuffle?sample(pool,wanted):pool.slice(0,wanted),'단원 학습');return true;
  }
  if(action==='set-again'||action==='set-errors'){
    const {ids,results}=state.session;
    startSession(ids.filter((v,i)=>action==='set-again'||(!results[i].correct&&!results[i].excluded)).map(v=>bank.get(v)),action==='set-again'?'단원 점검':'세트 오답');return true;
  }
  return false;
}

function trackOptions(programId=programOfTrack(currentTrack())){
  return TRACKS.filter(t=>programOfTrack(t)===programId).map(t=>{
    const ids=[...t.subjectIds];
    if(!t.source && (examRules.historyQuestionYears.includes(state.settings.year) || state.settings.historyPractice))ids.push(examRules.historySubjectId);
    const count=ids.filter(id=>QUESTIONS.some(q=>q.kind==='official'&&q.subjectId===id&&availableFor({...t,subjectIds:ids},q))).length;
    return `<option value="${t.id}" ${t.id===state.settings.trackId?'selected':''} ${count?'':'disabled'}>${t.grade} ${t.name} · ${count?count+'/'+ids.length+'과목':'자료 준비 중'}</option>`;
  }).join('');
}
function trackNote(){
  const track=currentTrack();
  const missing=track.subjectIds.filter(id=>!questions().some(q=>q.kind==='official'&&q.subjectId===id));
  return missing.length?`<p class="grade-note">현재 공통 과목 중심으로 학습합니다. 미수록 · ${missing.map(id=>subject(id).name).join(', ')}</p>`:'';
}
function questionPool(t,include){
  const native=QUESTIONS.filter(q=>programOfQuestion(q)===programOfTrack(t)&&availableFor(t,q));
  if(!include)return native;
  const units=new Set(native.filter(q=>q.kind==='official').map(q=>q.subjectId+':'+q.unit));
  const items=[...native];
  for (const q of QUESTIONS) {
    if(programOfQuestion(q)!==programOfTrack(t)||availableFor(t,q)) continue;
    const sub=t.source?q.subjectId:(examRules.subjectAliases[q.subjectId]||q.subjectId);
    const mapped=sub===q.subjectId?q:{...q,subjectId:sub,originalSubject:q.subjectId};
    if(availableFor(t,mapped,true,units))items.push(mapped);
  }
  return items;
}
function hydrate(items){
  loadLibrary(items,bank);
  for (const q of items) if(q.examId)examNames.set(q.examId,q.year+' '+q.examName);
  TRACKS.forEach(t=>{ t.available=QUESTIONS.some(q=>q.kind==='official'&&availableFor(t,q)); });
  if(!TRACKS.some(t=>t.available&&t.id===state.settings.trackId))state.settings.trackId=TRACKS[0].id;
}
async function startup(){
  if('serviceWorker' in navigator && (location.protocol==='https:' || ['localhost','127.0.0.1'].includes(location.hostname))){watchServiceUpdate(navigator.serviceWorker,document,()=>{save();location.reload();});navigator.serviceWorker.register('/sw.js').catch(()=>{});}
  try { hydrate(JSON.parse(localValue('gongbu:library')||'[]')); }catch{hydrate([]);}
  render();scheduleSync(100);
  tick();setInterval(()=>{tick();updateTimer();},1000);
  setInterval(()=>{if(!document.hidden)scheduleSync(100);},60000);
  if(!location.origin?.startsWith('https:'))return;
  try {
    const data=await getLibrary();admin=data.admin;
    hydrate(data.items);
    try{storage.setItem('gongbu:library',JSON.stringify(data.items));}catch{toast('추가 문항은 온라인에서만 볼 수 있습니다.');}
    if(!document.querySelector('dialog[open]') && (view==='today'||(data.items.length && view!=='session' && !taking && !document.querySelector('input:focus,select:focus'))))render();
  }catch{/* The verified local catalog is available even offline. */}
}

function mockAnswer(id,i) {
  const q=bank.get(id);
  const picked=state.mock.answers[i];
  return `<details class="result-item"><summary class="key-row">${i+1}. ${subject(q.subjectId).name} · 내 답 ${picked===null?'미응답':picked+1} / 정답 ${q.voided?'없음 · 제외':keyLabel(officialKey(q))} ${q.voided?'':accepts(q,picked)?'✓':'✕'}</summary>
    <div class="answer-feedback">
      <b>${sourceLabel(q)} · ${esc(q.unit)}</b>
      ${hasTranscript(q)?paperLink(q)+transcript(q):`<p>${esc(q.prompt)}</p><ol>${q.options.map(o=>`<li>${esc(o)}</li>`).join('')}</ol>`}
      <p class="explanation-label">공:부 자체 ${notes[q.id].length?'학습':'핵심'} 해설 · 출제 당시 기준</p><p>${esc(q.explanation)}</p>
      ${reviewNotice(q)}${choiceNotes(q,picked,false)}
      <button class="btn secondary" data-action="single" data-id="${id}">이 문제 다시 풀기</button>
    </div></details>`;
}

function examOptions(full) {
  const order=mockSubjects(full);
  return [...examNames].filter(([id])=>{try{paperSpec(QUESTIONS,id,order);return true;}catch{return false;}})
    .map(([id,name])=>`<option value="${id}">${esc(name)}</option>`).join('');
}
function mockSubjects(full) {
  if(currentTrack().profileId)return [...currentTrack().subjectIds];
  const professional=currentTrack().subjectIds.filter(id=>![...examRules.mockCommonSubjects,examRules.mockHistorySubject].includes(id));
  return [...examRules.mockCommonSubjects,...(full?[examRules.mockHistorySubject]:[]),...professional];
}
const supportsMock=()=>!!currentTrack().profileId||examRules.mockTrackIds.includes(currentTrack().id);
function examMinutes(id) {
  const fixed=profileOf(QUESTIONS.find(q=>q.examId===id))?.minutes;if(fixed)return fixed;
  const year=QUESTIONS.find(q=>q.examId===id)?.year;
  return examRules.mockPaperRules.find(r=>(r.fromYear===undefined||year>=r.fromYear)&&(r.throughYear===undefined||year<=r.throughYear))?.minutes||100;
}
function mockPanel() {
  const m=state.mock;
  if (m && !m.finished) return `<section class="panel study-tool"><h2>${examNames.get(m.examId)} 모의고사 진행 중</h2><p>${m.paused?'일시정지 중 · 남은 시간 '+duration(m.remaining):'화면을 닫아도 제한 시간이 흐릅니다.'}</p>${actionButton('시험 계속하기','mock-resume')}</section>`;
  if(!supportsMock())return '<p class="grade-note">현재 직렬의 모의고사 자료를 준비하고 있습니다. 과목별 세트를 이용할 수 있어요.</p>';
  const isHann=programOfTrack(currentTrack())==='hann',isRealtor=programOfTrack(currentTrack())==='realtor';
  const options=examOptions(true);
  const scoreIds=m?.finished?Object.keys(m.scores):[];
  const times=m?.finished?countBySubject(m,QUESTIONS):{};
  return `<section class="panel study-tool"><h2>실전 모의고사 · ${currentTrack().name}</h2>
    <p>${isRealtor?'1차 2과목 각 40문항 · 100분 · 과목별 문항당 2.5점. 각 과목 40점 이상이고 평균 60점 이상일 때 합격 기준에 도달합니다. 학습용 결과이며 실제 합격을 인증하지 않습니다.':isHann?'심화 공식 50문항 · 80분 · 문항별 1~3점 · 총 100점. 80점 이상 1급, 70점 이상 2급, 60점 이상 3급입니다. 아래 등급은 학습용 모의 결과입니다.':'5과목 실전은 선택한 직렬의 과목으로 구성한 100문항입니다. 2024년까지는 100분, 2025년부터는 110분입니다. 4과목 연습에서는 한국사를 뺍니다. 공식 정답이 없는 문제는 빼고 과목별 100점으로 환산합니다.'}</p>
    ${options?`<div class="tool-row"><select aria-label="모의고사 유형" id="mock-mode"><option value="full">${isRealtor?'1차 실전 · 80문항':isHann?'심화 실전 · 50문항':'5과목 실전 · 100문항'}</option>${isHann||isRealtor?'':'<option value="short">4과목 연습 · 80문항</option>'}</select>
    <select aria-label="모의고사 회차" id="mock-paper">${options}</select>
    <select aria-label="제한 시간" id="mock-duration" disabled>${(isRealtor?[100]:isHann?[80]:examRules.allowedMockMinutes).map(n=>`<option value="${n}" ${n===110?'selected':''}>${n}분</option>`).join('')}</select>
    ${actionButton('시험 시작','mock-start')}</div>`:'<p class="grade-note">전체 문항 검토가 끝난 회차를 준비 중입니다. 현재 수록된 문항은 과목별 학습에서 풀 수 있습니다.</p>'}
    ${m?.finished ? `<hr>${isRealtor&&m.assessment?'<p class="grade-note">'+(m.assessment.passed?'합격 기준 도달':'합격 기준 미달')+' · 학습용 결과'+(m.assessment.failedSubjects.length?' · 과락: '+m.assessment.failedSubjects.map(id=>subject(id).name).join(', '):'')+'</p>':''}${isHann?'<p class="grade-note">총점 '+m.totalScore+'점 · '+(m.credential||'인증 기준 미달')+' 수준 · 학습용 결과</p>':''}<h3>최근 결과 · ${examNames.get(m.examId)} · 평균 ${(Object.values(m.scores).reduce((a,b)=>a+b,0)/scoreIds.length).toFixed(1)}점</h3>
      ${scoreIds.map(id=>`<div class="record-row">${badge(subject(id))} <b>${m.scores[id]}점</b><span>${m.times?duration(times[id]||0):'시간 미기록'}</span></div>`).join('')}
      <p>목표 ${state.settings.targetScore}점 · 미응답 ${m.answers.filter(a=>a===null).length}개 · 채점 제외 ${m.voided?.length||0}개</p>
      ${m.missed.length?actionButton('오답·미응답 다시 풀기','mock-retry'):''}<details><summary>내 답과 정답 비교 · 해설</summary>${m.ids.map(mockAnswer).join('')}</details>` : ''}</section>`;
}
function examView() {
  const m=state.mock, q=bank.get(m.ids[m.index]);
  return `<div class="mock-bar"><strong id="clock"></strong><span>${m.index+1} / ${m.ids.length} · 미응답 ${m.answers.filter(a=>a===null).length}</span><button data-action="mock-pause" class="text-link">일시정지</button>${actionButton('제출','mock-submit')}</div>
    <section class="panel study-tool"><h2>${subject(q.subjectId).name} · ${sourceLabel(q)}</h2>
    ${inkBar(q.id)}${paperLink(q)}<div class="ink-area" data-id="${q.id}">${questionBody(q)}<canvas></canvas></div>
    <div class="answer-options ${hasTranscript(q)?'number-options':''}">${q.options.map((o,i)=>`<button data-action="mock-pick" data-i="${i}" class="answer-option ${m.answers[m.index]===i?'selected':''}" aria-pressed="${m.answers[m.index]===i}"><span class="option-number">${i+1}</span>${hasTranscript(q)?'':esc(o)}</button>`).join('')}</div>
    <div class="tool-row">${actionButton('이전','mock-move',m.index===0?'disabled':`data-i="${m.index-1}"`,'secondary')}${m.index<m.ids.length-1?actionButton('다음','mock-move',`data-i="${m.index+1}"`):actionButton('시험 제출','mock-submit')}</div>
    <details><summary>답안지 · 번호를 눌러 이동</summary><div class="omr">${m.answers.map((a,i)=>`<button class="${a===null?'':'filled'}" data-action="mock-move" data-i="${i}">${i+1}<br>${a===null?'–':'①②③④⑤'[a]}</button>`).join('')}</div></details></section>`;
}
function tick() {
  const m=state.mock;
  if (!m || m.finished || m.paused) return;
  const seconds=Math.max(0,Math.ceil((m.deadline-Date.now())/1000));
  const el=document.querySelector('#clock');
  if (el) el.textContent=Math.floor(seconds/60)+':'+String(seconds%60).padStart(2,'0');
  if (!seconds) finishMock();
}
let finishingMock=false;
function finishMock() {
  const mock=state.mock;if(!mock||mock.finished)return;
  if(incompatibleContent(mock,bank).length){mock.remaining=Math.max(0,mock.deadline-Date.now());mock.paused=true;taking=true;save();render();return;}
  if(repository.missing(mock.ids).length){
    if(finishingMock)return;finishingMock=true;
    repository.ensure(mock.ids).then(()=>{finishingMock=false;if(state.mock===mock)finishMock();}).catch(e=>{finishingMock=false;mock.remaining=Math.max(0,mock.deadline-Date.now());mock.paused=true;save();toast(e.message);});return;
  }
  logMockTime(state.mock);
  state=grade(state,QUESTIONS,dayKey(new Date(Math.min(Date.now(),state.mock.deadline))));
  taking=false; practiceTab='mock'; save(); navigate('practice'); toast('모의고사 채점을 완료했어요.');
}
function mistakes() {
  const wrong=missedPool();
  const subset=wrong.filter(q=>mistakesSubject==='all'||q.subjectId===mistakesSubject);
  const items=subset.filter(q=>!mistakesUnit||q.unit===mistakesUnit);
  return `<section class="panel study-tool"><h2>오답노트 · ${items.length}문항</h2><p>최근에 틀린 문제만 모았어요. 맞히면 목록에서 빠집니다.</p><div class="tool-row">
    <select id="mistake-subject" aria-label="오답 과목"><option value="all">전체 과목</option>${subjects().map(s=>`<option value="${s.id}" ${s.id===mistakesSubject?'selected':''}>${s.name}</option>`).join('')}</select>
    <select id="mistake-unit" aria-label="오답 단원"><option value="">전체 단원</option>${[...new Set(subset.map(q=>q.unit))].map(u=>`<option ${mistakesUnit===u?'selected':''}>${esc(u)}</option>`).join('')}</select>
    ${items.length?actionButton('오답 반복 풀기','retry'):''}</div>${items.length?`<details><summary>문제 목록 보기</summary>${questionRows(items)}</details>`:''}</section>`;
}
function planPanel(recommended) {
  const {remaining,days,pace}=planFor(state,questions().filter(q=>!prefs.current||q.review?.answer!==null));
  const {review,weak,regular,plan}=recommended;
  const title=days===null?'시험일 미설정':days>0?'D−'+days:days===0?'D-day':'시험일 경과';
  const lead=weak[0];
  const words=dailyWords(questions(),state.progress,dayKey());
  const weakUnit=lead && unitStats(state,questions().filter(q=>q.subjectId===lead.subjectId&&q.unit===lead.unit))[0];
  const rows=[
    ['review','복습',review,review.length?'기한이 지난 문제부터 다시 풀어요.':'오늘 남은 계획에 복습이 없어요.'],
    ['weak','약점 보강',weak,lead?`${subject(lead.subjectId).name} · ${lead.unit}${weakUnit?` · 정답률 ${weakUnit.accuracy}%`:' · 과목 보강'}`:'오답과 확신도를 보고 추천해요.'],
    ['regular','새 문제',regular,'과목별로 새 문제를 골고루 풀어요.']
  ];
  return `<div class="today-tools"><section class="panel routine"><div class="section-heading">
    <h2>맞춤 학습 순서</h2><button class="text-link" data-action="settings">${title} · 목표 ${state.settings.targetScore}점</button></div>
    ${plan.length?rows.filter(([, ,pool])=>pool.length).map(([key,name,pool,note])=>`
      <button class="routine-row" data-action="plan-part" data-part="${key}"><span class="stat-icon ${key==='review'?'peach':key==='weak'?'blue':'green'}">${icon(key==='review'?'repeat':key==='weak'?'target':'pen')}</span>
      <span><strong>${name}</strong><small>${esc(note)}</small></span><b>${pool.length}문항</b></button>`).join(''):'<p>지금은 예정된 문제가 없습니다. 원하는 과목을 자유롭게 풀어 보세요.</p>'}
    <p>미학습 기출 ${remaining}문항 · ${days>0?`시험 전날까지 매일 새 기출 ${pace}문항이 필요해요.`:days===0?'오늘은 오답 위주로 점검해 보세요.':'시험일을 정하면 필요한 하루 분량을 알려드려요.'}</p>
    <div class="tool-row">${pace?actionButton('시험일 맞춤 '+pace+'문항','pace','','secondary'):''}
    ${supportsMock()?`<button class="text-link" data-action="practice-tab" data-tab="mock">모의고사 ${state.mock&&!state.mock.finished?'계속하기':'회차 선택'}</button>`:''}</div>
    <details class="why daily-words"><summary>오늘의 영어 기출 어휘 · ${words.length}개</summary>
      <p>틀리거나 헷갈린 문항의 어휘부터 보여 드려요. 단어를 눌러 뜻을 확인해 보세요.</p>
      <div class="word-grid">${words.map(v=>`<details><summary>${esc(v.word)}</summary>${esc(v.meaning)}<br><button class="text-link" data-action="single" data-id="${v.id}">기출 풀기</button></details>`).join('')}</div>
    </details>
    <details class="why"><summary>추천 기준 보기</summary><p>오늘 푼 문항을 제외하고 복습일이 지난 문제를 먼저 배정해요. 과목·단원별 최근 12회에서 확실한 정답은 1점, 불확실한 정답은 0.6점, 오답은 0점으로 보아 목표에 못 미치는 단원을 우선해요. 시험일이 가까워지면 남은 계획의 최대 절반을 새 문제에 배정해요.</p></details>
    </section>${focusPanel()}</div>`;
}

const CLOCK_KEY=STORAGE_KEY+':clock';
const AUTO_KEY=STORAGE_KEY+':sync';
const RESTORE_KEY=STORAGE_KEY+':before-import';
function localValue(key) {
  try { return storage?.getItem(key) || ''; } catch { return ''; }
}
let started=Number(localValue(CLOCK_KEY)) || 0;
let lastCheckpoint=Date.now();
let currentDay=dayKey();
let pickedDay=currentDay;
function rangesNow(now=Date.now()) {
  return started ? unionRanges(state.focus,[[started,now]]) : state.focus;
}
function checkpoint(now=Date.now()) {
  if (!started) return;
  state.focus=rangesNow(now);
  lastCheckpoint=now;
  save();
}
function toggleTimer() {
  if (started) {
    checkpoint();
    started=0;
  } else {
    started=lastCheckpoint=Date.now();
  }
  try {storage.setItem(CLOCK_KEY,String(started));}
  catch {toast('이 기기에서는 새로고침하면 타이머가 중지됩니다.');}
  updateTimer();
  if (view==='today') render();
}
function updateTimer() {
  const now=Date.now();
  if (started && now-lastCheckpoint>=30000) {
    checkpoint(now);
    if (view==='today' && !document.querySelector('dialog[open]')) {
      const panel=document.querySelector('.focus-panel');
      if (panel && !panel.contains(document.activeElement)) panel.outerHTML=focusPanel();
    }
  }
  const days=dayKey();
  if (days!==currentDay && !document.querySelector('dialog[open]')) {
    currentDay=pickedDay=days;
    if (view==='today') render();
  }
  const text=duration(timeOnDay(rangesNow(now),days));
  for (const el of document.querySelectorAll('[data-elapsed]')) el.textContent=text;
  for (const el of document.querySelectorAll('[data-action="focus"]')) {
    el.setAttribute('aria-pressed',String(!!started));
    el.querySelector('b').textContent=started?'일시정지':text==='00:00:00'?'시작':'이어하기';
  }
}
function focusPanel() {
  const ranges=rangesNow();
  const days=Array.from({length:35},(_,i)=>addDays(dayKey(),i-34));
  const daysCount=days.map(d=>{
    const count=new Set(state.attempts.filter(a=>a.day===d).map(a=>a.questionId)).size;
    const time=timeOnDay(ranges,d);
    return {d,count,time,level: Math.min(4,Math.ceil(4*Math.max(count/state.settings.dailyGoal,time/3600000)))};
  });
  const selected=daysCount.find(row=>row.d===pickedDay)||daysCount.at(-1);
  return `<section class="panel focus-panel"><div class="section-heading"><h2>오늘 순공 시간</h2>${icon('clock')}</div>
    <div class="focus-control"><strong data-elapsed>${duration(daysCount.at(-1).time)}</strong>
      <button class="btn primary" data-action="focus" aria-pressed="${!!started}"><b>${started?'일시정지':daysCount.at(-1).time?'이어하기':'시작'}</b></button></div>
    <p>${started?'창을 닫아도 측정돼요. 쉴 때는 일시정지하세요.':'공부를 시작할 때 눌러 주세요. 모의고사 제한 시간과 별개예요.'}</p>
    <div class="grass-head"><b>최근 5주</b><span>출석 ${daysCount.filter(r=>r.level).length}일</span></div>
    <div class="grass">${daysCount.map(({d,count,time,level})=>`<button class="level-${level}" aria-label="${dateLabel(d)} · ${count}문항 · ${duration(time)}" aria-pressed="${d===selected.d}" data-action="focus-day" data-day="${d}"></button>`).join('')}</div>
    <p class="day-record">${dateLabel(selected.d)} · ${selected.count}문항 · <span ${selected.d===dayKey()?'data-elapsed':''}>${duration(selected.time)}</span></p>
    <small>일일 문항 목표나 순공 1시간에 가까울수록 진해져요.</small>
  </section>`;
}

function chartPanel(){
  const order=subjects().map(s=>s.id);
  const data=trends(state.attempts,questions(),weekly,dayKey(),order);
  return `<section class="panel study-tool"><div class="section-heading"><h2>과목별 성적 변화</h2>${actionButton(weekly?'일별 보기':'주별 보기','change-period','','secondary')}</div><p>${weekly?'오늘부터 7일씩 묶은 최근 7주':'최근 7일'} · 정답률(%)과 풀이 횟수 · — 기록 없음</p>
  <div class="table-scroll"><table><thead><tr><th>기간</th>${data.map(d=>`<th title="${d.start} ~ ${d.end}">${d.end.slice(5)}${weekly?'까지':''}</th>`).join('')}</tr></thead><tbody>
  ${order.map((id,i)=>`<tr><th>${subject(id).name}</th>${data.map(d=>`<td><b>${d.scores[i]??'—'}</b><div class="trend" style="width:${d.scores[i]??0}%;background:${subject(id).color}"></div></td>`).join('')}</tr>`).join('')}
  <tr><th>풀이 횟수</th>${data.map(d=>`<td>${d.count}</td>`).join('')}</tr></tbody></table></div></section>`;
}
function validateMock(){
  const m=state.mock;
  if (!m) return;
  if (!examNames.has(m.examId) || !m.ids.every(id=>bank.get(id)?.examId===m.examId) ||
      (m.finished && (!m.missed.every(id=>m.ids.includes(id)) ||
       !Object.keys(m.scores).every(id=>subject(id)&&Number.isFinite(m.scores[id])) || Object.keys(m.scores).length!==new Set(m.ids.map(id=>bank.get(id).subjectId)).size))) state.mock=null;
}
validateMock();
// Publish a separate checkpoint. Never replace a device's active question
// during background reconciliation. A completed set clears the checkpoint.
let lastSession=JSON.stringify(state.session);
function save() {
  const snapshot=JSON.stringify(state.session);
  if(lastSession!==snapshot){
    lastSession=snapshot;
    state.handoffAt=Math.max(Date.now(),state.handoffAt+1);
    state.handoff=state.session && state.session.index<state.session.ids.length ? JSON.parse(snapshot) : null;
  }
  try { if (!storage) throw new Error('Storage unavailable'); storage.setItem(STORAGE_KEY, JSON.stringify(state)); storageWarning=false; scheduleSync(); }
  catch { storageWarning = true; toast('저장 공간을 사용할 수 없습니다. 기록을 백업해 주세요.'); }
}
function toast(message) {
  const el = document.querySelector('#toast'); el.textContent = message; el.classList.add('visible');
  clearTimeout(toastTimer); toastTimer = setTimeout(() => el.classList.remove('visible'), 3500);
}
function subjects() { const ids=new Set(questions().map(q=>q.subjectId));return SUBJECTS.filter(s=>ids.has(s.id)); }
function currentTrack() { return TRACKS.find(t => t.id === state.settings.trackId && t.available) || TRACKS[0]; }
function questions() {
  const t=currentTrack();
  const items=questionPool(t,state.settings.includeOther);
  if(!t.source && (examRules.historyQuestionYears.includes(state.settings.year)||state.settings.historyPractice)) {
    items.push(...QUESTIONS.filter(q=>q.subjectId==='history'&&examRules.sharedHistorySources.includes(q.examType)));
  }
  return items;
}
function subject(id) { return SUBJECTS.find(s => s.id === id); }
function dateLabel(key) { const date = new Date(`${key}T12:00:00`); return `${date.getMonth() + 1}월 ${date.getDate()}일`; }
function formatDue(key) { return key <= dayKey() ? '오늘 복습' : key === addDays(dayKey(), 1) ? '내일' : dateLabel(key); }
function sourceLabel(q) { if(programOfQuestion(q)==='hann')return `제${q.round}회 심화 · ${q.number}번 · ${q.points}점`;return q.kind === 'official' ? `${q.examType?.endsWith("7")&&!currentTrack().source?.endsWith('7')?"고난도 · ":""}${q.year} ${esc(q.examName)} · ${q.booklet?esc(q.booklet)+'책형 ':''}${q.number}번` : '학습 예제'; }
function sourceBlock(q) {
  if (q.kind !== 'official') return `<div class="question-source">${icon('info')}${esc(q.source)} · 실제 기출 문항이 아닙니다.</div>`;
  return `<div class="official-source"><div>${icon('check')}${esc(q.source)} 출제 · ${sourceLabel(q)}</div><p>${q.examDate} 시행 · ${q.answerPublished} 공개 최종정답 기준</p><div class="source-links"><a href="${esc(q.questionPdf)}${q.questionPdf.startsWith('/exams/')?'#page='+q.page:''}" target="_blank" rel="noopener noreferrer">${q.questionPdf.startsWith('/exams/')?'문제 원본 PDF':'문제 원본 공고'} ↗</a><a href="${esc(q.answerPdf)}" target="_blank" rel="noopener noreferrer">최종정답표 ↗</a><a href="${esc(q.sourceUrl)}" target="_blank" rel="noopener noreferrer">문제 공고 ↗</a><a href="${esc(q.answerSourceUrl)}" target="_blank" rel="noopener noreferrer">최종정답 공고 ↗</a></div><small>${programOfQuestion(q)==='hann'?'국사편찬위원회 원문 · 무료 학습 목적 제공. 공:부 자체 해설 초안이며 전문 감수 전입니다.':'문제는 출제 당시 법령·판례 기준입니다. 해설과 단원 분류는 공:부에서 자체 작성했습니다.'}</small></div>`;
}
function percent(value) { return value === null ? '—' : `${value}%`; }
function actionButton(text, action, extra = '', style = 'primary') { return `<button class="btn ${style}" data-action="${action}" ${extra}>${text}${icon('arrow')}</button>`; }
function badge(s) { return `<span class="subject-badge" style="--subject:${s.color};--tint:${s.tint}">${s.name}</span>`; }
function heading(kicker, title, text, right = '') { return `<div class="page-heading"><div><p class="eyebrow">${kicker}</p><h1 tabindex="-1">${title}</h1><p class="subtitle">${text}</p></div>${right}</div>`; }
function empty(title, text, action = '', glyph = 'leaf') { return `<div class="empty-state"><span class="empty-icon">${icon(glyph)}</span><h3>${title}</h3><p>${text}</p>${action}</div>`; }

let contentError='';
let contentLoading=false;
function neededContent(){
  if(taking&&state.mock)return state.mock.ids;
  if(view==='session'&&state.session)return state.session.ids;
  if(view==='practice'&&practiceTab==='mock'&&state.mock?.finished)return state.mock.ids;
  if(view==='review')return [...new Set([...Object.keys(state.progress),...state.bookmarks])].filter(id=>bank.has(id));
  return [];
}
function render() {
  const required=neededContent();
  const active=taking?state.mock:view==='session'?state.session:null;
  if(active&&incompatibleContent(active,bank).length){
    app.innerHTML='<main class="panel"><h1>문항 내용이 업데이트되었습니다</h1><p>정답이나 보기가 변경되어 이전 답안으로 채점하지 않습니다. 저장한 답안·오답·북마크는 유지됩니다. 학습 목록에서 새 세트를 시작해 주세요.</p><button data-action="content-back">학습 목록으로</button></main>';return;
  }
  if(repository.missing(required).length){
    app.innerHTML='<main class="panel" aria-busy="'+!contentError+'"><h1>학습 자료 '+(contentError?'확인 필요':'불러오는 중')+'</h1><p role="status">'+esc(contentError||'선택한 과목과 연도의 문제·해설을 준비하고 있습니다.')+'</p>'+(contentError?'<button data-action="content-retry">다시 시도</button>':'')+'<button data-action="content-back">학습 목록으로</button></main>';
    if(!contentLoading&&!contentError){contentLoading=true;repository.ensure(required).catch(e=>{contentError=e.message;}).finally(()=>{contentLoading=false;render();});}
    return;
  }
  contentError='';
  const focused = document.activeElement;
  const focusAction = focused?.dataset?.action;
  const focusData = focused?.dataset ? { ...focused.dataset } : null;
  const pool = questions();
  // A session can include optional subjects outside the current track.
  if (state.session && (!state.session.ids.length || !state.session.ids.every(id=>bank.has(id)))) { state.session = null; save(); }
  const stats = summary(started?{...state,focus:rangesNow()}:state, pool);
  const navs = [['today','grid','오늘의 공부'], ['practice','pen','문제 풀이'], ['review','repeat','자동 복습'], ['insights','chart','약점 분석']];
  app.innerHTML = `<aside class="sidebar"><a class="brand" href="#today" aria-label="공부 홈"><span class="brand-icon">${icon('book')}</span><span>공<span class="brand-colon">:</span>부<small>나의 합격 루틴</small></span></a><button class="track-picker" data-action="settings"><span class="track-symbol">${esc(currentTrack().grade.replace("급", ""))}</span><span><strong>${esc(currentTrack().grade)} ${esc(currentTrack().name)}</strong><small>${state.settings.year}년 준비 중</small></span>${icon('chevron')}</button><p class="nav-label">MY STUDY</p><nav aria-label="주요 메뉴">${navs.map(([id, glyph, label]) => `<a href="#${id}" class="nav-item ${view === id ? 'active' : ''}" ${view === id ? 'aria-current="page"' : ''}>${icon(glyph)}<span>${label}</span>${id === 'review' && stats.due.length ? `<span class="nav-count">${stats.due.length}</span>` : ''}</a>`).join('')}</nav><div class="sidebar-bottom"><div class="encouragement">${icon('leaf')}<p>조금씩, 꾸준히.<br><strong>합격에 가까워지는 매일</strong></p><span class="tiny-line"></span><small>오늘의 나를 응원해요.</small></div><button class="nav-item settings-nav" data-action="settings">${icon('settings')}학습 설정</button><div class="profile"><span class="avatar">${esc(state.settings.name.slice(0, 1))}</span><div><strong>${esc(state.settings.name)}님</strong><small>나만의 속도로, 끝까지</small></div><span class="online-dot"></span></div></div></aside><div class="workspace"><header class="topbar"><div class="mast"><button data-action="settings" class="due-pill">${deadlineText()}</button><button data-action="switch-dark" class="theme-btn" aria-label="다크 모드 전환">${prefs.dark?'라이트':'다크'}</button></div><span class="breadcrumb">나의 학습 공간 <span>/</span> <strong>${view === 'session' ? '학습 중' : navs.find(n => n[0] === view)?.[2]}</strong></span><div class="topbar-right"><button class="timer-mini" data-action="focus" aria-label="순공 타이머" aria-pressed="${!!started}">${icon('clock')} <span data-elapsed></span> <b></b></button><button class="local-pill" data-action="settings" data-cloud>${esc(cloudLabel)}</button><button class="avatar avatar-button" data-action="settings" aria-label="학습 설정 열기">${esc(state.settings.name.slice(0, 1))}</button></div></header><main id="main">${view === 'today' ? dashboard(stats) : view === 'practice' ? practiceView() : view === 'review' ? reviewView() : view === 'insights' ? insightsView(stats) : sessionView()}${storageWarning ? '<div class="storage-warning" role="alert">학습 기록이 저장되지 않고 있습니다. 학습 설정에서 기록을 백업해 주세요.</div>' : ''}<footer><span>공:부 <span class="footer-dot">·</span> 매일 쌓이는 합격의 가능성</span><span>학습 자료 <span class="footer-dot">·</span> 기출 ${pool.filter(q => q.kind === 'official').length} · 예제 ${pool.filter(q => q.kind === 'sample').length}문항</span></footer></main></div><dialog id="reader-dialog" aria-label="학습 도구"></dialog><dialog id="settings-dialog" aria-labelledby="settings-title"></dialog>`;
  setupInk(storage,toast);
  const trackLabel = `${currentTrack().grade} ${currentTrack().name}`;
  document.querySelector('.track-picker strong').textContent = trackLabel;
  updateTimer();
  if (focusAction) {
    const replacement = [...document.querySelectorAll('[data-action]')].find(el => el.dataset.action === focusAction && Object.entries(focusData).every(([key, value]) => el.dataset[key] === value));
    if (replacement && !replacement.disabled) replacement.focus({ preventScroll:true });
  }
}

function dashboard(stats) {
  const recommended=recommendations(state,questions().filter(q=>!prefs.current||q.review?.answer!==null));
  const plan=recommended.plan;
  const rate = Math.min(100, Math.round(stats.todayCount / state.settings.dailyGoal * 100));
  const week = Array.from({ length: 7 }, (_, i) => addDays(dayKey(), i - 6));
  const todayText = new Intl.DateTimeFormat('ko-KR', { year:'numeric', month:'long', day:'numeric', weekday:'long' }).format(new Date());
  const hasSession = state.session && state.session.index < state.session.ids.length;
  const dueInPlan = plan.filter(q => state.progress[q.id]).length;
  const daysLeft = state.settings.targetDate ? Math.ceil((new Date(`${state.settings.targetDate}T00:00:00`) - new Date(`${dayKey()}T00:00:00`)) / 86400000) : null;
  return `${heading('YOUR DAILY ROUTINE', `${esc(state.settings.name)}님, 오늘도 한 걸음 더.`, '오늘의 계획과 공부 시간을 한곳에서 확인하세요.', `<div class="date-pill">${icon('calendar')}${todayText}</div>`)}
  ${state.handoff && state.handoff.ids.every(id=>bank.has(id)) && JSON.stringify(state.handoff)!==JSON.stringify(state.session)
    ? `<div class="resume-banner"><span>다른 기기 · ${esc(state.handoff.label)} ${state.handoff.index+1}/${state.handoff.ids.length}문항</span>
       <button class="text-link" data-action="handoff">여기서 이어 풀기</button></div>` : ''}
  ${trackNote()}${!localValue("gb:setup")?'<div class="setup-call"><b>어떤 시험을 준비하세요?</b><button class="text-link" data-action="settings">직렬과 시험일 선택</button></div>':''}
  <section class="hero"><div class="hero-copy"><span class="hero-eyebrow"><span class="live-dot"></span>오늘의 학습 플랜</span><h2>${stats.todayCount >= state.settings.dailyGoal ? '오늘의 목표를 해냈어요.<br>꾸준한 나에게 박수를!' : '오늘 남은 목표<br>'+(state.settings.dailyGoal-stats.todayCount)+'문항'}</h2><p>${plan.length ? `복습 ${dueInPlan}문항과 새로운 문제 ${plan.length - dueInPlan}문항을 준비했어요.` : stats.todayCount >= state.settings.dailyGoal ? '더 공부하고 싶다면 과목별 문제 풀이를 이어가세요.' : '새 문제를 모두 만났어요. 배운 내용을 다시 다져보세요.'}<br>${hasSession?'진행 중인 학습을 이어갈 수 있어요.':'최근 오답과 확신도를 반영했어요.'}</p>${hasSession ? actionButton('이어서 공부하기','resume') : plan.length ? actionButton('오늘의 공부 시작','daily') : actionButton('문제 더 풀기','navigate','data-view="practice"')}<span class="hero-footnote">${icon('clock')}${plan.length ? `${plan.length}문항 · 약 ${plan.length * 2}분` : '매일의 꾸준함이 가장 큰 실력이에요'}</span></div><div class="hero-art" aria-hidden="true"><div class="orbit orbit-one"></div><div class="orbit orbit-two"></div><span class="art-star star-one">✧</span><span class="art-star star-two">✦</span><div class="floating-check">${icon('check')}</div><div class="art-notebook"><div class="notebook-top">ONE STEP EVERY DAY</div><div class="notebook-lines"><i></i><i></i><i></i></div><div class="notebook-check">${icon('check')}오늘도, 차근차근</div><div class="notebook-spine"></div></div><div class="art-book book-bottom"></div><div class="art-pencil"></div><div class="art-leaf leaf-one"></div><div class="art-leaf leaf-two"></div></div></section>
  <section class="stat-grid" aria-label="학습 요약"><article class="stat-card"><span class="stat-icon green">${icon('target')}</span><div><p>오늘 푼 문제</p><strong>${stats.todayCount}<small> / ${state.settings.dailyGoal}문항</small></strong></div><span class="stat-hint">오늘의 목표</span></article><article class="stat-card"><span class="stat-icon peach">${icon('repeat')}</span><div><p>복습할 문제</p><strong>${stats.due.length}<small>문항</small></strong></div><a class="stat-link" href="#review" aria-label="자동 복습으로 이동">${icon('chevron')}</a></article><article class="stat-card"><span class="stat-icon blue">${icon('chart')}</span><div><p>누적 정답률</p><strong>${percent(stats.accuracy)}</strong></div><span class="stat-hint">${stats.attempts.length}회 풀이 기준</span></article><article class="stat-card"><span class="stat-icon yellow">${icon('flame')}</span><div><p>연속 학습</p><strong>${stats.streak}<small>일째</small></strong></div><span class="stat-hint">${stats.streak ? '좋은 흐름이에요' : '오늘부터 차곡차곡'}</span></article></section>
  ${planPanel(recommended)}
  <div class="dashboard-columns"><div class="main-column"><section class="panel subject-panel"><div class="section-heading"><div><h2>과목별 학습</h2><p>한 과목씩, 빈틈없이 실력을 채워요.</p></div><a href="#practice" class="text-link">전체 보기 ${icon('chevron')}</a></div><div class="subject-list">${subjects().map(s => { const data = subjectStats(state, questions(), s.id); return `<button class="subject-row" data-action="subject" data-subject="${s.id}"><span class="subject-icon" style="--subject:${s.color};--tint:${s.tint}">${icon(s.icon)}</span><span class="subject-description"><strong>${s.name}</strong><small>${s.description}</small></span><span class="subject-progress"><span><b>${data.studied}</b> / ${data.total}문항</span><span class="progress-track"><i style="width:${data.studied / data.total * 100}%;background:${s.color}"></i></span></span><span class="row-arrow">${icon('arrow')}</span></button>`; }).join('')}</div><div class="sample-notice">${icon('info')}공식 기출 ${questions().filter(q => q.kind === 'official').length}문항 · 예제는 별도 표시됩니다.</div></section>
  <section class="panel week-panel"><div class="section-heading"><div><h2>차곡차곡 쌓인 일주일</h2><p>많이 하는 하루보다, 계속하는 매일.</p></div><span class="legend"><i></i>풀이 문항 수</span></div><div class="week-chart">${week.map(day => { const count = new Set(stats.attempts.filter(a => a.day === day).map(a => a.questionId)).size; const max = Math.max(state.settings.dailyGoal, ...week.map(d => new Set(stats.attempts.filter(a => a.day === d).map(a => a.questionId)).size)); return `<div class="chart-day ${day === dayKey() ? 'is-today' : ''}"><span class="chart-count">${count}</span><div class="bar-space"><span class="chart-bar ${count ? '' : 'zero'}" style="height:${count ? Math.max(5, count / max * 100) : 3}%"></span></div><span class="chart-label">${day === dayKey() ? '오늘' : ['일','월','화','수','목','금','토'][new Date(`${day}T12:00:00`).getDay()]}</span></div>`; }).join('')}</div></section></div>
  <aside class="right-column"><section class="panel goal-panel"><div class="section-heading"><h2>오늘의 목표</h2><button class="icon-button" data-action="settings" aria-label="일일 목표 변경">${icon('settings')}</button></div><div class="goal-ring" style="--progress:${rate * 3.6}deg"><div><strong>${rate}<small>%</small></strong><span>${stats.todayCount >= state.settings.dailyGoal ? '목표 달성!' : '오늘도 할 수 있어요'}</span></div></div><div class="goal-caption"><span>학습한 문제</span><strong>${stats.todayCount} <small>/ ${state.settings.dailyGoal}문항</small></strong></div><div class="goal-note">${icon('spark')}${rate >= 100 ? '오늘의 약속을 지켰네요. 멋져요!' : '한 문제부터 시작해도 괜찮아요.'}</div></section>
  <section class="panel review-preview"><div class="section-heading"><h2>잊기 전에, 한 번 더</h2><span class="soft-icon">${icon('repeat')}</span></div><p>헷갈렸던 문제를 다시 만나면<br>기억은 더 단단해져요.</p>${stats.due.length ? `<div class="review-number"><strong>${stats.due.length}</strong>문항이 기다려요</div>${actionButton('복습 시작하기','start-due','','secondary')}` : `<div class="no-review">${icon('check')}오늘 예정된 복습이 없어요</div><a class="text-link" href="#review">복습 일정 확인 ${icon('arrow')}</a>`}</section>
  <div class="exam-card"><span class="exam-tag">MY NEXT CHAPTER</span><strong>${esc(currentTrack().grade)} ${esc(currentTrack().name)}</strong><p>${state.settings.year}년, 합격을 향한 여정</p>${daysLeft === null ? '<button data-action="settings" class="text-link">목표 시험일 설정하기 '+icon('arrow')+'</button>' : `<span class="d-day">${daysLeft > 0 ? `D − ${daysLeft}` : daysLeft === 0 ? 'D-DAY' : `D + ${Math.abs(daysLeft)}`}</span>`}<span class="exam-decoration" aria-hidden="true">↗</span></div></aside></div>`;
}

function filteredQuestions() {
  let pool=filterQuestions(questions(),filters,state);
  if(filters.law==='all-reviewed')pool=pool.filter(q=>q.review);
  if(filters.law==='new'||filters.law==='skip')pool=pool.filter(q=>reviewStatus(q)===filters.law);
  if(filters.law==='multiple')pool=pool.filter(q=>q.acceptedAnswers);
  if(filters.law==='pending')pool=pool.filter(q=>q.kind==='official'&&!q.review&&!q.voided&&['admin','law','publicadmin','publiclaw'].includes(q.subjectId));
  if(filters.latest)pool=pool.filter(q=>q.year>=2025&&['english','korean'].includes(q.subjectId));
  if(filters.first)pool=overview(state,pool).missed;
  return pool;
}
function deadlineText() {
  const {days}=planFor(state,[]);
  return days===null?'D-day 설정':days===0?'D-day':days>0?'D−'+days:'D+'+Math.abs(days);
}
function questionRows(pool, mode = 'practice') {
  return pool.map(q => { const s = subject(q.subjectId); const p = state.progress[q.id]; return `<article class="question-row"><div class="question-row-main">${badge(s)}<span class="question-unit">${esc(q.unit)}</span><h3>${esc(q.prompt.split('\n')[0])}</h3><div class="question-meta"><span class="${q.kind === 'official' ? 'official-label' : ''}">${sourceLabel(q)}${q.voided?' · 정답 없음':q.review?(q.review.answer===null?' · 현행 채점 제외':reviewStatus(q)==='same'?' · 현행 확인':' · 정답 변경'):q.acceptedAnswers?' · 복수정답':''}</span><span>·</span><span>${mode === 'review' && p ? `다음 복습 ${formatDue(p.due)}` : !p ? '아직 풀지 않은 문제' : p.correct ? p.confidence === 'sure' ? '최근 정답 · 확실함' : '최근 정답 · 복습 필요' : '최근 오답'}</span></div></div><div class="question-row-actions"><button class="icon-button bookmark-button ${state.bookmarks.includes(q.id) ? 'marked' : ''}" data-action="bookmark" data-id="${q.id}" aria-label="${state.bookmarks.includes(q.id) ? '즐겨찾기 해제' : '즐겨찾기 추가'}" aria-pressed="${state.bookmarks.includes(q.id)}">${icon('bookmark')}</button><button class="btn small secondary" data-action="single" data-id="${q.id}">풀기 ${icon('arrow')}</button></div></article>`; }).join('');
}
function references(){
  const words=questions().filter(q=>vocabulary(q).length);
  return `<section class="panel study-tool references"><h2>과목별 핵심 정리</h2>
    <details><summary>영어 기출 단어장 · ${words.length*4}개 보기</summary><p>표현을 눌러 뜻을 확인하세요.</p>
    ${words.map(q=>`<article><button data-action="single" data-id="${q.id}" class="text-link">${sourceLabel(q)} 풀기 ↗</button>
    <div class="word-grid">${vocabulary(q).map(v=>`<details><summary>${esc(v.word)}</summary>${esc(v.meaning)}</details>`).join('')}</div></article>`).join('')}</details>
    <details><summary>국어 문법 · ${grammar.length}개 개념</summary>${grammar.map(([term,note])=>`<article><strong>${term}</strong><p>${note}</p></article>`).join('')}</details>
    <details><summary>행정법 판례와 법령 확인</summary><p>출제 당시 판례의 쟁점입니다. 개정 조문과 시행일은 국가법령정보센터의 현행법령과 연혁을 대조하세요.</p>
    ${cases.map(([term,note,law,keyword])=>`<article><strong>${term}</strong><p>${note}</p><div class="tool-row"><a class="text-link" target="_blank" rel="noopener" href="https://www.law.go.kr/법령/${encodeURIComponent(law)}">${law} ↗</a><button class="text-link" data-action="case-study" data-term="${keyword}">관련 기출</button></div></article>`).join('')}</details></section>`;
}
function choiceNotes(q,selected,allowExtra=true) {
  const context=legalContext(q);
  const words=vocabulary(q);
  const official=officialKey(q);
  const rows=notes[q.id].map((reason,i)=>{
    const status=official.includes(i)?'출제 당시 정답':i===selected?'내 답':'';
    return `<li class="${official.includes(i)?'key':i===selected?'mine':''}"><span>${i+1}</span>
      <div>${status?`<strong>${status}${i===selected&&official.includes(i)?' · 내 답':''}</strong> `:''}
      ${words[i]?`<b>${esc(words[i].word)} · ${esc(words[i].meaning)}</b><br>`:''}${esc(reason)}</div></li>`;
  });
  const related=allowExtra&&!state.session.batch && questions().some(v=>!state.session.ids.includes(v.id)&&v.unit===q.unit&&v.subjectId===q.subjectId);
  return `${detailedSolution(q)}${rows.length?`<h3>선지별 해설</h3><ol class="reasons">${rows.join('')}</ol>`:''}
    ${context?`<div class="law-check"><b>관련 법령 확인</b>
      ${context.updated?'<p>2026년 지방직 행정학 20번에서는 국가결산보고서를 재정경제부장관이 기획예산처장관과 감사원에 제출합니다. 옛 기획재정부장관의 업무별 이관을 구분하세요. <a href="/exams/local-2026-admin.pdf#page=2" target="_blank" rel="noopener">2026년 원문</a></p>':''}
      <p>해설은 출제 당시 기준입니다. 국가법령정보센터에서 현행 조문과 연혁을 비교하세요.</p>
      ${context.links.map(name=>`<a target="_blank" rel="noopener noreferrer" href="https://www.law.go.kr/법령/${encodeURIComponent(name)}">${esc(name)}</a>`).join(' ')}</div>`:''}
    ${citation(q)}
    ${related?`<button class="text-link more-unit" data-action="queue-related" data-id="${q.id}">${esc(q.unit)} 유사 문제 추가</button>`:''}`;
}

function resultPage(pool,start=0) {
  const end=start+40;
  return questionRows(pool.slice(start,end))+(pool.length>end
    ? '<button class="btn secondary" data-action="show-more" data-start="'+end+'">다음 '+Math.min(40,pool.length-end)+'문항 더 보기</button>'
    : '');
}

function practiceView() {
  if(taking && state.mock && !state.mock.finished) return examView();
  const exam=state.mock&&!state.mock.finished;
  const tabs=[['papers','기출문제',paperPanel]];
  if(oxChoices().length)tabs.push(['ox','선지 O/X',oxPanel]);
  if(exam||supportsMock()){
    tabs.push(['mock',exam?'모의고사 진행 중':'모의고사',mockPanel]);
  }
  const ids=new Set(questions().map(q=>q.id));
  if(linked.some(a=>a.ids.some(id=>ids.has(id))))tabs.push(['laws','법령·판례',legalPanel]);
  if(questions().some(q=>['korean','english','law'].includes(q.subjectId)))tabs.push(['reference','핵심 정리',references]);
  if(!tabs.some(t=>t[0]===practiceTab))practiceTab='papers';
  const active=tabs.find(t=>t[0]===practiceTab);
  return `${heading('PRACTICE', '문제 풀이', currentTrack().grade+' '+currentTrack().name+' · 공식 기출 '+questions().filter(q=>q.kind==='official').length.toLocaleString('ko-KR')+'문항')}
    ${trackNote()}
    <div class="practice-tabs" role="group" aria-label="풀이 방식">
      ${tabs.map(([id,label])=>`<button data-action="practice-tab" data-tab="${id}" aria-pressed="${id===practiceTab}">${label}</button>`).join('')}
    </div>${active[2]()}`;
}
function paperPanel(){
  const pool = filteredQuestions();
  const eligible=questions();
  const available = filterQuestions(eligible, { ...filters, unit:'', status:'all', search:'' }, state);
  const units = [...new Set(available.map(q => q.unit))];
  const years = [...new Set(eligible.filter(q => q.kind === 'official').map(q => q.year))].sort((a,b) => b-a);
  const grouped = new Map();
  for (const q of eligible) {
    if(q.kind!=='official' || (filters.year!=='all'&&String(q.year)!==filters.year) ||
       (filters.examType!=='all'&&filters.examType!==q.examType) ||
       (filters.subject!=='all'&&filters.subject!==q.subjectId)) continue;
    const paperKey=q.examId+':'+q.subjectId;
    if(!grouped.has(paperKey)) grouped.set(paperKey,{...q,count:0});
    grouped.get(paperKey).count++;
  }
  const papers=[...grouped.values()].sort((a,b)=>b.examDate.localeCompare(a.examDate));
  return `${utilityPanel()}
  <details class="paper-list"><summary>${programOfTrack(currentTrack())==='realtor'?'회차 수록 문항 풀기':'회차 전체 풀기'} · ${papers.length}개 시험지</summary>  <p class="grade-note">과목·연도·시행처를 선택하면 해당 시험지만 표시됩니다.</p><div class="paper-grid">${papers.map(p => { const s = subject(p.subjectId),partial=p.programId==='realtor'&&p.count<40; return `<article class="panel paper-card"><div class="paper-card-top"><span class="subject-icon" style="--subject:${s.color};--tint:${s.tint}">${icon(s.icon)}</span><span class="paper-tag">실제 기출 · 최종정답 확인</span></div><p>${p.year}년 ${p.examName}</p><h2>${s.name}</h2><div class="paper-card-bottom"><span>${p.booklet?esc(p.booklet)+'책형 · ':''}${p.count}문항${partial?' / 원문 40문항 · 일부 수록':''}</span><button class="text-link" data-action="start-paper" data-label="${p.year} ${p.examName} · ${s.name}" data-exam="${p.examId}" data-subject="${p.subjectId}">${partial?'수록 문항 풀기':'회차 전체 풀기'} ${icon('arrow')}</button></div></article>`; }).join('')}</div></details>
  ${state.session ? `<div class="resume-banner"><span>${icon('book')}진행 중인 학습이 있어요. (${Math.min(state.session.index + 1, state.session.ids.length)}/${state.session.ids.length})</span><button class="text-link" data-action="resume">이어서 풀기 ${icon('arrow')}</button></div>` : ''}
  <section class="panel practice-panel"><div class="filter-subjects" role="group" aria-label="과목 필터"><button class="filter-chip ${filters.subject === 'all' ? 'selected' : ''}" data-action="filter-subject" data-subject="all" aria-pressed="${filters.subject === 'all'}">전체 과목</button>${subjects().map(s => `<button class="filter-chip ${filters.subject === s.id ? 'selected' : ''}" data-action="filter-subject" data-subject="${s.id}" aria-pressed="${filters.subject === s.id}">${s.name}</button>`).join('')}</div>
  <div class="filter-toolbar"><label class="search-field">${icon('search')}<input id="question-search" type="search" placeholder="문제·보기·단원 검색" aria-label="문제 또는 단원 검색" value="${esc(filters.search)}"></label><select id="source-filter" aria-label="문항 출처 필터"><option value="all" ${filters.source === 'all' ? 'selected' : ''}>전체 출처</option><option value="official" ${filters.source === 'official' ? 'selected' : ''}>공식 기출</option><option value="sample" ${filters.source === 'sample' ? 'selected' : ''}>학습 예제</option></select><select id="year-filter" aria-label="출제 연도 필터"><option value="all">전체 출제 연도</option>${years.map(y => `<option value="${y}" ${filters.year === String(y) ? 'selected' : ''}>${y}년 기출</option>`).join('')}</select><select id="exam-filter" aria-label="시행처 필터"><option value="all">전체 시행처</option>${Object.entries(exams).filter(([k])=>eligible.some(q=>q.examType===k)).map(([k,v])=>`<option value="${k}" ${filters.examType===k?'selected':''}>${v}</option>`).join('')}</select><select id="unit-filter" aria-label="단원 필터"><option value="">전체 단원</option>${units.map(u => `<option ${filters.unit === u ? 'selected' : ''}>${esc(u)}</option>`).join('')}</select><select id="status-filter" aria-label="풀이 상태 필터"><option value="all">모든 문제</option><option value="new" ${filters.status === 'new' ? 'selected' : ''}>안 푼 문제</option><option value="wrong" ${filters.status === 'wrong' ? 'selected' : ''}>최근 틀린 문제</option><option value="bookmarked" ${filters.status === 'bookmarked' ? 'selected' : ''}>즐겨찾기</option></select></div>
  <div class="set-controls"><label ${programOfTrack(currentTrack())!=='civil-service'?'hidden':''}>정답 기준 <select id="law-filter">${[['','전체 문항'],['all-reviewed','현행 검토 완료'],['new','현행 정답 변경'],['skip','현행 채점 제외'],['pending','법령·판례 검토 전'],['multiple','공식 복수정답']].map(([k,v])=>`<option value="${k}" ${filters.law===k?'selected':''}>${v}</option>`).join('')}</select></label><label>한 세트 <select id="set-size">${[5,10,20,40,0].map(n=>`<option value="${n}" ${n===10?'selected':''}>${n?n+'문항':'전체'}</option>`).join('')}</select></label>
  <button class="btn secondary" data-action="set-start">순서대로</button><button class="btn secondary" data-action="set-start" data-shuffle="1">무작위</button>
  <button class="text-link" data-action="filter-first">첫 오답만</button>${programOfTrack(currentTrack())==='civil-service'?'<button class="text-link" data-action="filter-latest">신경향 국어·영어</button>':''}</div>
  ${filters.first||filters.latest?`<button class="text-link" data-action="reset-filters">${filters.first?'첫 오답':'2025년 이후 국어·영어'} 필터 해제</button>`:''}
  <div class="list-header"><span>총 <strong>${pool.length}</strong>문항</span><button class="btn primary small" data-action="start-filtered" ${!pool.length ? 'disabled' : ''}>선택 범위 풀기 ${icon('arrow')}</button></div><div id="question-results">${pool.length ? resultPage(pool) : empty('조건에 맞는 문제가 없어요', filters.source === 'official' ? '연도나 시행처를 바꾸거나 전체 기출을 확인해 보세요.' : '다른 과목을 선택하거나 검색 조건을 바꿔 보세요.', '<div class="button-group"><button class="btn secondary" data-action="reset-filters">기출 전체 보기</button><button class="btn secondary" data-action="show-samples">학습 예제 보기</button></div>', 'search')}</div></section>`;
}

function reviewView() {
  const all = questions().filter(q => state.progress[q.id]);
  const due = dueQuestions(state, questions());
  const upcoming = all.filter(q => state.progress[q.id].due > dayKey()).sort((a,b) => state.progress[a.id].due.localeCompare(state.progress[b.id].due));
  const pool = reviewTab === 'due' ? due : reviewTab === 'upcoming' ? upcoming : all;
  return `${heading('REMEMBER A LITTLE LONGER', '다시 만나면, 더 단단해져요.', '틀린 문제와 헷갈린 문제를 알맞은 때에 다시 꺼내 드릴게요.', due.length ? actionButton(`오늘의 복습 ${due.length}문항`,'start-due') : '')}
  ${mistakes()}
  ${oxPanel()}
  <div class="review-explainer"><span class="review-explainer-icon">${icon('repeat')}</span><div><h2>맞혔어도 헷갈렸다면, 내일 다시.</h2><p>오답·헷갈림·모름은 1일 뒤, 확실히 맞힌 문제는 반복할수록 1 → 3 → 7 → 14 → 30일 뒤에 복습해요.</p></div></div>
  <section class="panel"><div class="tab-bar" role="group" aria-label="복습 목록"><button class="tab ${reviewTab === 'due' ? 'active' : ''}" data-action="review-tab" data-tab="due">오늘 복습 <span>${due.length}</span></button><button class="tab ${reviewTab === 'upcoming' ? 'active' : ''}" data-action="review-tab" data-tab="upcoming">예정된 복습 <span>${upcoming.length}</span></button><button class="tab ${reviewTab === 'all' ? 'active' : ''}" data-action="review-tab" data-tab="all">전체 기록 <span>${all.length}</span></button></div><div class="review-content">${pool.length ? `${reviewTab === 'upcoming' ? `<p class="upcoming-note">다음 복습은 <strong>${dateLabel(state.progress[upcoming[0].id].due)}</strong>이에요. 원하면 미리 풀어볼 수도 있어요.</p>` : ''}${questionRows(pool, 'review')}` : empty(reviewTab === 'due' ? '오늘 복습할 문제가 없어요' : '아직 쌓인 복습 기록이 없어요', all.length ? '예정된 복습일에 다시 만나요. 새로운 문제를 풀어도 좋아요.' : '첫 문제를 풀면, 나에게 맞는 복습 일정이 만들어져요.', actionButton('문제 풀러 가기','navigate','data-view="practice"'))}</div></section>`;
}

function insightsView(stats) {
  const units = unitStats(state, questions());
  return `${heading('KNOW YOUR NEXT STEP', '약점을 알면, 방향이 보여요.', '직접 푼 기록에서 지금 더 살펴봐야 할 부분을 찾아보세요.')}
  ${subjectRecord(questions())}
  ${chartPanel()}
  <div class="insight-top"><section class="panel insight-summary"><span class="stat-icon green">${icon('chart')}</span><div><p>나의 누적 정답률</p><strong>${percent(stats.accuracy)}</strong><span>${stats.attempts.length}회 풀이 · 서로 다른 ${stats.studied}문항</span></div></section><section class="panel insight-message"><span class="eyebrow">NEXT SMALL STEP</span><h2>${units.length ? `${subject(units[0].subjectId).name}, ${esc(units[0].unit)}` : '첫 문제에서 시작되는 나의 학습 지도'}</h2><p>${units.length ? `정답률 ${units[0].accuracy}% · 헷갈림·모름 응답 ${units[0].uncertain}회. 한 번 더 풀며 개념을 정리해 보세요.` : '문제를 풀면 과목별 정답률과 복습이 필요한 단원을 확인할 수 있어요.'}</p>${units.length ? `<button class="text-link" data-action="weak-unit" data-subject="${units[0].subjectId}" data-unit="${esc(units[0].unit)}">이 단원 복습하기 ${icon('arrow')}</button>` : '<a href="#practice" class="text-link">첫 문제 풀기 '+icon('arrow')+'</a>'}</section></div>
  <section class="panel"><div class="section-heading"><div><h2>과목별 정답률</h2><p>반복 풀이를 포함한 모든 응답 기준입니다.</p></div><span class="muted">전체 ${stats.attempts.length}회</span></div><div class="accuracy-list">${subjects().map(s => {const data = subjectStats(state, questions(), s.id); return `<div class="accuracy-row"><span class="subject-icon" style="--subject:${s.color};--tint:${s.tint}">${icon(s.icon)}</span><strong>${s.name}</strong><div class="accuracy-meter"><div class="progress-track"><i style="width:${data.accuracy || 0}%;background:${s.color}"></i></div></div><b>${percent(data.accuracy)}</b><span class="muted">${data.count}회 풀이</span></div>`;}).join('')}</div></section>
  <section class="panel weakness-panel"><div class="section-heading"><div><h2>조금 더 살펴볼 단원</h2><p>정답률이 낮은 순서로, 같다면 헷갈린 응답이 많은 순서로 보여드려요.</p></div>${icon('target')}</div>${units.length ? `<div class="table-scroll"><table><thead><tr><th>과목 / 단원</th><th>정답률</th><th>풀이 / 오답</th><th>헷갈림·모름</th><th><span class="sr-only">학습</span></th></tr></thead><tbody>${units.map(u => `<tr><td>${badge(subject(u.subjectId))}<strong>${esc(u.unit)}</strong></td><td><span class="${u.accuracy < 60 ? 'low-accuracy' : 'good-accuracy'}">${u.accuracy}%</span></td><td>${u.count}회 / ${u.wrong}회</td><td>${u.uncertain}회</td><td><button class="text-link" data-action="weak-unit" data-subject="${u.subjectId}" data-unit="${esc(u.unit)}">복습 ${icon('arrow')}</button></td></tr>`).join('')}</tbody></table></div>` : empty('아직 분석할 기록이 없어요', '정답 여부와 확신도를 기록하면 나만의 약점 분석이 시작돼요.', '', 'chart')}<p class="analysis-footnote">초기 기록은 문항 수가 적어 결과가 쉽게 달라질 수 있어요. 학습 방향을 정하는 참고로 활용해 주세요.</p></section>`;
}

function sessionView() {
  const session=state.session;
  if (!session) return empty('학습을 시작해 볼까요?', '오늘의 공부에서 나에게 맞는 문제를 만나보세요.',actionButton('오늘의 공부','navigate','data-view="today"'));
  const {ids,index,results}=session;
  if (index>=ids.length) {
    const correct=results.filter(r=>r.correct).length;
    const excluded=results.filter(r=>r.excluded).length;
    const missed=results.length-correct-excluded;
    return `<div class="session-complete panel"><span class="complete-icon">${icon('check')}</span><h1>세트를 마쳤어요</h1>
      <p>${esc(session.label)} · ${ids.length}문항 중 ${excluded}문항 채점 제외</p>
      <div class="complete-stats"><div><strong>${correct}</strong><span>정답</span></div><div><strong>${missed}</strong><span>오답</span></div><div><strong>${results.filter(r=>!r.excluded&&r.confidence!=='sure').length}</strong><span>헷갈림·모름</span></div></div>
      <div class="button-group">${missed?actionButton('이번 오답만 풀기','set-errors'):''}${actionButton('단원 다시 점검','set-again','','secondary')}${actionButton('오늘의 공부로','finish','','secondary')}</div></div>`;
  }
  const q=resolveQuestion(bank.get(ids[index]),session.current);
  const s=subject(q.subjectId);
  const result=results[index];
  const selected=result?result.answer:session.selected;
  const confidence=result?result.confidence:session.confidence;
  const excluded=q.answer===null;
  const hidden=session.batch&&!session.graded;
  const label=q.voided?'공식 정답 없음':session.current&&q.review?'현행 검토 기준':q.kind==='official'?session.current&&['law','admin','publiclaw','publicadmin'].includes(q.subjectId)?'현행 미검토 · 출제 기준':'출제 기준':'학습 예제';
  const progress=100*index/ids.length;
  const marked=session.crossed?.[q.id]||[];
  const skipped=excluded?'채점 제외 · 해설 확인':hidden?(index===ids.length-1?'전체 채점하기':'답 저장 후 다음'):'정답 확인하기';
  const gradeButton=excluded&&hidden&&index===ids.length-1?'전체 채점하기':skipped;
  return `<div class="session-top"><button class="text-link" data-action="leave-session">나중에 이어서 풀기</button>
    <span class="muted">${esc(session.label)} · ${session.graded?'채점 결과':hidden?'모아서 채점':'즉시 채점'} <strong>${index+1}</strong> / ${ids.length}</span></div>
    <div class="session-progress"><i style="width:${progress}%"></i></div>
    <div class="question-layout split"><section class="panel question-card">
    <div class="question-card-heading"><div>${badge(s)}<span class="question-unit">${esc(q.unit)}</span></div>
    <button class="icon-button bookmark-button ${state.bookmarks.includes(q.id)?'marked':''}" data-action="bookmark" data-id="${q.id}" aria-label="즐겨찾기" aria-pressed="${state.bookmarks.includes(q.id)}">${icon('bookmark')}</button></div>
    <span class="question-number">${sourceLabel(q)} · ${label}</span>${inkBar(q.id)}${paperLink(q)}
    <div class="ink-area" data-id="${q.id}">${questionBody(q,marked)}<canvas aria-label="문제 위 필기"></canvas></div>
    <div class="answer-options${hasTranscript(q)?' number-options':''}" role="group" aria-label="답 선택">${q.options.map((option,i)=>`
      <button class="answer-option ${selected===i?'selected':''} ${result&&accepts(q,i)?'correct-option':''} ${result&&selected===i&&!result.correct?'wrong-option':''} ${marked.includes(i)?'crossed':''}" data-action="answer-option" data-index="${i}" aria-pressed="${selected===i}" ${result||excluded?'disabled':''}>
      <span class="option-number">${i+1}</span>${hasTranscript(q)?'':`<span>${esc(option)}</span>`}${result&&accepts(q,i)?icon('check'):''}</button>`).join('')}</div>
    ${!result&&!excluded?`<div class="cross-tools">선지 지우기 ${q.options.map((_,i)=>`<button data-action="cross" data-i="${i}" aria-label="${i+1}번 지우기" aria-pressed="${marked.includes(i)}">${i+1}</button>`).join('')}</div>`:''}
    ${hidden||!result?'':sourceBlock(q)}</section>
    <aside class="panel confidence-panel">
    ${result?`<div class="answer-feedback ${result.correct?'is-correct':'is-wrong'}" role="status">
      <h2>${result.excluded?'채점 제외':result.correct?'정답이에요!':'정답은 '+keyLabel(scoringKey(q))+'이에요.'}</h2>
      ${reviewNotice(q)}<p class="explanation-label">공:부 자체 ${notes[q.id].length?'학습':'핵심'} 해설 · ${q.kind==='official'?'출제 당시 기준':'예제'}</p>
      ${q.verification?.explanationStatus==='self-authored-draft'?'<p class="grade-note">자체 작성 초안 · 전문 감수 전'+(q.verification?.choiceAnalysisPending?' · 그림 보기별 작품명 대조 대기':'')+'</p>':''}<p>${esc(q.explanation)}</p>${choiceNotes(q,selected)}
      ${result.due?`<div class="feedback-due">${icon('calendar')} 다음 복습 · ${dateLabel(result.due)}</div>`:''}</div>
      <div class="tool-row">${session.graded&&index>0?actionButton('이전 해설','previous','','secondary'):''}${actionButton(index===ids.length-1?'학습 결과 보기':'다음 문제','next')}</div>`:
    `${excluded?'<h2>채점에서 제외되는 문항입니다.</h2><p>학습 성적과 오답 통계에 포함하지 않습니다.</p>':`
    <h2>얼마나 확실한가요?</h2><p>답과 확신도를 골라 주세요.</p>
    <div class="confidence-options" role="group" aria-label="확신도 선택">${[['sure','확실해요','근거를 알고 골랐어요','check'],['unsure','헷갈려요','보기 사이에서 고민했어요','repeat'],['unknown','모르겠어요','추측해서 골랐어요','info']].map(([id,label,desc,glyph])=>`
    <button class="confidence-option ${confidence===id?'selected':''}" data-action="confidence" data-confidence="${id}" aria-pressed="${confidence===id}">${icon(glyph)}<span><strong>${label}</strong><small>${desc}</small></span><span class="radio-dot"></span></button>`).join('')}</div>`}
    ${hidden&&index?actionButton('이전 답 수정','previous','','secondary'):''}
    <button class="btn primary" data-action="submit-answer" ${!excluded&&(!Number.isInteger(selected)||!confidence)?'disabled':''}>${gradeButton}</button>
    <span class="confidence-help">${hidden?'모든 답을 제출한 뒤에 해설을 보여 드려요.':'채점 후 해설과 복습 일정을 확인하세요.'}</span>`}
    </aside></div>`;
}
function questionBody(q,crossed) {
  if(q.media?.length && !hasTranscript(q)) return renderQuestionText(q);
  return hasTranscript(q)?transcript(q,crossed):
    `<h1 class="question-prompt">${esc(q.prompt).replace(/\n/g,'<br>')}</h1>`;
}
function submitPractice() {
  const session=state.session;
  if(!session||session.results[session.index])return;
  const q=resolveQuestion(bank.get(session.ids[session.index]),session.current);
  const excluded=q.answer===null;
  const answer=excluded?null:session.selected;
  const confidence=excluded?'unknown':session.confidence;
  if(!excluded&&(!Number.isInteger(answer)||!confidence))return;
  if(session.batch){
    session.drafts[session.index]={answer,confidence};
    if(session.index<session.ids.length-1) return turnPage(1);
    state=gradePractice(state,bank,session.drafts);
  } else if(excluded){
    session.results.push({questionId:q.id,answer,confidence,excluded:true});
  } else {
    state=applyAnswer(state,q,answer,confidence);
    const attempt=state.attempts.at(-1);
    if(session.current&&q.review) attempt.checked=q.review.checked;
    session.results.push(attempt);
  }
  save();render();
  if(window.innerWidth<761)document.querySelector('.answer-feedback')?.scrollIntoView({block:'start'});
}
function turnPage(step){
  const s=state.session;
  if(!s||s.index+step<0||s.index+step>s.ids.length)return;
  if(s.batch&&!s.graded)s.drafts[s.index]={answer:s.selected,confidence:s.confidence};
  s.index+=step;
  s.selected=s.drafts?.[s.index]?.answer??null;
  s.confidence=s.drafts?.[s.index]?.confidence??null;
  save();navigate('session');
}
function navigate(next, focus = true) {
  if(next!=='practice') taking=false;
  view = next;
  if (next !== 'session') history.replaceState(null, '', `#${next}`);
  render(); window.scrollTo({ top: 0, behavior: 'instant' });
  if (focus) document.querySelector('main h1')?.focus({ preventScroll: true });
}
function startSession(pool, label) {
  if (!pool.length) { toast('현재 풀 수 있는 문제가 없어요.'); return; }
  state.session = { batch:prefs.batch, current:prefs.current, drafts:[], crossed:{}, ids: pool.map(q => q.id), index: 0, results: [], selected: null, confidence: null, label };
  state.session=pinContent(state.session,bank,repository.version);
  save(); navigate('session');
}
let remote=null;
let syncTimer;
let inFlight=false;
let autoAccount=localValue(AUTO_KEY);
let cloudLabel=autoAccount?'연결 대기':'기기에 저장';
function showStatus(text) {
  cloudLabel=text;
  document.querySelectorAll('[data-cloud]').forEach(el=>el.textContent=text);
}
function scheduleSync(delay=1200) {
  if (!autoAccount || !storage || storageWarning) return;
  if (delay===1200) showStatus('동기화 대기');
  clearTimeout(syncTimer);
  syncTimer=setTimeout(autoSync,delay);
}
async function autoSync() {
  if (!autoAccount || storageWarning) return;
  if (inFlight || document.querySelector('dialog[open]') || (state.mock&&!state.mock.finished)) {
    showStatus('동기화 대기');
    scheduleSync(4000);
    return;
  }
  const account=autoAccount;
  inFlight=true;
  showStatus('동기화 중');
  try {
    const combined=await reconcile(account,()=>{
      if (account!==autoAccount || localValue(AUTO_KEY)!==account) throw Error('cancelled');
      return state;
    });
    if (account!==autoAccount || localValue(AUTO_KEY)!==account) return;
    if (JSON.stringify(state)!==JSON.stringify(combined)) {
      if (document.querySelector('dialog[open]') || (state.mock&&!state.mock.finished)) {
        showStatus('동기화 대기'); scheduleSync(4000); return;
      }
      storage.setItem(STORAGE_KEY,JSON.stringify(combined));
      state=combined;
      validateMock();
      if (view!=='session' && !document.querySelector('#question-search:focus')) render();
    }
    showStatus('동기화 완료');
  } catch (err) {
    if (err.message==='cancelled') return;
    if (err.message==='account'||err.message==='403') {
      disableAuto();
      showStatus('계정 확인 필요');
      toast('계정이 바뀌어 자동 동기화를 중단했습니다.');
    } else showStatus(err.message==='401'?'로그인 필요':err.message==='413'?'저장 용량 초과':'동기화 대기');
  } finally {inFlight=false;}
}
function disableAuto() {
  autoAccount='';
  clearTimeout(syncTimer);
  storage?.removeItem(AUTO_KEY);
  showStatus('기기에 저장');
}
function syncBox(box) {
  const enabled=!!autoAccount;
  box.innerHTML=`<strong>계정 동기화</strong>
    <p>${remote.revision?`계정 기록 · ${new Date(remote.updated).toLocaleString('ko-KR')} · ${remote.state.attempts.length}회 풀이`:'아직 계정에 저장한 기록이 없습니다.'}</p>
    <button type="button" class="btn primary" data-action="${enabled?'auto-off':'auto-on'}">자동 동기화 ${enabled?'끄기':'켜기'}</button>
    <p>개인 기기마다 한 번씩 켜세요. 풀이·순공 시간은 합치고 설정과 즐겨찾기는 최근 변경을 따릅니다. 오늘의 공부에서 다른 기기의 일반 학습을 이어 풀 수 있습니다. 필기와 타이머 시작 상태는 이 기기에 남아요. 모의고사는 제출 후 동기화해요.</p>
    ${enabled?'':`<div class="tool-row"><button type="button" class="btn secondary" data-action="upload">이 기기 기록 올리기</button>
      ${remote.revision?'<button type="button" class="btn secondary" data-action="download">계정 기록 가져오기</button>':''}</div>
      <p>수동 전송은 선택한 쪽의 기록 전체를 교체합니다.</p>`}`;
}
async function checkCloud(dialog) {
  remote=null;
  const box=dialog.querySelector('.sync');
  try {
    const snapshot=await pull();
    if (!box.isConnected || !dialog.open) return;
    remote=snapshot;
    if (autoAccount && autoAccount!==remote.account) disableAuto();
    syncBox(box);
  } catch(err) {
    box.innerHTML=err.message==='401'?'<a class="btn secondary" href="/signin-with-chatgpt?return_to=/" target="_top">ChatGPT로 로그인</a>':'지금은 계정에 연결할 수 없습니다. 기기에 계속 저장합니다.';
    if (autoAccount) box.insertAdjacentHTML('beforeend','<button type="button" class="btn secondary" data-action="auto-off">자동 동기화 끄기</button>');
  }
}
async function synchronize(action,button) {
  const dialog=button.closest('dialog');
  if(action==='auto-off') {
    disableAuto(); dialog.close(); toast('자동 동기화를 껐어요.'); render(); return;
  }
  if (inFlight) return toast('동기화가 끝나면 다시 시도해 주세요.');
  if (state.mock && !state.mock.finished) return alert('모의고사 제출 후 동기화해 주세요.');
  try {
    if (action==='restore' || action==='download') {
      if (started) return alert('순공 타이머를 일시정지하고 다시 시도하세요.');
      if (autoAccount) return alert('자동 동기화를 끈 뒤 복원하세요.');
      if (!confirm('이 기기 기록을 교체할까요? 지금 기록은 이 브라우저에 한 번 백업합니다.')) return;
      const incoming=readSnapshot(action==='restore'?JSON.parse(localValue(RESTORE_KEY)):remote.state);
      storage.setItem(RESTORE_KEY,JSON.stringify(state));
      storage.setItem(STORAGE_KEY,JSON.stringify(incoming));
      state=incoming;lastSession=JSON.stringify(state.session);validateMock();dialog.close();navigate('today');toast('기록을 복원했어요.');return;
    }
    if (!remote) return;
    if (action==='auto-on') {
      if (!confirm('이 브라우저에 남아 있는 기록을 로그인한 계정과 합칠까요? 본인만 사용하는 기기에서 켜세요.')) return;
      storage.setItem(RESTORE_KEY,JSON.stringify(state));
      storage.setItem(AUTO_KEY,remote.account);
      autoAccount=remote.account;
      dialog.close(); scheduleSync(0); return;
    }
    if(remote.revision && !confirm('계정에 저장한 기록을 이 기기의 기록으로 교체할까요?'))return;
    button.disabled=true;
    checkpoint();
    await push(remote,state);
    toast('계정에 저장했어요.');
    await checkCloud(dialog);
  } catch(err) {
    button.disabled=false;
    alert(err.message==='409'?'다른 기기에서 변경했습니다. 계정 기록을 다시 확인하세요.':err.message==='413'?'용량을 초과했어요. 기록을 백업하세요.':'계정과 기기 저장 공간을 확인하세요. 기록을 교체하지 못했습니다.');
    await checkCloud(dialog);
  }
}

function openSettings() {
  settingsReturnFocus = document.activeElement;
  const dialog = document.querySelector('#settings-dialog');
  dialog.innerHTML = `<form id="settings-form"><div class="dialog-header"><div><p class="eyebrow">MY STUDY SETTINGS</p><h2 id="settings-title">나에게 맞는 공부 설정</h2></div><button type="button" class="icon-button" data-action="close-settings" aria-label="설정 닫기">${icon('close')}</button></div><label class="form-label">어떻게 불러드릴까요?<input name="name" maxlength="20" value="${esc(state.settings.name)}" placeholder="수험생" required></label><div class="form-grid"><label class="form-label">목표 시험 연도<select name="year">${examRules.studyYears.map(y => `<option value="${y}" ${state.settings.year === y ? 'selected' : ''}>${y}년</option>`).join('')}</select></label><label class="form-label">목표 평균 점수<input required type="number" min="0" max="100" name="targetScore" value="${state.settings.targetScore}"></label><label class="form-label">일일 학습 목표<select name="dailyGoal">${[5,10,20,30].map(n => `<option value="${n}" ${state.settings.dailyGoal === n ? 'selected' : ''}>하루 ${n}문항</option>`).join('')}</select></label></div><label class="form-label">준비하는 시험<select name="programId">${programs().map(p=>`<option value="${p.id}" ${p.id===programOfTrack(currentTrack())?'selected':''} ${p.status==='preparing'?'disabled':''}>${p.name}${p.status==='preparing'?' · 자료 준비 중':''}</option>`).join('')}</select></label><label class="form-label">직렬·등급 선택<select name="trackId">${trackOptions()}</select></label><p><a href="/coverage.html" target="_blank" rel="noopener">자료 수록·검수 현황</a></p><p class="settings-help">현재 수록한 과목 수입니다. 자료 준비 중인 시험과 직렬은 선택할 수 없습니다.</p>
  <div data-civil-settings ${programOfTrack(currentTrack())!=='civil-service'?'hidden':''}><label class="checkbox-label"><input type="checkbox" name="historyPractice" ${state.settings.historyPractice?'checked':''}>2027년 이후에도 9급 한국사 기출 학습</label>
    <label class="checkbox-label"><input type="checkbox" name="includeOther" ${state.settings.includeOther?'checked':''}>다른 시험의 같은 과목 포함 · 7급은 공통 단원만</label></div><label class="form-label">목표 시험일 <span class="optional">선택 · 직접 정한 날짜로 D-day를 계산해요</span><input type="date" name="targetDate" value="${esc(state.settings.targetDate)}" min="2026-01-01" max="2035-12-31"></label><div data-civil-settings ${programOfTrack(currentTrack())!=='civil-service'?'hidden':''}><div class="exam-notice">${icon('info')}<div>2027년부터 9급 공채 한국사는 한능검 3급 이상으로 대체됩니다.<a href="${EXAM_NOTICE}" target="_blank" rel="noopener noreferrer">인사혁신처 안내 확인 ↗</a></div></div><label class="checkbox-label"><input type="checkbox" name="historyCertified" ${state.settings.historyCertified ? 'checked' : ''}>한국사능력검정시험 3급 이상 취득 완료</label><p class="settings-help">이 항목은 나의 준비 상태를 기록하는 용도입니다.</p></div><div class="dialog-actions"><button type="button" class="btn secondary" data-action="restore-file">JSON 파일 복원</button><input id="backup-file" type="file" accept="application/json,.json" hidden><button type="button" class="btn secondary" data-action="backup">${icon('download')}기록 백업</button><button type="submit" class="btn primary">설정 저장 ${icon('check')}</button></div><p class="storage-note">기본 저장 위치는 이 브라우저입니다. 동기화하지 않은 기록은 브라우저 데이터를 지우면 사라집니다.</p>${admin?'<a class="btn secondary" href="/admin.html">문항 관리 · 소유자</a>':''}<section class="sync">계정 확인 중…</section>${localValue(RESTORE_KEY)?'<button type="button" class="text-link" data-action="restore">교체 전 기기 기록 복원</button>':''}</form>`;
  dialog.showModal();
  dialog.onclose=()=>scheduleSync(100);
  checkCloud(dialog);
}

app.addEventListener('click', async event => {
  const button = event.target.closest('[data-action]');
  if (!button || button.disabled) return;
  const action = button.dataset.action;
  if(action==='restore-file') {
    if(inFlight || started || (state.mock&&!state.mock.finished)) return toast('동기화·타이머·모의고사를 마친 뒤 복원해 주세요.');
    if(autoAccount) return toast('자동 동기화를 끈 뒤 파일을 복원해 주세요.');
    document.querySelector('#backup-file').click();return;
  }
  if(action==='expand-image') {
    const dialog=document.createElement('dialog');dialog.className='image-dialog';
    const controls=document.createElement('div');controls.className='image-controls';
    const viewport=document.createElement('div');viewport.className='image-viewport';
    const image=new Image();image.src=button.dataset.src;image.alt=button.dataset.alt;let zoom=1;
    for(const [label,step] of [['축소',-.25],['확대',.25]]) {
      const control=document.createElement('button');control.textContent=label;control.className='btn secondary';
      control.onclick=()=>{zoom=Math.min(4,Math.max(.5,zoom+step));image.style.width=`${zoom*100}%`;};controls.append(control);
    }
    const close=document.createElement('button');close.textContent='닫기';close.className='btn secondary';close.onclick=()=>dialog.close();controls.append(close);
    viewport.append(image);dialog.append(controls,viewport);document.body.append(dialog);
    dialog.addEventListener('close',()=>{dialog.remove();button.focus();});dialog.showModal();return;
  }
  if(action==='content-retry'){contentError='';render();return;}
  if(action==='content-back'){contentError='';taking=false;navigate('practice');return;}
  const targetId=button.dataset.id;
  let preflight=targetId&&bank.has(targetId)&&!['star','ref-star','underline'].includes(action)?[targetId]:[];
  if(action==='mock-start'){
    const exam=document.querySelector('#mock-paper').value;
    const ids=mockSubjects(document.querySelector('#mock-mode')?.value==='full');
    preflight=QUESTIONS.filter(q=>q.examId===exam&&ids.includes(q.subjectId)).map(q=>q.id);
  }else if(action==='mock-resume'){
    if(incompatibleContent(state.mock,bank).length){taking=true;render();return;}
    preflight=state.mock?.ids||[];
  }
  else if(action==='case-study')preflight=questions().filter(q=>q.subjectId==='law').map(q=>q.id);
  if(repository.missing(preflight).length){
    button.disabled=true;
    try{await repository.ensure(preflight);}catch(e){button.disabled=false;toast(e.message);return;}
    button.disabled=false;
  }
  if(ownAction(action,button))return;
  if(action==='practice-tab'){
    practiceTab=button.dataset.tab;
    if(view!=='practice')return navigate('practice');
    render();return;
  }
  if(action==='show-more'){
    button.insertAdjacentHTML('beforebegin',resultPage(filteredQuestions(),Number(button.dataset.start)));
    button.remove();return;
  }
  if(action==='filter-first'||action==='filter-latest'){
    filters=defaultFilters(action==='filter-first'?{first:true,source:'all'}:{latest:true});
    render();return;
  }
  if(action==='cross'){
    const s=state.session;
    const i=Number(button.dataset.i);
    const id=s.ids[s.index];
    s.crossed??={};
    const old=s.crossed[id]||[];
    s.crossed[id]=old.includes(i)?old.filter(v=>v!==i):[...old,i];
    if(s.selected===i)s.selected=null;
    save();render();return;
  }
  if (['upload','download','auto-on','auto-off','restore'].includes(action)) return synchronize(action,button);
  if (action==='focus') return toggleTimer();
  if (action==='focus-day') {pickedDay=button.dataset.day; render();return;}
  if (action==='plan-part') return startSession(recommendations(state,questions().filter(q=>!prefs.current||q.review?.answer!==null))[button.dataset.part], '맞춤 학습');
  if (action==='queue-related') {
    const q=bank.get(button.dataset.id);
    const next=questions().filter(v=>!state.session.ids.includes(v.id)&&v.unit===q.unit&&v.subjectId===q.subjectId)
      .sort((a,b)=>Number(!!state.progress[a.id])-Number(!!state.progress[b.id]))[0];
    if (!next) return toast('같은 단원의 문제가 이미 학습 목록에 있어요.');
    state.session.ids.splice(state.session.index+1,0,next.id);
    state.session.gradingRevisions??={};state.session.gradingRevisions[next.id]=next.gradingRevision||1;
    save();render();toast('다음 순서에 같은 단원 문제를 추가했어요.');return;
  }
  if (action.startsWith('mock-')) {
    practiceTab='mock';
    logMockTime(state.mock);
    if (action==='mock-start') {
      const full=document.querySelector('#mock-mode')?.value==='full';
      state.mock=makeMock(QUESTIONS,document.querySelector('#mock-paper').value,full?examMinutes(document.querySelector('#mock-paper').value):Number(document.querySelector('#mock-duration').value),Date.now(),mockSubjects(full));
      state.mock=pinContent(state.mock,bank,repository.version);
      taking=true;
    } else if (action==='mock-retry') {
      return startSession(state.mock.missed.map(id=>bank.get(id)), '모의고사 오답');
    } else if (!state.mock || state.mock.finished) return;
    else if (action==='mock-resume'){
      if(state.mock.paused) {
        state.mock.since=Date.now();state.mock.deadline=Date.now()+state.mock.remaining;
        state.mock.paused=false;
      }
      taking=true;
    } else if (Date.now()>=state.mock.deadline) return finishMock();
    else if (action==='mock-pause'){
      state.mock.remaining=Math.max(0,state.mock.deadline-Date.now());
      state.mock.paused=true;taking=false;
    }
    else if (action==='mock-submit') {
      if (confirm('미응답은 오답으로 처리됩니다. 시험을 제출할까요?')) finishMock();
      return;
    } else if (action==='mock-move') state.mock.index=Number(button.dataset.i);
    else if (action==='mock-pick') state.mock.answers[state.mock.index]=Number(button.dataset.i);
    save();
    if(action==='mock-pick') render(); else navigate('practice');
    tick(); return;
  }
  if (action==='case-study') return startSession(filterQuestions(questions(),defaultFilters({subject:'law',search:button.dataset.term}),state),'판례 연습');
  if (action==='retry') return startSession(missedPool().filter(q=>(mistakesSubject==='all'||q.subjectId===mistakesSubject)&&(!mistakesUnit||q.unit===mistakesUnit)),'오답 반복');
  if (action==='pace') return startSession(recommendations(state,questions()).fresh.filter(q=>q.kind==='official'&&(!prefs.current||q.review?.answer!==null)).slice(0,planFor(state,questions().filter(q=>!prefs.current||q.review?.answer!==null)).pace),'시험일 맞춤 학습');
  if (action==='change-period') {weekly=!weekly; render(); return;}
  if (action === 'settings') return openSettings();
  if (action === 'close-settings') { document.querySelector('#settings-dialog').close(); settingsReturnFocus?.focus(); return; }
  if (action === 'navigate') {
    if(button.dataset.view==='practice'&&!taking)practiceTab='papers';
    return navigate(button.dataset.view);
  }
  if (action === 'daily') return startSession(dailyPlan(state, questions().filter(q=>!prefs.current||q.review?.answer!==null)), '오늘의 공부');
  if(action==='handoff' && state.handoff){
    if(state.session && !confirm('현재 세트 대신 다른 기기에서 풀던 세트를 열까요? 이미 채점한 기록은 유지됩니다.'))return;
    state.session=structuredClone(state.handoff);
    save();return navigate('session');
  }
  if (action === 'resume') return navigate('session');
  if (action === 'subject') { practiceTab='papers'; filters = defaultFilters({ subject:button.dataset.subject, source:questions().some(q => q.subjectId === button.dataset.subject && q.kind === 'official') ? 'official' : 'sample' }); return navigate('practice'); }
  if (action === 'filter-subject') { filters.subject = button.dataset.subject; filters.unit = ''; render(); return; }
  if (action === 'reset-filters') { filters = defaultFilters(); render(); return; }
  if (action === 'show-samples') { filters = defaultFilters({ subject:filters.subject, source:'sample' }); render(); return; }
  if (action === 'start-paper') return startSession(questions().filter(q => q.examId === button.dataset.exam && q.subjectId === button.dataset.subject).sort((a,b) => a.number-b.number), button.dataset.label);
  if (action === 'start-filtered') return startSession(filteredQuestions(), '과목별 학습');
  if (action === 'start-due') return startSession(dueQuestions(state, questions()), '오늘의 복습');
  if (action === 'single') return startSession([bank.get(button.dataset.id)].filter(Boolean), '한 문제 학습');
  if (action === 'review-tab') { reviewTab = button.dataset.tab; render(); return; }
  if (action === 'weak-unit') return startSession(questions().filter(q => q.subjectId === button.dataset.subject && q.unit === button.dataset.unit), '약점 집중 학습');
  if (action === 'bookmark') { const id = button.dataset.id; state.edits['star:'+id]=Date.now(); state.bookmarks = state.bookmarks.includes(id) ? state.bookmarks.filter(b => b !== id) : [...state.bookmarks, id]; save(); render(); return; }
  if (action === 'leave-session') return navigate('today');
  if (action === 'answer-option' && !state.session.results[state.session.index]) { state.session.selected = Number(button.dataset.index);
    const s=state.session,id=s.ids[s.index];
    if(s.crossed?.[id])s.crossed[id]=s.crossed[id].filter(v=>v!==s.selected); save(); render(); return; }
  if (action === 'confidence' && !state.session.results[state.session.index]) { state.session.confidence = button.dataset.confidence; save(); render(); return; }
  if (action==='submit-answer') return submitPractice();
  if (action==='next' && state.session?.results[state.session.index]) return turnPage(1);
  if (action==='previous' && state.session?.index>0) return turnPage(-1);
  if (action === 'finish' || action === 'finish-insights') { state.session = null; save(); return navigate(action === 'finish' ? 'today' : 'insights'); }
  if (action === 'backup') {
    checkpoint();
    const blob = new Blob([JSON.stringify(state, null, 2)], { type:'application/json' });
    const url = URL.createObjectURL(blob); const link = document.createElement('a'); link.href = url; link.download = `gongbu-${dayKey()}.json`; link.click(); setTimeout(() => URL.revokeObjectURL(url), 1000); toast('학습 기록을 JSON 파일로 백업했어요.');
  }
});
app.addEventListener('change', async event => {
  if(event.target.name==='programId'){
    const id=event.target.value,form=event.target.form;form.elements.trackId.innerHTML=trackOptions(id);
    const prior=state.settings.programPreferences?.[id];
    if(prior){for(const key of ['trackId','year','targetScore','targetDate'])if(prior[key]!==undefined)form.elements[key].value=prior[key];}
    else{form.elements.targetDate.value='';form.elements.targetScore.value=id==='hann'?'80':id==='realtor'?'60':'85';}
    document.querySelectorAll('[data-civil-settings]').forEach(el=>el.hidden=id!=='civil-service');return;
  }
  if(event.target.id==='backup-file') {
    const file=event.target.files[0];if(!file)return;
    try {
      if(file.size>20*1024*1024)throw Error('20MB 이하의 JSON 파일을 선택해 주세요.');
      const incoming=parseBackup(await file.text());
      if(!storage || inFlight || started || autoAccount || (state.mock&&!state.mock.finished))throw Error('동기화·타이머·모의고사를 멈춘 뒤 다시 복원해 주세요.');
      if(!confirm(`현재 기기 기록을 백업의 풀이 ${incoming.attempts.length}회로 교체할까요? 현재 기록은 이 브라우저에 한 번 보관합니다.`))return;
      storage.setItem(RESTORE_KEY,JSON.stringify(state));
      storage.setItem(STORAGE_KEY,JSON.stringify(incoming));
      state=incoming;storageWarning=false;lastSession=JSON.stringify(state.session);validateMock();filters=defaultFilters();
      document.querySelector('#settings-dialog').close();navigate('today');toast('JSON 학습 기록을 복원했어요.');
    } catch(error){toast(error.message);} finally {event.target.value='';}
    return;
  }
  if(event.target.id==='mock-mode'){
    const full=event.target.value==='full';
    document.querySelector('#mock-paper').innerHTML=examOptions(full);
    const duration=document.querySelector('#mock-duration');
    duration.disabled=full;duration.value=full?String(examMinutes(document.querySelector('#mock-paper').value)):'90';return;
  }
  if(event.target.id==='mock-paper' && document.querySelector('#mock-mode').value==='full'){
    document.querySelector('#mock-duration').value=String(examMinutes(event.target.value));return;
  }
  if(event.target.id==='ox-subject'||event.target.id==='ox-unit'){
    if(event.target.id==='ox-subject'){drillSubject=event.target.value;drillUnit='';}
    else drillUnit=event.target.value;
    render();return;
  }
  if(event.target.id==='atlas-filter'){
    const filter=event.target.value;
    document.querySelectorAll('[data-ref]').forEach(el=>el.hidden=filter==='fav'?!marked(el.dataset.ref):!!filter&&el.dataset.law!==filter);
    return;
  }
  if (event.target.id==='mistake-subject') {mistakesSubject=event.target.value; mistakesUnit=''; render(); return;}
  if (event.target.id==='mistake-unit') {mistakesUnit=event.target.value; render(); return;}
  if (event.target.id === 'law-filter') filters.law=event.target.value;
  else if (event.target.id === 'unit-filter') filters.unit = event.target.value;
  else if (event.target.id === 'status-filter') filters.status = event.target.value;
  else if (event.target.id === 'source-filter') { filters.source = event.target.value; filters.unit = ''; if (filters.source === 'sample') { filters.year = 'all'; filters.examType = 'all'; } }
  else if (event.target.id === 'year-filter') { filters.year = event.target.value; filters.unit = ''; }
  else if (event.target.id === 'exam-filter') { filters.examType = event.target.value; filters.unit = ''; }
  else return;
  render();
});
app.addEventListener('input', async event => {
  if (event.target.id !== 'question-search') return;
  const position = event.target.selectionStart;
  filters.search = event.target.value;
  const searchValue=filters.search;
  if(searchValue.trim()){
    const ids=filterQuestions(questions(),{...filters,search:''},state).map(q=>q.id);
    if(repository.missing(ids).length){try{await repository.ensure(ids);}catch(e){toast(e.message);return;}if(searchValue!==filters.search)return;}
  } render();
  const input = document.querySelector('#question-search'); if(!input)return;input.focus();
  try { input.setSelectionRange(position, position); } catch { /* Search fields may not expose a selection API. */ }
});
app.addEventListener('submit', event => {
  if (event.target.id !== 'settings-form') return;
  event.preventDefault();
  const form = new FormData(event.target);
  const nextYear = Number(form.get('year'));
  const trackId = String(form.get('trackId'));
  const oldSettings=state.settings;
  const programId=programOfTrack(TRACKS.find(t=>t.id===trackId));
  const changedProgram=programId!==programOfTrack(currentTrack());
  if(changedProgram){
    if(state.mock&&!state.mock.finished&&!state.mock.paused){state.mock={...state.mock,paused:true,remaining:Math.max(0,state.mock.deadline-Date.now())};}
    state=switchStudyProgram(state,programId);taking=false;if(view==='session')view='practice';
  }
  if(!changedProgram&&state.mock&&!state.mock.finished&&trackId!==oldSettings.trackId)return alert('모의고사 제출 후 직렬을 변경하세요.');
  try{storage.setItem('gb:setup','1');}catch{}
  const previousGoal=Object.fromEntries(['trackId','year','targetScore','targetDate'].map(k=>[k,oldSettings[k]]));
  state.settings = { ...state.settings, programId,programPreferences:{...oldSettings.programPreferences,[oldSettings.programId||'civil-service']:previousGoal}, includeOther:form.get('includeOther')==='on',historyPractice:form.get('historyPractice')==='on', name: String(form.get('name')).trim() || '수험생', year: nextYear, trackId: TRACKS.some(t => t.id === trackId && t.available) ? trackId : TRACKS[0].id, targetScore:Number(form.get('targetScore')), dailyGoal: Number(form.get('dailyGoal')), targetDate: String(form.get('targetDate')), historyCertified: form.get('historyCertified') === 'on' };
  if(['programId','trackId','includeOther','historyPractice','year'].some(key=>oldSettings[key]!==state.settings[key])) {
    filters=defaultFilters();drillSubject='all';drillUnit='';mistakesSubject='all';mistakesUnit='';
  }
  for (const key of Object.keys(state.settings)) {
    if (oldSettings[key]!==state.settings[key]) state.edits['setting:'+key]=Date.now();
  }
  if (!subjects().some(s => s.id === filters.subject)) { filters.subject = 'all'; filters.unit = ''; }
  save(); document.querySelector('#settings-dialog').close(); render(); toast('나에게 맞는 학습 설정을 저장했어요.');
});
window.addEventListener('hashchange', () => { const next = location.hash.slice(1); if (['today','practice','review','insights'].includes(next)) {if(next==='practice')practiceTab='papers';navigate(next);} });
window.addEventListener('storage', event => {
  if(event.key===AUTO_KEY) {
    autoAccount=localValue(AUTO_KEY);
    showStatus(autoAccount?'동기화 대기':'기기에 저장');
    scheduleSync();
  }
  if(event.key===CLOCK_KEY) started=Number(localValue(CLOCK_KEY))||0;
  if(event.key===STORAGE_KEY) {
    state=loadState(storage); lastSession=JSON.stringify(state.session);validateMock();
    if (taking && (!state.mock || state.mock.finished)) taking=false;
  }
  if ([CLOCK_KEY,STORAGE_KEY].includes(event.key) && !document.querySelector('dialog[open]')) render();
});
window.addEventListener('online',()=>scheduleSync(100));
document.addEventListener('visibilitychange',()=>{
  if(document.hidden) checkpoint();
  else {updateTimer();tick();scheduleSync(100);}
});
window.addEventListener('pagehide',()=>checkpoint());
startup();
