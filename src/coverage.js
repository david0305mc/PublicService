import{contentManifest as m}from'./content-index.js';
import{SUBJECTS,TRACKS}from'./curriculum.js';
const esc=v=>String(v??'').replace(/[&<>"']/g,c=>'&#'+c.charCodeAt(0)+';');
const names=new Map(SUBJECTS.map(s=>[s.id,s.name]));
const bytes=n=>new Intl.NumberFormat('ko-KR',{maximumFractionDigits:2}).format(n/1e6)+' MB';
const rows=m.coverage;
const hann=rows.find(r=>r.subjectId==='hann-history');
document.querySelector('#coverage').innerHTML=`<header><a href="/#today">공:부 학습실</a><h1>자료 수록·검수 현황</h1><p>공식 ${m.official.toLocaleString()}문항 · 예제 ${m.samples}문항 · 과목·연도별 ${m.chunks.length}개 자료</p></header>
<p>배포 기본 자료 기준이며 운영 관리자의 추가·수정 문항은 별도입니다. 상세 해설의 자체 검산과 전문 감수는 다릅니다. 법령 검토 근거 기록은 이번 배포의 현행 재검토 완료를 뜻하지 않습니다.</p>
<div class="coverage-scroll"><table><thead><tr>${['과목','공식 문항','기출 연도','전체 선지 해설','상세 해설 자체검산','전문 감수','법령 근거 기록','이미지 누락'].map(t=>'<th>'+t+'</th>').join('')}</tr></thead><tbody>${rows.map(r=>`<tr><th>${esc(names.get(r.subjectId))}</th><td>${r.official}</td><td>${r.years.join(', ')||'준비 중'}</td><td>${r.choiceNotes}</td><td>${r.detailed}</td><td>${r.expertReviewed}</td><td>${r.legalReviewRecorded}</td><td>${r.missingImages}</td></tr>`).join('')}</tbody></table></div>
<h2>시험별 수록</h2><ul>${m.programCoverage.map(p=>`<li>${esc(p.name)} · 공식 ${p.official}문항 · ${p.papers}회차${p.status==='preparing'?' · 자료 준비 중':''}</li>`).join('')}</ul><p>한능검은 심화만 제공합니다. 자체 해설 초안 ${hann?.official||0}개 중 전체 선지 해설 ${hann?.choiceNotes||0}개입니다. 전문 감수 완료는 ${hann?.expertReviewed||0}개입니다.</p><h2>직렬별 과목</h2><ul>${TRACKS.filter(t=>t.grade==='9급').map(t=>`<li>${esc(t.name)}: ${t.subjectIds.map(id=>esc(names.get(id))+' '+(rows.find(r=>r.subjectId===id)?.official||0)+'문항').join(' · ')}</li>`).join('')}</ul>
<p>학습 데이터 ${bytes(m.dataBytes)} · 수식/도면 ${m.images}개 ${bytes(m.imageBytes)}. 공통과목은 직렬마다 복제하지 않습니다.</p>
<details><summary>콘텐츠 업데이트 이력</summary>${m.history.releases.slice().reverse().map(r=>`<p>추가 ${r.added}개 · 수정 ${r.changed}개 · 채점 관련 변경 ${r.gradingChanged}개${r.baseline?' · 최초 버전 기준 등록':''}</p>`).join('')}</details>`;
