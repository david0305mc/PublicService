import { archive } from './archive.js';
import { papers } from './papers.js';

const notice = id => `https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=${id}`;

export const scanQuestions = [...papers,...archive].flatMap(paper => {
  const { examDate, examType, subjectId, booklet, answerPublished, answerPage, qid, aid } = paper;
  const year = Number(examDate.slice(0, 4));
  const base = `/exams/${examType}-${year}`;
  return paper.entries.map((entry, index) => ({
    ...entry,
    id: `official-${year}-${examType}-${subjectId}-${String(index + 1).padStart(2, '0')}`,
    kind: 'official', source: '인사혁신처', year, examDate, examType, subjectId, booklet, answerPublished,
    examName: examType === 'local' ? '지방직 9급' : '국가직 9급',
    examId: `${examType}-9-${year}`,
    number: index + 1,
    options: ['①', '②', '③', '④'],
    questionPdf: `${base}-${subjectId}.pdf`,
    image: `${base}-${subjectId}-${index + 1}.webp`,
    answerPdf: `${base}-answers.pdf#page=${answerPage}`,
    sourceUrl: notice(qid), answerSourceUrl: notice(aid),
    explanationSource: '공:부 자체 학습 해설 · 출제 당시 기준'
  }));
});
