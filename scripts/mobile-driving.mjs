import {readFile, readdir} from 'node:fs/promises';

const root = new URL('../mobile/content/', import.meta.url);
const read = async name => JSON.parse(await readFile(new URL(name, root), 'utf8'));
const programId = 'driving';
const subjectId = 'driving-theory';
const profileId = 'driving-ko';
const edition = '2026-11-30';

export function reviewedDrivingItems(meta, batches) {
  if (meta.language !== 'ko' || meta.effectiveDate !== edition ||
      meta.textTerms !== '이용허락범위 제한 없음' || meta.rows.length !== 1136) {
    throw Error('운전면허 한국어 원본 판본 또는 이용 조건 불일치');
  }
  const seen = new Set();
  return batches.flatMap(batch => {
    if (batch.schemaVersion !== 1 || batch.edition !== edition || !batch.unit?.trim() || !batch.items?.length)
      throw Error('운전면허 단원 확인 필요');
    return batch.items.map(item => {
      const {number, page, prompt, options, answer, explanation, choiceNotes} = item;
      const [n, pdfPage, count, key, mode] = meta.rows[number - 1] || [];
      if (n !== number || !Number.isInteger(number) || seen.has(n) || pdfPage !== page ||
          count !== 4 || mode !== 'one' || !Number.isInteger(answer) || String(answer) !== key ||
          (n >= 681 && n <= 1000) || !prompt?.trim() || !explanation?.trim() ||
          ![options, choiceNotes].every(a => Array.isArray(a) && a.length === count &&
            new Set(a).size === count && a.every(v => typeof v === 'string' && v.trim()))) {
        throw Error('운전면허 문항·정답·해설 대조 실패: ' + number);
      }
      seen.add(n);
      return {
        id: 'driving-ko-20261130-' + String(n).padStart(4, '0'),
        programId, profileId, subjectId, unit: batch.unit, kind: 'official', publishReady: true,
        examType: programId, examName: '운전면허 한국어 문제은행', examId: 'driving-ko-20261130',
        year: 2026, examDate: edition, number, subjectNumber: n, booklet: null,
        prompt, options, answer: answer - 1, explanation, choiceNotes,
        source: meta.agency, sourceUrl: meta.sourceUrl, answerSourceUrl: meta.downloadUrl,
        answerPublished: meta.published, sourceSha256: meta.sha256, answerSha256: meta.sha256,
        page, answerPage: page, license: meta.textTerms, licenseUrl: meta.catalogUrl, media: [],
        verification: {
          officialAnswersVerified: true, transcriptionSelfChecked: true,
          choiceAnalysisSelfChecked: true, expertReviewed: false, currentStandardReviewed: false,
          explanationStatus: 'self-authored-draft', checkedAt: meta.checked,
          paperReviewStatus: 'partial-review-pending', subjectReviewStatus: 'partial-review-pending',
        },
      };
    });
  });
}

// Keep the practice bank separate from complete, timed exam papers.
export async function addDrivingBank(curriculum, rules) {
  const meta = await read('reviews/driving-ko-20261130.json');
  const files = (await readdir(new URL('driving/', root))).filter(f => f.endsWith('.json')).sort();
  const batches = await Promise.all(files.map(f => read('driving/' + f)));
  const rows = reviewedDrivingItems(meta, batches);
  if (!rows.length || rules.profiles[profileId] || rules.programs.some(p => p.id === programId))
    throw Error('운전면허 과정이 비어 있거나 중복됨');
  rules.programs.push({id: programId, name: '운전면허', status: 'available'});
  rules.profiles[profileId] = {programId, optionCount: 4, sourceUrl: meta.sourceUrl, practiceOnly: true};
  curriculum.exams[programId] = '운전면허 학과시험';
  curriculum.subjects.push({id: subjectId, name: '학과시험', short: '운', icon: 'book',
    description: meta.scope + ' 한국어 문제은행', tint: '#e2f3ee', color: '#246959'});
  curriculum.tracks.push({id: profileId, programId, profileId, grade: '운전면허', name: '학과시험',
    source: programId, subjectIds: [subjectId], available: true});
  for (const [i, batch] of batches.entries()) {
    curriculum.units.push({id: 'unit-driving-' + files[i].slice(0, -5), subjectId,
      label: batch.unit, sourceLabels: [batch.unit]});
  }
  return rows.sort((a, b) => a.number - b.number);
}
