const escape = value => String(value ?? '').replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);
export function detailedSolution(question) {
  const s = question.solution;
  if(question.programId==='realtor') {
    const notes=question.studyNotes||{};
    const paragraph=(label,value)=>value?`<h3>${label}</h3><p>${escape(value)}</p>`:'';
    const refs=(question.references||[]).filter(ref=>{try{return new URL(ref.url).protocol==='https:';}catch{return false;}});
    return `<section class="detailed-solution" aria-label="공인중개사 자체 해설"><p class="solution-status">공:부 자체 작성 · 공식 최종정답 대조${s?.reviewStatus==='self-checked'?' · 자체 검산':''}<br>전문 감수 전 · 출제 당시 기준 · 현행 법령 전체 검토 전</p>
      ${paragraph('핵심 개념',notes.keyConcept)}${paragraph('적용 공식',s?.formula)}${paragraph('공식의 의미',s?.meaning)}${paragraph('기호와 단위',s?.symbols)}
      ${s?.steps?.length?`<h3>풀이 순서와 계산</h3><ol>${s.steps.map(step=>`<li>${escape(step)}</li>`).join('')}</ol>`:''}
      ${paragraph('암기 포인트',notes.memoryPoint||s?.memory)}${paragraph('자주 출제되는 함정',notes.trap)}${paragraph('자주 하는 실수',s?.mistake)}${paragraph('빠른 확인',s?.fast)}
      ${refs.length?`<details><summary>해설 근거 원문</summary><p>출제 당시 해설의 근거입니다. 현행 법령 전체 검토 완료를 뜻하지 않습니다.</p>${refs.map(ref=>`<p><a href="${escape(ref.url)}" target="_blank" rel="noopener noreferrer">${escape(ref.label||ref.title||'공식 근거')}</a></p>`).join('')}</details>`:''}</section>`;
  }
  if (!s) return '';
  const safeLink = url => {try {return new URL(url).protocol === 'https:';} catch {return false;}};
  return `<section class="detailed-solution" aria-label="단계별 자체 해설">
    <p class="solution-status">공:부 자체 작성 · 공식 최종정답 대조 · 자체 검산<br>전문 감수 전 · 현행 설계기준 개정 전체 대조 전</p>
    <h3>적용 공식과 핵심 개념</h3><p class="solution-formula">${escape(s.formula)}</p>
    <p>${escape(s.symbols)}</p><h3>풀이 순서</h3><ol>${s.steps.map(step => `<li>${escape(step)}</li>`).join('')}</ol>
    <h3>암기 포인트</h3><p>${escape(s.memory)}</p><h3>자주 하는 실수</h3><p>${escape(s.mistake)}</p>
    ${s.fast ? `<h3>빠른 확인</h3><p>${escape(s.fast)}</p>` : ''}
    ${s.references?.length ? `<details><summary>관련 설계기준 원문</summary><p>아래는 관련 기준 열람 링크입니다. 해설은 출제 당시 기준이며 현행 개정 검토 완료를 뜻하지 않습니다.</p>${s.references.filter(ref => safeLink(ref.url)).map(ref => `<p><a href="${escape(ref.url)}" target="_blank" rel="noopener noreferrer">${escape(ref.title)}</a></p>`).join('')}</details>` : ''}
    </section>`;
}
