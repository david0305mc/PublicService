import {readFile} from 'node:fs/promises';

// A foundation set plus seven independent forecast papers per qualification. The syllabus year is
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
    const {prompt, options, answer, explanation, circuit} = item;
    if (circuit !== undefined) {
      // DC source, series resistance, shunt, load. A fifth flag puts all three in series.
      if (!Array.isArray(circuit) || ![4,5].includes(circuit.length) ||
          (circuit.length === 5 && circuit[4] !== 'series') ||
          !Number.isInteger(circuit[0]) || circuit[0] <= 0 || !prompt.includes(circuit[0]+' V') ||
          !circuit.slice(1,3).every(r => Number.isInteger(r) && r >= 0) ||
          !(circuit[3] === 'RL' || (Number.isInteger(circuit[3]) && circuit[3] > 0)) ||
          !circuit.slice(1,4).every(r => !r || prompt.includes(r === 'RL' ? r : r+' Ω')))
        throw Error('회로도 조건 오류: ' + id + '/' + (i + 1));
    }
    if (item.number !== i + 1 || !valid(prompt) || !valid(explanation) ||
        !Array.isArray(options) || options.length !== 4 || new Set(options).size !== 4 ||
        !options.every(valid) || !Number.isInteger(answer) || answer < 0 || answer > 3)
      throw Error('필기 연습 문항 오류: ' + id + '/' + (i + 1));
  }
}

export async function addTechnicalPractice(curriculum, rules) {
  const questions = [];
  const forecasts = [];
  const olderForecasts = [];
  const prompts = new Set();
  for (const [programId, code, minutes, subjectIds] of programs) {
    const program = rules.programs.find(p => p.id === programId);
    const profileId = programId + '-written';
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
      const forecast = JSON.parse(await readFile(new URL('forecast/' + subjectId + '.json', file), 'utf8'));
      if (forecast.id !== subjectId || forecast.name !== unit ||
          forecast.sets?.map(set => set.year).join() !== '2020,2021,2022,2023,2024,2025,2026')
        throw Error('실전 예상 연도 또는 과목 오류: ' + subjectId);
      for (const set of forecast.sets) {
        if (!Number.isInteger(set.year)) throw Error('실전 예상 연도 오류');
        validatePracticeSubject({...forecast, items: set.items}, subjectId);
      }
      const papers = [{year: 2026, items: subject.items, foundation: true}, ...forecast.sets.map(({year, items}) => ({year, items}))];
      for (const {year, items, foundation} of papers) {
        const series = foundation ? 'practice' : 'forecast';
        const examId = profileId + '-' + year + '-' + series;
        for (const {number, prompt, options, answer, explanation, circuit} of items) {
          if (prompts.has(prompt)) throw Error('중복 필기 연습 문항: ' + prompt);
          prompts.add(prompt);
          const destination = foundation ? questions : year < 2024 ? olderForecasts : forecasts;
          destination.push({
            id: series + '-' + year + '-' + subjectId + '-' + String(number).padStart(2, '0'),
            programId, profileId, subjectId, unit, kind: 'sample', publishReady: true,
            examType: programId, examName: foundation ? examName : program.name + ' 실전 예상',
            examId, year, number, subjectNumber: number,
            prompt, options, answer, explanation, source: '스마트 기출 자체 제작', media: [],
            ...(circuit ? {circuit} : {}),
            verification: {officialAnswersVerified: false, expertReviewed: false,
              currentStandardReviewed: false, explanationStatus: 'self-authored-draft'},
          });
        }
      }
    }
  }
  return [...questions, ...forecasts, ...olderForecasts];
}
