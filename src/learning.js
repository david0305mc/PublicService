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
  return { version: 1, settings: { name: '수험생', trackId: 'general-admin-9', year: 2027, targetDate: '', dailyGoal: 10, targetScore: 85, historyCertified: false }, progress: {}, attempts: [], bookmarks: [], mock: null, session: null };
}
export function loadState(storage) {
  try {
    const raw = JSON.parse(storage.getItem(STORAGE_KEY));
    if (!raw || raw.version !== 1) return initialState();
    const fresh = initialState();
    const progress = Object.fromEntries(Object.entries(raw.progress || {}).filter(([, p]) => p && Number.isInteger(p.stage) && p.stage >= 0 && p.stage < INTERVALS.length && /^\d{4}-\d{2}-\d{2}$/.test(p.due) && Number.isInteger(p.count) && typeof p.correct === 'boolean'));
    const settings = { ...fresh.settings, ...raw.settings };
    settings.name = typeof settings.name === 'string' ? settings.name.slice(0, 20) : '수험생';
    settings.year = [2026, 2027, 2028].includes(Number(settings.year)) ? Number(settings.year) : 2027;
    settings.dailyGoal = [5, 10, 20, 30].includes(Number(settings.dailyGoal)) ? Number(settings.dailyGoal) : 10;
    settings.targetScore = Number.isInteger(settings.targetScore) && settings.targetScore >= 0 && settings.targetScore <= 100 ? settings.targetScore : 85;
    settings.trackId = typeof settings.trackId === 'string' ? settings.trackId : fresh.settings.trackId;
    settings.targetDate = typeof settings.targetDate === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(settings.targetDate) ? settings.targetDate : '';
    const attempts = Array.isArray(raw.attempts) ? raw.attempts.filter(a => a && typeof a.questionId === 'string' && typeof a.correct === 'boolean' && /^\d{4}-\d{2}-\d{2}$/.test(a.day) && ['sure','unsure','unknown'].includes(a.confidence)) : [];
    const session = raw.session && Array.isArray(raw.session.ids) && raw.session.ids.every(id => typeof id === 'string') && Number.isInteger(raw.session.index) && raw.session.index >= 0 && raw.session.index <= raw.session.ids.length && Array.isArray(raw.session.results) ? raw.session : null;
    const m = raw.mock;
    const mock = m && Array.isArray(m.ids) && m.ids.length === 80 && new Set(m.ids).size === 80 &&
      Number.isFinite(m.deadline) && Number.isInteger(m.index) && m.index >= 0 && m.index < 80 &&
      Array.isArray(m.answers) && m.answers.length === 80 && m.answers.every(n => n === null || (Number.isInteger(n) && n >= 0 && n < 4)) &&
      (!m.finished || (m.scores && Array.isArray(m.missed))) ? m : null;
    return { ...fresh, settings, progress, attempts, session, mock, bookmarks: Array.isArray(raw.bookmarks) ? raw.bookmarks.filter(id => typeof id === 'string') : [] };
  } catch { return initialState(); }
}
export function activeSubjects(state, tracks, subjects) {
  const track = tracks.find(t => t.id === state.settings.trackId && t.available) || tracks[0];
  const ids = track.subjectIds;
  return subjects.filter(s => ids.includes(s.id));
}
export function dueQuestions(state, questions, today = dayKey()) {
  return questions.filter(q => state.progress[q.id]?.due <= today).sort((a, b) => state.progress[a.id].due.localeCompare(state.progress[b.id].due));
}
export function dailyPlan(state, questions, today = dayKey()) {
  const ids = new Set(questions.map(q => q.id));
  const completed = new Set(state.attempts.filter(a => a.day === today && ids.has(a.questionId)).map(a => a.questionId));
  const remaining = Math.max(0, state.settings.dailyGoal - completed.size);
  const due = dueQuestions(state, questions, today).filter(q => !completed.has(q.id));
  // Prioritize genuine past questions; alternate the available subjects.
  const unstudied = questions.filter(q => !state.progress[q.id] && !completed.has(q.id));
  const official = unstudied.filter(q => q.kind === 'official');
  const newPool = official.length ? official : unstudied;
  const groups = new Map();
  newPool.forEach(q => { if (!groups.has(q.subjectId)) groups.set(q.subjectId, []); groups.get(q.subjectId).push(q); });
  const fresh = [];
  while ([...groups.values()].some(group => group.length)) for (const group of groups.values()) if (group.length) fresh.push(group.shift());
  return [...due, ...fresh].slice(0, remaining);
}
export function applyAnswer(state, question, answer, confidence, today = dayKey(), mock = false) {
  if ((!(mock && answer === null) && (!Number.isInteger(answer) || answer < 0 || answer >= question.options.length)) || !['sure','unsure','unknown'].includes(confidence)) throw new Error('답과 확신도를 선택해 주세요.');
  const correct = question.answer === answer;
  const previous = state.progress[question.id];
  const stage = correct && confidence === 'sure' ? (previous ? Math.min(previous.stage + 1, INTERVALS.length - 1) : 0) : 0;
  const due = addDays(today, INTERVALS[stage]);
  const result = { ...(mock ? {mock:true} : {}), questionId: question.id, answer, correct, confidence, day: today, due };
  return { ...state, progress: { ...state.progress, [question.id]: { stage, due, correct, confidence, count: (previous?.count || 0) + 1, lastStudied: today } }, attempts: [...state.attempts, result] };
}
export function summary(state, questions, today = dayKey()) {
  const ids = new Set(questions.map(q => q.id));
  const attempts = state.attempts.filter(a => ids.has(a.questionId));
  const todayAttempts = attempts.filter(a => a.day === today);
  const studiedDays = new Set(attempts.map(a => a.day));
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
