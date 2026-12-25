const escape = value => String(value ?? '').replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);
export function detailedSolution(question) {
  const s = question.solution;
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
