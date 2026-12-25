import { addDays, applyAnswer, dayKey } from './learning.js';

export const subjectOrder = ['korean','english','law','admin'];
export function makeMock(pool, examId, minutes, now = Date.now()) {
  const ids = subjectOrder.flatMap(subject => pool.filter(q => q.examId === examId && q.subjectId === subject)
    .sort((a,b) => a.number - b.number).map(q => q.id));
  if (ids.length !== 80 || ![80,90,100,110].includes(minutes)) throw new Error('시험 구성을 확인해 주세요.');
  return { ids, examId, index:0, deadline:now + minutes * 60000, answers:Array(80).fill(null) };
}

export function grade(state, pool, today = dayKey()) {
  const mock = state.mock;
  if (!mock || mock.finished) return state;
  let next = state;
  const scores = Object.fromEntries(subjectOrder.map(id => [id,0]));
  const missed = [];
  mock.ids.forEach((id,i) => {
    const q = pool.find(item => item.id === id);
    const answer = mock.answers[i];
    if (answer === q.answer) scores[q.subjectId] += 5;
    else missed.push(id);
    next = applyAnswer(next, q, answer, answer === null ? 'unknown' : 'unsure', today, true);
  });
  return {...next, mock:{...mock, scores, missed, finished:today, finishedAt:Date.now()}};
}

export function planFor(state, pool, today = dayKey()) {
  const remaining = pool.filter(q => q.kind === 'official' && !state.progress[q.id]).length;
  const days = state.settings.targetDate ? Math.round((Date.parse(state.settings.targetDate)-Date.parse(today))/86400000) : null;
  return {remaining,days,pace:days > 0 ? Math.ceil(remaining/days) : 0};
}

export function trends(attempts, pool, weekly, today = dayKey()) {
  const span = weekly ? 7 : 1;
  const subjects = new Map(pool.map(q => [q.id,q.subjectId]));
  return Array.from({length:7},(_,index) => {
    const end = addDays(today,(index-6)*span);
    const start = addDays(end,1-span);
    const rows = attempts.filter(a => a.day >= start && a.day <= end && subjects.has(a.questionId));
    const scores = subjectOrder.map(id => {
      const group = rows.filter(a => subjects.get(a.questionId) === id);
      return group.length ? Math.round(100*group.filter(a=>a.correct).length/group.length) : null;
    });
    return {start,end,count:rows.length,scores};
  });
}
