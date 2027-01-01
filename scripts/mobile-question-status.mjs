// Stored answer indices are zero based. Only an explicit official decision may
// classify an item as defective. A pending commentary never implies an error.
export function classifyQuestion(q) {
  const flags = [];
  const keys = q.acceptedAnswers ?? (q.answer == null ? [] : [q.answer]);
  if (q.voided) {
    if (keys.length) throw Error('채점 제외 문항에 정답이 있습니다: '+q.id);
    flags.push('void');
  } else if (!keys.length || !keys.includes(q.answer) || new Set(keys).size !== keys.length ||
             keys.some(i => !Number.isInteger(i) || i < 0 || i >= q.options.length)) {
    throw Error('허용 정답 오류: '+q.id);
  } else if (keys.length > 1) {
    flags.push(keys.length === q.options.length ? 'all' : 'multiple');
  }
  if (q.verification?.explanation === 'pending') {
    if (!q.verification.officialAnswersVerified || !q.explanation?.trim() || q.voided)
      throw Error('해설 보류 근거 확인 필요: '+q.id);
    flags.push('pending');
  }
  if (q.review && Object.hasOwn(q.review,'answer') && q.review.answer !== q.answer) {
    if (!q.review.basis || !q.review.checked || !q.review.url) throw Error('법령 변경 근거 누락: '+q.id);
    flags.push('law');
  }
  if (q.id === 'official-2026-national7-silviculture-24') flags.push('standard');
  if (q.id === 'official-2018-local-civil-08') flags.push('changed');
  if (q.verification?.officialError) {
    if (!q.verification.officialError.url || !q.verification.officialError.reason)
      throw Error('공식 출제 오류 공고 필요: '+q.id);
    flags.push('error');
  }
  return flags;
}

export function buildStatusLedger(records) {
  const entries = {}, counts = {};
  for (const q of records) {
    const flags = classifyQuestion(q);
    if (!flags.length) continue;
    for (const flag of flags) counts[flag] = (counts[flag] ?? 0)+1;
    const source = q.answerSourceUrl || q.sourceUrl;
    if (!source) throw Error('상태 근거 누락: '+q.id);
    entries[q.id] = {flags, source, review:q.review?.url, checked:q.review?.checked,
      decision:q.verification?.officialError, reviewFile:q.verification?.reviewFile};
  }
  return {schemaVersion:1, inspected:records.length, counts, entries};
}
