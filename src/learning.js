import{programOfTrack,trackForProgram}from'./exam-engine.js';
import {examRules} from './curriculum.js';
import {accepts} from './answer-key.js';
import { unionRanges } from './focus.js';
export const STORAGE_KEY = 'gongbu:v1';
export const INTERVALS = [1, 3, 7, 14, 30];
export function dayKey(date = new Date()) {
  return `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}-${String(date.getDate()).padStart(2, '0')}`;
}
export function addDays(key, days) {
  const date = new Date(`${key}T12:00:00`);
  date.setDate(date.getDate() + days);
  return dayKey(date);
}
export function initialState() {
  return { version: 1, settings: { name: '수험생', programId:'civil-service', programPreferences:{}, includeOther:false, historyPractice:false, trackId: 'general-admin-9', year: examRules.defaultStudyYear, targetDate: '', dailyGoal: 10, targetScore: 85, historyCertified: false }, progress: {}, attempts: [], focus: [], edits: {}, bookmarks: [], studySpaces:{}, mock: null, session: null, handoff:null, handoffAt:0 };
}
function readSession(s){
  if(!s || !Array.isArray(s.ids) || !s.ids.length || !s.ids.every(id=>typeof id==='string')
    || !Number.isInteger(s.index) || s.index<0 || s.index>s.ids.length
    || !Array.isArray(s.results) || s.results.length>s.ids.length
    || !s.results.every(r=>r&&typeof r==='object')
    || (s.batch && !Array.isArray(s.drafts))
    || (s.crossed && !Object.values(s.crossed).every(Array.isArray))) return null;
  return s;
}
function readMock(m){
  const profile=examRules.profiles[m?.profileId||'civil-choice'];
  return m&&profile&&Array.isArray(m.ids)&&profile.subjectCounts.some(n=>n*profile.questionsPerSubject===m.ids.length)&&new Set(m.ids).size===m.ids.length&&m.ids.every(id=>typeof id==='string')&&Number.isFinite(m.deadline)&&Number.isInteger(m.index)&&m.index>=0&&m.index<m.ids.length&&(!m.paused||Number.isFinite(m.remaining))&&Array.isArray(m.answers)&&m.answers.length===m.ids.length&&m.answers.every(n=>n===null||Number.isInteger(n)&&n>=0&&n<profile.optionCount)&&(!m.finished||(m.scores&&Array.isArray(m.missed)))?m:null;
}
export function loadState(storage) {
  try {
    const raw = JSON.parse(storage.getItem(STORAGE_KEY));
    if (!raw || raw.version !== 1) return initialState();
    const fresh = initialState();
    const progress = Object.fromEntries(Object.entries(raw.progress || {}).filter(([, p]) => p && Number.isInteger(p.stage) && p.stage >= 0 && p.stage < INTERVALS.length && /^\d{4}-\d{2}-\d{2}$/.test(p.due) && Number.isInteger(p.count) && typeof p.correct === 'boolean'));
    const settings = { ...fresh.settings, ...raw.settings };
    settings.name = typeof settings.name === 'string' ? settings.name.slice(0, 20) : '수험생';
    settings.year = examRules.studyYears.includes(Number(settings.year)) ? Number(settings.year) : examRules.defaultStudyYear;
    settings.dailyGoal = [5, 10, 20, 30].includes(Number(settings.dailyGoal)) ? Number(settings.dailyGoal) : 10;
    settings.targetScore = Number.isInteger(settings.targetScore) && settings.targetScore >= 0 && settings.targetScore <= 100 ? settings.targetScore : 85;
    settings.trackId = typeof settings.trackId === 'string' ? settings.trackId : fresh.settings.trackId;
    settings.targetDate = typeof settings.targetDate === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(settings.targetDate) ? settings.targetDate : '';
    const attempts = Array.isArray(raw.attempts) ? raw.attempts.filter(a => a && typeof a.questionId === 'string' && typeof a.correct === 'boolean' && /^\d{4}-\d{2}-\d{2}$/.test(a.day) && ['sure','unsure','unknown'].includes(a.confidence)) : [];
    const session = readSession(raw.session);
    const handoff = readSession(raw.handoff);
    const handoffAt = Number.isSafeInteger(raw.handoffAt) && raw.handoffAt>0 ? raw.handoffAt : 0;
    const mock = readMock(raw.mock);
    const inferred=programOfTrack(trackForProgram(settings.programId,settings.trackId));
    settings.programId=inferred;
    settings.programPreferences=settings.programPreferences&&typeof settings.programPreferences==='object'&&!Array.isArray(settings.programPreferences)?settings.programPreferences:{};
    const studySpaces=Object.fromEntries(Object.entries(raw.studySpaces||{}).filter(([id,v])=>examRules.programs.some(p=>p.id===id)&&v&&Number.isSafeInteger(v.updatedAt)).map(([id,v])=>[id,{session:readSession(v.session),mock:readMock(v.mock),updatedAt:v.updatedAt}]));
    const edits = Object.fromEntries(Object.entries(raw.edits || {}).filter(([k,v])=>
      /^(setting|star):[가-힣a-zA-Z0-9-]+$/.test(k) && Number.isSafeInteger(v) && v>0));
    const focus = Array.isArray(raw.focus) ? unionRanges(raw.focus) : [];
    return { ...fresh, settings, studySpaces, edits, focus, progress, attempts, session, handoff, handoffAt, mock, bookmarks: Array.isArray(raw.bookmarks) ? raw.bookmarks.filter(id => typeof id === 'string') : [] };
  } catch { return initialState(); }
}
export function activeSubjects(state, tracks, subjects) {
  const track = tracks.find(t => t.id === state.settings.trackId && t.available) || tracks[0];
  const ids = [...track.subjectIds];
  if(programOfTrack(track)==='civil-service'&&!track.source && (examRules.historyQuestionYears.includes(state.settings.year)||state.settings.historyPractice)) ids.push(examRules.historySubjectId);
  return subjects.filter(s => ids.includes(s.id));
}
export function dueQuestions(state, questions, today = dayKey()) {
  return questions.filter(q => state.progress[q.id]?.due <= today).sort((a, b) => state.progress[a.id].due.localeCompare(state.progress[b.id].due));
}
// Rank fresh questions by the last 12 responses per unit. A guessed correct
// answer is a weaker signal than a mistake. Keep all subjects in rotation.
export function recommendations(state, questions, today = dayKey()) {
  const bank = new Map(questions.map(q=>[q.id,q]));
  const done = new Set();
  const units = new Map();
  const subjects = new Map();
  const unitKey = q => q.subjectId + ':' + q.unit;
  for (const a of state.attempts) {
    const q = bank.get(a.questionId);
    if (!q) continue;
    if (a.day === today) done.add(q.id);
    for (const [map,key] of [[units,unitKey(q)],[subjects,q.subjectId]]) {
      const list = map.get(key) || [];
      list.push(a);
      if (list.length > 12) list.shift();
      map.set(key,list);
    }
  }
  function need(rows=[]) {
    if (!rows.length) return 0;
    const score = rows.reduce((sum,a)=>sum+(a.correct ? (a.confidence==='sure' ? 1 : 0.6) : 0),0);
    return Math.max(0,state.settings.targetScore/100-score/rows.length);
  }
  const scores = new Map(questions.map(q=>[q.id,need(units.get(unitKey(q)))*2 + need(subjects.get(q.subjectId))]));
  const priority = q => scores.get(q.id);
  const left = Math.max(0,state.settings.dailyGoal-done.size);
  const due = dueQuestions(state,questions,today).filter(q=>!done.has(q.id))
    .sort((a,b)=>state.progress[a.id].due.localeCompare(state.progress[b.id].due) ||
      Number(state.progress[a.id].correct)-Number(state.progress[b.id].correct) || priority(b)-priority(a));
  const unseen = questions.filter(q=>!q.voided&&!state.progress[q.id] && !done.has(q.id));
  const fresh = [];
  for (const kind of ['official','sample']) {
    const groups = new Map();
    for (const q of unseen.filter(q=>q.kind===kind)) {
      if (!groups.has(q.subjectId)) groups.set(q.subjectId,[]);
      groups.get(q.subjectId).push(q);
    }
    const rank = (a,b)=>priority(b)-priority(a) || (b.year||0)-(a.year||0);
    const queues = [...groups.values()].map(group=>group.sort(rank));
    while (queues.some(queue=>queue.length)) {
      queues.filter(queue=>queue.length).sort((a,b)=>rank(a[0],b[0])).forEach(queue=>fresh.push(queue.shift()));
    }
  }
  // Leave room for new material when recurring reviews fill the entire goal.
  const days = Math.round((Date.parse(state.settings.targetDate)-Date.parse(today))/86400000);
  const pace = days>0 ? Math.ceil(fresh.filter(q=>q.kind==='official').length/days) : 0;
  const reserve = Math.min(fresh.length,Math.floor(left/2),Math.max(Math.floor(left/4),pace));
  const review = due.slice(0,left-reserve);
  const next = fresh.slice(0,left-review.length);
  const weak = next.filter(q=>priority(q)>0);
  const regular = next.filter(q=>priority(q)===0);
  return { review, weak, regular, fresh, plan:[...review,...next] };
}
export function dailyPlan(state, questions, today = dayKey()) {
  return recommendations(state, questions, today).plan;
}
export function applyAnswer(state, question, answer, confidence, today = dayKey(), mock = false) {
  if ((!(mock && answer === null) && (!Number.isInteger(answer) || answer < 0 || answer >= question.options.length)) || !['sure','unsure','unknown'].includes(confidence)) throw new Error('답과 확신도를 선택해 주세요.');
  if(question.answer===null) throw Error('정답 없음 · 채점 제외');
  const correct = accepts(question,answer);
  const previous = state.progress[question.id];
  const stage = correct && confidence === 'sure' ? (previous ? Math.min(previous.stage + 1, INTERVALS.length - 1) : 0) : 0;
  const due = addDays(today, INTERVALS[stage]);
  const result = { id: crypto.randomUUID(), at: Date.now(), ...(mock ? {mock:true} : {}), questionId: question.id, answer, correct, confidence, day: today, due };
  if(question.contentRevision)Object.assign(result,{contentRevision:question.contentRevision,gradingRevision:question.gradingRevision||1});
  return { ...state, progress: { ...state.progress, [question.id]: { stage, due, correct, confidence, count: (previous?.count || 0) + 1, lastStudied: today } }, attempts: [...state.attempts, result] };
}
export function summary(state, questions, today = dayKey()) {
  const ids = new Set(questions.map(q => q.id));
  const attempts = state.attempts.filter(a => ids.has(a.questionId));
  const todayAttempts = attempts.filter(a => a.day === today);
  const studiedDays = new Set(attempts.map(a => a.day));
  for (const [a,b] of state.focus) {
    const end = dayKey(new Date(Math.min(Date.now(),b-1)));
    for (let d = dayKey(new Date(a)); d<=end; d=addDays(d,1)) studiedDays.add(d);
  }
  let cursor = studiedDays.has(today) ? today : addDays(today, -1);
  let streak = 0;
  while (studiedDays.has(cursor)) { streak++; cursor = addDays(cursor, -1); }
  return { attempts, todayAttempts, todayCount: new Set(todayAttempts.map(a => a.questionId)).size, studied: questions.filter(q => state.progress[q.id]).length, accuracy: attempts.length ? Math.round(attempts.filter(a => a.correct).length / attempts.length * 100) : null, streak, due: dueQuestions(state, questions, today) };
}
export function subjectStats(state, questions, subjectId) {
  const pool = questions.filter(q => q.subjectId === subjectId);
  const ids = new Set(pool.map(q => q.id));
  const attempts = state.attempts.filter(a => ids.has(a.questionId));
  return { total: pool.length, studied: pool.filter(q => state.progress[q.id]).length, count: attempts.length, accuracy: attempts.length ? Math.round(attempts.filter(a => a.correct).length / attempts.length * 100) : null };
}
export function unitStats(state, questions) {
  const groups = new Map();
  for (const q of questions) {
    const key = `${q.subjectId}:${q.unit}`;
    if (!groups.has(key)) groups.set(key, { subjectId: q.subjectId, unit: q.unit, ids: new Set() });
    groups.get(key).ids.add(q.id);
  }
  return [...groups.values()].map(g => {
    const attempts = state.attempts.filter(a => g.ids.has(a.questionId));
    return { subjectId: g.subjectId, unit: g.unit, count: attempts.length, wrong: attempts.filter(a => !a.correct).length, uncertain: attempts.filter(a => a.confidence !== 'sure').length, accuracy: attempts.length ? Math.round(attempts.filter(a => a.correct).length / attempts.length * 100) : null };
  }).filter(g => g.count).sort((a, b) => a.accuracy - b.accuracy || b.uncertain - a.uncertain || b.count - a.count);
}
