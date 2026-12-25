import { grammar, cases, vocabulary } from './reference.js';
import { grade, makeMock, planFor, trends, subjectOrder } from './training.js';
import { TRACKS, SUBJECTS, QUESTIONS, EXAM_NOTICE } from './data.js';
import { defaultFilters, filterQuestions } from './library.js';
import { STORAGE_KEY, dayKey, addDays, loadState, activeSubjects, dueQuestions, dailyPlan, applyAnswer, summary, subjectStats, unitStats } from './learning.js';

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
if (!TRACKS.some(t => t.id === state.settings.trackId && t.available)) state.settings.trackId = TRACKS[0].id;
let storageWarning = false;
let view = ['today','practice','review','insights'].includes(location.hash.slice(1)) ? location.hash.slice(1) : 'today';
let filters = defaultFilters();
let reviewTab = 'due';
let toastTimer;
let settingsReturnFocus;
const app = document.querySelector('#app');

let taking = false;
let weekly = false;
let mistakesSubject = 'all';
let mistakesUnit = '';
const bank = new Map(QUESTIONS.map(q => [q.id,q]));
const examNames = new Map(QUESTIONS.filter(q => q.examId).sort((a,b) => b.examDate.localeCompare(a.examDate)).map(q=>[q.examId,`${q.year} ${q.examName}`]));
const missedPool = () => questions().filter(q => state.progress[q.id]?.correct === false);
function mockPanel() {
  const m = state.mock;
  if (m && !m.finished) return `<section class="panel study-tool"><h2>${examNames.get(m.examId)} 모의고사 진행 중</h2><p>화면을 닫아도 제한 시간이 흐릅니다.</p>${actionButton('시험 계속하기','mock-resume')}</section>`;
  return `<section class="panel study-tool"><span class="eyebrow">MOCK EXAM</span><h2>실전 모의고사</h2>
    <p>4과목 80문항 · 제출 후 일괄 채점합니다. 제한 시간은 연습용으로 선택하세요.</p>
    <div class="tool-row"><select aria-label="모의고사 회차" id="mock-paper">${[...examNames].map(([id,name])=>`<option value="${id}">${name}</option>`).join('')}</select>
    <select aria-label="제한 시간" id="mock-duration">${[80,90,100,110].map(n=>`<option value="${n}" ${n===90?'selected':''}>${n}분</option>`).join('')}</select>
    ${actionButton('시험 시작','mock-start')}</div>
    ${m?.finished ? `<hr><h3>최근 결과 · ${examNames.get(m.examId)} · 평균 ${Object.values(m.scores).reduce((a,b)=>a+b,0)/4}점</h3><p>${subjectOrder.map(id=>`${subject(id).name} ${Number(m.scores[id])}점`).join(' · ')}<br>목표 ${state.settings.targetScore}점 · 미응답 ${m.answers.filter(a=>a===null).length}개</p>${m.missed.length?actionButton('오답·미응답 다시 풀기','mock-retry'):''}<details><summary>내 답과 정답 비교</summary>${m.ids.map((id,i)=>`<button class="key-row" data-action="single" data-id="${id}">${i+1}. ${subject(bank.get(id).subjectId).name} · 내 답 ${m.answers[i]===null?'미응답':m.answers[i]+1} / 정답 ${bank.get(id).answer+1} ${m.missed.includes(id)?'✕':'✓'}</button>`).join('')}</details>` : ''}</section>`;
}
function examView() {
  const m=state.mock, q=bank.get(m.ids[m.index]);
  return `<div class="mock-bar"><strong id="clock"></strong><span>${m.index+1} / 80 · 미응답 ${m.answers.filter(a=>a===null).length}</span>${actionButton('제출','mock-submit')}</div>
    <section class="panel study-tool"><h2>${subject(q.subjectId).name} · ${sourceLabel(q)}</h2>
    ${q.image?`<a class="exam-scan" href="${q.image}" target="_blank" rel="noopener"><img src="${q.image}" alt="${esc(q.text)}">원문 크게 보기 ↗</a>`:`<p style="white-space:pre-line">${esc(q.prompt)}</p>`}
    <div class="answer-options ${q.image?'scan-options':''}">${q.options.map((o,i)=>`<button data-action="mock-pick" data-i="${i}" class="answer-option ${m.answers[m.index]===i?'selected':''}" aria-pressed="${m.answers[m.index]===i}"><span class="option-number">${i+1}</span>${q.image?'':esc(o)}</button>`).join('')}</div>
    <div class="tool-row">${actionButton('이전','mock-move',m.index===0?'disabled':`data-i="${m.index-1}"`,'secondary')}${m.index<79?actionButton('다음','mock-move',`data-i="${m.index+1}"`):actionButton('시험 제출','mock-submit')}</div>
    <details><summary>답안지 · 번호를 눌러 이동</summary><div class="omr">${m.answers.map((a,i)=>`<button class="${a===null?'':'filled'}" data-action="mock-move" data-i="${i}">${i+1}<br>${a===null?'–':'①②③④'[a]}</button>`).join('')}</div></details></section>`;
}
function tick() {
  const m=state.mock;
  if (!m || m.finished) return;
  const seconds=Math.max(0,Math.ceil((m.deadline-Date.now())/1000));
  const el=document.querySelector('#clock');
  if (el) el.textContent=Math.floor(seconds/60)+':'+String(seconds%60).padStart(2,'0');
  if (!seconds) finishMock();
}
function finishMock() {
  state=grade(state,questions(),dayKey(new Date(Math.min(Date.now(),state.mock.deadline))));
  taking=false; save(); navigate('practice'); toast('모의고사 채점을 완료했어요.');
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
function planPanel(){
  const {remaining,days,pace}=planFor(state,questions());
  const weak=unitStats(state,questions()).find(u=>u.accuracy<state.settings.targetScore || u.uncertain);
  return `<section class="panel study-tool"><h2>목표 ${state.settings.targetScore}점 · ${days===null?'시험일 미설정':days>0?'D−'+days:days===0?'D-day':'시험일 경과'}</h2>
    <p>미학습 기출 ${remaining}문항 · ${days>0?`시험 전날까지 하루 새 문제 ${pace}개씩 풀면 한 바퀴를 마쳐요.`:days===0?'오늘은 헷갈린 문제를 점검하세요.':'학습 설정에서 시험일을 지정하면 하루 분량을 계산해요.'}</p>
    <div class="tool-row">${pace?actionButton('오늘 분량 풀기','pace'):''}${weak?actionButton(`${subject(weak.subjectId).name} · ${esc(weak.unit)} 보강`,'weak-unit',`data-subject="${weak.subjectId}" data-unit="${esc(weak.unit)}"`,'secondary'):''}</div></section>`;
}
function chartPanel(){
  const data=trends(state.attempts,questions(),weekly);
  return `<section class="panel study-tool"><div class="section-heading"><h2>과목별 성적 변화</h2>${actionButton(weekly?'일별 보기':'주별 보기','change-period','','secondary')}</div><p>${weekly?'오늘부터 7일씩 묶은 최근 7주':'최근 7일'} · 정답률(%)과 풀이 횟수 · — 기록 없음</p>
  <div class="table-scroll"><table><thead><tr><th>기간</th>${data.map(d=>`<th title="${d.start} ~ ${d.end}">${d.end.slice(5)}${weekly?'까지':''}</th>`).join('')}</tr></thead><tbody>
  ${subjectOrder.map((id,i)=>`<tr><th>${subject(id).name}</th>${data.map(d=>`<td><b>${d.scores[i]??'—'}</b><div class="trend" style="width:${d.scores[i]??0}%;background:${subject(id).color}"></div></td>`).join('')}</tr>`).join('')}
  <tr><th>풀이 횟수</th>${data.map(d=>`<td>${d.count}</td>`).join('')}</tr></tbody></table></div></section>`;
}
function validateMock(){
  const m=state.mock;
  if (!m) return;
  if (!examNames.has(m.examId) || !m.ids.every(id=>bank.get(id)?.examId===m.examId) ||
      (m.finished && (!m.missed.every(id=>m.ids.includes(id)) ||
       !subjectOrder.every(id=>Number.isFinite(m.scores[id])) || Object.keys(m.scores).length!==4))) state.mock=null;
}
validateMock();
function save() {
  try { if (!storage) throw new Error('Storage unavailable'); storage.setItem(STORAGE_KEY, JSON.stringify(state)); }
  catch { storageWarning = true; toast('저장 공간을 사용할 수 없습니다. 기록을 백업해 주세요.'); }
}
function toast(message) {
  const el = document.querySelector('#toast'); el.textContent = message; el.classList.add('visible');
  clearTimeout(toastTimer); toastTimer = setTimeout(() => el.classList.remove('visible'), 3500);
}
function subjects() { return activeSubjects(state, TRACKS, SUBJECTS); }
function currentTrack() { return TRACKS.find(t => t.id === state.settings.trackId && t.available) || TRACKS[0]; }
function questions() { const ids = new Set(subjects().map(s => s.id)); return QUESTIONS.filter(q => ids.has(q.subjectId)); }
function subject(id) { return SUBJECTS.find(s => s.id === id); }
function dateLabel(key) { const date = new Date(`${key}T12:00:00`); return `${date.getMonth() + 1}월 ${date.getDate()}일`; }
function formatDue(key) { return key <= dayKey() ? '오늘 복습' : key === addDays(dayKey(), 1) ? '내일' : dateLabel(key); }
function sourceLabel(q) { return q.kind === 'official' ? `${q.year} ${q.examName} · ${q.booklet}책형 ${q.number}번` : '학습 예제'; }
function sourceBlock(q) {
  if (q.kind !== 'official') return `<div class="question-source">${icon('info')}${esc(q.source)} · 실제 기출 문항이 아닙니다.</div>`;
  return `<div class="official-source"><div>${icon('check')}인사혁신처 출제 · ${sourceLabel(q)}</div><p>${q.examDate} 시행 · ${q.answerPublished} 공개 최종정답 기준</p><div class="source-links"><a href="${q.questionPdf}#page=${q.page}" target="_blank" rel="noopener noreferrer">문제 원본 PDF ↗</a><a href="${q.answerPdf}" target="_blank" rel="noopener noreferrer">최종정답표 ↗</a><a href="${q.sourceUrl}" target="_blank" rel="noopener noreferrer">공식 공개 공고 ↗</a></div><small>문제는 출제 당시 법령·판례 기준입니다. 해설과 단원 분류는 공:부에서 자체 작성했습니다.</small></div>`;
}
function percent(value) { return value === null ? '—' : `${value}%`; }
function actionButton(text, action, extra = '', style = 'primary') { return `<button class="btn ${style}" data-action="${action}" ${extra}>${text}${icon('arrow')}</button>`; }
function badge(s) { return `<span class="subject-badge" style="--subject:${s.color};--tint:${s.tint}">${s.name}</span>`; }
function heading(kicker, title, text, right = '') { return `<div class="page-heading"><div><p class="eyebrow">${kicker}</p><h1 tabindex="-1">${title}</h1><p class="subtitle">${text}</p></div>${right}</div>`; }
function empty(title, text, action = '', glyph = 'leaf') { return `<div class="empty-state"><span class="empty-icon">${icon(glyph)}</span><h3>${title}</h3><p>${text}</p>${action}</div>`; }

function render() {
  const focused = document.activeElement;
  const focusAction = focused?.dataset?.action;
  const focusData = focused?.dataset ? { ...focused.dataset } : null;
  const pool = questions();
  // Discard a session if its curriculum no longer matches the selected exam year.
  if (state.session && (!state.session.ids.length || !state.session.ids.every(id => pool.some(q => q.id === id)))) { state.session = null; save(); }
  const stats = summary(state, pool);
  const navs = [['today','grid','오늘의 공부'], ['practice','pen','문제 풀이'], ['review','repeat','자동 복습'], ['insights','chart','약점 분석']];
  app.innerHTML = `<aside class="sidebar"><a class="brand" href="#today" aria-label="공부 홈"><span class="brand-icon">${icon('book')}</span><span>공<span class="brand-colon">:</span>부<small>나의 합격 루틴</small></span></a><button class="track-picker" data-action="settings"><span class="track-symbol">${esc(currentTrack().grade.replace("급", ""))}</span><span><strong>${esc(currentTrack().grade)} ${esc(currentTrack().name)}</strong><small>${state.settings.year}년 준비 중</small></span>${icon('chevron')}</button><p class="nav-label">MY STUDY</p><nav aria-label="주요 메뉴">${navs.map(([id, glyph, label]) => `<a href="#${id}" class="nav-item ${view === id ? 'active' : ''}" ${view === id ? 'aria-current="page"' : ''}>${icon(glyph)}<span>${label}</span>${id === 'review' && stats.due.length ? `<span class="nav-count">${stats.due.length}</span>` : ''}</a>`).join('')}</nav><div class="sidebar-bottom"><div class="encouragement">${icon('leaf')}<p>조금씩, 꾸준히.<br><strong>합격에 가까워지는 매일</strong></p><span class="tiny-line"></span><small>오늘의 나를 응원해요.</small></div><button class="nav-item settings-nav" data-action="settings">${icon('settings')}학습 설정</button><div class="profile"><span class="avatar">${esc(state.settings.name.slice(0, 1))}</span><div><strong>${esc(state.settings.name)}님</strong><small>나만의 속도로, 끝까지</small></div><span class="online-dot"></span></div></div></aside><div class="workspace"><header class="topbar"><span class="breadcrumb">나의 학습 공간 <span>/</span> <strong>${view === 'session' ? '학습 중' : navs.find(n => n[0] === view)?.[2]}</strong></span><div class="topbar-right"><span class="local-pill"><span></span>이 기기에 저장 중</span><button class="avatar avatar-button" data-action="settings" aria-label="학습 설정 열기">${esc(state.settings.name.slice(0, 1))}</button></div></header><main id="main">${view === 'today' ? dashboard(stats) : view === 'practice' ? practiceView() : view === 'review' ? reviewView() : view === 'insights' ? insightsView(stats) : sessionView()}${storageWarning ? '<div class="storage-warning" role="alert">학습 기록이 저장되지 않고 있습니다. 학습 설정에서 기록을 백업해 주세요.</div>' : ''}<footer><span>공:부 <span class="footer-dot">·</span> 매일 쌓이는 합격의 가능성</span><span>학습 자료 <span class="footer-dot">·</span> 기출 ${pool.filter(q => q.kind === 'official').length} · 예제 ${pool.filter(q => q.kind === 'sample').length}문항</span></footer></main></div><dialog id="settings-dialog" aria-labelledby="settings-title"></dialog>`;
  const trackLabel = `${currentTrack().grade} ${currentTrack().name}`;
  document.querySelector('.track-picker strong').textContent = trackLabel;
  if (focusAction) {
    const replacement = [...document.querySelectorAll('[data-action]')].find(el => el.dataset.action === focusAction && Object.entries(focusData).every(([key, value]) => el.dataset[key] === value));
    if (replacement && !replacement.disabled) replacement.focus({ preventScroll:true });
  }
}

function dashboard(stats) {
  const plan = dailyPlan(state, questions());
  const rate = Math.min(100, Math.round(stats.todayCount / state.settings.dailyGoal * 100));
  const week = Array.from({ length: 7 }, (_, i) => addDays(dayKey(), i - 6));
  const todayText = new Intl.DateTimeFormat('ko-KR', { year:'numeric', month:'long', day:'numeric', weekday:'long' }).format(new Date());
  const hasSession = state.session && state.session.index < state.session.ids.length;
  const dueInPlan = plan.filter(q => state.progress[q.id]).length;
  const daysLeft = state.settings.targetDate ? Math.ceil((new Date(`${state.settings.targetDate}T00:00:00`) - new Date(`${dayKey()}T00:00:00`)) / 86400000) : null;
  return `${heading('YOUR DAILY ROUTINE', `${esc(state.settings.name)}님, 오늘도 한 걸음 더.`, '작은 공부가 쌓여, 합격이라는 큰 변화를 만들어요.', `<div class="date-pill">${icon('calendar')}${todayText}</div>`)}
  <section class="hero"><div class="hero-copy"><span class="hero-eyebrow"><span class="live-dot"></span>오늘의 학습 플랜</span><h2>${stats.todayCount >= state.settings.dailyGoal ? '오늘의 목표를 해냈어요.<br>꾸준한 나에게 박수를!' : '오늘의 작은 성취가<br>내일의 실력이 되니까.'}</h2><p>${plan.length ? `복습 ${dueInPlan}문항과 새로운 문제 ${plan.length - dueInPlan}문항을 준비했어요.` : stats.todayCount >= state.settings.dailyGoal ? '더 공부하고 싶다면 과목별 문제 풀이를 이어가세요.' : '새 문제를 모두 만났어요. 배운 내용을 다시 다져보세요.'}<br>지금, 나만의 공부 루틴을 시작해 보세요.</p>${hasSession ? actionButton('이어서 공부하기','resume') : plan.length ? actionButton('오늘의 공부 시작','daily') : actionButton('문제 더 풀기','navigate','data-view="practice"')}<span class="hero-footnote">${icon('clock')}${plan.length ? `${plan.length}문항 · 약 ${plan.length * 2}분` : '매일의 꾸준함이 가장 큰 실력이에요'}</span></div><div class="hero-art" aria-hidden="true"><div class="orbit orbit-one"></div><div class="orbit orbit-two"></div><span class="art-star star-one">✧</span><span class="art-star star-two">✦</span><div class="floating-check">${icon('check')}</div><div class="art-notebook"><div class="notebook-top">ONE STEP EVERY DAY</div><div class="notebook-lines"><i></i><i></i><i></i></div><div class="notebook-check">${icon('check')}오늘도, 차근차근</div><div class="notebook-spine"></div></div><div class="art-book book-bottom"></div><div class="art-pencil"></div><div class="art-leaf leaf-one"></div><div class="art-leaf leaf-two"></div></div></section>
  <section class="stat-grid" aria-label="학습 요약"><article class="stat-card"><span class="stat-icon green">${icon('target')}</span><div><p>오늘 푼 문제</p><strong>${stats.todayCount}<small> / ${state.settings.dailyGoal}문항</small></strong></div><span class="stat-hint">오늘의 목표</span></article><article class="stat-card"><span class="stat-icon peach">${icon('repeat')}</span><div><p>복습할 문제</p><strong>${stats.due.length}<small>문항</small></strong></div><a class="stat-link" href="#review" aria-label="자동 복습으로 이동">${icon('chevron')}</a></article><article class="stat-card"><span class="stat-icon blue">${icon('chart')}</span><div><p>누적 정답률</p><strong>${percent(stats.accuracy)}</strong></div><span class="stat-hint">${stats.attempts.length}회 풀이 기준</span></article><article class="stat-card"><span class="stat-icon yellow">${icon('flame')}</span><div><p>연속 학습</p><strong>${stats.streak}<small>일째</small></strong></div><span class="stat-hint">${stats.streak ? '좋은 흐름이에요' : '오늘부터 차곡차곡'}</span></article></section>
  ${planPanel()}
  <div class="dashboard-columns"><div class="main-column"><section class="panel subject-panel"><div class="section-heading"><div><h2>과목별 학습</h2><p>한 과목씩, 빈틈없이 실력을 채워요.</p></div><a href="#practice" class="text-link">전체 보기 ${icon('chevron')}</a></div><div class="subject-list">${subjects().map(s => { const data = subjectStats(state, questions(), s.id); return `<button class="subject-row" data-action="subject" data-subject="${s.id}"><span class="subject-icon" style="--subject:${s.color};--tint:${s.tint}">${icon(s.icon)}</span><span class="subject-description"><strong>${s.name}</strong><small>${s.description}</small></span><span class="subject-progress"><span><b>${data.studied}</b> / ${data.total}문항</span><span class="progress-track"><i style="width:${data.studied / data.total * 100}%;background:${s.color}"></i></span></span><span class="row-arrow">${icon('arrow')}</span></button>`; }).join('')}</div><div class="sample-notice">${icon('info')}공식 기출 ${questions().filter(q => q.kind === 'official').length}문항 · 예제는 별도 표시됩니다.</div></section>
  <section class="panel week-panel"><div class="section-heading"><div><h2>차곡차곡 쌓인 일주일</h2><p>많이 하는 하루보다, 계속하는 매일.</p></div><span class="legend"><i></i>풀이 문항 수</span></div><div class="week-chart">${week.map(day => { const count = new Set(stats.attempts.filter(a => a.day === day).map(a => a.questionId)).size; const max = Math.max(state.settings.dailyGoal, ...week.map(d => new Set(stats.attempts.filter(a => a.day === d).map(a => a.questionId)).size)); return `<div class="chart-day ${day === dayKey() ? 'is-today' : ''}"><span class="chart-count">${count}</span><div class="bar-space"><span class="chart-bar ${count ? '' : 'zero'}" style="height:${count ? Math.max(5, count / max * 100) : 3}%"></span></div><span class="chart-label">${day === dayKey() ? '오늘' : ['일','월','화','수','목','금','토'][new Date(`${day}T12:00:00`).getDay()]}</span></div>`; }).join('')}</div></section></div>
  <aside class="right-column"><section class="panel goal-panel"><div class="section-heading"><h2>오늘의 목표</h2><button class="icon-button" data-action="settings" aria-label="일일 목표 변경">${icon('settings')}</button></div><div class="goal-ring" style="--progress:${rate * 3.6}deg"><div><strong>${rate}<small>%</small></strong><span>${stats.todayCount >= state.settings.dailyGoal ? '목표 달성!' : '오늘도 할 수 있어요'}</span></div></div><div class="goal-caption"><span>학습한 문제</span><strong>${stats.todayCount} <small>/ ${state.settings.dailyGoal}문항</small></strong></div><div class="goal-note">${icon('spark')}${rate >= 100 ? '오늘의 약속을 지켰네요. 멋져요!' : '한 문제부터 시작해도 괜찮아요.'}</div></section>
  <section class="panel review-preview"><div class="section-heading"><h2>잊기 전에, 한 번 더</h2><span class="soft-icon">${icon('repeat')}</span></div><p>헷갈렸던 문제를 다시 만나면<br>기억은 더 단단해져요.</p>${stats.due.length ? `<div class="review-number"><strong>${stats.due.length}</strong>문항이 기다려요</div>${actionButton('복습 시작하기','start-due','','secondary')}` : `<div class="no-review">${icon('check')}오늘 예정된 복습이 없어요</div><a class="text-link" href="#review">복습 일정 확인 ${icon('arrow')}</a>`}</section>
  <div class="exam-card"><span class="exam-tag">MY NEXT CHAPTER</span><strong>${esc(currentTrack().grade)} ${esc(currentTrack().name)}</strong><p>${state.settings.year}년, 합격을 향한 여정</p>${daysLeft === null ? '<button data-action="settings" class="text-link">목표 시험일 설정하기 '+icon('arrow')+'</button>' : `<span class="d-day">${daysLeft > 0 ? `D − ${daysLeft}` : daysLeft === 0 ? 'D-DAY' : `D + ${Math.abs(daysLeft)}`}</span>`}<span class="exam-decoration" aria-hidden="true">↗</span></div></aside></div>`;
}

function filteredQuestions() { return filterQuestions(questions(), filters, state); }
function questionRows(pool, mode = 'practice') {
  return pool.map(q => { const s = subject(q.subjectId); const p = state.progress[q.id]; return `<article class="question-row"><div class="question-row-main">${badge(s)}<span class="question-unit">${q.unit}</span><h3>${esc(q.prompt.split('\n')[0])}</h3><div class="question-meta"><span class="${q.kind === 'official' ? 'official-label' : ''}">${sourceLabel(q)}</span><span>·</span><span>${mode === 'review' && p ? `다음 복습 ${formatDue(p.due)}` : !p ? '아직 풀지 않은 문제' : p.correct ? p.confidence === 'sure' ? '최근 정답 · 확실함' : '최근 정답 · 복습 필요' : '최근 오답'}</span></div></div><div class="question-row-actions"><button class="icon-button bookmark-button ${state.bookmarks.includes(q.id) ? 'marked' : ''}" data-action="bookmark" data-id="${q.id}" aria-label="${state.bookmarks.includes(q.id) ? '즐겨찾기 해제' : '즐겨찾기 추가'}" aria-pressed="${state.bookmarks.includes(q.id)}">${icon('bookmark')}</button><button class="btn small secondary" data-action="single" data-id="${q.id}">풀기 ${icon('arrow')}</button></div></article>`; }).join('');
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
function choiceNotes(q){
  if(q.examType==='national' && q.year===2026 && q.subjectId==='law' && q.number===5) {
    const reasons=['이행강제금은 장래의 의무 이행을 유도하는 간접강제 수단입니다.',
      '의무를 이행하면 추가 부과는 중지하지만 이미 부과한 금액은 징수합니다.',
      '건축법상 납부의무는 일신전속적이므로 사망자에 대한 부과는 당연무효입니다.',
      '합의제행정기관의 의결로 금액을 정하는 경우의 예외를 무시한 설명입니다.'];
    return `<div class="choice-notes">${reasons.map((r,i)=>`<p><b>${i+1}. ${i===q.answer?'틀린 설명':'옳은 설명'}</b> · ${r}</p>`).join('')}</div>`;
  }
  const vocab=vocabulary(q);
  if(!vocab.length)return '';
  return `<div class="choice-notes">${vocab.map((v,i)=>`<p><b>${i+1}. ${esc(v.word)}</b> · ${esc(v.meaning)} ${i===q.answer?'✓':''}</p>`).join('')}</div>`;
}
function practiceView() {
  if(taking && state.mock && !state.mock.finished) return examView();
  const pool = filteredQuestions();
  const available = filterQuestions(questions(), { ...filters, unit:'', status:'all', search:'' }, state);
  const units = [...new Set(available.map(q => q.unit))];
  const years = [...new Set(questions().filter(q => q.kind === 'official').map(q => q.year))].sort((a,b) => b-a);
  const papers = [...new Set(questions().filter(q => q.kind === 'official').map(q => `${q.examId}:${q.subjectId}`))].map(key => { const [examId, subjectId] = key.split(':'); const items = questions().filter(q => q.examId === examId && q.subjectId === subjectId); return { ...items[0], count:items.length }; });
  return `${heading('PRACTICE MAKES PROGRESS', '진짜 기출로, 실력을 쌓아요.', '공식 최종정답으로 채점하고, 헷갈린 문제는 내일 다시 만나세요.')}
  ${mockPanel()}
  ${references()}
  <div class="notice-banner">${icon('check')}<span><strong>9급 기출 ${questions().filter(q => q.kind === 'official').length}문항</strong> 인사혁신처 공식 최종정답 기준이며, 해설은 공:부 자체 작성입니다.</span></div>
  <details class="paper-list"><summary>회차 전체 풀기 · ${papers.length}개 시험지</summary>  <div class="paper-grid">${papers.map(p => { const s = subject(p.subjectId); return `<article class="panel paper-card"><div class="paper-card-top"><span class="subject-icon" style="--subject:${s.color};--tint:${s.tint}">${icon(s.icon)}</span><span class="paper-tag">실제 기출 · 최종정답 확인</span></div><p>${p.year}년 ${p.examName}</p><h2>${s.name}</h2><div class="paper-card-bottom"><span>${p.booklet}책형 · ${p.count}문항</span><button class="text-link" data-action="start-paper" data-label="${p.year} ${p.examName} · ${s.name}" data-exam="${p.examId}" data-subject="${p.subjectId}">회차 전체 풀기 ${icon('arrow')}</button></div></article>`; }).join('')}</div></details>
  ${state.session ? `<div class="resume-banner"><span>${icon('book')}진행 중인 학습이 있어요. (${Math.min(state.session.index + 1, state.session.ids.length)}/${state.session.ids.length})</span><button class="text-link" data-action="resume">이어서 풀기 ${icon('arrow')}</button></div>` : ''}
  <section class="panel practice-panel"><div class="filter-subjects" role="group" aria-label="과목 필터"><button class="filter-chip ${filters.subject === 'all' ? 'selected' : ''}" data-action="filter-subject" data-subject="all" aria-pressed="${filters.subject === 'all'}">전체 과목</button>${subjects().map(s => `<button class="filter-chip ${filters.subject === s.id ? 'selected' : ''}" data-action="filter-subject" data-subject="${s.id}" aria-pressed="${filters.subject === s.id}">${s.name}</button>`).join('')}</div>
  <div class="filter-toolbar"><label class="search-field">${icon('search')}<input id="question-search" type="search" placeholder="문제·보기·단원 검색" aria-label="문제 또는 단원 검색" value="${esc(filters.search)}"></label><select id="source-filter" aria-label="문항 출처 필터"><option value="all" ${filters.source === 'all' ? 'selected' : ''}>전체 출처</option><option value="official" ${filters.source === 'official' ? 'selected' : ''}>공식 기출</option><option value="sample" ${filters.source === 'sample' ? 'selected' : ''}>학습 예제</option></select><select id="year-filter" aria-label="출제 연도 필터"><option value="all">전체 출제 연도</option>${years.map(y => `<option value="${y}" ${filters.year === String(y) ? 'selected' : ''}>${y}년 기출</option>`).join('')}</select><select id="exam-filter" aria-label="시행처 필터"><option value="all">전체 시행처</option><option value="national" ${filters.examType === 'national' ? 'selected' : ''}>국가직</option><option value="local" ${filters.examType === 'local' ? 'selected' : ''}>지방직</option></select><select id="unit-filter" aria-label="단원 필터"><option value="">전체 단원</option>${units.map(u => `<option ${filters.unit === u ? 'selected' : ''}>${esc(u)}</option>`).join('')}</select><select id="status-filter" aria-label="풀이 상태 필터"><option value="all">모든 문제</option><option value="new" ${filters.status === 'new' ? 'selected' : ''}>안 푼 문제</option><option value="wrong" ${filters.status === 'wrong' ? 'selected' : ''}>최근 틀린 문제</option><option value="bookmarked" ${filters.status === 'bookmarked' ? 'selected' : ''}>즐겨찾기</option></select></div>
  <div class="list-header"><span>총 <strong>${pool.length}</strong>문항</span><button class="btn primary small" data-action="start-filtered" ${!pool.length ? 'disabled' : ''}>선택 범위 풀기 ${icon('arrow')}</button></div><div id="question-results">${pool.length ? questionRows(pool) : empty('조건에 맞는 문제가 없어요', filters.source === 'official' ? '연도나 시행처를 바꾸거나 전체 기출을 확인해 보세요.' : '다른 과목을 선택하거나 검색 조건을 바꿔 보세요.', '<div class="button-group"><button class="btn secondary" data-action="reset-filters">기출 전체 보기</button><button class="btn secondary" data-action="show-samples">학습 예제 보기</button></div>', 'search')}</div></section>`;
}

function reviewView() {
  const all = questions().filter(q => state.progress[q.id]);
  const due = dueQuestions(state, questions());
  const upcoming = all.filter(q => state.progress[q.id].due > dayKey()).sort((a,b) => state.progress[a.id].due.localeCompare(state.progress[b.id].due));
  const pool = reviewTab === 'due' ? due : reviewTab === 'upcoming' ? upcoming : all;
  return `${heading('REMEMBER A LITTLE LONGER', '다시 만나면, 더 단단해져요.', '틀린 문제와 헷갈린 문제를 알맞은 때에 다시 꺼내 드릴게요.', due.length ? actionButton(`오늘의 복습 ${due.length}문항`,'start-due') : '')}
  ${mistakes()}
  <div class="review-explainer"><span class="review-explainer-icon">${icon('repeat')}</span><div><h2>맞혔어도 헷갈렸다면, 내일 다시.</h2><p>오답·헷갈림·모름은 1일 뒤, 확실히 맞힌 문제는 반복할수록 1 → 3 → 7 → 14 → 30일 뒤에 복습해요.</p></div></div>
  <section class="panel"><div class="tab-bar" role="group" aria-label="복습 목록"><button class="tab ${reviewTab === 'due' ? 'active' : ''}" data-action="review-tab" data-tab="due">오늘 복습 <span>${due.length}</span></button><button class="tab ${reviewTab === 'upcoming' ? 'active' : ''}" data-action="review-tab" data-tab="upcoming">예정된 복습 <span>${upcoming.length}</span></button><button class="tab ${reviewTab === 'all' ? 'active' : ''}" data-action="review-tab" data-tab="all">전체 기록 <span>${all.length}</span></button></div><div class="review-content">${pool.length ? `${reviewTab === 'upcoming' ? `<p class="upcoming-note">다음 복습은 <strong>${dateLabel(state.progress[upcoming[0].id].due)}</strong>이에요. 원하면 미리 풀어볼 수도 있어요.</p>` : ''}${questionRows(pool, 'review')}` : empty(reviewTab === 'due' ? '오늘 복습할 문제가 없어요' : '아직 쌓인 복습 기록이 없어요', all.length ? '예정된 복습일에 다시 만나요. 새로운 문제를 풀어도 좋아요.' : '첫 문제를 풀면, 나에게 맞는 복습 일정이 만들어져요.', actionButton('문제 풀러 가기','navigate','data-view="practice"'))}</div></section>`;
}

function insightsView(stats) {
  const units = unitStats(state, questions());
  return `${heading('KNOW YOUR NEXT STEP', '약점을 알면, 방향이 보여요.', '직접 푼 기록에서 지금 더 살펴봐야 할 부분을 찾아보세요.')}
  ${chartPanel()}
  <div class="insight-top"><section class="panel insight-summary"><span class="stat-icon green">${icon('chart')}</span><div><p>나의 누적 정답률</p><strong>${percent(stats.accuracy)}</strong><span>${stats.attempts.length}회 풀이 · 서로 다른 ${stats.studied}문항</span></div></section><section class="panel insight-message"><span class="eyebrow">NEXT SMALL STEP</span><h2>${units.length ? `${subject(units[0].subjectId).name}, ${esc(units[0].unit)}` : '첫 문제에서 시작되는 나의 학습 지도'}</h2><p>${units.length ? `정답률 ${units[0].accuracy}% · 헷갈림·모름 응답 ${units[0].uncertain}회. 한 번 더 풀며 개념을 정리해 보세요.` : '문제를 풀면 과목별 정답률과 복습이 필요한 단원을 확인할 수 있어요.'}</p>${units.length ? `<button class="text-link" data-action="weak-unit" data-subject="${units[0].subjectId}" data-unit="${esc(units[0].unit)}">이 단원 복습하기 ${icon('arrow')}</button>` : '<a href="#practice" class="text-link">첫 문제 풀기 '+icon('arrow')+'</a>'}</section></div>
  <section class="panel"><div class="section-heading"><div><h2>과목별 정답률</h2><p>반복 풀이를 포함한 모든 응답 기준입니다.</p></div><span class="muted">전체 ${stats.attempts.length}회</span></div><div class="accuracy-list">${subjects().map(s => {const data = subjectStats(state, questions(), s.id); return `<div class="accuracy-row"><span class="subject-icon" style="--subject:${s.color};--tint:${s.tint}">${icon(s.icon)}</span><strong>${s.name}</strong><div class="accuracy-meter"><div class="progress-track"><i style="width:${data.accuracy || 0}%;background:${s.color}"></i></div></div><b>${percent(data.accuracy)}</b><span class="muted">${data.count}회 풀이</span></div>`;}).join('')}</div></section>
  <section class="panel weakness-panel"><div class="section-heading"><div><h2>조금 더 살펴볼 단원</h2><p>정답률이 낮은 순서로, 같다면 헷갈린 응답이 많은 순서로 보여드려요.</p></div>${icon('target')}</div>${units.length ? `<div class="table-scroll"><table><thead><tr><th>과목 / 단원</th><th>정답률</th><th>풀이 / 오답</th><th>헷갈림·모름</th><th><span class="sr-only">학습</span></th></tr></thead><tbody>${units.map(u => `<tr><td>${badge(subject(u.subjectId))}<strong>${esc(u.unit)}</strong></td><td><span class="${u.accuracy < 60 ? 'low-accuracy' : 'good-accuracy'}">${u.accuracy}%</span></td><td>${u.count}회 / ${u.wrong}회</td><td>${u.uncertain}회</td><td><button class="text-link" data-action="weak-unit" data-subject="${u.subjectId}" data-unit="${esc(u.unit)}">복습 ${icon('arrow')}</button></td></tr>`).join('')}</tbody></table></div>` : empty('아직 분석할 기록이 없어요', '정답 여부와 확신도를 기록하면 나만의 약점 분석이 시작돼요.', '', 'chart')}<p class="analysis-footnote">초기 기록은 문항 수가 적어 결과가 쉽게 달라질 수 있어요. 학습 방향을 정하는 참고로 활용해 주세요.</p></section>`;
}

function sessionView() {
  const session = state.session;
  if (!session) return empty('학습을 시작해 볼까요?', '오늘의 공부에서 나에게 맞는 문제를 만나보세요.', actionButton('오늘의 공부','navigate','data-view="today"'));
  if (session.index >= session.ids.length) {
    const correct = session.results.filter(r => r.correct).length;
    const unsure = session.results.filter(r => r.confidence !== 'sure').length;
    return `<div class="session-complete panel"><span class="complete-icon">${icon('check')}</span><p class="eyebrow">ONE STEP CLOSER</p><h1>한 걸음 더 가까워졌어요!</h1><p>오늘 쌓은 작은 성취를 기억해 주세요.</p><div class="complete-stats"><div><strong>${session.ids.length}</strong><span>풀어낸 문제</span></div><div><strong>${correct}</strong><span>맞힌 문제</span></div><div><strong>${unsure}</strong><span>헷갈림·모름</span></div></div><div class="complete-note">${icon('repeat')}틀렸거나 헷갈린 문제는 내일 복습으로 다시 만나요.</div><div class="button-group">${actionButton('오늘의 공부로','finish')}${actionButton('약점 확인하기','finish-insights','','secondary')}</div></div>`;
  }
  const q = QUESTIONS.find(q => q.id === session.ids[session.index]);
  const s = subject(q.subjectId);
  const result = session.results[session.index];
  const selected = result ? result.answer : session.selected;
  const confidence = result ? result.confidence : session.confidence;
  return `<div class="session-top"><button class="text-link" data-action="leave-session">${icon('chevron','back-icon')}나중에 이어서 풀기</button><span class="muted">${esc(session.label)} <strong>${session.index + 1}</strong> / ${session.ids.length}</span></div><div class="session-progress"><i style="width:${session.index / session.ids.length * 100}%"></i></div><div class="question-layout"><section class="panel question-card"><div class="question-card-heading"><div>${badge(s)}<span class="question-unit">${q.unit}</span></div><button class="icon-button bookmark-button ${state.bookmarks.includes(q.id) ? 'marked' : ''}" data-action="bookmark" data-id="${q.id}" aria-label="즐겨찾기 ${state.bookmarks.includes(q.id) ? '해제' : '추가'}" aria-pressed="${state.bookmarks.includes(q.id)}">${icon('bookmark')}</button></div><span class="question-number">${q.kind === 'official' ? sourceLabel(q) : `QUESTION ${String(session.index + 1).padStart(2, '0')} · 학습 예제`}</span>${q.image ? `<h1 class="visually-hidden">${esc(q.prompt)}</h1><a class="exam-scan" href="${q.image}" target="_blank" rel="noopener"><img src="${q.image}" alt="${esc(q.text)}"><small>원문 크게 보기 ↗</small></a>` : `<h1 class="question-prompt">${esc(q.prompt).replace(/\n\n/g, '</h1><div class="passage">').replace(/\n/g, '<br>')}${q.prompt.includes('\n\n') ? '</div>' : '</h1>'}`}<div class="answer-options${q.image ? ' scan-options' : ''}" role="group" aria-label="답 선택">${q.options.map((option, i) => `<button class="answer-option ${selected === i ? 'selected' : ''} ${result && i === q.answer ? 'correct-option' : ''} ${result && selected === i && !result.correct ? 'wrong-option' : ''}" data-action="answer-option" data-index="${i}" aria-pressed="${selected === i}" ${result ? 'disabled' : ''}><span class="option-number">${i + 1}</span>${q.image ? '' : `<span>${esc(option)}</span>`}${result && i === q.answer ? icon('check') : result && selected === i && !result.correct ? icon('close') : ''}</button>`).join('')}</div>${result ? `<div class="answer-feedback ${result.correct ? 'is-correct' : 'is-wrong'}" role="status"><h2>${icon(result.correct ? 'check' : 'info')}${result.correct ? '정답이에요!' : `정답은 ${q.answer + 1}번이에요.`}</h2><p class="explanation-label">${q.kind === 'official' ? '공:부 자체 학습 해설 · 출제 당시 기준' : '학습 해설'}</p><p>${esc(q.explanation)}</p>${choiceNotes(q)}<div class="feedback-due">${icon('calendar')}다음 복습: ${dateLabel(result.due)}${result.confidence !== 'sure' && result.correct ? ' · 헷갈렸던 만큼 한 번 더 확인해요.' : ''}</div></div>` : ''}${sourceBlock(q)}</section><aside class="panel confidence-panel"><span class="eyebrow">CHECK YOUR CONFIDENCE</span><h2>얼마나 확실한가요?</h2><p>맞혔어도 헷갈렸다면<br>다시 복습할 수 있도록 알려주세요.</p><div class="confidence-options" role="group" aria-label="확신도 선택">${[['sure','확실해요','근거를 알고 골랐어요','check'],['unsure','헷갈려요','보기 사이에서 고민했어요','repeat'],['unknown','모르겠어요','추측해서 골랐어요','info']].map(([id,label,desc,glyph]) => `<button class="confidence-option ${confidence === id ? 'selected' : ''}" data-action="confidence" data-confidence="${id}" aria-pressed="${confidence === id}" ${result ? 'disabled' : ''}>${icon(glyph)}<span><strong>${label}</strong><small>${desc}</small></span><span class="radio-dot"></span></button>`).join('')}</div>${result ? actionButton(session.index === session.ids.length - 1 ? '학습 결과 보기' : '다음 문제','next') : `<button class="btn primary" data-action="submit-answer" ${!Number.isInteger(selected) || !confidence ? 'disabled' : ''}>정답 확인하기 ${icon('arrow')}</button>`}<span class="confidence-help">${result ? '학습 기록과 복습 일정을 저장했어요.' : '답과 확신도를 모두 선택해 주세요.'}</span></aside></div>`;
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
  state.session = { ids: pool.map(q => q.id), index: 0, results: [], selected: null, confidence: null, label };
  save(); navigate('session');
}
let remote=null;
async function checkCloud(dialog) {
  remote=null;
  const box=dialog.querySelector('.sync');
  try {
    const res=await fetch('/api/progress',{cache:'no-store'});
    if(!box.isConnected)return;
    if(res.status===401){
      box.innerHTML='<a class="btn secondary" href="/signin-with-chatgpt" target="_top">ChatGPT로 로그인</a>';
      return;
    }
    if(!res.ok)throw new Error();
    remote=await res.json();
    box.innerHTML=`<strong>계정 동기화</strong><p>${remote.revision?`저장된 기록 · ${new Date(remote.updated).toLocaleString('ko-KR')} · ${remote.state.attempts.length}회 풀이`:'아직 계정에 저장한 기록이 없습니다.'}</p>
      <div class="tool-row"><button type="button" class="btn secondary" data-action="upload">이 기기 기록 올리기</button>
      ${remote.revision?'<button type="button" class="btn secondary" data-action="download">계정 기록 가져오기</button>':''}</div>
      <p>직접 동기화할 때만 선택한 쪽의 전체 기록을 교체합니다. 기기를 바꾸기 전에 올리고 새 기기에서 가져오세요.</p>`;
  } catch {box.textContent='지금은 계정에 연결할 수 없습니다. 이 기기에 계속 저장합니다.';}
}
async function synchronize(action,button){
  if(!remote)return;
  const dialog=button.closest('dialog');
  if(state.mock && !state.mock.finished) return alert('모의고사 제출 후 동기화해 주세요.');
  if(action==='download'){
    if(!confirm('현재 기기 기록을 계정 기록으로 교체할까요? 기존 기록은 이 브라우저에 한 번 백업합니다.'))return;
    try {
      const incoming=loadState({getItem:()=>JSON.stringify(remote.state)});
      if(!remote.state || remote.state.version!==1 || incoming.attempts.length!==remote.state.attempts.length)throw new Error();
      storage.setItem(STORAGE_KEY+':before-import',JSON.stringify(state));
      storage.setItem(STORAGE_KEY,JSON.stringify(incoming));
      state=incoming;validateMock();dialog.close();navigate('today');toast('계정 기록을 가져왔어요.');
    } catch {alert('저장 공간 또는 기록 형식을 확인하세요.');}
    return;
  }
  if(remote.revision && !confirm('계정에 저장한 기록을 이 기기의 기록으로 교체할까요?'))return;
  button.disabled=true;
  try{
    const res=await fetch('/api/progress',{method:'PUT',headers:{'Content-Type':'application/json'},body:JSON.stringify({revision:remote.revision,state})});
    if(res.status===409)alert('다른 기기에서 변경된 기록이 있습니다. 계정 기록을 먼저 확인하세요.');
    else if(res.status===413)alert('저장 가능한 용량을 초과했습니다. JSON으로 백업하세요.');
    else if(!res.ok)throw new Error();
    else button.closest('.sync').textContent='계정에 저장했습니다.';
    await checkCloud(dialog);
  }catch{button.disabled=false;alert('업로드에 실패했습니다. 이 기기 기록은 유지됩니다.');}
}

function openSettings() {
  settingsReturnFocus = document.activeElement;
  const dialog = document.querySelector('#settings-dialog');
  dialog.innerHTML = `<form id="settings-form"><div class="dialog-header"><div><p class="eyebrow">MY STUDY SETTINGS</p><h2 id="settings-title">나에게 맞는 공부 설정</h2></div><button type="button" class="icon-button" data-action="close-settings" aria-label="설정 닫기">${icon('close')}</button></div><label class="form-label">어떻게 불러드릴까요?<input name="name" maxlength="20" value="${esc(state.settings.name)}" placeholder="수험생" required></label><div class="form-grid"><label class="form-label">목표 시험 연도<select name="year">${[2026,2027,2028].map(y => `<option value="${y}" ${state.settings.year === y ? 'selected' : ''}>${y}년</option>`).join('')}</select></label><label class="form-label">목표 평균 점수<input required type="number" min="0" max="100" name="targetScore" value="${state.settings.targetScore}"></label><label class="form-label">일일 학습 목표<select name="dailyGoal">${[5,10,20,30].map(n => `<option value="${n}" ${state.settings.dailyGoal === n ? 'selected' : ''}>하루 ${n}문항</option>`).join('')}</select></label></div><label class="form-label">준비하는 직렬<select name="trackId">${TRACKS.map(t => `<option value="${t.id}" ${t.id === state.settings.trackId ? 'selected' : ''} ${!t.available ? 'disabled' : ''}>${t.grade} ${t.name}${!t.available ? ' · 준비 중' : ''}</option>`).join('')}</select></label><label class="form-label">목표 시험일 <span class="optional">선택 · 직접 정한 날짜로 D-day를 계산해요</span><input type="date" name="targetDate" value="${esc(state.settings.targetDate)}" min="2026-01-01" max="2035-12-31"></label><div class="exam-notice">${icon('info')}<div>2027년부터 9급 공채 한국사는 한능검 3급 이상으로 대체됩니다.<a href="${EXAM_NOTICE}" target="_blank" rel="noopener noreferrer">인사혁신처 안내 확인 ↗</a></div></div><label class="checkbox-label"><input type="checkbox" name="historyCertified" ${state.settings.historyCertified ? 'checked' : ''}>한국사능력검정시험 3급 이상 취득 완료</label><p class="settings-help">이 항목은 나의 준비 상태를 기록하는 용도입니다.</p><div class="dialog-actions"><button type="button" class="btn secondary" data-action="backup">${icon('download')}기록 백업</button><button type="submit" class="btn primary">설정 저장 ${icon('check')}</button></div><p class="storage-note">학습 기록은 이 브라우저에 저장돼요. 브라우저 데이터를 삭제하면 기록도 삭제됩니다.</p><section class="sync">계정 확인 중…</section></form>`;
  dialog.showModal(); checkCloud(dialog);
}

app.addEventListener('click', event => {
  const button = event.target.closest('[data-action]');
  if (!button || button.disabled) return;
  const action = button.dataset.action;
  if (action==='upload'||action==='download') return synchronize(action,button);
  if (action.startsWith('mock-')) {
    if (action==='mock-start') {
      state.mock=makeMock(questions(),document.querySelector('#mock-paper').value,Number(document.querySelector('#mock-duration').value));
      taking=true;
    } else if (action==='mock-retry') {
      return startSession(state.mock.missed.map(id=>bank.get(id)), '모의고사 오답');
    } else if (!state.mock || state.mock.finished) return;
    else if (Date.now()>=state.mock.deadline) return finishMock();
    else if (action==='mock-resume') taking=true;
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
  if (action==='pace') return startSession(questions().filter(q=>q.kind==='official'&&!state.progress[q.id]).slice(0,planFor(state,questions()).pace),'시험일 맞춤 학습');
  if (action==='change-period') {weekly=!weekly; render(); return;}
  if (action === 'settings') return openSettings();
  if (action === 'close-settings') { document.querySelector('#settings-dialog').close(); settingsReturnFocus?.focus(); return; }
  if (action === 'navigate') return navigate(button.dataset.view);
  if (action === 'daily') return startSession(dailyPlan(state, questions()), '오늘의 공부');
  if (action === 'resume') return navigate('session');
  if (action === 'subject') { filters = defaultFilters({ subject:button.dataset.subject, source:questions().some(q => q.subjectId === button.dataset.subject && q.kind === 'official') ? 'official' : 'sample' }); return navigate('practice'); }
  if (action === 'filter-subject') { filters.subject = button.dataset.subject; filters.unit = ''; render(); return; }
  if (action === 'reset-filters') { filters = defaultFilters(); render(); return; }
  if (action === 'show-samples') { filters = defaultFilters({ subject:filters.subject, source:'sample' }); render(); return; }
  if (action === 'start-paper') return startSession(questions().filter(q => q.examId === button.dataset.exam && q.subjectId === button.dataset.subject).sort((a,b) => a.number-b.number), button.dataset.label);
  if (action === 'start-filtered') return startSession(filteredQuestions(), '과목별 학습');
  if (action === 'start-due') return startSession(dueQuestions(state, questions()), '오늘의 복습');
  if (action === 'single') return startSession(questions().filter(q => q.id === button.dataset.id), '한 문제 학습');
  if (action === 'review-tab') { reviewTab = button.dataset.tab; render(); return; }
  if (action === 'weak-unit') return startSession(questions().filter(q => q.subjectId === button.dataset.subject && q.unit === button.dataset.unit), '약점 집중 학습');
  if (action === 'bookmark') { const id = button.dataset.id; state.bookmarks = state.bookmarks.includes(id) ? state.bookmarks.filter(b => b !== id) : [...state.bookmarks, id]; save(); render(); return; }
  if (action === 'leave-session') return navigate('today');
  if (action === 'answer-option' && !state.session.results[state.session.index]) { state.session.selected = Number(button.dataset.index); save(); render(); return; }
  if (action === 'confidence' && !state.session.results[state.session.index]) { state.session.confidence = button.dataset.confidence; save(); render(); return; }
  if (action === 'submit-answer') {
    const session = state.session;
    if (!session || session.results[session.index]) return;
    const q = QUESTIONS.find(q => q.id === session.ids[session.index]);
    try { state = applyAnswer(state, q, session.selected, session.confidence); state.session.results.push(state.attempts.at(-1)); save(); render(); document.querySelector('.answer-feedback')?.scrollIntoView({ block: 'nearest', behavior: 'smooth' }); } catch (error) { toast(error.message); }
    return;
  }
  if (action === 'next') { if (!state.session.results[state.session.index]) return; state.session.index++; state.session.selected = null; state.session.confidence = null; save(); navigate('session'); return; }
  if (action === 'finish' || action === 'finish-insights') { state.session = null; save(); return navigate(action === 'finish' ? 'today' : 'insights'); }
  if (action === 'backup') {
    const blob = new Blob([JSON.stringify(state, null, 2)], { type:'application/json' });
    const url = URL.createObjectURL(blob); const link = document.createElement('a'); link.href = url; link.download = `gongbu-${dayKey()}.json`; link.click(); setTimeout(() => URL.revokeObjectURL(url), 1000); toast('학습 기록을 JSON 파일로 백업했어요.');
  }
});
app.addEventListener('change', event => {
  if (event.target.id==='mistake-subject') {mistakesSubject=event.target.value; mistakesUnit=''; render(); return;}
  if (event.target.id==='mistake-unit') {mistakesUnit=event.target.value; render(); return;}
  if (event.target.id === 'unit-filter') filters.unit = event.target.value;
  else if (event.target.id === 'status-filter') filters.status = event.target.value;
  else if (event.target.id === 'source-filter') { filters.source = event.target.value; filters.unit = ''; if (filters.source === 'sample') { filters.year = 'all'; filters.examType = 'all'; } }
  else if (event.target.id === 'year-filter') { filters.year = event.target.value; filters.unit = ''; }
  else if (event.target.id === 'exam-filter') { filters.examType = event.target.value; filters.unit = ''; }
  else return;
  render();
});
app.addEventListener('input', event => {
  if (event.target.id !== 'question-search') return;
  const position = event.target.selectionStart;
  filters.search = event.target.value; render();
  const input = document.querySelector('#question-search'); input.focus();
  try { input.setSelectionRange(position, position); } catch { /* Search fields may not expose a selection API. */ }
});
app.addEventListener('submit', event => {
  if (event.target.id !== 'settings-form') return;
  event.preventDefault();
  const form = new FormData(event.target);
  const nextYear = Number(form.get('year'));
  const trackId = String(form.get('trackId'));
  state.settings = { ...state.settings, name: String(form.get('name')).trim() || '수험생', year: nextYear, trackId: TRACKS.some(t => t.id === trackId && t.available) ? trackId : TRACKS[0].id, targetScore:Number(form.get('targetScore')), dailyGoal: Number(form.get('dailyGoal')), targetDate: String(form.get('targetDate')), historyCertified: form.get('historyCertified') === 'on' };
  if (!subjects().some(s => s.id === filters.subject)) { filters.subject = 'all'; filters.unit = ''; }
  save(); document.querySelector('#settings-dialog').close(); render(); toast('나에게 맞는 학습 설정을 저장했어요.');
});
window.addEventListener('hashchange', () => { const next = location.hash.slice(1); if (['today','practice','review','insights'].includes(next)) navigate(next); });
window.addEventListener('storage', event => { if (event.key === STORAGE_KEY) { state = loadState(storage); validateMock(); render(); toast('다른 탭의 학습 기록을 반영했어요.'); } });
render();

tick(); setInterval(tick,1000);
