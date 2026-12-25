import{examRules}from'./curriculum.js';
import { loadState, STORAGE_KEY } from './learning.js';

export function parseBackup(text) {
  if (typeof text !== 'string' || text.length > 20 * 1024 * 1024) throw new Error('20MB 이하의 학습 기록 JSON을 선택해 주세요.');
  let raw;
  try { raw = JSON.parse(text); } catch { throw new Error('올바른 JSON 파일이 아닙니다.'); }
  if (!raw || raw.version !== 1 || !raw.settings || typeof raw.settings !== 'object' || Array.isArray(raw.settings) || !raw.progress || typeof raw.progress !== 'object' || Array.isArray(raw.progress) || !Array.isArray(raw.attempts) || !Array.isArray(raw.bookmarks)) throw new Error('지원하는 공:부 학습 백업 형식이 아닙니다.');
  const restored = loadState({ getItem:key => key === STORAGE_KEY ? text : null });
  if (restored.attempts.length !== raw.attempts.length || Object.keys(restored.progress).length !== Object.keys(raw.progress).length || restored.bookmarks.length !== raw.bookmarks.length) throw new Error('손상된 학습 기록이 포함되어 복원을 중단했습니다.');
  if (raw.session && !restored.session) throw new Error('학습 세션 형식이 손상되었습니다.');
  if (raw.handoff && !restored.handoff) throw new Error('이어 풀기 기록 형식이 손상되었습니다.');
  if (raw.mock && !restored.mock) throw new Error('모의고사 기록 형식이 손상되었습니다.');
  function validateSession(session){
    if(!session)return;
    const maximum=(examRules.profiles[session.profileId||'civil-choice']?.optionCount||4)-1;
    const invalidResult = (result, i) => !result || result.questionId !== session.ids[i] ||
      (result.excluded !== true && typeof result.correct !== 'boolean') ||
      (!(result.excluded === true && result.answer == null) && (!Number.isInteger(result.answer) || result.answer < 0 || result.answer > maximum)) ||
      (!(result.excluded === true && result.confidence == null) && !['sure','unsure','unknown'].includes(result.confidence));
    if ((session.label != null && typeof session.label !== 'string') ||
        (!session.batch && (session.results.length < session.index || session.results.length > session.index + 1)) ||
        session.results.some(invalidResult) ||
        (session.selected != null && (!Number.isInteger(session.selected) || session.selected < 0 || session.selected > maximum)) ||
        (session.confidence != null && !['sure','unsure','unknown'].includes(session.confidence))) throw new Error('학습 세션 형식이 손상되었습니다.');
  }
  validateSession(raw.session);
  if(raw.studySpaces&&(typeof raw.studySpaces!=='object'||Array.isArray(raw.studySpaces)))throw Error('시험별 기록 형식이 손상되었습니다.');
  for(const [id,space]of Object.entries(raw.studySpaces||{})){
    const saved=restored.studySpaces[id];
    if(!saved||(space.session&&!saved.session)||(space.mock&&!saved.mock))throw Error('시험별 이어 풀기 기록이 손상되었습니다.');
    validateSession(space.session);
  }
  return restored;
}
