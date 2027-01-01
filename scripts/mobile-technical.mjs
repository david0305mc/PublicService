import {readFile} from 'node:fs/promises';

// One original written practice set per qualification. The syllabus year is
// not a sitting date. Never attach official answer fields to these samples.
const programs = [
  ['industrial-safety', 1431, 180, ['safety-prevention', 'safety-human', 'safety-machine',
    'safety-electric', 'safety-chemical', 'safety-build']],
  ['electrical-engineer', 1150, 150, ['ee-field', 'ee-power', 'ee-machines', 'ee-control', 'ee-install']],
  ['electrical-craftsman', 7780, 60, ['ec-theory', 'ec-machines', 'ec-install']],
];

export function validatePracticeSubject(subject, id) {
  const valid = v => typeof v === 'string' && v.trim() && v === v.trim();
  if (subject.id !== id || !valid(subject.name) || subject.items?.length !== 20)
    throw Error('필기 연습 과목 구성 오류: ' + id);
  for (const [i, item] of subject.items.entries()) {
    const {prompt, options, answer, explanation} = item;
    if (item.number !== i + 1 || !valid(prompt) || !valid(explanation) ||
        !Array.isArray(options) || options.length !== 4 || new Set(options).size !== 4 ||
        !options.every(valid) || !Number.isInteger(answer) || answer < 0 || answer > 3)
      throw Error('필기 연습 문항 오류: ' + id + '/' + (i + 1));
  }
}

export async function addTechnicalPractice(curriculum, rules) {
  const questions = [];
  const prompts = new Set();
  for (const [programId, code, minutes, subjectIds] of programs) {
    const program = rules.programs.find(p => p.id === programId);
    const profileId = programId + '-written';
    const examId = profileId + '-2026-practice';
    const examName = program.name + ' 자체 연습';
    const sourceUrl = 'https://www.q-net.or.kr/crf005.do?id=crf00503&jmCd=' + code;
    if (program.status !== 'preparing' || rules.profiles[profileId]) throw Error('필기 과정 중복: ' + programId);
    program.status = 'available';
    rules.profiles[profileId] = {programId, optionCount: 4, questionsPerSubject: 20,
      minutes, sourceUrl, practiceOnly: true, passScore: 60,
      subjectMinimum: programId === 'electrical-craftsman' ? null : 40};
    curriculum.exams[programId] = examName;
    curriculum.tracks.push({id: profileId, programId, profileId, grade: program.name,
      name: '필기 · 자체 연습', source: programId, subjectIds, available: true});
    for (const subjectId of subjectIds) {
      const file = new URL('../mobile/content/technical/' + subjectId + '.json', import.meta.url);
      const subject = JSON.parse(await readFile(file, 'utf8'));
      validatePracticeSubject(subject, subjectId);
      const unit = subject.name;
      curriculum.subjects.push({id: subjectId, name: unit, short: unit.slice(0, 2), icon: 'book',
        description: examName, tint: '#e2f3ee', color: '#246959'});
      curriculum.units.push({id: 'unit-' + subjectId, subjectId, label: unit, sourceLabels: [unit]});
      for (const {number, prompt, options, answer, explanation} of subject.items) {
        if (prompts.has(prompt)) throw Error('중복 필기 연습 문항: ' + prompt);
        prompts.add(prompt);
        questions.push({
          id: 'practice-2026-' + subjectId + '-' + String(number).padStart(2, '0'),
          programId, profileId, subjectId, unit, kind: 'sample', publishReady: true,
          examType: programId, examName, examId, year: 2026, number, subjectNumber: number,
          prompt, options, answer, explanation, source: '스마트 기출 자체 제작', media: [],
          verification: {officialAnswersVerified: false, expertReviewed: false,
            currentStandardReviewed: false, explanationStatus: 'self-authored-draft'},
        });
      }
    }
  }
  return questions;
}
