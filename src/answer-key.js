// Keep the original scoring key visible when a later legal review changes it.
// A multiple key means that any ONE of its printed choices receives credit.
export function officialKey(q) {
  if (q.voided) return [];
  if (q.acceptedAnswers) return q.acceptedAnswers;
  const key=q.originalAnswer ?? q.answer;
  return key===null ? [] : [key];
}
export function scoringKey(q) {
  if (q.voided || q.answer===null) return [];
  return q.originalAnswer!==undefined ? [q.answer] : officialKey(q);
}
export function accepts(q,choice) {
  return Number.isInteger(choice) && scoringKey(q).includes(choice);
}
export function keyLabel(key) {
  return key.length ? key.map(i=>(i+1)+'번').join(' 또는 ') : '없음';
}
export function reviewStatus(q) {
  if (!q.review) return 'none';
  if (q.review.answer===null) return 'skip';
  const key=officialKey(q);
  return key.length===1 && key[0]===q.review.answer ? 'same' : 'new';
}
